import { test } from "node:test";
import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { readFileSync } from "node:fs";
import { render, subjects, settings } from "../src/engraving.js";
import { validDrawing } from "../src/generate.js";
import worker from "../src/index.js";

test("D1: lectura de ficha y grabado, sin escritura pública", async () => {
  const db = new DatabaseSync(":memory:");
  db.exec(readFileSync("migrations/0001_library.sql", "utf8"));
  const drawing = readFileSync("../zigni/RoseStudy.json", "utf8");
  db.prepare("INSERT INTO books(work_id,title) VALUES(?,?)").run("OL8996439W", "El nombre de la rosa");
  db.prepare("INSERT INTO book_illustrations(work_id,version,drawing) VALUES(?,1,?)").run("OL8996439W", drawing);
  const DB = { prepare: sql => ({ bind: (...args) => ({ first: () => db.prepare(sql).get(...args) }) }) };
  const get = (path, method = "GET") => worker.fetch(new Request("https://example.test" + path, { method }), { DB });
  const path = "/api/books/OL8996439W";
  assert.equal((await (await get(path)).json()).title, "El nombre de la rosa");
  assert.deepEqual(await (await get(path + "/illustration")).json(), JSON.parse(drawing));
  assert.equal((await get(path + "/illustration", "POST")).status, 401);
  assert.equal((await get("/api/books/OL42W")).status, 404);
  assert.equal((await get("/api/books/invalid")).status, 404);
  assert.equal((await get("/health")).status, 200);
  db.close();
});

test("Autorización, error de saldo, concurrencia y lectura sin segunda generación", async t => {
  const db = new DatabaseSync(":memory:");
  for (const migration of ["0001_library", "0002_generation", "0003_budget"]) {
    db.exec(readFileSync("migrations/" + migration + ".sql", "utf8"));
  }
  t.after(() => db.close());
  const env = {
    GENERATION_TOKEN: "test",
    OPENAI_API_KEY: "mock",
    DB: {
      prepare: sql => ({ bind: (...args) => ({
        first: () => db.prepare(sql).get(...args),
        run: () => ({ meta: db.prepare(sql).run(...args) }),
      }) }),
      batch: statements => statements.map(statement => statement.run()),
    },
  };
  const path = "https://example.test/api/books/OL8996439W/illustration";
  const request = () => worker.fetch(new Request(path, { method: "POST",
    headers: { Authorization: "Bearer test" } }), env);
  const art = {anchor:"butterflies",connection:"literal",subject:"butterfly", setting:"flight", tilt:1};
  const model = t.mock.method(globalThis, "fetch", async () =>
    Response.json({ error: { code: "credit_balance_exhausted" } }, { status: 429 }));
  assert.equal((await request()).status, 502);
  assert.equal((await worker.fetch(new Request(path), env)).status, 404);
  model.mock.mockImplementation(async () => Response.json({
    status: "completed", model: "test-fixture",
    output: [{ content: [{ type: "output_text", text: JSON.stringify(art) }] }],
  }));
  const responses = await Promise.all([request(), request()]);
  assert.deepEqual(responses.map(r => r.status).sort(), [200, 409]);
  assert.equal((await (await request()).json()).cached, true);
  assert.equal(model.mock.callCount(), 2);
  env.PERSONAL_TOKEN = "personal";
  const other = (id, token = "personal") => worker.fetch(new Request(path.replace("OL8996439W", id), {
    method: "POST", headers: { Authorization: "Bearer " + token },
    body: JSON.stringify({ title: "Cien años de soledad", authors: "Gabriel García Márquez", synopsis: "Macondo" })
  }), env);
  assert.equal((await other("OL42W", "invalid")).status, 401);
  assert.equal((await other("OL42W")).status, 200);
  assert.match(JSON.parse(model.mock.calls.at(-1).arguments[1].body).input, /Cien años de soledad/);
  assert.match(JSON.parse(model.mock.calls.at(-1).arguments[1].body).input, /Macondo/);
  art.connection = "central_theme";
  assert.equal((await other("OL45W")).status, 422);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM book_illustrations WHERE work_id='OL45W'").get().n, 0);
  db.exec("UPDATE illustration_budget SET attempts=10");
  assert.equal((await other("OL43W")).status, 429);
  assert.equal((await (await other("OL42W")).json()).cached, true);
  assert.equal(model.mock.callCount(), 4);
  assert.deepEqual((await (await worker.fetch(new Request(path), env)).json()).ink, render(art).ink);
});

test("Todas las composiciones producen geometría válida y reproducible", () => {
  for (const subject of subjects) for (const setting of settings) for (const tilt of [-1,0,1]) {
    const plan = {subject, setting, tilt};
    const drawing = render(plan);
    assert.ok(validDrawing(drawing), JSON.stringify(plan));
    assert.deepEqual(drawing, render(plan));
  }
  assert.throws(() => render({subject:"unknown", setting:"sun", tilt:0}));
});
