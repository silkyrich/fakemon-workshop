const pages = "https://silkyrich.github.io/fakemon-workshop";
const assets = new Set(["/", "/index.html", "/gallery.js", "/style.css"]);

export default {
  async fetch(request) {
    const url = new URL(request.url);
    if (!["GET", "HEAD"].includes(request.method) || !assets.has(url.pathname)) {
      return new Response("Not found", { status: 404 });
    }
    if (url.protocol === "http:" && url.hostname === "fakemon.richmorgan.co.uk") {
      url.protocol = "https:";
      return Response.redirect(url, 301);
    }
    const upstream = await fetch(pages + url.pathname, { method: request.method, redirect: "manual" });
    if (!upstream.ok) {
      return new Response("The field guide is temporarily unavailable.", { status: 503 });
    }
    const headers = new Headers(upstream.headers);
    headers.set("X-Content-Type-Options", "nosniff");
    headers.set("Referrer-Policy", "same-origin");
    return new Response(upstream.body, { status: upstream.status, headers });
  }
};
