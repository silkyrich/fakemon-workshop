import { colourOptions, elementOptions, ideaGoals, partOptions, validDesign } from "../design-options.js";

const sites = new Set(["https://fakemon.richmorgan.co.uk", "https://silkyrich.github.io",
  "http://127.0.0.1:8739", "http://localhost:8000"]);
const styles = {
  animated: "expressive animated adventure game character art, bold shapes and soft detailed painted lighting",
  field: "a beautifully painted creature field guide plate, with natural textures and soft plant detail",
  card: "dramatically lit collectible creature portrait, rich color, polished fantasy character design"
};
const elements = {
  Grove: "an emerald forest clearing", Flame: "warm volcanic rock with floating embers",
  Tide: "a turquoise rock pool", Storm: "a twilight bluff with tiny sparks",
  Cosmic: "a violet star-lit clearing"
};
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const passFormat = /^FP1\.[a-f0-9]{64}$/;
const rewardFormat = /^FR1\.[a-f0-9]{64}$/;
const rewardSources = ["Maths", "Tutor", "Chores", "Gift", "Other"];
const stageNames = ["Hatchling", "Vanguard", "Champion"];
const encoder = new TextEncoder();
const maxInputLength = 180_000;
const seconds = () => Math.floor(Date.now() / 1000);

const json = (value, status = 200) => Response.json(value, { status, headers: { "Cache-Control": "no-store" } });
const problem = (message, status) => json({ error: message }, status);
const auth = request => request.headers.get("Authorization")?.match(/^Bearer (\S{1,150})$/)?.[1] ?? "";
const hex = bytes => Array.from(bytes, byte => byte.toString(16).padStart(2, "0")).join("");
const digest = value => crypto.subtle.digest("SHA-256", encoder.encode(value));
const hash = async value => hex(new Uint8Array(await digest(value)));

async function isAdmin(candidate, key) {
  if (!candidate || !key) return false;
  const [actual, expected] = await Promise.all([digest(candidate), digest(key)]);
  return crypto.subtle.timingSafeEqual(actual, expected);
}

async function limitedJSON(request, limit) {
  const reader = request.body?.getReader();
  if (!reader) return null;
  const chunks = [];
  let size = 0;
  try {
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      size += value.byteLength;
      if (size > limit) {
        await reader.cancel();
        return null;
      }
      chunks.push(value);
    }
    return JSON.parse(await new Blob(chunks).text());
  } catch {
    return null;
  } finally {
    reader.releaseLock();
  }
}

async function mint(request, env) {
  if (!await isAdmin(auth(request), env.PORTRAIT_ADMIN_KEY)) return problem("The parent portrait key is incorrect.", 401);
  const key = "FP1." + hex(crypto.getRandomValues(new Uint8Array(32)));
  await env.DB.prepare("INSERT INTO ai_devices(hash, created) VALUES (?, ?)")
    .bind(await hash(key), seconds()).run();
  return json({ pass: key }, 201);
}

