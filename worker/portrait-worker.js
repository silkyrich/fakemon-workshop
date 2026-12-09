import { colourOptions, elementOptions, ideaGoals, partOptions, validDesign } from "../design-options.js";
import { imageModel, imageSettings, maxRenderInputLength, parseRenderInput } from "./render-input.js";

const sites = new Set(["https://fakemon.richmorgan.co.uk", "https://silkyrich.github.io",
  "http://127.0.0.1:8739", "http://localhost:8000"]);
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const passFormat = /^FP1\.[a-f0-9]{64}$/;
const rewardFormat = /^FR1\.[a-f0-9]{64}$/;
const rewardSources = ["Maths", "Tutor", "Chores", "Gift", "Other"];
const stageNames = ["Hatchling", "Vanguard", "Champion"];
const selectGalleryCards = `SELECT g.id, g.name, g.element, g.stage, r.edition, r.region, r.style, r.style_title AS styleTitle
  FROM gallery_entries g LEFT JOIN portrait_renders r ON r.portrait_id = g.id`;
const encoder = new TextEncoder();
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
  const data = await limitedJSON(request, maxRenderInputLength);
  if (typeof data?.request !== "string" || !uuid.test(data.request) ||
      (data.creature != null && (typeof data.creature !== "string" || !uuid.test(data.creature)))) {
    return problem("Choose a creature to illustrate.", 400);
  }
  const creature = data.creature?.toLowerCase() ?? null;
  const existingResult = () => env.DB.prepare(
    "SELECT id, state, created FROM portraits WHERE pass_hash = ? AND request_key = ?"
  ).bind(passHash, data.request).first();

  const previous = await existingResult();
  if (previous) return renderResponse(previous);

  const render = parseRenderInput(data);
  if (!render) return problem("Choose an art style and use 384 × 384 workshop reference images.", 400);
  const { edition, region, error } = publicationLabels(data);
  if (error) return error;

  const id = crypto.randomUUID();
  const referenceStatements = await Promise.all(render.references.map(async (reference, position) => {
    const sha256 = hex(new Uint8Array(await crypto.subtle.digest("SHA-256", reference.bytes)));
    return env.DB.prepare(`INSERT INTO portrait_render_references (portrait_id, position, role, png, sha256)
      SELECT ?, ?, ?, ?, ? FROM portrait_renders WHERE portrait_id = ?`)
      .bind(id, position, reference.role, reference.png, sha256, id);
  }));
  const [saved] = await env.DB.batch([
    env.DB.prepare(`INSERT INTO portraits (id, pass_hash, request_key, created, state)
      VALUES (?, ?, ?, ?, 'pending') ON CONFLICT (pass_hash, request_key) DO NOTHING`)
      .bind(id, passHash, data.request, seconds()),
    env.DB.prepare(`INSERT INTO portrait_renders (
      portrait_id, creature, style, style_title, element, model, prompt, settings, edition, region)
      SELECT id, ?, ?, ?, ?, ?, ?, ?, ?, ? FROM portraits WHERE id = ? AND pass_hash = ?`)
      .bind(creature, render.style, render.styleTitle, render.element, imageModel, render.prompt,
        JSON.stringify(imageSettings), edition, region, id, passHash),
    ...referenceStatements
  ]);
  if (!saved.meta.changes) return renderResponse(await existingResult());

  const rendering = renderPortrait(env, id, render);
  ctx.waitUntil(rendering);
  return json({ id, state: await rendering });
}

function visibleState(row) {
  return row.state === "pending" && row.created < seconds() - 180 ? "failed" : row.state;
}

function renderResponse(row) {
  if (!row) return problem("Portrait not found.", 404);
  const state = visibleState(row);
  return json({ id: row.id, state }, state === "pending" ? 202 : 200);
}

