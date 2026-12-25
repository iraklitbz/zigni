import { readFileSync } from "node:fs";
import { createHash } from "node:crypto";

const read = path => readFileSync(path, "utf8");
const literal = s => "'" + s.replaceAll("'", "''") + "'";
console.log(read("migrations/0005_editorial.sql"));
for (const row of JSON.parse(read("editorial/catalog.json"))) {
  const [slug,title,author,aliases,works,manual,cardScale] = row;
  const art = JSON.parse(read("editorial/" + slug + ".json"));
  const drawing = JSON.stringify({ ...art, cardScale });
  const revision = createHash("sha256").update(JSON.stringify(row)).update(drawing).digest("hex");
  const values = [slug,title,author,JSON.stringify(aliases),JSON.stringify(works),String(+manual),drawing,revision];
  console.log("INSERT OR REPLACE INTO editorial_illustrations (slug,title,author,aliases,works,allow_manual,drawing,revision) VALUES (" + values.map(literal).join(",") + ");");
}
