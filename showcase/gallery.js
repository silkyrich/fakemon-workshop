const api = "https://fakemon-portraits.silkyrich.workers.dev";
const idFormat = /^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i;
const collator = new Intl.Collator("en-GB", { numeric: true });
const filters = [
  { field: "edition", all: "All editions", unlisted: "Unassigned edition" },
  { field: "region", all: "All regions", unlisted: "Region not listed" },
  { field: "element", all: "All elements", unlisted: "Element not listed" }
];
const missingValue = "unlisted";
const $ = id => document.getElementById(id);

let collection;
let navigation = 0;

function element(tag, content) {
  const node = document.createElement(tag);
  if (content) node.textContent = content;
  return node;
}

function metadata(record, field) {
  const value = record[field];
  if (typeof value === "string") return value.trim();
  return typeof value === "number" && Number.isFinite(value) ? String(value) : "";
}

function filterKey(value) {
  return value ? "value:" + value : missingValue;
}

function countLabel(count) {
  return count + (count === 1 ? " creature" : " creatures");
}

function description(record, fields) {
  return fields.map(field => metadata(record, field)).filter(Boolean).join(" · ");
}

function art(record, asThumbnail = false) {
  const image = element("img");
  if (asThumbnail) image.loading = "lazy";
  image.alt = asThumbnail ? "" : description(record, ["name", "element", "stage"]);
  image.src = api + "/portraits/" + record.id + "/image";
  return image;
}

async function read(path) {
  const response = await fetch(api + path);
  if (!response.ok) throw new Error("Gallery entry unavailable");
  return response.json();
}

function creatures() {
  collection ??= read("/gallery").then(records => {
    if (!Array.isArray(records)) throw new Error("Gallery unavailable");
    return records.filter(record => record && idFormat.test(record.id) && metadata(record, "name"));
  }).catch(error => {
    collection = undefined;
    throw error;
  });
  return collection;
}

function choices(records, filter) {
  const names = new Set(records.map(record => metadata(record, filter.field)));
  const choices = [...names].filter(Boolean).sort(collator.compare);
  const options = choices.map(name => new Option(name, filterKey(name)));
  if (names.has("")) options.push(new Option(filter.unlisted, missingValue));
  return [new Option(filter.all, ""), ...options];
}

function prepareFilters(records) {
  const query = new URLSearchParams(location.search);
  for (const filter of filters) {
    const control = $(filter.field + "-filter");
    control.replaceChildren(...choices(records, filter));
    const selected = query.get(filter.field) ?? "";
    control.value = [...control.options].some(option => option.value === selected) ? selected : "";
  }
}

function syncFilterURL() {
  const url = new URL(location.href);
  for (const { field } of filters) {
    const value = $(field + "-filter").value;
    if (value) url.searchParams.set(field, value);
    else url.searchParams.delete(field);
  }
  history.replaceState(null, "", url);
}

function groupByEdition(records) {
  const groups = new Map();
  for (const record of records) {
    const edition = metadata(record, "edition");
    if (!groups.has(edition)) groups.set(edition, []);
    groups.get(edition).push(record);
  }
  return [...groups].sort(([left], [right]) => {
    if (!left || !right) return Number(!left) - Number(!right);
    return collator.compare(left, right);
  });
}

function creatureCard(record) {
  const card = element("article");
  card.className = "card";
  const link = element("a");
  link.href = "#creature=" + record.id;
  const details = element("div");
  details.className = "card-details";
  details.append(element("h3", record.name));
  const caption = description(record, ["region", "element", "stage"]);
  if (caption) details.append(element("p", caption));
  link.append(art(record, true), details);
  card.append(link);
  return card;
}

function editionSection(edition, records, index) {
  const group = element("section");
  group.className = "edition";
  const title = element("h2", edition || filters[0].unlisted);
  title.id = "edition-group-" + index;
  group.setAttribute("aria-labelledby", title.id);

  const heading = element("div");
  heading.className = "edition-heading";
  const count = element("p", countLabel(records.length));
  heading.append(title, count);

  const grid = element("div");
  grid.className = "grid";
  grid.append(...records.map(creatureCard));

  group.append(heading, grid);
  return group;
}

function renderGallery(records) {
  const selected = filters.map(({ field }) => [field, $(field + "-filter").value]);
  const visible = records.filter(record => selected.every(([field, value]) =>
    !value || value === filterKey(metadata(record, field))
  ));
  const groups = groupByEdition(visible);
  $("gallery-cards").replaceChildren(...groups.map(([edition, records], index) => editionSection(edition, records, index)));
  $("gallery-status").textContent = !records.length
    ? "Published creatures will appear here."
    : visible.length
      ? countLabel(visible.length) + (visible.length < records.length ? " shown" : " published")
      : "No creatures match these filters.";
}

function portrait(record) {
  const panel = element("article");
  panel.className = "portrait";
  const heading = element("h1", record.name);
  const details = element("dl");
  for (const [label, value] of [
    ["Dex edition", metadata(record, "edition")],
    ["Region", metadata(record, "region")],
    ["Element", metadata(record, "element")],
    ["Evolution", metadata(record, "stage")],
    ["Art style", metadata(record, "styleTitle") || metadata(record, "style")]
  ]) {
    if (!value) continue;
    const pair = element("div");
    pair.append(element("dt", label), element("dd", value));
    details.append(pair);
  }
  panel.append(art(record), heading, details);
  return panel;
}

async function show() {
  const current = ++navigation;
  const id = new URLSearchParams(location.hash.slice(1)).get("creature");
  $("gallery").hidden = !!id;
  $("detail").hidden = !id;
  document.title = "Fakemon Field Guide";

  if (id) {
    $("back").href = location.pathname + location.search + "#";
    $("detail-card").replaceChildren(element("p", "Loading the creature…"));
    try {
      if (!idFormat.test(id)) throw new Error("Invalid creature link");
      const record = await read("/gallery/" + id);
      if (current !== navigation) return;
      $("detail-card").replaceChildren(portrait(record));
      document.title = record.name + " · Fakemon Field Guide";
    } catch {
      if (current === navigation) $("detail-card").replaceChildren(element("p", "This creature is unavailable."));
    }
    return;
  }

  try {
    const records = await creatures();
    if (current !== navigation) return;
    prepareFilters(records);
    $("gallery-filters").hidden = records.length === 0;
    renderGallery(records);
  } catch {
    if (current === navigation) $("gallery-status").textContent = "The field guide is temporarily unavailable.";
  }
}

for (const { field } of filters) {
  $(field + "-filter").addEventListener("change", async () => {
    syncFilterURL();
    renderGallery(await creatures());
  });
}
window.addEventListener("hashchange", show);
show();