async function renderPortrait(env, id, render) {
  try {
    const result = await env.AI.run(imageModel, {
      prompt: render.prompt, images: render.references.map(reference => "data:image/png;base64," + reference.png),
      ...imageSettings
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

async function portraitDetails(env, device, id) {
  const row = await env.DB.prepare(`SELECT p.id, p.state, p.created, p.published,
    r.creature, r.style, r.style_title AS styleTitle, r.element, r.model, r.prompt, r.settings, r.edition, r.region
    FROM portraits p LEFT JOIN portrait_renders r ON r.portrait_id = p.id
    WHERE p.id = ? AND p.pass_hash = ?`).bind(id, device).first();
  if (!row) return problem("Portrait not found.", 404);
  const result = { id: row.id, state: visibleState(row) };
  if (row.model) {
    const references = await env.DB.prepare(`SELECT position, role, sha256
      FROM portrait_render_references WHERE portrait_id = ? ORDER BY position`).bind(id).all();
    result.provenance = {
      creature: row.creature, style: row.style, styleTitle: row.styleTitle, element: row.element,
      model: row.model, prompt: row.prompt, settings: JSON.parse(row.settings),
      edition: row.edition, region: row.region, created: row.created, published: Boolean(row.published),
      references: references.results
    };
  }
  return json(result);
}

async function portraitHistory(env, device, query) {
  const creature = query.get("creature")?.toLowerCase() ?? "";
  const before = query.get("before");
  if (!uuid.test(creature) || (before && !uuid.test(before))) return problem("Choose a creature to view its portraits.", 400);
  const pageSize = 30;
  const rows = await env.DB.prepare(`SELECT p.id, p.state, p.created, p.published, r.style, r.style_title AS styleTitle,
    r.element, r.model, r.creature, r.edition, r.region
    FROM portrait_renders r JOIN portraits p ON p.id = r.portrait_id
    WHERE p.pass_hash = ?1 AND r.creature = ?2
      AND (?3 IS NULL OR (p.created, p.id) < (
        SELECT prior.created, prior.id FROM portraits prior
        JOIN portrait_renders pr ON pr.portrait_id = prior.id
        WHERE prior.id = ?3 AND prior.pass_hash = ?1 AND pr.creature = ?2))
    ORDER BY p.created DESC, p.id DESC LIMIT ?4`).bind(device, creature, before, pageSize + 1).all();
  return json({
    portraits: rows.results.slice(0, pageSize).map(row => ({
      id: row.id, state: visibleState(row), created: row.created, published: Boolean(row.published),
      style: row.style, styleTitle: row.styleTitle, element: row.element, model: row.model,
      creature: row.creature, edition: row.edition, region: row.region
    })),
    next: rows.results.length > pageSize ? rows.results[pageSize - 1].id : null
  });
}

async function originalReference(env, device, id, position) {
  const row = await env.DB.prepare(`SELECT r.png, r.sha256 FROM portrait_render_references r
    JOIN portraits p ON p.id = r.portrait_id WHERE p.pass_hash = ? AND p.id = ? AND r.position = ?`)
    .bind(device, id, position).first();
  if (!row) return problem("Reference image not found.", 404);
  return new Response(Uint8Array.fromBase64(row.png), { headers: {
    "Content-Type": "image/png", "X-Content-Type-Options": "nosniff",
    "Cache-Control": "no-store", "ETag": '"' + row.sha256 + '"'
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

function displayLabel(value) {
  if (value == null) return null;
  if (typeof value !== "string") return undefined;
  const trimmed = value.trim();
  if (trimmed === "") return null;
  if (trimmed.length > 32 || !/^[\p{L}\p{N}][\p{L}\p{M}\p{N} .,’'&:()!\/–—-]*$/u.test(trimmed)) return undefined;
  return trimmed;
}

function publicationLabels(data) {
  const edition = displayLabel(data.edition);
  const region = displayLabel(data.region);
  const error = edition === undefined || region === undefined
    ? problem("Use up to 32 characters for each edition or region label.", 400)
    : null;
  return { edition, region, error };
}

async function publish(request, env, device, id) {
  const data = await limitedJSON(request, 1024);
  if (typeof data?.name !== "string" || data.name.length < 2 || data.name.length > 24 ||
      !/^[\p{L}\p{N}][\p{L}\p{M}\p{N} ’'-]*$/u.test(data.name) ||
      !elementOptions.includes(data.element) || !Number.isInteger(data.stage) || !stageNames[data.stage]) {
    return problem("Give your creature a name before publishing.", 400);
  }
  const { edition, region, error } = publicationLabels(data);
  if (error) return error;

  const statements = [
    env.DB.prepare(`INSERT INTO gallery_entries(id, name, element, stage, created)
      SELECT id, ?, ?, ?, ? FROM portraits WHERE id = ? AND pass_hash = ? AND state = 'ready'
      ON CONFLICT(id) DO UPDATE SET name = excluded.name, element = excluded.element, stage = excluded.stage`)
      .bind(data.name, data.element, stageNames[data.stage], seconds(), id, device),
    env.DB.prepare("UPDATE portraits SET published = 1 WHERE id = ? AND pass_hash = ? AND state = 'ready'")
      .bind(id, device)
  ];
  const setEdition = Object.hasOwn(data, "edition");
  const setRegion = Object.hasOwn(data, "region");
  if (setEdition || setRegion) {
    statements.push(env.DB.prepare(`INSERT INTO portrait_renders(portrait_id, edition, region)
      SELECT id, ?1, ?2 FROM portraits WHERE id = ?3 AND pass_hash = ?4 AND state = 'ready'
      ON CONFLICT(portrait_id) DO UPDATE SET
        edition = CASE WHEN ?5 THEN excluded.edition ELSE portrait_renders.edition END,
        region = CASE WHEN ?6 THEN excluded.region ELSE portrait_renders.region END`)
      .bind(edition, region, id, device, Number(setEdition), Number(setRegion)));
  }
  const [entry] = await env.DB.batch(statements);
  return entry.meta.changes ? json({ id, published: true }) : problem("Generate a portrait before publishing.", 404);
}

async function router(request, env, ctx) {
  const { pathname, searchParams } = new URL(request.url);
  const method = request.method;
  if (pathname === "/health" && method === "GET") return json({ ok: true, configured: !!env.PORTRAIT_ADMIN_KEY, renderReferences: true });
  if (pathname === "/passes" && method === "POST") return mint(request, env);
  if (pathname === "/grants" && method === "POST") return issueReward(request, env);
  if (pathname === "/gallery" && method === "GET") {
    const entries = await env.DB.prepare(selectGalleryCards + " ORDER BY g.created DESC, g.id LIMIT 100").all();
    return json(entries.results);
  }
  const entryId = pathname.startsWith("/gallery/") ? pathname.slice(9) : "";
  if (uuid.test(entryId) && method === "GET") {
    const entry = await env.DB.prepare(selectGalleryCards + " WHERE g.id = ?").bind(entryId).first();
    return entry ? json(entry) : problem("Creature not found.", 404);
  }

  const route = /^\/portraits\/([a-f0-9-]+)(\/(?:image|publish|reference\/([0-9]+)))?$/.exec(pathname);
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
  if (pathname === "/portraits" && method === "GET") return portraitHistory(env, passHash, searchParams);
  if (!route || !uuid.test(route[1])) return problem("Portrait not found.", 404);
  const id = route[1];
  if (route[2] === "/publish" && method === "POST") return publish(request, env, passHash, id);
  if (route[2] === "/image" && method === "GET") {
    const row = await env.DB.prepare("SELECT image FROM portraits WHERE id = ? AND pass_hash = ? AND state = 'ready'")
      .bind(id, passHash).first();
    return picture(row, false);
  }
  if (route[3] !== undefined && method === "GET") {
    const position = Number(route[3]);
    if (!Number.isSafeInteger(position)) return problem("Reference image not found.", 404);
    return originalReference(env, passHash, id, position);
  }
  if (!route[2] && method === "GET") return portraitDetails(env, passHash, id);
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
