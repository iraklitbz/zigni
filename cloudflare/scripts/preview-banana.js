import { mkdirSync, writeFileSync } from "node:fs";
import { illustrate } from "./banana.js";

const key = process.env.GEMINI_API_KEY?.trim();
if (!key) throw new Error("Falta GEMINI_API_KEY en ../../.env.local");
const [title = "El Señor de los Anillos", authors = "J. R. R. Tolkien", synopsis = ""] = process.argv.slice(2);
if (process.argv.length === 3) throw new Error("Indica título y autor.");
const book = { title, authors, synopsis };

async function generate(model, text, generationConfig) {
  const response = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`, {
    method: "POST", redirect: "error",
    headers: { "x-goog-api-key": key, "Content-Type": "application/json" },
    body: JSON.stringify({ contents: [{ parts: [{ text }] }], generationConfig })
  });
  if (!response.ok) throw new Error(`${model}: HTTP ${response.status}`);
  const result = await response.json();
  return result.candidates?.[0]?.content?.parts ?? [];
}

const { bytes, extension, ...plan } = await illustrate(book, generate);
mkdirSync("previews", { recursive: true });
const path = "previews/" + Date.now();
writeFileSync(path + ".json", JSON.stringify({ book, ...plan }, null, 2));
writeFileSync(path + "." + extension, bytes);
console.log(plan.scene, path + "." + extension);
