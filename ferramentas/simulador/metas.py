"""Quanto tempo cada patente leva. Uso: python3 metas.py <partidas por perfil> <meta final, em milhões> [<milhões> ...]"""
import v21, json, sys, random
from concurrent.futures import ProcessPoolExecutor
v21.C.update(json.load(open("precos.json")))
def g(a):
    p, i, metas = a
    v21.G = metas[-1] * 1e6
    r0 = random.Random(1)
    for _ in range(i + 1):
        o = r0.sample(list("FFFFMMMMOOOO"), 12)
    x = v21.run(p, i, order=o)
    return p, [next((a for a, b in x["H"] if b >= m * 1e6), 60000) for m in metas], sum(x["cows"]), sum(x["eq"]), x["ppm"]
if __name__ == "__main__":
    n, metas = int(sys.argv[1]), [float(x) for x in sys.argv[2:]]
    m = lambda l: sorted(l)[len(l) // 2]
    with ProcessPoolExecutor() as e:
        R = list(e.map(g, [(p, i, metas) for p in v21.PF for i in range(n)]))
    for p in v21.PF:
        r = [x for x in R if x[0] == p]
        print("%-11s" % p, "  ".join("$ %g mi: %s" % (k, v21.f(m([x[1][j] for x in r]))) for j, k in enumerate(metas)), "  no fim: %d vacas, %d equipamentos, %d potes/min" % (m([x[2] for x in r]), m([x[3] for x in r]), m([x[4] for x in r])))
