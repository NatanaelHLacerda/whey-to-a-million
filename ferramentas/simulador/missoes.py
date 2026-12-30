"""Quando cada marco das missões acontece, em minutos (mediana). Uso: python3 missoes.py <partidas por perfil>"""
import v21, json, sys, random
from concurrent.futures import ProcessPoolExecutor
v21.C.update(json.load(open("precos.json")))
v21.G = 3e6
MARCOS = {
    "2 vacas": lambda s: sum(s["cows"]) >= 2, "100 potes": lambda s: s["rev"] >= 13000, "1 skill": lambda s: s["rev"] >= 5e3,
    "alimentador": lambda s: s["ali"] >= 1, "outra raça": lambda s: sum(s["cows"][1:]) >= 1, "2 máquinas": lambda s: s["eq"][2] >= 2,
    "4 skills": lambda s: s["rev"] >= 1e5, "2 caminhões": lambda s: s["tr"] >= 2, "10 vacas": lambda s: sum(s["cows"]) >= 10,
    "50 vacas": lambda s: sum(s["cows"]) >= 50, "$ 1 mi": lambda s: s["rev"] >= 1e6,
    **{"%d potes/min" % n: (lambda s, n=n: s["ppm"] >= n) for n in (10, 20, 30, 60, 100, 200)}}
def g(a):
    p, i = a
    r0 = random.Random(1)
    for _ in range(i + 1):
        o = r0.sample(list("FFFFMMMMOOO"), 11)
    quando = {}
    for t in range(120, 30000, 240):
        s = v21.run(p, i, order=o, snap=t)
        for k, f in MARCOS.items():
            if "tr" in s and k not in quando and f(s):
                quando[k] = t / 60
        if len(quando) == len(MARCOS) or "ESP" in s:
            break
    return p, quando
if __name__ == "__main__":
    n = int(sys.argv[1])
    with ProcessPoolExecutor() as e:
        R = list(e.map(g, [(p, i) for p in ("medio", "aprendendo") for i in range(n)]))
    for p in ("medio", "aprendendo"):
        m = {k: sorted(q.get(k, 999) for x, q in R if x == p)[n // 2] for k in MARCOS}
        print(p, "  ".join("%s: %.0f" % (k, v) for k, v in sorted(m.items(), key=lambda x: x[1])))