async function suggest(request, env) {
  const data = await limitedJSON(request, 2500);
  if (!data || !Object.hasOwn(ideaGoals, data.goal) || !validDesign(data.design)) {
    return problem("Choose an idea to try for your current creature.", 400);
  }
  const schema = {
    type: "object",
    required: ["type", "colours", "parts"],
    properties: {
      type: { type: "string", enum: elementOptions },
      colours: { type: "array", minItems: 2, maxItems: 2, items: { type: "string", enum: colourOptions } },
      parts: {
        type: "object", required: Object.keys(partOptions),
        properties: Object.fromEntries(Object.entries(partOptions).map(([part, values]) =>
          [part, { type: "string", enum: values }]))
      }
    }
  };
  const design = { type: data.design.type, colours: data.design.colours,
    parts: Object.fromEntries(Object.keys(partOptions).map(part => [part, data.design.parts[part]])) };
  const result = await env.AI.run("@cf/meta/llama-3.3-70b-instruct-fp8-fast", {
    messages: [
      { role: "system", content: "You help a child design an original fantasy creature in a parts builder. " +
        "Return a JSON object with type, colours (body and contrast), and every parts field. Match the provided schema. " +
        "Follow the design goal and make a few meaningful changes to the current design. " +
        "Part meanings: bean is a sprout/round form; fang is a smile with a fang; star eyes are magical; fintail is a fish fin. " +
        "Preserve the current element except when the goal permits changing it. The available options are " + JSON.stringify(schema) },
      { role: "user", content: ideaGoals[data.goal] + " Current design: " + JSON.stringify(design) }
    ],
    response_format: { type: "json_schema", json_schema: schema },
    max_tokens: 240,
    temperature: 0.7
  });
  const suggestion = typeof result.response === "string" ? JSON.parse(result.response) : result.response;
  if (!validDesign(suggestion)) return problem("The helper didn’t find a usable idea. Try another goal.", 502);
  return json({
    type: data.goal === "surprise" ? suggestion.type : data.design.type,
    colours: suggestion.colours,
    parts: Object.fromEntries(Object.keys(partOptions).map(part => [part, suggestion.parts[part]]))
  });
}

function modelImage(encoded) {
  if (typeof encoded !== "string" || encoded.length > 1_750_000 || !/^[a-z0-9+/]+={0,2}$/i.test(encoded)) return null;
  const beginning = atob(encoded.slice(0, 16));
  if (beginning.startsWith("\xFF\xD8\xFF")) return "image/jpeg";
  if (beginning.startsWith("\x89PNG\r\n\x1A\n")) return "image/png";
  if (beginning.startsWith("RIFF") && beginning.slice(8, 12) === "WEBP") return "image/webp";
  return null;
}

async function generate(request, env, ctx, passHash) {
  const data = await limitedJSON(request, maxInputLength + 2048);
  if (!data || typeof data.reference !== "string" || data.reference.length > maxInputLength ||
      !data.reference.startsWith("iVBORw0KGgo") || !Object.hasOwn(styles, data.style) ||
      !Object.hasOwn(elements, data.element) || typeof data.request !== "string" || !uuid.test(data.request)) {
    return problem("Choose an art style and assemble a creature first.", 400);
  }
  let reference;
  try {
    reference = Uint8Array.from(atob(data.reference), character => character.charCodeAt(0));
  } catch {
    return problem("The creature preview could not be read. Please try again.", 400);
  }
  if (reference.length < 24) return problem("The creature preview was incomplete.", 400);
  const dimensions = new DataView(reference.buffer);
  if (dimensions.getUint32(16) !== 384 || dimensions.getUint32(20) !== 384) {
    return problem("Use the creature preview from the workshop.", 400);
  }
  const previous = await env.DB.prepare("SELECT id, state FROM portraits WHERE pass_hash = ? AND request_key = ?")
    .bind(passHash, data.request).first();
  if (previous) return json(previous, previous.state === "pending" ? 202 : 200);

  const now = seconds();
  const id = crypto.randomUUID();
  const result = await env.DB.prepare(`INSERT INTO portraits (id, pass_hash, request_key, created, state)
    VALUES (?, ?, ?, ?, 'pending')
    ON CONFLICT (pass_hash, request_key) DO NOTHING`)
    .bind(id, passHash, data.request, now).run();
  if (!result.meta.changes) {
    const existing = await env.DB.prepare("SELECT id, state FROM portraits WHERE pass_hash = ? AND request_key = ?")
      .bind(passHash, data.request).first();
    return json(existing, existing.state === "pending" ? 202 : 200);
  }
  const rendering = renderPortrait(env, id, data.reference, data.style, data.element);
  ctx.waitUntil(rendering);
  return json({ id, state: await rendering });
}

