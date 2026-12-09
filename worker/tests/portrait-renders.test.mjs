import assert from "node:assert/strict";
import { createHash, randomUUID } from "node:crypto";
import { readFileSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import test from "node:test";
import { crc32, deflateSync } from "node:zlib";
import worker from "../portrait-worker.js";

const owner = "FP1." + "1".repeat(64);
const visitor = "FP1." + "2".repeat(64);
const ownerHash = sha256(owner);

function sha256(bytes) {
  return createHash("sha256").update(bytes).digest("hex");
}

function png(grey, size = 384) {
  function chunk(name, payload = Buffer.alloc(0)) {
    const data = Buffer.concat([Buffer.from(name), payload]);
    const length = Buffer.alloc(4);
    length.writeUInt32BE(payload.length);
    const checksum = Buffer.alloc(4);
    checksum.writeUInt32BE(crc32(data));
    return Buffer.concat([length, data, checksum]);
  }
  const header = Buffer.alloc(13);
  header.writeUInt32BE(size);
  header.writeUInt32BE(size, 4);
  header[8] = 8;
  const scanline = Buffer.alloc(size + 1, grey);
  scanline[0] = 0;
  const pixels = Buffer.concat(Array.from({ length: size }, () => scanline));
  return Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", header),
    chunk("IDAT", deflateSync(pixels)), chunk("IEND")
  ]);
}

function setup() {
  const sqlite = new DatabaseSync(":memory:");
  sqlite.exec(readFileSync(new URL("../schema.sql", import.meta.url), "utf8"));
  const device = sqlite.prepare("INSERT INTO ai_devices(hash, created) VALUES (?, 1)");
  device.run(ownerHash);
  device.run(sha256(visitor));
  const calls = [];
  const env = {
    DB: {
      prepare(query) {
        const statement = sqlite.prepare(query);
        function bind(...values) {
          return {
            run: () => ({ meta: statement.run(...values) }),
            first: () => statement.get(...values),
            all: () => ({ results: statement.all(...values) })
          };
        }
        return { ...bind(), bind };
      },
      batch(statements) {
        sqlite.exec("BEGIN");
        try {
          const result = statements.map(statement => statement.run());
          sqlite.exec("COMMIT");
          return result;
        } catch (error) {
          sqlite.exec("ROLLBACK");
          throw error;
        }
      }
    },
    AI: {
      async run(model, input, options) {
        calls.push({ model, input, options });
        return { result: { image: png(79).toString("base64") } };
      }
    }
  };
  function call(path, { key = owner, body, origin } = {}) {
    const headers = new Headers();
    if (key) headers.set("Authorization", "Bearer " + key);
    if (origin) headers.set("Origin", origin);
    if (body !== undefined) headers.set("Content-Type", "application/json");
    return worker.fetch(new Request("https://worker.invalid" + path, {
      method: body === undefined ? "GET" : "POST",
      body: body === undefined ? undefined : JSON.stringify(body),
      headers
    }), env, { waitUntil() {} });
  }
  return { call, calls, sqlite };
}

test("renders with the legacy contract and leaves existing portraits readable", async () => {
  const { call, calls, sqlite } = setup();
  const legacyID = randomUUID();
  sqlite.prepare(`INSERT INTO portraits(id, pass_hash, request_key, created, state, image)
    VALUES (?, ?, ?, 1, 'ready', ?)`).run(legacyID, ownerHash, randomUUID(), png(55).toString("base64"));
  const legacy = await call("/portraits/" + legacyID);
  assert.deepEqual(await legacy.json(), { id: legacyID, state: "ready" });
  assert.equal((await call("/portraits/" + legacyID + "/image")).status, 200);

  const input = { request: randomUUID(), reference: png(123).toString("base64"), element: "Grove", style: "field" };
  const created = await call("/portraits", { body: input });
  const result = await created.json();
  assert.equal(created.status, 200);
  assert.equal(result.state, "ready");
  assert.equal(calls.length, 1);
  const info = await (await call("/portraits/" + result.id)).json();
  assert.equal(info.provenance.style, "field");
  assert.equal(info.provenance.references[0].role, "sculpt");
  assert.equal(info.provenance.creature, null);
});

