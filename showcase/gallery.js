const api = "https://fakemon-portraits.silkyrich.workers.dev";
const idFormat = /^[a-f0-9-]{36}$/i;
const $ = id => document.getElementById(id);

function element(tag, content) {
  const node = document.createElement(tag);
  if (content) node.textContent = content;
  return node;
}

function art(record) {
  const image = element("img");
  image.loading = "lazy";
  image.alt = record.name + ", " + record.element + " " + record.stage;
  image.src = api + "/portraits/" + record.id + "/image";
  return image;
}

async function read(path) {
  const response = await fetch(api + path);
  if (!response.ok) throw new Error("Gallery entry unavailable");
  return response.json();
}

async function show() {
  const id = new URLSearchParams(location.hash.slice(1)).get("creature");
  $("gallery").hidden = !!id;
  $("detail").hidden = !id;
  document.title = "Fakemon Field Guide";
  if (id) {
    $("detail-card").replaceChildren(element("p", "Loading the creature…"));
    try {
      if (!idFormat.test(id)) throw new Error();
      const record = await read("/gallery/" + id);
      if (location.hash !== "#creature=" + id) return;
      const panel = element("article");
      panel.className = "portrait";
      panel.append(art(record), element("h1", record.name), element("p", record.element + " · " + record.stage));
      $("detail-card").replaceChildren(panel);
      document.title = record.name + " · Fakemon Field Guide";
    } catch {
      $("detail-card").replaceChildren(element("p", "This creature is unavailable."));
    }
    return;
  }

  $("gallery-status").textContent = "Loading the field guide…";
  try {
    const records = await read("/gallery");
    $("gallery-status").textContent = records.length ? "" : "Published creatures will appear here.";
    $("gallery-cards").replaceChildren(...records.map(record => {
      const card = element("article");
      card.className = "card";
      const link = element("a");
      link.href = "#creature=" + record.id;
      link.append(art(record), element("h2", record.name), element("p", record.element + " · " + record.stage));
      card.append(link);
      return card;
    }));
  } catch {
    $("gallery-status").textContent = "The field guide is temporarily unavailable.";
  }
}

window.addEventListener("hashchange", show);
show();
