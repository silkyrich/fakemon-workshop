const encoder = new TextEncoder();
const decoder = new TextDecoder("utf-8", { fatal: true });
const algorithm = { name: "ECDSA", namedCurve: "P-256" };
const signAlgorithm = { name: "ECDSA", hash: "SHA-256" };
const origin = new URL("./", location.href);

export const sources = ["Maths", "Tutor", "Chores", "Gift", "Other"];

export function pack(value) {
  return bytesToText(encoder.encode(JSON.stringify(value)));
}

export function unpack(value) {
  return JSON.parse(decoder.decode(textToBytes(value)));
}

function bytesToText(bytes) {
  return btoa(String.fromCharCode(...bytes)).replaceAll("+", "-").replaceAll("/", "_").replace(/=+$/, "");
}

function textToBytes(text) {
  if (typeof text !== "string" || !/^[\w-]{1,4096}$/.test(text)) throw new Error("This code is incomplete.");
  return Uint8Array.from(atob(text.replaceAll("-", "+").replaceAll("_", "/")), char => char.charCodeAt(0));
}

export function read(key, fallback) {
  try { return JSON.parse(localStorage.getItem(key)) ?? fallback; }
  catch { return fallback; }
}

export function write(key, value) {
  localStorage.setItem(key, JSON.stringify(value));
}

export function link(kind, value) {
  const address = new URL(origin);
  address.hash = new URLSearchParams({ [kind]: value }).toString();
  return address.href;
}

export function codeFrom(value, kind) {
  const trimmed = value.trim();
  if (/^https?:\/\//.test(trimmed)) {
    const url = new URL(trimmed);
    if (url.origin !== origin.origin || url.pathname !== origin.pathname) throw new Error("Use a link from this workshop.");
    return new URLSearchParams(url.hash.slice(1)).get(kind) ?? "";
  }
  return trimmed;
}

export async function createIssuer() {
  const keys = await crypto.subtle.generateKey(algorithm, true, ["sign", "verify"]);
  return {
    publicKey: bytesToText(new Uint8Array(await crypto.subtle.exportKey("raw", keys.publicKey))),
    privateKey: await crypto.subtle.exportKey("jwk", keys.privateKey)
  };
}

export async function importIssuer(publicKey) {
  return crypto.subtle.importKey("raw", textToBytes(publicKey), algorithm, false, ["verify"]);
}

export async function issue(privateKey, grant) {
  const payload = pack(grant);
  const key = await crypto.subtle.importKey("jwk", privateKey, algorithm, false, ["sign"]);
  const signature = await crypto.subtle.sign(signAlgorithm, key, encoder.encode(payload));
  return "FK1." + payload + "." + bytesToText(new Uint8Array(signature));
}

export async function verify(code, issuer) {
  const [version, payload, signature, ...extra] = code.split(".");
  if (version !== "FK1" || !payload || !signature || extra.length) throw new Error("Enter a complete parent credit code.");
  if (!issuer) throw new Error("Open your parent’s pairing link first.");
  const key = await importIssuer(issuer);
  const valid = await crypto.subtle.verify(signAlgorithm, key, textToBytes(signature), encoder.encode(payload));
  if (!valid) throw new Error("This code was issued by a different parent device or was changed.");
  const grant = unpack(payload);
  if (!grant || typeof grant.id !== "string" || !/^[\da-f-]{36}$/i.test(grant.id) ||
      !Number.isInteger(grant.amount) || grant.amount < 1 || grant.amount > 500 || !sources.includes(grant.source)) {
    throw new Error("This credit grant is invalid.");
  }
  return grant;
}

export function readReceipt(text) {
  const match = /\bMS1\.([\w-]{1,1200})\b/.exec(text.trim());
  if (!match) throw new Error("Paste the receipt shared from Math Steps.");
  const receipt = unpack(match[1]);
  const validId = receipt?.source === "daily" ? /^\d{4}-\d{2}-\d{2}$/ : /^[\da-f-]{36}$/i;
  if (!["daily", "practice"].includes(receipt?.source) || typeof receipt.id !== "string" || !validId.test(receipt.id) ||
      typeof receipt.equation !== "string" || !/^\d{1,6}(?: [+−×÷] \d{1,6}){1,5}$/.test(receipt.equation)) {
    throw new Error("That Math Steps receipt is invalid.");
  }
  return receipt;
}

export function withLock(name, update) {
  return navigator.locks.request("fakemon-" + name, update);
}

export async function copy(input, status) {
  try {
    await navigator.clipboard.writeText(input.value);
    status.textContent = "Copied.";
  } catch {
    input.focus();
    input.select();
    status.textContent = "Select and copy the link.";
  }
}
