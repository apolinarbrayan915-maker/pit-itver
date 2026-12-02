"""Recalibración del umbral τ del recomendador «Tutor ideal» (PIT ITVER).

Replica server/src/utils/semantico.js (Sentence-BERT + coseno, pesos 45/35/20) y la búsqueda
por palabras clave (buscarEnDirectorio) sobre los tutores con cupo en producción, para dos
conjuntos de dudas:
  · calibracion  (consultas.json, 44 dudas de la evaluación del 23-nov-2026)
  · validacion   (validacion.json, 36 dudas nuevas: 20 paráfrasis + 16 ajenas a la tutoría)
Guarda, por duda, el ordenamiento completo (10 primeros con su puntaje) para evaluar cualquier τ.

Uso:
  set PIT_PASS=<contraseña de la cuenta demo de alumno>
  python evaluar_recalibracion.py            -> resultados_recalibracion.json
  python evaluar_recalibracion.py --vivo     -> vivo_recalibracion.json (consulta la API en producción)
"""
import os, json, re, time, hashlib, unicodedata, sys, statistics, urllib.request

AQUI = os.path.dirname(os.path.abspath(__file__))
BASE = "https://pit-itver.vercel.app/api"
MODELO = "sentence-transformers/paraphrase-multilingual-MiniLM-L12-v2"
PESOS = dict(sem=0.45, proj=0.35, cert=0.20); COS_MIN, COS_MAX = 0.10, 0.75
CUENTA = os.environ.get("PIT_CUENTA", "l25020112@veracruz.tecnm.mx")


def http(method, path, body=None, token=None):
    req = urllib.request.Request(BASE + path, method=method,
        data=json.dumps(body).encode() if body is not None else None,
        headers={"Content-Type": "application/json", **({"Authorization": "Bearer " + token} if token else {})})
    t0 = time.perf_counter()
    with urllib.request.urlopen(req, timeout=40) as r:
        datos = json.loads(r.read().decode("utf-8"))
    return datos, (time.perf_counter() - t0) * 1000


def cargar(n): return json.load(open(os.path.join(AQUI, n), encoding="utf-8"))


login, _ = http("POST", "/auth/login", {"correo": CUENTA, "password": os.environ.get("PIT_PASS", ""), "rol": "alumno"})
tok = login["token"]

