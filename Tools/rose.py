"""One local Responses API request. No user quotes or credentials in the app."""
from pathlib import Path
import json
import math
import os
import sys
import urllib.request
import urllib.error

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "cloudflare" / "test" / "fixtures" / "RoseStudy.json"
MODEL = os.getenv("ZIGNI_MODEL", "gpt-6-luna")
PROMPT = """Draw an original fine-line copperplate vignette for Umberto Eco's El nombre de la rosa.
Design your own geometry evoking a medieval abbey, a labyrinthine library and a hidden rose.
Aim for a coherent recognisable silhouette with one focal point and careful architectural detail.
360 x 236 canvas, origin upper left, positive y down. Keep ink inside x=35..325 y=16..202.
No words, fills, border or background. Use fine hatching sparingly. Each stroke is independent.
Each numeric array in lines is a connected polyline [x,y,x,y,...] (even length);
circles are [cx,cy,r]; curves are cubic Beziers [x0,y0,c1x,c1y,c2x,c2y,x1,y1].
Bold main lines in ink, lighter construction/details in shade. Use about 45-85 strokes."""
def obj(props):
    return dict(type="object", properties=props, required=list(props), additionalProperties=False)

paths = dict(type="array", items=dict(type="array", items=dict(type="number")))
layer = obj({k: paths for k in ("lines","circles","curves")})
schema = obj({"ink":layer, "shade":layer})

def validate(drawing):
    total = 0
    for group in ("ink","shade"):
        for kind in ("lines","circles","curves"):
            for p in drawing[group][kind]:
                if not all(type(v) in (float,int) and math.isfinite(v) and abs(v)<=500 for v in p):
                    raise ValueError("Invalid coordinates")
                if kind=="lines" and (len(p)<4 or len(p)%2): raise ValueError("Invalid line")
                if kind=="circles" and (len(p)!=3 or not 0<p[2]<=min(p[0],360-p[0],p[1],236-p[1])): raise ValueError("Invalid circle")
                if kind=="curves" and len(p)!=8: raise ValueError("Invalid curve")
                total+=len(p)
    if not 24<=total<=6000: raise ValueError("Invalid drawing size")

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None

def generate():
    env = (ROOT.parent / ".env.local").read_text().splitlines()
    key = next((s.split("=",1)[1].strip().strip(chr(34)+chr(39)) for s in env if s.startswith("OPENAI_API_KEY=")), "")
    if not key.startswith("sk-"): sys.exit("Revisa OPENAI_API_KEY en ../.env.local")
    body = dict(model=MODEL, input=PROMPT, store=False, max_output_tokens=4500,
                reasoning={"effort":"none"}, text={"format":dict(type="json_schema",name="engraving",strict=True,schema=schema)})
    req = urllib.request.Request("https://api.openai.com/v1/responses", data=json.dumps(body).encode(),
        headers={"Authorization":"Bearer "+key,"Content-Type":"application/json"})
    try:
        with urllib.request.build_opener(NoRedirect).open(req, timeout=100) as response:
            result = json.load(response)
    except urllib.error.HTTPError as error:
        sys.exit(f"OpenAI HTTP {error.code}. No se modificó el dibujo.")
    except (OSError,ValueError):
        sys.exit("No se pudo conectar con OpenAI. Se conserva el dibujo anterior.")
    if result.get("status")!="completed": sys.exit("Respuesta incompleta. Se conserva el dibujo.")
    raw = next((c["text"] for item in result["output"] for c in item.get("content",[]) if c["type"]=="output_text"),None)
    if not raw: sys.exit("Sin dibujo. Se conserva el anterior.")
    art = json.loads(raw)
    validate(art)
    tmp = OUT.with_suffix(".tmp")
    tmp.write_text(json.dumps(dict(source=result["model"], **art),ensure_ascii=False))
    tmp.replace(OUT)
    print("Grabado guardado.", result.get("usage",{}))

if __name__=="__main__":
    if sys.argv[1:]==["--generate"]: generate()
    elif sys.argv[1:]==["--check"]: validate(json.loads(OUT.read_text()))
    else: sys.exit("python3 Tools/rose.py --generate | --check")
