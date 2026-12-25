import { test } from "node:test";
import assert from "node:assert/strict";
import { DatabaseSync } from "node:sqlite";
import { readFileSync } from "node:fs";
import worker from "../src/index.js";

test("Autores: ficha breve, foto libre, autorización, caché y generación única",async t=>{
  const db = new DatabaseSync(":memory:");
  t.after(()=>db.close());
  for(const file of ["0001_library","0002_generation","0003_budget","0006_authors","0007_author_index"])
    db.exec(readFileSync("migrations/"+file+".sql","utf8"));
  db.exec("DELETE FROM authors");
  const env = {OPENAI_API_KEY:"mock",PERSONAL_TOKEN:"test",DB:{prepare:sql=>({bind:(...args)=>({
    first:()=>db.prepare(sql).get(...args),run:()=>({meta:db.prepare(sql).run(...args)})
  })})}};
  const call = (path, method="GET", token="") => worker.fetch(new Request("https://example.test/api/authors"+path,{
    method,headers:{Authorization:"Bearer "+token}
  }),env);
  let paid=0;
  const claim=value=>[{mainsnak:{datavalue:{value}}}];
  t.mock.method(globalThis,"fetch",async (url,options)=>{
    if(url.includes("wbsearchentities")) return Response.json({search:[{id:"Q868",label:"Aristóteles"}]});
    if(url.includes("wbgetentities")) return Response.json({entities:{Q868:{
      sitelinks:{eswiki:{site:"eswiki",title:"Aristóteles"}},
      claims:{P31:claim({id:"Q5"}),P18:claim("Bust.jpg"),P569:claim({time:"-0384-00",precision:9})}
    }}});
    if(url.includes("commons.wikimedia.org")) return Response.json({query:{pages:{a:{imageinfo:[{
      extmetadata:{LicenseShortName:{value:"Public domain"}},thumburl:"https://thumb.wikimedia.org/bust.jpg"
    }]}}}});
    assert.equal(options.redirect, "manual");
    if(url.includes("thumb.wikimedia.org")) throw Error("thumbnail unavailable");
    if(url.includes("upload.wikimedia.org")) return new Response("mock",{headers:{"Content-Type":"image/jpeg"}});
    assert.ok(url.endsWith("/images/edits"));
    assert.equal(options.body.get("size"),"1536x1024");
    paid++;
    return Response.json({data:[{b64_json:"AA=="}]});
  });
  assert.deepEqual(await (await call("?name=Desconocido")).json(),{reference:false});
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM authors").get().n,0);
  const profile=await (await call("?name=Aristoteles")).json();
  assert.equal(profile.article,"https://es.wikipedia.org/wiki/Arist%C3%B3teles");
  assert.equal(profile.reference,true);
  await call("?name=Arist%C3%B3teles");
  assert.equal(db.prepare("SELECT COUNT(*) AS n FROM authors").get().n,1);
  assert.equal(db.prepare("SELECT normalized_name FROM authors WHERE qid='Q868'").get().normalized_name,"aristoteles");
  const path="/Q868/portrait";
  assert.equal((await call(path)).status,404);
  assert.equal((await call(path,"POST")).status,401);
  assert.equal(paid,0);
  assert.equal((await call(path,"POST","test")).status,200);
  assert.equal((await call(path,"POST","test")).status,200);
  assert.equal((await (await call(path)).json()).jpeg,"AA==");
  assert.equal(paid,1);
});