async function renderPortrait(env, id, reference, style, element) {
  try {
    const prompt = "Illustrate the same individual original elemental creature shown in the reference image. " +
      "Preserve its silhouette, palette, markings, face, crest, tail and any wings or crown. " +
      "Make it a fully rendered, friendly, adventurous fantasy creature, whole body visible, centered with a little breathing room. " +
      "Use " + styles[style] + " and set it in " + elements[element] +
      ". One creature, clean composition, no labels, text, logos, characters from existing games, weaponry or injury.";
    const result = await env.AI.run("openai/gpt-image-2", {
      prompt, images: ["data:image/png;base64," + reference], quality: "high",
      size: "1024x1024", output_format: "webp", output_compression: 85
    }, { gateway: { id: "ai-images-gateway", skipCache: true, collectLog: false } });
    const output = result?.result?.image ?? result?.image ?? result?.data?.[0]?.b64_json;
    let encoded = output;
    if (typeof output === "string" && output.startsWith("https://")) {
      const image = await fetch(output);
      if (!image.ok) throw new Error("The model’s image could not be retrieved");
      const reader = image.body.getReader();
      const chunks = [];
      let length = 0;
      try {
        for (;;) {
          const { done, value } = await reader.read();
          if (done) break;
          length += value.length;
          if (length > 1_250_000) {
            await reader.cancel();
            throw new Error("The model returned an oversized image");
          }
          chunks.push(value);
        }
      } finally { reader.releaseLock(); }
      const blob = new Blob(chunks);
      const bytes = new Uint8Array(await blob.arrayBuffer());
      let binary = "";
      for (let offset = 0; offset < bytes.length; offset += 8192) {
        binary += String.fromCharCode(...bytes.subarray(offset, offset + 8192));
      }
      encoded = btoa(binary);
    }
    if (!modelImage(encoded)) throw new Error("The model returned no supported image");
    await env.DB.prepare("UPDATE portraits SET state = 'ready', image = ? WHERE id = ?").bind(encoded, id).run();
    return "ready";
  } catch (error) {
    console.error("Portrait generation failed", { id, message: error.message });
    await env.DB.prepare("UPDATE portraits SET state = 'failed' WHERE id = ?").bind(id).run();
    return "failed";
  }
}

function picture(row, isPublic) {
  const type = modelImage(row?.image);
  if (!type) return problem("Portrait not found.", 404);
  const bytes = Uint8Array.from(atob(row.image), character => character.charCodeAt(0));
  return new Response(bytes, { headers: {
    "Content-Type": type, "X-Content-Type-Options": "nosniff",
    "Cache-Control": isPublic ? "public, max-age=3600" : "no-store"
  } });
}

async function issueReward(request, env) {
  if (!await isAdmin(auth(request), env.PORTRAIT_ADMIN_KEY)) return problem("The parent setup key is incorrect.", 401);
  const data = await limitedJSON(request, 1024);
  if (!data || !Number.isInteger(data.amount) || data.amount < 1 || data.amount > 500 ||
      !rewardSources.includes(data.source) || (data.receipt != null &&
      (data.source !== "Maths" || typeof data.receipt !== "string" ||
      !(/^\d{4}-\d{2}-\d{2}$/.test(data.receipt) || uuid.test(data.receipt))))) {
    return problem("Choose an activity and between 1 and 500 credits.", 400);
  }
  const code = "FR1." + hex(crypto.getRandomValues(new Uint8Array(32)));
  const result = await env.DB.prepare(`INSERT INTO reward_grants (hash, amount, source, receipt)
    VALUES (?, ?, ?, ?) ON CONFLICT(receipt) DO NOTHING`)
    .bind(await hash(code), data.amount, data.source, data.receipt ?? null).run();
  if (!result.meta.changes) return problem("This maths receipt has already been approved.", 409);
  return json({ code }, 201);
}

async function wallet(env, device) {
  const row = await env.DB.prepare(`SELECT
    COALESCE((SELECT SUM(amount) FROM reward_grants WHERE device = ?1), 0) -
    COALESCE((SELECT SUM(cost) FROM evolution_spends WHERE device = ?1), 0) AS credits`)
    .bind(device).first();
  return json(row);
}

