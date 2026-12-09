const styles = {
  animated: {
    title: "Animated Adventure",
    direction: "expressive animated adventure art with bold shapes, painted lighting and a lively pose"
  },
  field: {
    title: "Painted Field Guide",
    direction: "an illustrated naturalist’s plate in watercolour and coloured pencil, with specimen-like clarity and fine botanical details"
  },
  card: {
    title: "Collector Card",
    direction: "a polished fantasy trading-card illustration with vivid rim light, a heroic pose and elemental effects, without a card frame or lettering"
  },
  manga: {
    title: "Manga Ink",
    direction: "an original adventure manga splash illustration with confident brush ink, expressive speed lines and hand-placed screentone, keeping the creature’s distinctive colours as selective accents"
  },
  clay: {
    title: "Clay Diorama",
    direction: "a photograph of a handmade stop-motion clay creature in a tiny physical set, with fingerprints in the clay, tactile miniature props and warm studio light"
  },
  pixel: {
    title: "Pixel Arcade",
    direction: "a crisp 32-bit pixel-art game portrait with deliberate clusters of square pixels, a limited palette and no smoothing"
  },
  storybook: {
    title: "Storybook",
    direction: "a warm classic picture-book illustration in gouache on textured paper, with soft edges, composed scenery and a gentle, playful expression"
  }
};

const habitats = {
  Grove: "an emerald forest clearing",
  Flame: "warm volcanic rock with floating embers",
  Tide: "a turquoise rock pool",
  Storm: "a twilight bluff with tiny sparks",
  Cosmic: "a violet star-lit clearing"
};

const roleDirections = {
  sculpt: "a workshop sculpt. Match its body proportions, silhouette, colour placement, face, crest, tail and any wings or crown",
  sketch: "a hand-drawn concept sketch. Carry over its intentional shapes, markings and accessories. Interpret rough marks as construction lines unless they describe a feature; translate the drawing into the selected illustration style",
  photo: "a visual reference photo. Borrow relevant creature shapes, colours, textures or distinctive details. Leave out the photo’s background and any identifiable people or personal details"
};

const maxReferenceLength = 825_000;
const maxAdditionalReferences = 3;
const pngSignature = [137, 80, 78, 71, 13, 10, 26, 10];

export const maxRenderInputLength = (1 + maxAdditionalReferences) * maxReferenceLength + 4096;
export const imageModel = "openai/gpt-image-2";
export const imageSettings = Object.freeze({
  quality: "high", size: "1024x1024", output_format: "webp", output_compression: 85
});

export function parseRenderInput(data) {
  if (typeof data?.style !== "string" || !Object.hasOwn(styles, data.style) ||
      typeof data.element !== "string" || !Object.hasOwn(habitats, data.element)) return null;
  const additional = data.additionalReferences ?? [];
  if (!Array.isArray(additional) || additional.length > maxAdditionalReferences) return null;
  const inputs = [{ role: data.referenceKind ?? "sculpt", reference: data.reference }, ...additional];
  const references = [];
  for (const input of inputs) {
    if (typeof input?.role !== "string" || !Object.hasOwn(roleDirections, input.role)) return null;
    const bytes = decodeReference(input.reference);
    if (!bytes) return null;
    references.push({ role: input.role, png: input.reference, bytes });
  }

  const style = styles[data.style];
  const directions = references.map((reference, index) =>
    `Reference ${index + 1} is ${roleDirections[reference.role]}.`);
  const priority = references.length > 1
    ? "Reference 1 defines the creature’s identity. Use the remaining references for compatible details and resolve conflicts in favour of reference 1. "
    : "";
  const prompt = "Create an original, friendly elemental creature portrait for an adventure workshop. " +
    directions.join(" ") + " " + priority +
    "Show one creature, whole body visible and centred with room around it. " +
    "Render the creature as " + style.direction + " in " + habitats[data.element] +
    ". No labels, titles, logos, existing franchise characters, weaponry or injury.";
  return { references, style: data.style, styleTitle: style.title, element: data.element, prompt };
}

function decodeReference(value) {
  if (typeof value !== "string" || value.length > maxReferenceLength ||
      !value.startsWith("iVBORw0KGgo")) return null;
  let bytes;
  try {
    bytes = Uint8Array.fromBase64(value, { lastChunkHandling: "strict" });
  } catch {
    return null;
  }
  if (bytes.length < 45 || !pngSignature.every((byte, index) => bytes[index] === byte)) return null;
  const header = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const hasIHDR = header.getUint32(8) === 13 && header.getUint32(12) === 0x49484452;
  const hasIEND = header.getUint32(bytes.length - 12) === 0 && header.getUint32(bytes.length - 8) === 0x49454e44;
  if (!hasIHDR || !hasIEND || header.getUint32(16) !== 384 || header.getUint32(20) !== 384) return null;
  return bytes;
}
