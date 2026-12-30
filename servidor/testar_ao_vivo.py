"""Testes do repetidor de movimento. Uso: python3 testar_ao_vivo.py          só as regras, em segundos
                                          python3 testar_ao_vivo.py 12 600   carga: 12 pessoas na mesma fazenda por 600 segundos"""
import asyncio
import os
import secrets
import socket
import struct
import subprocess
import sys
import time

import ao_vivo as a

SEG = b"segredo-de-teste"
DONO = "d" * 24
certos = erros = 0


def ok(c, nome):
    global certos, erros
    certos, erros = certos + bool(c), erros + (not c)
    print("  ok     " if c else "  FALHOU ", nome, sep="")


class Rede:
    def __init__(s):
        s.saiu = []

    def sendto(s, m, onde):
        s.saiu.append((m, onde))

    def tudo(s):
        r, s.saiu = s.saiu, []
        return r


def regras():
    T, r = [1000.0], Rede()
    v = a.AoVivo(SEG, lambda: T[0])
    v.connection_made(r)
    f = lambda n, dono=DONO, exp=45, seg=SEG: b"H" + bytes.fromhex(a.ficha(seg, dono, f"{n:024x}", T[0] + exp))
    pos = lambda ses, n=1, k=3: b"P" + ses + struct.pack(">H", n) + b"x" * 12 * k

    def entra(n, **k):
        v.datagram_received(f(n, **k), ("casa", n))
        s = r.tudo()
        return s[0][0][1:] if s else None
    um, dois = entra(1), entra(2)
    ok(um and dois and um != dois and len(um) == 8, "ficha boa entra e recebe a sua sessão")
    ok(entra(3, seg=b"outro") is None and entra(3, exp=-1) is None, "ficha falsa ou vencida fica sem resposta")
    v.datagram_received(pos(um), ("casa", 1))
    s = r.tudo()
    ok(len(s) == 1 and s[0][1] == ("casa", 2) and s[0][0][:13] == b"P" + bytes.fromhex(f"{1:024x}") and um not in s[0][0], "a posição vai para o outro, com o número público, e a sessão não vaza")
    longe = entra(9, dono="e" * 24)
    v.datagram_received(pos(longe), ("casa", 9))
    ok(r.tudo() == [], "quem está em outra fazenda não vê nem é visto")
    for m in (b"", b"P", b"P" + secrets.token_bytes(8) + b"x" * 38, pos(um)[:-1], pos(um, k=9), b"Z" + um, b"H" + b"x" * 44):
        v.datagram_received(m, ("casa", 1))
    ok(r.tudo() == [], "mensagem torta ou de sessão inventada é ignorada")
    for i in range(500):
        v.datagram_received(pos(um), ("casa", 1))
    ok(len(r.tudo()) <= a.POR_SEGUNDO, "quem manda demais é contido")
    T[0] += 1
    dona = entra(int(DONO, 16))
    v.datagram_received(b"F" + dona + b"\0\1\0\1" + b"y" * 1100, ("casa", "dona"))
    s = r.tudo()
    ok(sorted(x[1][1] for x in s) == [1, 2] and s[0][0] == b"F\0\1\0\1" + b"y" * 1100, "a fazenda do dono vai para todas as visitas")
    v.datagram_received(b"F" + um + b"\0\1\0\1" + b"y" * 1100, ("casa", 1))
    v.datagram_received(b"F" + dona + b"\0\1\0\1" + b"y" * 1300, ("casa", "dona"))
    ok(r.tudo() == [], "visita não manda a fazenda do dono, e pedaço grande demais é ignorado")
    for i in range(500):
        v.datagram_received(b"F" + dona + b"\0\1\0\1" + b"y" * 1100, ("casa", "dona"))
    ok(len(r.tudo()) <= a.PEDACOS * 2, "fazenda mandada demais é contida")
    v.datagram_received(b"V" + b"0" * 16, ("fora", 1))
    s = r.tudo()
    ok(s == [(b"V" + a.EU, ("fora", 1))] and len(s[0][0]) < 17, "diz que está no ar, com uma resposta menor que a pergunta")
    v.hoje = a.TETO_DIA + 1
    v.datagram_received(pos(um), ("casa", 1))
    ok(r.tudo() == [], "passou do teto de internet do dia: para de repetir")
    T[0] += 86400
    v.varrer()
    ok(v.hoje == 0, "no dia seguinte, volta")
    um, dois = entra(1), entra(2)
    r.tudo()
    v.datagram_received(b"K" + um, ("casa nova", 1))
    v.datagram_received(pos(dois), ("casa", 2))
    ok([x[1] for x in r.tudo()] == [("casa nova", 1)] * 2, "se a rede de casa troca de porta, continua funcionando")
    todos = [entra(n) for n in range(3, 14)]
    ok(sum(x is not None for x in todos) == 10, "no máximo 12 na mesma fazenda")
    v.datagram_received(b"X" + um, ("casa", 1))
    ok(entra(20) is not None, "quem sai abre o lugar")
    T[0] += 46
    v.datagram_received(pos(dois), ("casa", 2))
    ok(r.tudo() == [] and dois not in v.pessoas, "sem renovar a ficha, a pessoa sai: quem perde o lugar na fazenda perde aqui")
    v.varrer()
    ok(not v.pessoas and not v.salas, "nada fica na memória depois que todos saem")
    os.environ.update({"AOVIVO": "x:1", "AOVIVO_SEGREDO": SEG.decode()})
    import local  # noqa: F401
    import funcao
    r2 = funcao.ao_vivo(f"{1:024x}", DONO, int(T[0] * 1000), [1])["ao_vivo"]
    v.datagram_received(b"H" + bytes.fromhex(r2["ficha"]), ("casa", 1))
    ok(len(r.tudo()) == 1 and funcao.ao_vivo("a" * 24, DONO, 1, []) == {}, "a ficha feita por funcao.py é aceita, e quem está sozinho não recebe uma")