async function redeem(request, env, device) {
  const data = await limitedJSON(request, 512);
  if (typeof data?.code !== "string" || !rewardFormat.test(data.code)) return problem("Enter a complete reward link.", 400);
  const reward = await hash(data.code);
  await env.DB.prepare("UPDATE reward_grants SET device = ? WHERE hash = ? AND device IS NULL").bind(device, reward).run();
  const claim = await env.DB.prepare("SELECT device FROM reward_grants WHERE hash = ?").bind(reward).first();
  if (claim?.device !== device) return problem("This reward is missing or already redeemed on another device.", 404);
  return wallet(env, device);
}

async function evolve(request, env, device) {
  const data = await limitedJSON(request, 512);
  if (typeof data?.creature !== "string" || !uuid.test(data.creature) || ![1, 2].includes(data.stage)) {
    return problem("Choose a creature to evolve.", 400);
  }
  const cost = data.stage === 1 ? 15 : 30;
  const outcome = await env.DB.prepare(`INSERT INTO evolution_spends(device, creature, stage, cost)
    SELECT ?1, ?2, ?3, ?4
    WHERE (?3 = 1 OR EXISTS (SELECT 1 FROM evolution_spends WHERE device = ?1 AND creature = ?2 AND stage = 1))
      AND (COALESCE((SELECT SUM(amount) FROM reward_grants WHERE device = ?1), 0) -
        COALESCE((SELECT SUM(cost) FROM evolution_spends WHERE device = ?1), 0)) >= ?4
    ON CONFLICT(device, creature, stage) DO NOTHING`).bind(device, data.creature, data.stage, cost).run();
  if (!outcome.meta.changes) {
    const spent = await env.DB.prepare("SELECT cost FROM evolution_spends WHERE device = ? AND creature = ? AND stage = ?")
      .bind(device, data.creature, data.stage).first();
    if (!spent) return problem("You need more credits or the previous evolution first.", 409);
  }
  return wallet(env, device);
}

