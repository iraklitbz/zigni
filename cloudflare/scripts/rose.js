import { readFileSync } from "node:fs";
import { validDrawing } from "../src/generate.js";

const url = "https://zigni-api.iraklitbz.workers.dev/api/books/OL8996439W/illustration";
const token = readFileSync("../../.env.local","utf8").match(/^ZIGNI_GENERATION_TOKEN=(.+)$/m)?.[1]?.trim();
if (!token) throw new Error("Falta ZIGNI_GENERATION_TOKEN");
const request = () => fetch(url, { method: "POST", redirect: "error", headers: { Authorization: "Bearer " + token } });
const response = await request();
const status = await response.json();
console.log(response.status, status);
if (!response.ok) process.exit(1);
const result = await fetch(url);
const drawing = await result.json();
if (!result.ok || !validDrawing(drawing)) throw new Error("No se pudo verificar el grabado");
console.log("GET", result.status, drawing.source);