test("stores ordered exact inputs and model provenance, once per request", async () => {
  const { call, calls } = setup();
  const sketch = png(19);
  const photo = png(181);
  const first = {
    request: randomUUID(), creature: randomUUID(), style: "manga", element: "Storm",
    edition: "Storm Season", region: "North Crags",
    referenceKind: "sketch", reference: sketch.toString("base64"),
    additionalReferences: [{ role: "photo", reference: photo.toString("base64") }]
  };
  const responses = await Promise.all([call("/portraits", { body: first }), call("/portraits", { body: first })]);
  const [original, retried] = await Promise.all(responses.map(response => response.json()));
  assert.equal(original.id, retried.id);
  assert.equal(calls.length, 1);
  const [render] = calls;
  assert.equal(render.model, "openai/gpt-image-2");
  assert.deepEqual(render.input.images, [first.reference, first.additionalReferences[0].reference]
    .map(encoded => "data:image/png;base64," + encoded));
  assert.match(render.input.prompt, /Reference 1 is a hand-drawn concept sketch/);
  assert.match(render.input.prompt, /Reference 2 is a visual reference photo/);
  assert.match(render.input.prompt, /manga splash illustration/);
  assert.doesNotMatch(render.input.prompt, /Storm Season|North Crags/);

  const path = "/portraits/" + original.id;
  const detail = await (await call(path)).json();
  assert.deepEqual(detail.provenance.references, [
    { position: 0, role: "sketch", sha256: sha256(sketch) },
    { position: 1, role: "photo", sha256: sha256(photo) }
  ]);
  assert.equal(detail.provenance.style, "manga");
  assert.equal(detail.provenance.creature, first.creature);
  assert.equal(detail.provenance.prompt, render.input.prompt);
  assert.equal(detail.provenance.settings.quality, "high");
  assert.equal(detail.provenance.edition, "Storm Season");
  assert.equal(detail.provenance.region, "North Crags");
  assert.equal((await call("/gallery/" + original.id, { key: null })).status, 404);

  const recovered = await call(path + "/reference/1");
  assert.equal(recovered.status, 200);
  assert.equal(recovered.headers.get("Content-Type"), "image/png");
  assert.equal(recovered.headers.get("Cache-Control"), "no-store");
  assert.equal(recovered.headers.get("ETag"), '"' + sha256(photo) + '"');
  assert.deepEqual(Buffer.from(await recovered.arrayBuffer()), photo);

  const history = await (await call("/portraits?creature=" + first.creature.toUpperCase())).json();
  assert.equal(history.portraits.length, 1);
  assert.equal(history.portraits[0].styleTitle, "Manga Ink");
  assert.equal(history.portraits[0].edition, "Storm Season");
  assert.equal(history.portraits[0].region, "North Crags");
  assert.equal(history.next, null);
  const otherHistory = await (await call("/portraits?creature=" + first.creature, { key: visitor })).json();
  assert.deepEqual(otherHistory.portraits, []);
  assert.equal((await call(path, { key: visitor })).status, 404);
  assert.equal((await call(path + "/reference/1", { key: visitor })).status, 404);
});

test("shares finished portraits while keeping original references and metadata private", async () => {
  const { call } = setup();
  const body = {
    request: randomUUID(), creature: randomUUID(), element: "Tide", style: "clay", edition: "Draft Edition",
    referenceKind: "photo", reference: png(197).toString("base64")
  };
  const { id } = await (await call("/portraits", { body })).json();
  const path = "/portraits/" + id;
  const origin = "https://fakemon.richmorgan.co.uk";
  assert.equal((await call(path + "/image", { key: null, origin })).status, 404);
  const publish = {
    name: "Glimmerfin", element: "Tide", stage: 1, edition: "  Collector’s Trial  ",
    region: "Upper Tide / East", style: "fake-style", styleTitle: "Fake Title"
  };
  assert.equal((await call(path + "/publish", { body: publish })).status, 200);

  const publicImage = await call(path + "/image", { key: null, origin });
  assert.equal(publicImage.status, 200);
  assert.equal(publicImage.headers.get("Access-Control-Allow-Origin"), origin);
  assert.equal((await call(path + "/reference/0", { key: null, origin })).status, 403);
  assert.equal((await call(path + "/reference/0", { key: null })).status, 401);
  const publicEntry = await (await call("/gallery/" + id, { key: null, origin })).json();
  assert.deepEqual(publicEntry, {
    id, name: "Glimmerfin", element: "Tide", stage: "Vanguard",
    edition: "Collector’s Trial", region: "Upper Tide / East", style: "clay", styleTitle: "Clay Diorama"
  });
  const publicList = await (await call("/gallery", { key: null, origin })).json();
  assert.deepEqual(publicList, [publicEntry]);
  const detail = await (await call(path)).json();
  assert.equal(detail.provenance.published, true);
});

