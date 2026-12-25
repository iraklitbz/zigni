import { test } from "node:test";
import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { readFileSync } from "node:fs";
import { render, subjects, settings } from "../src/engraving.js";
import { validDrawing } from "../src/generate.js";
import { addPath } from "../src/paths.js";
import worker from "../src/index.js";

test("D1: lectura de ficha y grabado, sin escritura pública", async () => {
  const db = new DatabaseSync(":memory:");
  db.exec(readFileSync("migrations/0001_library.sql", "utf8"));
  const drawing = readFileSync("test/fixtures/RoseStudy.json", "utf8");
  db.prepare("INSERT INTO books(work_id,title) VALUES(?,?)").run("OL8996439W", "El nombre de la rosa");
  db.prepare("INSERT INTO book_illustrations(work_id,version,drawing) VALUES(?,4,?)").run("OL8996439W", drawing);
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
  const art = { scene: "Una casa", shading: ["M 110 120 L 120 110"], contour: ["M 100 200 L 100 100 L 200 100 Z", "M10 20 C 20 30 40 50 60 70", "no es un trazo", "M50 50 A 10 10 0 0 1 70 50"] };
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
  assert.equal(model.mock.callCount(), 3);
  const [endpoint, options] = model.mock.calls.at(-1).arguments;
  assert.equal(endpoint, "https://api.openai.com/v1/responses");
  const payload = JSON.parse(options.body);
  assert.equal(payload.model, "gpt-6.1-terra");
  assert.match(payload.input, /Cien años de soledad/);
  assert.match(payload.input, /Gabriel García Márquez/);
  assert.match(payload.input, /Macondo/);
  art.contour = ["no es un trazo"];
  assert.equal((await other("OL45W")).status, 502);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM book_illustrations WHERE work_id='OL45W'").get().n, 0);
  db.exec("UPDATE illustration_budget SET attempts=10");
  env.DAILY_LIMIT = "10";
  assert.equal((await other("OL43W")).status, 429);
  delete env.DAILY_LIMIT;
  assert.equal((await other("OL43W")).status, 502);
  assert.equal(db.prepare("SELECT attempts FROM illustration_budget").get().attempts, 11);
  assert.equal((await (await other("OL42W")).json()).cached, true);
  assert.equal(model.mock.callCount(), 5);
  const saved = await (await worker.fetch(new Request(path), env)).json();
  assert.deepEqual(saved.ink.lines, [[100,200,100,100,200,100,100,200]]);
  assert.equal(saved.ink.curves.length, 3);
  assert.deepEqual(saved.shade.lines, [[110,120,120,110]]);
  art.scene = "UNKNOWN";
  art.contour = art.shading = [];
  assert.equal((await other("OL46W")).status, 422);
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM book_illustrations WHERE work_id='OL46W'").get().n, 0);
  assert.equal(model.mock.callCount(), 6);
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

test("Conversión de trazos SVG", () => {
  const convert = text => { const layer = { lines: [], curves: [] }; return addPath(layer, text) && layer; };
  assert.deepEqual(convert("m10 10h20v5l-20 0z").lines, [[10,10,30,10,30,15,10,15,10,10]]);
  assert.deepEqual(convert("M0 0 Q 30 0 30 30").curves, [[0,0,20,0,30,10,30,30]]);
  assert.deepEqual(convert("M0 0 C 0 10 10 20 20 20 S 40 10 40 0").curves[1], [20,20,30,20,40,10,40,0]);
  const circle = convert("M100 50 a50 50 0 1 1 -100 0a50 50 0 11 100 0").curves;
  assert.equal(circle.length, 4);
  assert.deepEqual(circle.map(c => c.slice(-2)), [[50,100],[0,50],[50,0],[100,50]]);
  for (const bad of ["", "L 1 2", "M 1", "M 1 2 C 3 4", "M1 2 url(x)"]) assert.equal(convert(bad), false, bad);
});

test("Astra y Gemini comparten obra con Terra sin mezclar cachés ni facturar dos veces", async t => {
  const db = new DatabaseSync(":memory:");
  t.after(() => db.close());
  for (const migration of ["0001_library", "0002_generation", "0003_budget"]) {
    db.exec(readFileSync("migrations/" + migration + ".sql", "utf8"));
  }
  db.exec("INSERT INTO books(work_id,title) VALUES('OL8996439W','Rosa'); INSERT INTO book_illustrations VALUES('OL8996439W',4,'{}',CURRENT_TIMESTAMP)");
  const env = {
    PERSONAL_TOKEN: "private", GEMINI_API_KEY: "mock",
    DB: {
      prepare: sql => ({ bind: (...args) => ({
        first: () => db.prepare(sql).get(...args),
        run: () => ({ meta: db.prepare(sql).run(...args) }),
      }) }),
      batch: statements => statements.map(statement => statement.run()),
    },
  };
  const path = "https://example.test/api/books/OL8996439W/illustration";
  const request = (method, query="?v=5") => worker.fetch(new Request(path+query, {
    method, headers: { Authorization: "Bearer private" }
  }), env);
  const model = t.mock.method(globalThis, "fetch", async (url, options) => {
    assert.match(url, /gemini-nano-banana-3:generateContent$/);
    assert.equal(options.headers["x-goog-api-key"], "mock");
    const svg = '<svg viewBox="0 0 360 236"><path d="M80 80L120 80L120 160Z M90 90C100 100 110 110 100 120 M90 90L105 105L105 120Z"/></svg>';
    const parts = [{inlineData:{mimeType:"image/svg+xml", data:btoa(svg)}}];
    return Response.json({candidates:[{content:{parts}}]});
  });
  assert.equal((await request("GET")).status,404);
  assert.equal((await request("POST")).status,200);
  assert.equal((await (await request("POST")).json()).cached,true);
  assert.equal((await (await request("GET")).json()).source,"gemini-nano-banana-3");
  assert.deepEqual(await (await request("GET","")).json(),{});
  assert.equal(model.mock.callCount(),1);

  model.mock.mockImplementation(async (url, options) => {
    assert.equal(url, "https://api.openai.com/v1/responses");
    assert.equal(JSON.parse(options.body).model, "gpt-6.3-astra");
    const text = JSON.stringify({scene:"rose", contour:["M80 80L120 80L120 160Z M90 90C100 100 110 110 100 120 M90 90L105 105L105 120Z"], shading:[]});
    return Response.json({status:"completed", model:"gpt-6.3-astra", output:[{content:[{type:"output_text", text}]}]});
  });
  assert.equal((await request("GET","?v=6")).status,404);
  assert.equal((await request("POST","?v=6")).status,200);
  assert.equal((await (await request("POST","?v=6")).json()).cached,true);
  assert.equal((await (await request("GET","?v=6")).json()).source,"gpt-6.3-astra");
  assert.equal(model.mock.callCount(),2);
});

test("Sinopsis por obra: autorización, español sin IA, traducción, búsqueda y caché", async t => {
  const db = new DatabaseSync(":memory:");
  t.after(() => db.close());
  for (const migration of ["0001_library", "0004_synopsis"])
    db.exec(readFileSync("migrations/" + migration + ".sql", "utf8"));
  const env = { PERSONAL_TOKEN: "private", OPENAI_API_KEY: "mock", DB: {
    prepare: sql => ({ bind: (...args) => ({
      first: () => db.prepare(sql).get(...args),
      run: () => ({ meta: db.prepare(sql).run(...args) }),
    }) }),
    batch: statements => statements.map(statement => statement.run()),
  }};
  const call = (id, text, language = "auto", token = "private") => worker.fetch(
    new Request("https://example.test/api/books/OL" + id + "W/synopsis", {
      method: text === undefined ? "GET" : "POST",
      headers: { Authorization: "Bearer " + token },
      body: text === undefined ? undefined : JSON.stringify({ title: "Libro", authors: "Autor", language, text }),
    }), env);
  const model = t.mock.method(globalThis, "fetch", async (_, options) => {
    const input = JSON.parse(options.body);
    assert.equal(input.model, "gpt-6.1-terra");
    const annotations = input.tools && model.mock.callCount() > 0
      ? [{type:"url_citation", url:"https://example.org/book"}] : [];
    return Response.json({status:"completed",output:[
      {type:"web_search_call",status:"completed"},
      {content:[{type:"output_text",text:"En español",annotations}]},
    ]});
  });
  assert.equal((await call(1)).status,404);
  assert.equal((await call(1,"texto","es","invalid")).status,401);
  assert.equal((await (await call(1,"Original","es")).json()).synopsis,"Original");
  assert.equal((await (await call(1,"other")).json()).synopsis,"Original");
  assert.equal(model.mock.callCount(),0);
  assert.equal((await (await call(2,"English")).json()).synopsis,"En español");
  assert.equal((await (await call(2)).json()).synopsis,"En español");
  assert.deepEqual((await (await call(3,"")).json()).sources,["https://example.org/book"]);
  assert.equal(model.mock.callCount(),2);
  db.exec("INSERT INTO synopsis_jobs VALUES('OL4W',9999999999999)");
  assert.equal((await call(4,"")).status,409);
  model.mock.mockImplementation(async () => Response.json({status:"completed",output:[
    {content:[{type:"output_text",text:"Sin fuentes"}]},
  ]}));
  assert.equal((await call(5,"")).status,422);
  assert.equal((await call(5)).status,404);
});

test("v7: revisión visual antes de guardar y reutilización del JPEG", async t => {
  const db = new DatabaseSync(":memory:");
  t.after(() => db.close());
  for (const migration of ["0001_library", "0002_generation", "0003_budget"])
    db.exec(readFileSync("migrations/" + migration + ".sql", "utf8"));
  db.exec("INSERT INTO books(work_id,title) VALUES('OL274505W','Cien años'); INSERT INTO book_illustrations VALUES('OL274505W',6,'{}',CURRENT_TIMESTAMP)");
  const env = { PERSONAL_TOKEN:"test", OPENAI_API_KEY:"mock", DB:{
    prepare: sql => ({ bind: (...args) => ({
      first: () => db.prepare(sql).get(...args),
      run: () => ({ meta: db.prepare(sql).run(...args) }),
    }) }),
    batch: statements => statements.map(statement => statement.run()),
  }};
  const call = (method, v = 7, id = "OL274505W") => worker.fetch(new Request(
    "https://example.test/api/books/" + id + "/illustration?v=" + v,
    { method, headers:{Authorization:"Bearer test"},
      body:method === "POST" ? JSON.stringify({title:"Cien años",authors:"García Márquez"}) : undefined }
  ),env);
  let scene = "Macondo", verdict = "SAFE";
  const api = t.mock.method(globalThis,"fetch",async (url,options) => {
    const body = JSON.parse(options.body);
    if (url.endsWith("/responses")) {
      assert.equal(body.model,"gpt-6.1-terra");
      const review = Array.isArray(body.input);
      if (review) assert.equal(body.input[0].content[0].image_url,"data:image/jpeg;base64,AA==");
      return Response.json({status:"completed",output:[{content:[{type:"output_text",text:review ? verdict : scene}]}]});
    }
    assert.equal(body.model,"gpt-image-2.6-sunburst");
    assert.equal(body.quality,"xhigh");
    assert.match(body.prompt,/Macondo/);
    return Response.json({data:[{b64_json:"AA=="}],usage:{output_tokens:2459}});
  });
  assert.equal((await call("POST",7,"OL1W")).status,403);
  assert.equal((await call("GET")).status,404);
  assert.equal((await (await call("POST")).json()).usage.image.output_tokens,2459);
  assert.equal((await (await call("POST")).json()).cached,true);
  assert.equal((await (await call("GET")).json()).jpeg,"AA==");
  assert.deepEqual(await (await call("GET",6)).json(),{});
  assert.equal(api.mock.callCount(),3);
  assert.equal((await (await call("GET",8)).json()).jpeg,"AA==");
  assert.equal((await (await call("POST",8)).json()).cached,true);
  assert.equal((await call("POST",8,"OL1W")).status,200);
  assert.equal((await (await call("GET",8,"OL1W")).json()).jpeg,"AA==");
  assert.equal(api.mock.callCount(),6);
  scene = "An esvástica";
  assert.equal((await call("POST",8,"OL2W")).status,422);
  assert.equal(api.mock.callCount(),7);
  scene = "Macondo";
  for (const result of ["BLOCK","unclear"]) {
    verdict = result;
    assert.equal((await call("POST",8,"OL2W")).status,422);
    assert.equal((await call("GET",8,"OL2W")).status,404);
  }
});
