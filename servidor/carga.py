"""1.200 partidas ao mesmo tempo contra um servidor local. Uso: python3 carga.py http://127.0.0.1:8787"""
import http.client
import json
import secrets
import sys
import threading
import time

JOGOS, SINAIS, FILAS = 1200, 6, 24
lugar = sys.argv[1].split("//")[1]
jogos = [(secrets.token_hex(32), secrets.token_hex(16)) for _ in range(JOGOS)]
tempos, ruins, trava = [], [], threading.Lock()


def fila(n):
    c = http.client.HTTPConnection(lugar, timeout=30)
    for i in range(SINAIS):
        for chave, partida in jogos[n::FILAS]:
            corpo = json.dumps({"chave": chave, "partida": partida, "versao": "0.2.0", "tempo": i * 60000, "fat": i * 1300, "pausado": 0, "salto": False, "metrica": {"gargalo": "leite", "fps": 60, "produtos": 50, "skills": []}})
            t = time.perf_counter()
            c.request("POST", "/sinal", corpo, {"X-Agora": str(1_800_000_000 + i * 60)})
            r = c.getresponse()
            d = json.loads(r.read())
            with trava:
                tempos.append(time.perf_counter() - t)
                if r.status != 200 or not d["vale"]:
                    ruins.append((r.status, d))


t0 = time.perf_counter()
ts = [threading.Thread(target=fila, args=(n,)) for n in range(FILAS)]
[t.start() for t in ts], [t.join() for t in ts]
seg = time.perf_counter() - t0
tempos.sort()
print(f"{JOGOS} partidas, {len(tempos)} sinais em {seg:.0f} s = {len(tempos) / seg:.0f} por segundo (na AWS chegam 20). Resposta: metade em {tempos[len(tempos) // 2] * 1000:.0f} ms, 99% em {tempos[int(len(tempos) * .99)] * 1000:.0f} ms. Recusados ou com erro: {len(ruins)} {ruins[:2]}")
raise SystemExit(bool(ruins))
