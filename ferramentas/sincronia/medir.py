"""Mede o atraso do outro jogador na tela, com dois jogos de verdade e uma internet imitada no meio.
Uso: GODOT=... PROJETO=... python3 medir.py [antes|depois|queda] [ping em ms] [perda em %] [segundos] [fazenda]
queda: o repetidor morre no meio da medição, e o jogo precisa voltar sozinho ao caminho de antes.
O ping é a ida e a volta entre cada jogador e o servidor. De um jogador ao outro, a mensagem leva pelo menos isso.
TCP perdido não some: chega depois, e segura o que vem atrás. UDP perdido some."""
import asyncio
import json
import os
import random
import secrets
import shutil
import socket
import subprocess
import sys
import tempfile

fazenda = "fazenda" in sys.argv      # mede peças, potes e faturamento, e não o movimento
modo, ping, perda, dura = sys.argv[1], float(sys.argv[2]), float(sys.argv[3]) / 100, sys.argv[4]
AQUI = os.path.dirname(os.path.abspath(__file__))
RAIZ = os.environ.get("PROJETO", os.path.join(AQUI, "../.."))
IDA = ping / 2000


def livre():
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    return s.getsockname()[1]


def viagem():
    return IDA + random.expovariate(1 / (IDA * 0.1 + 0.001))      # a rede treme um pouco


async def cano(de, para):
    """TCP com atraso, em ordem."""
    fila, relogio = asyncio.Queue(), asyncio.get_running_loop().time

    async def entrega():
        while (x := await fila.get()) is not None:
            await asyncio.sleep(max(0, x[0] - relogio()))
            para.write(x[1])
            await para.drain()
        para.close()
    t = asyncio.create_task(entrega())
    try:
        while b := await de.read(65536):
            fila.put_nowait((relogio() + viagem() + (0.2 + ping / 1000 if random.random() < perda else 0), b))
    except ConnectionError:
        pass
    fila.put_nowait(None)
    await asyncio.gather(t, return_exceptions=True)


class Udp(asyncio.DatagramProtocol):
    """Um lado do caminho do repetidor. Cada jogador ganha a sua porta de saída."""

    def __init__(s, destino):
        s.destino, s.de = destino, {}

    def connection_made(s, t):
        s.t = t

    def datagram_received(s, b, quem):
        if random.random() >= perda:
            asyncio.get_running_loop().call_later(viagem(), lambda: asyncio.create_task(s.passar(b, quem)))

    async def passar(s, b, quem):
        if quem not in s.de:
            fora = s

            class Volta(asyncio.DatagramProtocol):
                def datagram_received(self, r, _):
                    if random.random() >= perda:
                        asyncio.get_running_loop().call_later(viagem(), fora.t.sendto, r, quem)
            s.de[quem] = (await asyncio.get_running_loop().create_datagram_endpoint(Volta, remote_addr=s.destino))[0]
        s.de[quem].sendto(b)


async def main():
    lo, servidor, repete, porta_tcp, porta_udp, filhos = asyncio.get_running_loop(), livre(), livre(), livre(), livre(), []
    segredo = secrets.token_hex(16)
    amb = {**os.environ, "AOVIVO_SEGREDO": segredo, **({"AOVIVO": f"127.0.0.1:{porta_udp}"} if modo != "antes" else {})}
    try:
        filhos.append(subprocess.Popen([sys.executable, RAIZ + "/servidor/local.py", str(servidor)], env=amb, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL))
        if modo != "antes":
            filhos.append(subprocess.Popen([sys.executable, RAIZ + "/servidor/ao_vivo.py", str(repete)], env=amb, stdout=subprocess.DEVNULL))
            await lo.create_datagram_endpoint(lambda: Udp(("127.0.0.1", repete)), local_addr=("127.0.0.1", porta_udp))

        async def ligou(r, w):
            try:
                r2, w2 = await asyncio.open_connection("127.0.0.1", servidor)
            except OSError:
                return w.close()
            await asyncio.gather(cano(r, w2), cano(r2, w))
        await asyncio.start_server(ligou, "127.0.0.1", porta_tcp)
        for _ in range(80):
            try:
                (await asyncio.open_connection("127.0.0.1", servidor))[1].close()
                break
            except OSError:
                await asyncio.sleep(0.25)
        chave, casa = secrets.token_hex(32), tempfile.mkdtemp()      # longe da partida de verdade deste computador
        os.makedirs(casa + '/godot/app_userdata/Whey to a Million')
        isolado = {**os.environ, **{k: casa for k in ('XDG_DATA_HOME', 'XDG_CONFIG_HOME', 'XDG_CACHE_HOME')}}
        jogo = lambda papel, nome, d: asyncio.create_subprocess_exec(
            os.environ.get("GODOT", "godot"), "--headless", "--path", RAIZ, "res://ferramentas/sincronia/medir.tscn", "--",
            f"--papel={papel}", f"--nome={nome}", f"--servidor=http://127.0.0.1:{porta_tcp}", f"--chave={chave}", f"--dura={d}", *(["--o_que=fazenda"] if fazenda else []), stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.STDOUT, env=isolado)
        dona = await jogo("dona", "Dona Teste", int(dura) + 70)
        feito = {}

        async def ouvir():
            while x := await dona.stdout.readline():
                if x.startswith(b"FEZ"):
                    feito[int(x.split()[1])] = float(x.split()[2])
                elif b"SCRIPT ERROR" in x:
                    print("dona:", x.decode().strip())
        asyncio.create_task(ouvir())
        visita = await jogo("visita", "Visita Teste", dura)
        saida = b""
        while x := await visita.stdout.readline():
            saida += x
            if x.startswith(b"MEDINDO") and modo == "queda":
                lo.call_later(int(dura) / 2, filhos[1].kill)
        saida = saida.decode()
        dona.kill()
        await dona.wait()
        shutil.rmtree(casa, ignore_errors=True)
        r = [x[4:] for x in saida.splitlines() if x.startswith("RES")]
        if fazenda:
            for o in ("peca", "pote", "fat"):
                viu = [(int(x.split()[2]), float(x.split()[3])) for x in saida.split("MEDINDO")[-1].splitlines() if x.startswith("VIU " + o)][1:]
                # a mudança que a visita nem chegou a ver conta até a tela dela mostrar outra mais nova
                l = sorted(1000 * (min(h for j, h in viu if j >= i) - quando) for i, quando in feito.items() if viu and viu[0][0] <= i <= viu[-1][0])
                r.append(f"{o}: {len(l)} vezes, mediana {l[len(l) // 2]:.0f} ms, 95% {l[int((len(l) - 1) * .95)]:.0f} ms, maior {l[-1]:.0f} ms" if l else o + ": nada")
            r = [" | ".join(r)]
        erros = [x for x in saida.splitlines() if "SCRIPT ERROR" in x]
        print(modo, f"ping {ping:.0f} ms, perda {perda * 100:.0f}%:", r[0] if r else "SEM RESULTADO\n" + saida[-1500:], *erros[:3], flush=True)
    finally:
        for f in filhos:
            f.kill()

asyncio.run(main())