if "--vivo" in sys.argv:
    ids = ["Q02", "Q05", "Q09", "Q21", "Q32", "Q37", "N01", "N03", "V03", "V13", "VN05", "VN12"]
    todas = {c["id"]: c for c in cargar("consultas.json") + cargar("validacion.json")}
    vivo = []
    for i in ids:
        c = todas[i]
        try:
            r, ms = http("POST", "/tutores/recomendar", {"duda": c["duda"]}, token=tok)
            vivo.append({"id": i, "ms": round(ms), "modo": r.get("modo"), "motor": r.get("motor"),
                         "ids": [x["tutor_id"] for x in r.get("candidatos", [])],
                         "scores": [x.get("score") for x in r.get("candidatos", [])]})
        except Exception as e:
            vivo.append({"id": i, "error": str(e)})
        print(vivo[-1], file=sys.stderr)
        time.sleep(8.5)  # límite de 8 consultas por minuto
    try: http("POST", "/auth/logout", {}, token=tok)
    except Exception: pass
    json.dump({"fecha": time.strftime("%Y-%m-%d %H:%M UTC", time.gmtime()), "vivo": vivo},
              open(os.path.join(AQUI, "vivo_recalibracion.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print("listo: vivo_recalibracion.json", file=sys.stderr); sys.exit(0)

d, _ = http("GET", "/tutores/disponibles", token=tok)
tutores = [t for t in d["tutores"] if t["disponible"]]
print("tutores con cupo:", len(tutores), "de", len(d["tutores"]), file=sys.stderr)

GEN = set('entiendo dudas aprender apoyo busco materia clase tema como cual duda ayuda ayudar necesito quiero para sobre tengo puedo buscar porque donde alguien usar hacer del los las una uno por con mis nos que'.split())
def sinacentos(s): return ''.join(c for c in unicodedata.normalize('NFD', s.lower()) if unicodedata.category(c) != 'Mn')
def palabras(s): return [p for p in re.findall(r'[a-z0-9]+', sinacentos(s)) if (len(p) >= 3 or p in ('ux', 'ia')) and p not in GEN]
def directorio(duda):
    q = set(palabras(duda)); cands = []
    for t in tutores:
        areas = list(dict.fromkeys(x for x in [*(t["areas_apoyo"] or []), t["especialidad"]] if x))
        co = [a for a in areas if any(p in q for p in palabras(a))]
        mat = [m for m in t.get("materias_reportadas", []) if any(p in q for p in palabras(m))]
        if not co and not mat: continue
        voc = set(p for x in co + mat for p in palabras(x))
        af = len([p for p in q if p in voc]) / len(q) if q else 0
        cands.append((t["tutor_id"], af, len(co) + len(mat), t["nombre"]))
    cands.sort(key=lambda c: (-c[1], -c[2], c[3]))
    return [c[0] for c in cands[:3]]

def limpiar(s): return re.sub(r'\s+', ' ', str(s or '')).strip()
def fragmentos(t):
    cv = [limpiar(x) for x in [*(t["areas_apoyo"] or []), t["especialidad"], *(t["enfoque"] or [])]]
    cv = [x for x in cv if len(x) >= 3]
    pres = limpiar(t["presentacion"])[:500]
    if len(pres) >= 20: cv.append(pres)
    mats = [limpiar(m) for m in t.get("materias_reportadas", [])]
    return [("cv", x) for x in dict.fromkeys(cv)] + [("materias", x) for x in dict.fromkeys(m for m in mats if len(m) >= 3)]

import numpy as np
from sentence_transformers import SentenceTransformer
t0 = time.perf_counter(); modelo = SentenceTransformer(MODELO, device="cpu"); carga = time.perf_counter() - t0
frags = {t["tutor_id"]: fragmentos(t) for t in tutores}
textos = list(dict.fromkeys(x for f in frags.values() for _, x in f))
t0 = time.perf_counter(); V = modelo.encode(textos, batch_size=32, normalize_embeddings=True); t_idx = time.perf_counter() - t0
vec = dict(zip(textos, V))
muestra_hash = [{"hash": hashlib.sha256(x.encode()).hexdigest()[:10], "texto": x, "v5": [round(float(a), 5) for a in vec[x][:5]]} for x in textos[:3]]

def norm(c): return min(1, max(0, (c - COS_MIN) / (COS_MAX - COS_MIN)))
def top3prom(a): a = sorted(a, reverse=True)[:3]; return sum(a) / len(a) if a else 0
def puntuar(qv, pesos=PESOS):
    res = []
    for t in tutores:
        sims = [(s, float(np.dot(qv, vec[x]))) for s, x in frags[t["tutor_id"]]]
        if not sims: continue
        sem = top3prom([c for _, c in sims]); semcv = top3prom([c for s, c in sims if s == "cv"])
        comp = dict(sem=norm(sem), proj=norm(semcv * 0.7), cert=norm(semcv * 0.6))
        res.append((t["tutor_id"], sum(pesos[k] * comp[k] for k in pesos)))
    res.sort(key=lambda r: -r[1]); return res

relev = cargar("relevancia.json")
def relevantes(cat):
    if cat not in relev: return []
    rx = re.compile(relev[cat])
    return [t["tutor_id"] for t in tutores if rx.search(sinacentos(' '.join([*(t["areas_apoyo"] or []), t["especialidad"] or '', *(t["enfoque"] or []), *t.get("materias_reportadas", [])])))]

salida = {}
for conjunto, archivo in [("calibracion", "consultas.json"), ("validacion", "validacion.json")]:
    filas = []
    for c in cargar(archivo):
        t0 = time.perf_counter(); qv = modelo.encode([c["duda"]], normalize_embeddings=True)[0]; ms_q = (time.perf_counter() - t0) * 1000
        t0 = time.perf_counter(); r = puntuar(qv); ms_r = (time.perf_counter() - t0) * 1000
        filas.append({**c, "relevantes": relevantes(c["cat"]), "top10": [[i, round(s, 4)] for i, s in r[:10]],
                      "kw_top": directorio(c["duda"]), "ms_vector": round(ms_q, 1), "ms_ranking": round(ms_r, 2)})
    salida[conjunto] = filas
    print(conjunto, len(filas), file=sys.stderr)

try: http("POST", "/auth/logout", {}, token=tok)
except Exception: pass
json.dump({"fecha": time.strftime("%Y-%m-%d %H:%M UTC", time.gmtime()), "n_tutores": len(tutores), "n_total": len(d["tutores"]),
           "n_textos": len(textos), "seg_carga_modelo": round(carga, 1), "seg_indexar": round(t_idx, 2), "muestra_hash": muestra_hash, **salida},
          open(os.path.join(AQUI, "resultados_recalibracion.json"), "w", encoding="utf-8"), ensure_ascii=False)
print("listo: resultados_recalibracion.json", file=sys.stderr)
