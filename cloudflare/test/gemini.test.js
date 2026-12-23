import { test } from "node:test";
import assert from "node:assert/strict";
import { parseEngraving, geminiDrawing } from "../src/gemini.js";

const svg = '<svg viewBox="0 0 720 472"><rect width="100%" height="100%" fill="white"/><g transform="translate(20, 0)" fill="none" stroke="black"><path d="M80 80L120 80L120 160Z"/><g id="shade"><path d="M80 90q20 10 30 20"/></g></g></svg>';
test("ignora fondo y normaliza coordenadas y capas", () => {
  const art = parseEngraving(svg);
  assert.deepEqual(art.ink.lines, [[50,40,70,40,70,80,50,40]]);
  assert.equal(art.shade.curves.length, 1);
});
test("rechaza imágenes incrustadas y SVG sin tinta", () => {
  assert.throws(() => parseEngraving('<svg viewBox="0 0 1 1"><image href="x"/></svg>'));
  assert.throws(() => parseEngraving('<svg viewBox="0 0 1 1"/>'));
});
test("Nano Banana pide SVG y descarta la previsualización", async t => {
  const mock = t.mock.method(globalThis, "fetch", async (_, options) => {
    assert.equal(options.redirect, "manual");
    assert.equal(JSON.parse(options.body).generationConfig.imageConfig.task, "SVG_LAYERING");
    const parts = [{inlineData:{mimeType:"image/png", data:"xxx"}}, {inlineData:{mimeType:"image/svg+xml", data:btoa(svg)}}];
    return Response.json({candidates:[{content:{parts}}]});
  });
  const result = await geminiDrawing({title:"Libro"}, "mock");
  assert.equal(mock.mock.callCount(), 1);
  assert.deepEqual(result.art, parseEngraving(svg));
});

test("distingue cuota de Google de SVG incompatible sin exponer datos", async t => {
  const mock = t.mock.method(globalThis, "fetch", async () => new Response("private", {status:429}));
  await assert.rejects(geminiDrawing({}, "mock"), {message:"Gemini HTTP 429"});
  mock.mock.mockImplementation(async () => Response.json({candidates:[{content:{parts:[]}}]}));
  await assert.rejects(geminiDrawing({}, "mock"), {message:"Gemini: no SVG"});
});
