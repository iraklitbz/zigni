import { test } from "node:test";
import assert from "node:assert/strict";
import { illustrate } from "../scripts/banana.js";

const book = { title: "El Señor de los Anillos", authors: "J. R. R. Tolkien" };
test("el ilustrador recibe la escena, sin reinterpretar el título", async () => {
  const calls = [];
  const result = await illustrate(book, async (model, input) => {
    calls.push(input);
    return calls.length === 1 ? [{ text: "Un anillo ante un volcán" }] :
      [{ inlineData: { mimeType: "image/png", data: "iVBORw0KGgo=" } }];
  });
  assert.equal(calls.length, 2);
  assert.match(calls[0], /Tolkien/);
  assert.match(calls[1], /Un anillo ante un volcán/);
  assert.doesNotMatch(calls[1], /Tolkien/);
  assert.equal(result.extension, "png");
});

test("sin identificación no se genera una imagen genérica", async () => {
  let calls = 0;
  await assert.rejects(illustrate(book, async () => {
    calls++;
    return [{ text: "UNKNOWN" }];
  }), /identificar/);
  assert.equal(calls, 1);
});
