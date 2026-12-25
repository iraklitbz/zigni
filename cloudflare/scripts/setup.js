import { execFileSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";

const name = "zigni-library";
const file = "wrangler.remote.json";
const run = (...args) => execFileSync("wrangler", args, { stdio: "inherit" });
function findDatabase() {
  const output = execFileSync("wrangler", ["d1", "list", "--json"], {
    encoding: "utf8", stdio: ["inherit", "pipe", "inherit"],
  });
  return JSON.parse(output).find(db => db.name === name);
}

try {
  let db = findDatabase();
  if (!db) {
    run("d1", "create", name, "--location", "weur", "--no-update-config");
    db = findDatabase();
  }
  if (!db?.uuid) throw new Error("Missing database ID");
  const config = JSON.parse(readFileSync("wrangler.jsonc", "utf8"));
  config.d1_databases = [{ binding: "DB", database_name: name, database_id: db.uuid }];
  writeFileSync(file, JSON.stringify(config, null, 2) + "\n");
  run("d1", "migrations", "apply", name, "--remote", "--config", file);
  run("d1", "execute", name, "--remote", "--config", file, "--command",
      "SELECT books.work_id, book_illustrations.version FROM books LEFT JOIN book_illustrations USING(work_id) LIMIT 0");
  console.log("D1 configurada. Worker pendiente de publicación.");
} catch {
  console.error("No se pudo completar la configuración. Revisa el mensaje anterior de Wrangler.");
  process.exitCode = 1;
}