test("updates labels without losing values on legacy publishes and keeps older cards readable", async () => {
  const { call, sqlite } = setup();
  const id = randomUUID();
  sqlite.prepare(`INSERT INTO portraits(id, pass_hash, request_key, created, state, image)
    VALUES (?, ?, ?, 1, 'ready', ?)`).run(id, ownerHash, randomUUID(), png(89).toString("base64"));
  const publishPath = "/portraits/" + id + "/publish";
  const base = { name: "Moonwake", element: "Cosmic", stage: 0 };
  const galleryPath = "/gallery/" + id;
  const publicCard = async () => (await call(galleryPath, { key: null })).json();
  const initial = await call(publishPath, { body: base });
  assert.equal(initial.status, 200);
  assert.deepEqual(await initial.json(), { id, published: true });
  assert.deepEqual(await publicCard(), {
    id, name: "Moonwake", element: "Cosmic", stage: "Hatchling",
    edition: null, region: null, style: null, styleTitle: null
  });

  const labels = { edition: "First Edition", region: "Îles d’Ambre" };
  const visitorPublish = await call(publishPath, { body: { ...base, ...labels }, key: visitor });
  assert.equal(visitorPublish.status, 404);
  assert.equal((await publicCard()).edition, null);

  const fromWorkshop = await call(publishPath, { body: { ...base, ...labels } });
  assert.equal(fromWorkshop.status, 200);
  assert.equal((await publicCard()).edition, "First Edition");

  const fromOlderWorkshop = await call(publishPath, { body: { ...base, name: "Moonwake Blue" } });
  assert.equal(fromOlderWorkshop.status, 200);
  const renamed = await publicCard();
  assert.equal(renamed.name, "Moonwake Blue");
  assert.equal(renamed.edition, "First Edition");
  assert.equal(renamed.region, "Îles d’Ambre");
  assert.equal(renamed.style, null);

  for (const badLabels of [{ edition: "a".repeat(33) }, { region: "<img>" }, { region: ["fake"] }]) {
    assert.equal((await call(publishPath, { body: { ...base, ...badLabels } })).status, 400);
    assert.deepEqual(await publicCard(), renamed);
  }

  const cleared = await call(publishPath, { body: { ...base, edition: "" } });
  assert.equal(cleared.status, 200);
  assert.equal((await publicCard()).edition, null);
  assert.equal((await publicCard()).region, "Îles d’Ambre");
  const privateCard = await (await call("/portraits/" + id)).json();
  assert.deepEqual(privateCard, { id, state: "ready" });
  const health = await (await call("/health", { key: null })).json();
  assert.equal(health.renderReferences, true);
});

test("rejects invalid role, type, cropped dimensions and excess references before inference", async () => {
  const { call, calls, sqlite } = setup();
  const reference = png(44).toString("base64");
  const common = { request: randomUUID(), element: "Flame", style: "pixel", reference };
  const invalid = [
    { referenceKind: "video" }, { referenceKind: ["sketch"] }, { style: ["animated"] },
    { reference: png(17, 383).toString("base64") }, { reference: reference.slice(0, -16) },
    { additionalReferences: [{ role: "unknown", reference }] },
    { additionalReferences: Array.from({ length: 4 }, () => ({ role: "photo", reference })) },
    { creature: "a-name-is-not-an-id" }, { edition: "a".repeat(33) }, { region: "Broken\nLabel" }
  ];
  for (const override of invalid) {
    assert.equal((await call("/portraits", { body: { ...common, ...override } })).status, 400);
  }
  assert.equal(calls.length, 0);
  assert.equal(sqlite.prepare("SELECT COUNT(*) AS n FROM portraits").get().n, 0);
});
