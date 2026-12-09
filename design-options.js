export const partOptions = {
  body: ["blob", "round", "tall", "bean", "pear"],
  eyes: ["dot", "big", "sleepy", "star"],
  mouth: ["smile", "open", "fang", "cat"],
  head: ["none", "ears", "horns", "leaf", "fin", "antennae"],
  tail: ["none", "curl", "fintail", "bolt", "fluff"],
  pattern: ["none", "belly", "spots", "stripes"]
};
export const colourOptions = [
  "Fern", "Gold", "Ember", "Coral", "Mist", "Tide", "Iris", "Cloud", "Slate", "Sand",
  "Mint", "Teal", "Lime", "Emerald", "Forest", "Olive", "Lemon", "Amber", "Copper", "Chocolate",
  "Rust", "Cherry", "Crimson", "Rose", "Magenta", "Plum", "Lavender", "Royal Blue",
  "Navy", "Ice Blue", "Turquoise", "Black", "Silver", "White"
];
export const elementOptions = ["Grove", "Flame", "Tide", "Storm", "Cosmic"];
export const ideaGoals = {
  dragon: "Make it look more like a little dragon, keeping the current element.",
  element: "Make its shape, markings and palette feel more connected to its current element.",
  heroic: "Make it look like the hero of its own adventure, with a bold silhouette and confident expression.",
  surprise: "Invent a distinctive variation with an unexpected, coherent combination. Change the element only if it suits the design."
};

export function validDesign(design) {
  return !!design && elementOptions.includes(design.type) &&
    Array.isArray(design.colours) && design.colours.length === 2 &&
    design.colours.every(colour => colourOptions.includes(colour)) &&
    Object.keys(partOptions).every(part => partOptions[part].includes(design.parts?.[part]));
}
