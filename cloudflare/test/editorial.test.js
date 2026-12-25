import { test } from "node:test";
import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { execFileSync } from "node:child_process";
import worker from "../src/index.js";

test("Editorial: importación repetible, catálogo público de solo lectura y revalidación", async () => {
  const db = new DatabaseSync(":memory:");
  const sql = execFileSync(process.execPath, ["scripts/editorial.js"], {encoding:"utf8"});
  db.exec(sql);
  db.exec(sql);
  const DB = {prepare: sql => ({all: () => ({results:db.prepare(sql).all()})})};
  const get = options => worker.fetch(new Request("https://example.test/api/editorial", options), {DB});
  const response = await get();
  const catalog = await response.json();
  assert.equal(catalog.length, 9);
  assert.equal(catalog.find(e => e.works.includes("OL1184991W")).author, "Erich Fromm");
  assert.ok(!catalog.some(e => e.works.includes("OL97725W")));
  for (const entry of catalog) assert.ok(entry.drawing.ink.lines.length);
  assert.equal(catalog.find(e => e.title === "Mein Kampf").manual, false);
  assert.equal(catalog.find(e => e.works.includes("OL27775440W")).title, "Doce metros");
  assert.ok(catalog.find(e => e.title === "Doce metros").aliases.includes("Doce metros / Twelve Meters"));
  for (const entry of catalog) {
    assert.equal(entry.drawing.cardScale ?? 1, entry.author === "Tati Ballesteros" ? 1.32 : 1);
  }
  assert.equal((await get({method:"POST"})).status,404);
  const headers = {"If-None-Match":response.headers.get("ETag")};
  assert.equal((await get({headers})).status,304);
  db.exec("UPDATE editorial_illustrations SET revision='new' WHERE slug='AbbeyStudy'");
  assert.equal((await get({headers})).status,200);
});
