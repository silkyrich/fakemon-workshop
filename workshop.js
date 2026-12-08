import { codeFrom, copy, importIssuer, link, pack, read, unpack, verify, withLock, write } from "./credits.js";

const $ = id => document.getElementById(id);
const { CATALOG, renderFakemon } = window.FK;
const types = {
  Grove: { colours: ["#123e34", "#527f5b", "#f7da86"], move: "Thorn Shield", icon: "❋" },
  Flame: { colours: ["#502721", "#a35432", "#ffc966"], move: "Ember Rush", icon: "▲" },
  Tide: { colours: ["#153853", "#397887", "#b8fff1"], move: "Tidal Turn", icon: "≈" },
  Storm: { colours: ["#252b56", "#6861a0", "#f3d589"], move: "Thunder Dash", icon: "ϟ" },
  Cosmic: { colours: ["#31234d", "#834d91", "#ffb9d9"], move: "Starburst", icon: "✧" }
};
const names = ["Bramblefin", "Flintwing", "Mosswhisk", "Riftfang", "Shellspark", "Mistbit", "Duskflare", "Glintail"];
const palettes = {
  Fern: "#83c77d", Gold: "#f9d574", Ember: "#f68564", Coral: "#efa5b7", Mist: "#a5dfda",
  Tide: "#6db1df", Iris: "#b8a8fa", Cloud: "#e8edf4", Slate: "#8990ae", Sand: "#cbab82"
};
const groups = { body: "Body", head: "Crest", eyes: "Eyes", mouth: "Face", tail: "Tail", pattern: "Markings", colours: "Colours" };
const labels = { blob:"Bud", round:"Orb", tall:"Tower", bean:"Sprout", pear:"Pod", fin:"Fin", fintail:"Fin",
  dot:"Bright", big:"Wide", sleepy:"Sleepy", star:"Star", none:"None", cat:"Grin", open:"Open",
  horns:"Horns", leaf:"Leaf", ears:"Ears", antennae:"Feelers", belly:"Belly", fluff:"Fluff",
  curl:"Curl", bolt:"Bolt", spots:"Spots", stripes:"Stripes", fang:"Fang", smile:"Smile" };
