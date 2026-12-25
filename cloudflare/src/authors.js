import { artPolicy } from "./art-policy.js";
import { illustrator } from "./engraving-v7.js";

const fail = status => Response.json({error:"Author unavailable"}, {status});
const normalize = name => name.trim().replace(/\s+/g," ").toLowerCase().normalize("NFD").replace(/\p{M}/gu,"");
const headers = {"User-Agent":"Zigni/1.0 (https://zigni-api.iraklitbz.workers.dev)"};

async function wiki(params, host="www.wikidata.org") {
  const r = await fetch("https://" + host + "/w/api.php?" + new URLSearchParams({...params,format:"json"}), {headers});
  if (!r.ok) throw Error("Wiki unavailable");
  const data = await r.json();
  if (data.error) throw Error("Wiki error");
  return data;
}

function claim(entity, prop) {
  const items = (entity.claims[prop] || []).filter(c => c.rank !== "deprecated");
  return (items.find(c => c.rank === "preferred") || items[0])?.mainsnak.datavalue?.value;
}

async function reference(file) {
  if (!file || !/\.(jpg|jpeg|png)$/i.test(file)) return null;
  const data = await wiki({action:"query",titles:"File:"+file,prop:"imageinfo",
    iiprop:"url|extmetadata",iiurlwidth:960},"commons.wikimedia.org");
  const info = Object.values(data.query.pages)[0]?.imageinfo?.[0];
  const license = info?.extmetadata?.LicenseShortName?.value;
  if (!["Public domain","CC0"].includes(license) || !info.thumburl) return null;
  const url = new URL(info.thumburl);
  if (!["thumb.wikimedia.org","upload.wikimedia.org"].includes(url.hostname) || url.protocol !== "https:") return null;
  return {url:url.href,license,file};
}

export async function lookup(name) {
  const {search} = await wiki({action:"wbsearchentities",language:"es",uselang:"es",search:name,limit:5});
  const hits = search.filter(h => [h.label,h.match?.text].some(t => t && normalize(t) === normalize(name)));
  const hit = hits[0];
  if (!hit || !/^Q\d+$/.test(hit.id)) return {};
  const {entities} = await wiki({action:"wbgetentities",ids:hit.id,props:"claims|sitelinks",sitefilter:"eswiki|enwiki"});
  const entity = entities[hit.id];
  if (claim(entity,"P31")?.id !== "Q5") return {};
  const site = entity.sitelinks?.eswiki || entity.sitelinks?.enwiki;
  if (!site?.title) return {id:hit.id,name:hit.label,article:null};
  const language = site.site === "eswiki" ? "es" : "en";
  const article = "https://" + language + ".wikipedia.org/wiki/" + encodeURIComponent(site.title.replaceAll(" ","_"));
  const ref = await reference(claim(entity,"P18"));
  return {id:hit.id,name:hit.label,article,ref};
}

async function profile(name, db) {
  const key = normalize(name);
  if (key.length < 2 || key.length > 100 || !/\p{L}/u.test(key)) return fail(400);
  const now = Math.floor(Date.now()/1000);
  const row = await db.prepare("SELECT profile,updated FROM author_profiles WHERE name_key=?").bind(key).first();
  let data = row && JSON.parse(row.profile);
  if (!row || (data.id && !("article" in data)) || now-row.updated > (data.id ? 604800 : 86400)) {
    data = await lookup(name);
    if (data.id) {
      await db.prepare(`INSERT INTO authors(qid,name,normalized_name,wikipedia_url) VALUES(?,?,?,?)
        ON CONFLICT(qid) DO UPDATE SET name=excluded.name,normalized_name=excluded.normalized_name,
        wikipedia_url=excluded.wikipedia_url,updated_at=CURRENT_TIMESTAMP`)
        .bind(data.id,data.name,normalize(data.name),data.article).run();
      await db.prepare("INSERT OR REPLACE INTO author_profiles VALUES(?,?,?,?)")
        .bind(key,data.id,JSON.stringify(data),now).run();
    }
  }
  const {ref,...fields} = data;
  return Response.json({...fields,reference:!!ref});
}