async function publish(request, env, device, id) {
  const data = await limitedJSON(request, 1024);
  if (typeof data?.name !== "string" || data.name.length < 2 || data.name.length > 24 ||
      !/^[\p{L}\p{N}][\p{L}\p{M}\p{N} ’'-]*$/u.test(data.name) ||
      !elementOptions.includes(data.element) || !Number.isInteger(data.stage) || !stageNames[data.stage]) {
    return problem("Give your creature a name before publishing.", 400);
  }
  const [entry] = await env.DB.batch([
    env.DB.prepare(`INSERT INTO gallery_entries(id, name, element, stage, created)
      SELECT id, ?, ?, ?, ? FROM portraits WHERE id = ? AND pass_hash = ? AND state = 'ready'
      ON CONFLICT(id) DO UPDATE SET name = excluded.name, element = excluded.element, stage = excluded.stage`)
      .bind(data.name, data.element, stageNames[data.stage], seconds(), id, device),
    env.DB.prepare("UPDATE portraits SET published = 1 WHERE id = ? AND pass_hash = ? AND state = 'ready'")
      .bind(id, device)
  ]);
  return entry.meta.changes ? json({ id, published: true }) : problem("Generate a portrait before publishing.", 404);
}

async function router(request, env, ctx) {
  const { pathname } = new URL(request.url);
  const method = request.method;
  if (pathname === "/health" && method === "GET") return json({ ok: true, configured: !!env.PORTRAIT_ADMIN_KEY });
  if (pathname === "/passes" && method === "POST") return mint(request, env);
  if (pathname === "/grants" && method === "POST") return issueReward(request, env);
  if (pathname === "/gallery" && method === "GET") {
    const entries = await env.DB.prepare("SELECT id, name, element, stage FROM gallery_entries ORDER BY created DESC, id LIMIT 100").all();
    return json(entries.results);
  }
  const entryId = pathname.startsWith("/gallery/") ? pathname.slice(9) : "";
  if (uuid.test(entryId) && method === "GET") {
    const entry = await env.DB.prepare("SELECT id, name, element, stage FROM gallery_entries WHERE id = ?").bind(entryId).first();
    return entry ? json(entry) : problem("Creature not found.", 404);
  }

  const route = /^\/portraits\/([a-f0-9-]+)(\/(?:image|publish))?$/.exec(pathname);
  if (route && uuid.test(route[1]) && route[2] === "/image" && method === "GET" && !auth(request)) {
    const row = await env.DB.prepare("SELECT image FROM portraits WHERE id = ? AND published = 1").bind(route[1]).first();
    return picture(row, true);
  }
  const pass = auth(request);
  if (!passFormat.test(pass)) return problem("Open the AI access link from Parent credits first.", 401);
  const passHash = await hash(pass);
  const device = await env.DB.prepare("SELECT hash FROM ai_devices WHERE hash = ?").bind(passHash).first();
  if (!device) return problem("This browser’s AI access key could not be verified.", 401);
  if (pathname === "/pass" && method === "GET") return json({ active: true });
  if (pathname === "/ideas" && method === "POST") return suggest(request, env);
  if (pathname === "/wallet" && method === "GET") return wallet(env, passHash);
  if (pathname === "/redeem" && method === "POST") return redeem(request, env, passHash);
  if (pathname === "/evolve" && method === "POST") return evolve(request, env, passHash);
  if (pathname === "/portraits" && method === "POST") return generate(request, env, ctx, passHash);
  if (!route || !uuid.test(route[1])) return problem("Portrait not found.", 404);
  const id = route[1];
  if (route[2] === "/publish" && method === "POST") return publish(request, env, passHash, id);
  if (route[2] === "/image" && method === "GET") {
    const row = await env.DB.prepare("SELECT image FROM portraits WHERE id = ? AND pass_hash = ? AND state = 'ready'")
      .bind(id, passHash).first();
    return picture(row, false);
  }
  if (!route[2] && method === "GET") {
    const row = await env.DB.prepare("SELECT id, state, created FROM portraits WHERE id = ? AND pass_hash = ?")
      .bind(id, passHash).first();
    if (!row) return problem("Portrait not found.", 404);
    const state = row.state === "pending" && row.created < seconds() - 180 ? "failed" : row.state;
    return json({ id: row.id, state });
  }
  return problem("Portrait not found.", 404);
}

export default {
  async fetch(request, env, ctx) {
    const origin = request.headers.get("Origin");
    if (origin) {
      const path = new URL(request.url).pathname;
      const isShowcase = path === "/gallery" || path.startsWith("/gallery/") ||
        /^\/portraits\/[a-f0-9-]+\/image$/.test(path);
      if (!sites.has(origin) || !isShowcase || !["GET", "OPTIONS"].includes(request.method) || auth(request)) {
        return problem("Open Fakemon Workshop on iPad to build or change a creature.", 403);
      }
    }
    let response;
    try {
      response = request.method === "OPTIONS" ? new Response(null, { status: 204 }) : await router(request, env, ctx);
    } catch (error) {
      console.error("Portrait request failed", { path: new URL(request.url).pathname, message: error.message });
      response = problem("The portrait workshop is temporarily unavailable.", 503);
    }
    const headers = new Headers(response.headers);
    headers.set("Vary", "Origin");
    if (origin) {
      headers.set("Access-Control-Allow-Origin", origin);
      headers.set("Access-Control-Allow-Methods", "GET, POST, OPTIONS");
      headers.set("Access-Control-Allow-Headers", "Authorization, Content-Type");
      headers.set("Access-Control-Max-Age", "600");
    }
    return new Response(response.body, { status: response.status, headers });
  }
};
