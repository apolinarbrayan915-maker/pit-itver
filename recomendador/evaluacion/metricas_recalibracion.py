"""Métricas de la recalibración de τ a partir de resultados_recalibracion.json.

Uso: python metricas_recalibracion.py  -> metricas_recalibracion.json
"""
import json, os
from math import comb

AQUI = os.path.dirname(os.path.abspath(__file__))
R = json.load(open(os.path.join(AQUI, "resultados_recalibracion.json"), encoding="utf-8"))


def mostrado(r, tau):
    """Lo que ve el estudiante: hasta 3 tutores con Score >= τ (ranking) o el mejor (fallback)."""
    ok = [i for i, s in r["top10"] if s >= tau]
    return (ok[:3], "ranking") if ok else ([r["top10"][0][0]], "fallback")


def met(filas, key):
    n = len(filas); h1 = h3 = mrr = p3 = 0
    for r, top in filas:
        rel = set(r["relevantes"]); top = top[:3]
        h1 += bool(top) and top[0] in rel
        h3 += any(t in rel for t in top)
        mrr += next((1 / (k + 1) for k, t in enumerate(top) if t in rel), 0)
        p3 += sum(t in rel for t in top) / 3
    return dict(n=n, hit1=round(h1 / n, 3), hit3=round(h3 / n, 3), mrr=round(mrr / n, 3), p3=round(p3 / n, 3))


def mcnemar(b, c):
    n = b + c
    if n == 0: return 1.0
    k = min(b, c)
    return min(1.0, 2 * sum(comb(n, i) for i in range(k + 1)) / 2 ** n)


out = {"fecha": R["fecha"], "n_tutores": R["n_tutores"], "n_textos": R["n_textos"]}
for conj in ("calibracion", "validacion"):
    C = R[conj]; pos = [r for r in C if r["tipo"] != "negativa"]; neg = [r for r in C if r["tipo"] == "negativa"]
    res = {"n_pos": len(pos), "n_neg": len(neg)}
    grupos = {"todas": pos, "literal": [r for r in pos if r["tipo"] == "literal"], "parafrasis": [r for r in pos if r["tipo"] == "parafrasis"]}
    for tau in (0.40, 0.30):
        d = {}
        for g, sub in grupos.items():
            if not sub: continue
            d[g] = met([(r, mostrado(r, tau)[0]) for r in sub], "sem")
            d[g]["ranking"] = sum(mostrado(r, tau)[1] == "ranking" for r in sub)
            d[g]["ranking_3"] = sum(len(mostrado(r, tau)[0]) == 3 for r in sub)
        d["neg_en_ranking"] = sum(mostrado(r, tau)[1] == "ranking" for r in neg)
        d["neg_max"] = sorted(round(r["top10"][0][1], 3) for r in neg)
        # McNemar frente a palabras clave (acierto = algún pertinente en lo mostrado)
        b = c = 0
        for r in pos:
            rel = set(r["relevantes"])
            s = any(t in rel for t in mostrado(r, tau)[0]); k = any(t in rel for t in r["kw_top"])
            b += s and not k; c += k and not s
        d["mcnemar_vs_kw"] = {"sem_si_kw_no": b, "kw_si_sem_no": c, "p": round(mcnemar(b, c), 6)}
        # McNemar entre τ=0.30 y τ=0.40 (Hit@3 de lo mostrado)
        res[f"tau_{tau:.2f}"] = d
    b = c = 0
    for r in pos:
        rel = set(r["relevantes"])
        a = any(t in rel for t in mostrado(r, 0.30)[0]); z = any(t in rel for t in mostrado(r, 0.40)[0])
        b += a and not z; c += z and not a
    res["mcnemar_030_vs_040"] = {"mejora": b, "empeora": c, "p": round(mcnemar(b, c), 6)}
    for g, sub in grupos.items():
        if sub:
            res.setdefault("kw", {})[g] = met([(r, r["kw_top"]) for r in sub], "kw")
            res["kw"][g]["vacias"] = sum(not r["kw_top"] for r in sub)
    res["sweep"] = [[t / 100, sum(r["top10"][0][1] >= t / 100 for r in pos), sum(r["top10"][0][1] >= t / 100 for r in neg)] for t in range(20, 66, 5)]
    out[conj] = res
json.dump(out, open(os.path.join(AQUI, "metricas_recalibracion.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print(json.dumps(out, ensure_ascii=False, indent=1))