async function downloadReference(url) {
  const alternate = new URL(url);
  alternate.hostname = "upload.wikimedia.org";
  for (const address of new Set([url, alternate.href])) {
    try {
      const response = await fetch(address,{headers,redirect:"manual"});
      if (!response.ok) continue;
      const image = await response.blob();
      if (["image/jpeg","image/png"].includes(image.type) && image.size && image.size <= 5000000)
        return image;
    } catch (error) { console.warn("Portrait reference failed", error.message); }
  }
  return null;
}

async function portrait(request, env, id) {
  const db = env.DB;
  const existing = () => db.prepare("SELECT drawing FROM author_portraits WHERE qid=?").bind(id).first();
  const cached = await existing();
  if (cached) return new Response(cached.drawing,{headers:{"Content-Type":"application/json"}});
  if (request.method === "GET") return fail(404);
  if (![env.PERSONAL_TOKEN,env.GENERATION_TOKEN].some(t => t && request.headers.get("Authorization")==="Bearer "+t)) return fail(401);
  if (!env.OPENAI_API_KEY) return fail(503);
  const row = await db.prepare("SELECT profile FROM author_profiles WHERE qid=? ORDER BY updated DESC LIMIT 1").bind(id).first();
  const info = row && JSON.parse(row.profile);
  const ref = info?.article && info.ref;
  if (!ref) return fail(422);
  const start = Math.floor(Date.now()/1000);
  const key = "author:"+id;
  const job = await db.prepare(`INSERT INTO illustration_jobs VALUES(?,?)
    ON CONFLICT(work_id) DO UPDATE SET started_at=excluded.started_at WHERE started_at < excluded.started_at-360`).bind(key,start).run();
  if (!job.meta.changes) return fail(409);
  try {
    const saved = await existing();
    if (saved) return Response.json(JSON.parse(saved.drawing));
    const blob = await downloadReference(ref.url);
    if (!blob) return Response.json({error:"reference_unavailable"}, {status:503});
    const form = new FormData();
    form.set("image",blob,blob.type==="image/png"?"portrait.png":"portrait.jpg");
    form.set("model",illustrator);
    form.set("size","1536x1024");
    form.set("quality","xhigh");
    form.set("output_format","jpeg");
    form.set("output_compression","90");
    form.set("prompt","Only the central person's head and shoulders, preserve their likeness, pose and features. If the source is a bust, retain the sculptural form. Isolated literary nineteenth-century etching, medium black pen contours on pure white, sparse short hatching, no solid fills or lettering. Wide 3:2, centered, ample margins. "+artPolicy);
    const budget = await db.prepare(`INSERT INTO illustration_budget(day,attempts) VALUES (?,1)
      ON CONFLICT(day) DO UPDATE SET attempts=attempts+1 WHERE attempts < ?`)
      .bind(new Date().toISOString().slice(0,10),Number(env.DAILY_LIMIT)||Number.MAX_SAFE_INTEGER).run();
    if (!budget.meta.changes) return fail(429);
    const response = await fetch("https://api.openai.com/v1/images/edits",{
      method:"POST",headers:{Authorization:"Bearer "+env.OPENAI_API_KEY},body:form,redirect:"manual"
    });
    if (!response.ok) {
      const detail = (await response.json().catch(() => null))?.error;
      const code = String(detail?.code || response.status).slice(0,60);
      console.warn("Portrait rejected",id,response.status,code,detail?.param);
      return Response.json({error:"portrait_"+code}, {status:502});
    }
    const jpeg = (await response.json()).data?.[0]?.b64_json;
    if (!jpeg || jpeg.length > 1800000) return fail(502);
    const drawing = {source:illustrator,jpeg,file:ref.file,license:ref.license};
    await db.prepare("INSERT INTO author_portraits(qid,drawing) VALUES(?,?)").bind(id,JSON.stringify(drawing)).run();
    return Response.json(drawing);
  } finally {
    await db.prepare("DELETE FROM illustration_jobs WHERE work_id=? AND started_at=?").bind(key,start).run();
  }
}

export async function authors(request,env) {
  const url = new URL(request.url);
  if (url.pathname === "/api/authors" && request.method === "GET")
    return profile((url.searchParams.get("name") || "").trim(),env.DB);
  const match = /^\/api\/authors\/(Q\d{1,15})\/portrait$/.exec(url.pathname);
  return match && ["GET","POST"].includes(request.method) ? portrait(request,env,match[1]) : fail(404);
}