const stages = ["Hatchling", "Vanguard", "Champion"];
const evolutionCosts = [15, 30];
const key = "fakemon.workshop.v1";
const newState = () => ({ creatures: [], issuer: null, ledger: [] });
const load = () => read(key, newState());
const balance = state => state.ledger.reduce((total, entry) => total + entry.amount, 0);
const pick = items => items[Math.floor(Math.random() * items.length)];
const cleanName = value => value.trim().replace(/\s+/g, " ");
const validName = name => name.length >= 2 && name.length <= 24 && /^[\p{L}\p{N}][\p{L}\p{M}\p{N} ’'-]*$/u.test(name);
const newDraft = () => ({
  id: crypto.randomUUID(), name: "Bramblefin", type: "Grove", colours: ["Fern", "Gold"], stage: 0,
  parts: { body: "bean", head: "horns", eyes: "big", mouth: "fang", tail: "fluff", pattern: "spots" }
});
let draft = newDraft();
let group = "body";
let page = "workshop";

function checkedCreature(value) {
  if (!value || typeof value.name !== "string" || !validName(value.name) || !Object.hasOwn(types, value.type) ||
      !Number.isInteger(value.stage) || !stages[value.stage] || !Array.isArray(value.colours) || value.colours.length !== 2 ||
      !value.colours.every(colour => Object.hasOwn(palettes, colour)) ||
      !Object.keys(CATALOG).every(part => CATALOG[part].includes(value.parts?.[part]))) return null;
  return {
    name: value.name, type: value.type, stage: value.stage, colours: value.colours.slice(),
    parts: Object.fromEntries(Object.keys(CATALOG).map(part => [part, value.parts[part]]))
  };
}

function art(creature) {
  return renderFakemon({ ...creature, colors: creature.colours.map(colour => palettes[colour]) });
}

function scene(element, type) {
  const [background, glow, spark] = types[type].colours;
  element.style.setProperty("--scene", background);
  element.style.setProperty("--glow", glow);
  element.style.setProperty("--spark", spark);
}

function button(text, className, handler) {
  const element = document.createElement("button");
  element.type = "button";
  element.className = className;
  element.textContent = text;
  element.addEventListener("click", handler);
  return element;
}

function visiblePanel(panel) {
  page = panel;
  for (const name of ["workshop", "dex", "showcase"]) $(name).hidden = name !== panel;
  for (const name of ["workshop", "dex"]) {
    if (name === panel) $(name + "-tab").setAttribute("aria-current", "page");
    else $(name + "-tab").removeAttribute("aria-current");
  }
  if (panel === "dex") renderDex();
}

function go(panel) {
  if (location.hash) history.replaceState(null, "", location.pathname + location.search);
  visiblePanel(panel);
}

function refreshWallet() {
  const state = load();
  $("balance").textContent = balance(state);
  $("dex-count").textContent = state.creatures.length;
  $("wallet-summary").textContent = state.issuer
    ? balance(state) + " available. Evolutions cost 15 and 30 credits."
    : "Ask your parent for the pairing link and a reward code.";
  $("ledger").replaceChildren(...state.ledger.slice().reverse().map(entry => {
    const row = document.createElement("li");
    const amount = document.createElement("strong");
    amount.textContent = (entry.amount > 0 ? "+" : "") + entry.amount;
    row.append(entry.source, amount);
    return row;
  }));
}

function preview() {
  const name = draft.name || "Unnamed Fakemon";
  $("preview-name").textContent = name;
  $("preview-type").textContent = types[draft.type].icon + " " + draft.type;
  $("preview-stage").textContent = stages[draft.stage];
  $("preview-power").textContent = types[draft.type].move;
  $("preview").innerHTML = art(draft);
  $("preview").setAttribute("aria-label", name + ", " + draft.type + " " + stages[draft.stage].toLowerCase());
  scene($("scene"), draft.type);
  const cost = evolutionCosts[draft.stage];
  $("evolve").disabled = !cost;
  $("evolve").textContent = cost ? "Evolve · " + cost + " credits" : "Fully evolved";
}

function choices() {
  for (const element of $("elements").children) element.setAttribute("aria-pressed", String(element.dataset.key === draft.type));
  for (const tab of $("part-tabs").children) tab.setAttribute("aria-pressed", String(tab.dataset.key === group));
  $("part-legend").textContent = groups[group];
  $("part-legend").parentElement.hidden = group === "colours";
  $("colour-options").hidden = group !== "colours";
}

function renderPartOptions() {
  choices();
  if (group === "colours") {
    $("colour-options").replaceChildren(...["Body colour", "Accent colour"].map((title, slot) => {
      const fieldset = document.createElement("fieldset");
      const legend = document.createElement("legend");
      legend.textContent = title;
      const row = document.createElement("div");
      row.className = "swatches";
      for (const [name, colour] of Object.entries(palettes)) {
        const swatch = button("", "swatch", () => {
          draft.colours[slot] = name;
          preview();
          for (const other of row.children) other.setAttribute("aria-pressed", String(other === swatch));
        });
        swatch.setAttribute("aria-label", title + ": " + name);
        swatch.setAttribute("aria-pressed", String(name === draft.colours[slot]));
        const square = document.createElement("span");
        square.style.backgroundColor = colour;
        swatch.append(square);
        row.append(swatch);
      }
      fieldset.append(legend, row);
      return fieldset;
    }));
    return;
  }

  const row = $("part-options");
  row.replaceChildren(...CATALOG[group].map(value => {
    const option = button(labels[value], "part-card", () => {
      draft.parts[group] = value;
      preview();
      for (const other of row.children) other.setAttribute("aria-pressed", String(other === option));
    });
    option.setAttribute("aria-pressed", String(value === draft.parts[group]));
    const thumbnail = document.createElement("template");
    thumbnail.innerHTML = art({ ...draft, parts: { ...draft.parts, [group]: value } });
    const svg = thumbnail.content.firstElementChild;
    svg.setAttribute("aria-hidden", "true");
    option.prepend(svg);
    return option;
  }));
}

function edit(creature) {
  draft = { ...checkedCreature(creature), id: creature.id };
  group = "body";
  $("name").value = draft.name;
  $("status").textContent = "";
  preview();
  renderPartOptions();
  go("workshop");
}

async function storeCreature(evolve) {
  const creature = checkedCreature({ ...draft, name: cleanName(draft.name) });
  if (!creature) {
    $("status").textContent = "Give your creature a name of 2–24 letters or numbers.";
    $("name").focus();
    return;
  }
  const id = draft.id;
  try {
    const stored = await withLock("workshop", () => {
      const state = load();
      const index = state.creatures.findIndex(item => item.id === id);
      const stage = index < 0 ? 0 : state.creatures[index].stage;
      creature.stage = stage;
      if (evolve) {
        const cost = evolutionCosts[stage];
        if (!cost) throw new Error("This creature is fully evolved.");
        if (balance(state) < cost) throw new Error("You need " + (cost - balance(state)) + " more credits for this evolution.");
        creature.stage++;
        state.ledger.push({ amount: -cost, source: creature.name + " · " + stages[creature.stage] });
      }
      const item = { ...creature, id };
      if (index >= 0) state.creatures[index] = item;
      else state.creatures.unshift(item);
      write(key, state);
      return item;
    });
    draft.stage = stored.stage;
    draft.name = stored.name;
    $("name").value = draft.name;
    preview();
    renderPartOptions();
    refreshWallet();
    $("status").textContent = evolve
      ? stored.name + " evolved into a " + stages[stored.stage] + " and was saved to your Dex."
      : stored.name + " saved to your Dex.";
  } catch (error) {
    $("status").textContent = error.message;
  }
}

function showShare(creature) {
  const snapshot = checkedCreature(creature);
  if (!snapshot) return;
  $("share-url").value = link("creature", pack(snapshot));
  $("share-status").textContent = "";
  $("share-dialog").showModal();
}

function renderDex() {
  const creatures = load().creatures;
  $("dex-empty").hidden = creatures.length > 0;
  $("dex-grid").replaceChildren(...creatures.map(creature => {
    const card = document.createElement("article");
    card.className = "dex-card";
    const box = document.createElement("div");
    box.className = "scene";
    scene(box, creature.type);
    const image = document.createElement("div");
    image.className = "creature";
    image.innerHTML = art(creature);
    image.setAttribute("aria-hidden", "true");
    box.append(image);
    const title = document.createElement("h2");
    title.textContent = creature.name;
    const info = document.createElement("p");
    info.textContent = creature.type + " · " + stages[creature.stage];
    card.append(box, title, info, button("Edit", "outline", () => edit(creature)),
      button("Share", "outline", () => showShare(creature)));
    return card;
  }));
}

function showCard(creature) {
  $("showcase-title").textContent = creature.name;
  $("showcase-details").textContent = creature.type + " · " + stages[creature.stage] + " · " + types[creature.type].move;
  $("showcase-art").innerHTML = art(creature);
  $("showcase-art").setAttribute("aria-label", creature.name);
  scene($("showcase-scene"), creature.type);
  visiblePanel("showcase");
}

async function redeem(text) {
  const code = codeFrom(text, "grant");
  const initialIssuer = load().issuer;
  const grant = await verify(code, initialIssuer);
  await withLock("workshop", () => {
    const state = load();
    if (initialIssuer !== state.issuer) throw new Error("Pair the workshop and try again.");
    if (state.ledger.some(item => item.id === grant.id)) throw new Error("This reward has already been redeemed here.");
    state.ledger.push({ id: grant.id, source: grant.source, amount: grant.amount });
    write(key, state);
  });
  refreshWallet();
  $("grant-code").value = "";
  $("wallet-status").textContent = grant.amount + " credits added!";
}

async function openSharedLink() {
  const params = new URLSearchParams(location.hash.slice(1));
  if (params.has("creature")) {
    try {
      const creature = checkedCreature(unpack(params.get("creature")));
      if (creature) { showCard(creature); return; }
    } catch { /* The fallback below handles incomplete links. */ }
    go("workshop");
    $("status").textContent = "That field card link is incomplete.";
  } else if (params.has("pair")) {
    const issuer = params.get("pair");
    go("workshop");
    $("wallet").showModal();
    try {
      await importIssuer(issuer);
      await withLock("workshop", () => {
        const state = load();
        if (state.issuer && state.issuer !== issuer) throw new Error("This workshop is already paired.");
        if (!state.issuer) write(key, { ...state, issuer });
      });
      refreshWallet();
      $("wallet-status").textContent = "Parent device paired. Redeem a reward when you get one.";
    } catch (error) { $("wallet-status").textContent = error.message; }
  } else if (params.has("grant")) {
    const grant = params.get("grant");
    go("workshop");
    $("wallet").showModal();
    $("grant-code").value = grant;
    $("wallet-status").textContent = "Choose Redeem credits to add this reward.";
  } else {
    visiblePanel("workshop");
  }
}

for (const [type, detail] of Object.entries(types)) {
  const element = button(detail.icon + " " + type, "choice", () => {
    draft.type = type;
    preview();
    choices();
  });
  element.dataset.key = type;
  $("elements").append(element);
}
for (const [part, label] of Object.entries(groups)) {
  const element = button(label, "choice", () => {
    group = part;
    renderPartOptions();
  });
  element.dataset.key = part;
  $("part-tabs").append(element);
}
$("workshop-tab").addEventListener("click", () => go("workshop"));
$("dex-tab").addEventListener("click", () => go("dex"));
$("new-specimen").addEventListener("click", () => edit(newDraft()));
$("name").addEventListener("input", () => { draft.name = $("name").value; preview(); });
$("name-roll").addEventListener("click", () => {
  draft.name = pick(names.filter(name => name !== draft.name));
  $("name").value = draft.name;
  preview();
});
$("randomise").addEventListener("click", () => {
  draft.name = pick(names.filter(name => name !== draft.name));
  draft.type = pick(Object.keys(types));
  draft.colours = [pick(Object.keys(palettes)), pick(Object.keys(palettes))];
  draft.parts = Object.fromEntries(Object.entries(CATALOG).map(([part, values]) => [part, pick(values)]));
  $("name").value = draft.name;
  $("status").textContent = "";
  preview();
  renderPartOptions();
});
for (const [id, evolved] of [["save", false], ["evolve", true]]) {
  $(id).addEventListener("click", async () => {
    $("save").disabled = true;
    $("evolve").disabled = true;
    await storeCreature(evolved);
    $("save").disabled = false;
    $("evolve").disabled = !evolutionCosts[draft.stage];
  });
}
$("wallet-open").addEventListener("click", () => {
  refreshWallet();
  $("wallet").showModal();
});
$("redeem-form").addEventListener("submit", async event => {
  event.preventDefault();
  const submit = event.submitter;
  submit.disabled = true;
  try { await redeem($("grant-code").value); }
  catch (error) { $("wallet-status").textContent = error.message; }
  finally { submit.disabled = false; }
});
for (const close of document.querySelectorAll(".close-dialog")) close.addEventListener("click", () => close.closest("dialog").close());
$("copy-share").addEventListener("click", () => copy($("share-url"), $("share-status")));
window.addEventListener("hashchange", openSharedLink);
window.addEventListener("storage", event => {
  if (event.key !== key) return;
  refreshWallet();
  if (page === "dex") renderDex();
});
$("name").value = draft.name;
preview();
renderPartOptions();
refreshWallet();
openSharedLink();