async def carga(n, seg):
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.bind(("127.0.0.1", 0))
    porta = s.getsockname()[1]
    s.close()
    p = subprocess.Popen([sys.executable, "ao_vivo.py", str(porta)], env={**os.environ, "AOVIVO_SEGREDO": SEG.decode()}, stdout=subprocess.DEVNULL)
    await asyncio.sleep(0.5)
    demora, conta, bytes_ = [], [0, 0], [0]

    class Um(asyncio.DatagramProtocol):
        sessao = None

        def datagram_received(self, m, _):
            bytes_[0] += len(m) + 28
            if m[:1] == b"O":
                self.sessao = m[1:]
            elif m[:1] == b"P":
                conta[1] += 1
                if conta[1] % 50 == 0:
                    demora.append(time.monotonic() * 1000 % 2 ** 32 - struct.unpack("<I", m[-12:-8])[0])

    async def pessoa(i):
        t, u = await asyncio.get_running_loop().create_datagram_endpoint(Um, remote_addr=("127.0.0.1", porta))
        fim, k = time.monotonic() + seg, 0
        while time.monotonic() < fim:
            if k % 600 == 0:
                t.sendto(b"H" + bytes.fromhex(a.ficha(SEG, DONO, f"{i:024x}", time.time() + 45)))
            if u.sessao:
                t.sendto(b"P" + u.sessao + struct.pack("<H", k % 65536) + struct.pack("<IhhhH", int(time.monotonic() * 1000) % 2 ** 32, 1, 2, 3, 4) * 3)
                conta[0] += 1
            k += 1
            await asyncio.sleep(1 / 30)
    await asyncio.gather(*(pessoa(i) for i in range(n)))
    await asyncio.sleep(0.3)
    tempos = open(f"/proc/{p.pid}/stat").read().split()
    cpu, mem = (int(tempos[13]) + int(tempos[14])) / os.sysconf("SC_CLK_TCK"), int(open(f"/proc/{p.pid}/statm").read().split()[1]) * 4096 / 1e6
    vivo = p.poll() is None
    p.kill()
    demora.sort()
    chegou = conta[1] / (conta[0] * (n - 1))
    ok(vivo and chegou > 0.999, f"{n} pessoas por {seg} s: {conta[1]:,} mensagens entregues, {chegou * 100:.2f}% do esperado")
    print(f"         processador {100 * cpu / seg:.1f}% de um núcleo, memória {mem:.0f} MB, repetição em {demora[len(demora) // 2]:.1f} ms (95%: {demora[int(len(demora) * .95)]:.1f} ms), {bytes_[0] / seg * 3600 / 1e9:.2f} GB por hora para fora")


if len(sys.argv) > 2:
    asyncio.run(carga(int(sys.argv[1]), int(sys.argv[2])))
else:
    regras()
print(f"\n{certos} de {certos + erros} verificações do movimento ao vivo passaram")
raise SystemExit(bool(erros))
