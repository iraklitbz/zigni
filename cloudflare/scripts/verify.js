import { execFileSync } from "node:child_process";

const sql = `SELECT 'OK' AS esquema,
  (SELECT COUNT(*) FROM (SELECT work_id,title,authors,synopsis,cover_url FROM books LIMIT 1)) AS hay_libros,
  (SELECT COUNT(*) FROM (SELECT work_id,version,drawing FROM book_illustrations LIMIT 1)) AS hay_grabados`;
try {
  execFileSync("wrangler", ["d1", "execute", "zigni-library", "--remote",
    "--config", "wrangler.remote.json", "--command", sql], { stdio: "inherit" });
  console.log("D1 verificada. Las dos tablas de Zigni están disponibles.");
} catch {
  console.error("No se pudo verificar D1. Revisa el mensaje de Wrangler.");
  process.exitCode = 1;
}
