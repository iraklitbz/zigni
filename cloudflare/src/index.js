import { synopsis } from "./synopsis.js";
import { generate, version } from "./generate.js";

const notFound = () => Response.json({ error: "Not found" }, { status: 404 });

export default {
  async fetch(request, env) {
    const { pathname } = new URL(request.url);
    const summary = /^\/api\/books\/(OL[0-9]{1,16}W)\/synopsis$/.exec(pathname);
    if (summary && ["GET", "POST"].includes(request.method)) {
      try { return await synopsis(request, env, summary[1]); }
      catch { return Response.json({ error: "Synopsis unavailable" }, { status: 503 }); }
    }
    const match = /^\/api\/books\/(OL[0-9]{1,16}W)(\/illustration)?$/.exec(pathname);
    if (match?.[2] && request.method === "POST") {
      try { return await generate(request, env, match[1]); }
      catch { return Response.json({ error: "Generation unavailable" }, { status: 503 }); }
    }
    if (!match && pathname !== "/health") return notFound();
    if (request.method !== "GET") {
      return new Response(null, { status: 405, headers: { Allow: "GET" } });
    }
    if (!match) return Response.json({ service: "zigni-api", status: "ok" });

    const [, id, illustration] = match;
    // New clients can read both raster engravings and legacy vectors.
    const sql = illustration && version(request) === 8
      ? "SELECT drawing FROM book_illustrations WHERE work_id = ? AND version BETWEEN 4 AND ? ORDER BY version DESC LIMIT 1"
      : illustration
      ? "SELECT drawing FROM book_illustrations WHERE work_id = ? AND version = ?"
      : "SELECT work_id, title, authors, synopsis, cover_url FROM books WHERE work_id = ?";
    try {
      const row = await env.DB.prepare(sql).bind(...(illustration ? [id, version(request)] : [id])).first();
      if (!row) return notFound();
      return Response.json(illustration ? JSON.parse(row.drawing) : row, {
        headers: { "Cache-Control": "public, max-age=3600" },
      });
    } catch {
      return Response.json({ error: "Library unavailable" }, { status: 503 });
    }
  },
};
