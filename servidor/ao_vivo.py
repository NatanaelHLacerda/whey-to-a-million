"""O movimento ao vivo: um repetidor sempre ligado, que passa a posição de cada pessoa a quem está na mesma fazenda.

Ele não conhece contas nem o banco. Quem decide se a pessoa pode entrar (campainha, senha, limite de 12) continua sendo
funcao.py, que entrega uma ficha assinada e curta. Sem ficha válida, este servidor não responde nada.
Se ele cair, o jogo volta sozinho ao caminho de antes.

Uso: AOVIVO_SEGREDO=... python3 ao_vivo.py [porta]        só a biblioteca padrão do Python

Mensagens, por UDP. As do movimento têm no máximo 64 bytes, e as da fazenda, 1.200:
  H ficha               quero entrar, ou renovar a ficha      volta  O sessão
  P sessão nº posições  por onde andei                        vai aos outros como  P jogador nº posições
  F sessão pedaço       a minha fazenda agora: só o dono manda  vai aos outros como  F pedaço
  K sessão              ainda estou aqui                      volta  K
  X sessão              saí
  V 16 letras           está no ar?                           volta  V e o começo do resumo deste arquivo
"""
import asyncio
import hashlib
import hmac
import os
import secrets
import struct
import sys
import time

FICHA = struct.Struct(">12s12sI16s")
PASSA_S = 5          # sem notícia por este tempo, a pessoa saiu
POR_SEGUNDO = 60     # mensagens de uma pessoa: o jogo manda 31
PEDACOS = 60         # pedaços da fazenda por segundo: uma fazenda cheia usa perto de 12
LOTACAO = 12
TETO_DIA = 15 * 10 ** 9      # bytes por dia. O pacote da AWS tem 500 GB por mês: passando disto, o jogo volta ao caminho de antes
EU = hashlib.sha256(open(os.path.abspath(__file__), "rb").read()).digest()[:8]


def ficha(segredo, dono, jogador, expira):
    corpo = struct.pack(">12s12sI", bytes.fromhex(dono), bytes.fromhex(jogador), int(expira))
    return (corpo + hmac.new(segredo, corpo, hashlib.sha256).digest()[:16]).hex()


class Pessoa:
    __slots__ = ("sessao", "dono", "jogador", "onde", "expira", "visto", "conta", "pedacos", "segundo")


class AoVivo(asyncio.DatagramProtocol):
    def __init__(s, segredo, agora=time.time):
        s.segredo, s.agora, s.pessoas, s.salas = segredo, agora, {}, {}
        s.saiu = s.bytes = s.dia = s.hoje = 0

    def connection_made(s, t):
        s.t = t

    def mandar(s, m, onde):
        if s.hoje > TETO_DIA:
            return
        s.saiu, s.bytes, s.hoje = s.saiu + 1, s.bytes + len(m) + 28, s.hoje + len(m) + 28
        s.t.sendto(m, onde)

    def datagram_received(s, m, onde):
        if not 9 <= len(m) <= (1200 if m[:1] == b"F" else 64):
            return
        s.hoje += len(m) + 28
        if m[:1] == b"V":      # a resposta é menor que a pergunta: não serve para atacar ninguém
            return s.mandar(b"V" + EU, onde) if len(m) == 17 else None
        if m[:1] == b"H":
            return s.entrar(m[1:], onde)
        p, agora = s.pessoas.get(m[1:9]), s.agora()
        if not p:
            return
        if p.expira < agora:
            return s.tirar(p)
        if int(agora) != p.segundo:
            p.segundo, p.conta, p.pedacos = int(agora), 0, 0
        if m[:1] == b"F":
            p.pedacos += 1
            if p.jogador != p.dono or p.pedacos > PEDACOS or len(m) < 14:
                return
        else:
            p.conta += 1
            if p.conta > POR_SEGUNDO:
                return
        p.visto, p.onde = agora, onde      # a rede de casa pode trocar a porta no meio
        if m[:1] == b"P" and len(m) >= 23 and (len(m) - 11) % 12 == 0:
            fora = b"P" + p.jogador + m[9:]
            for q in s.salas[p.dono].values():
                if q is not p and agora - q.visto < PASSA_S:
                    s.mandar(fora, q.onde)
        elif m[:1] == b"F":
            for q in s.salas[p.dono].values():
                if q is not p and agora - q.visto < PASSA_S:
                    s.mandar(b"F" + m[9:], q.onde)
        elif m[:1] == b"K":
            s.mandar(b"K", onde)
        elif m[:1] == b"X":
            s.tirar(p)

    def entrar(s, f, onde):
        if len(f) != FICHA.size:
            return
        dono, jogador, expira, selo = FICHA.unpack(f)
        agora = s.agora()
        if expira < agora or not hmac.compare_digest(selo, hmac.new(s.segredo, f[:28], hashlib.sha256).digest()[:16]):
            return
        sala = s.salas.setdefault(dono, {})
        p = sala.get(jogador)
        if not p:
            for q in [q for q in sala.values() if agora - q.visto > PASSA_S]:
                s.tirar(q)
            sala = s.salas.setdefault(dono, {})
            if len(sala) >= LOTACAO:
                return
            p = Pessoa()
            p.sessao, p.dono, p.jogador, p.conta, p.pedacos, p.segundo = secrets.token_bytes(8), dono, jogador, 0, 0, 0
            sala[jogador] = s.pessoas[p.sessao] = p
        p.onde, p.expira, p.visto = onde, expira, agora
        s.mandar(b"O" + p.sessao, onde)

    def tirar(s, p):
        s.pessoas.pop(p.sessao, None)
        sala = s.salas.get(p.dono, {})
        sala.pop(p.jogador, None)
        if not sala:
            s.salas.pop(p.dono, None)

    def varrer(s):
        if int(s.agora()) // 86400 != s.dia:
            s.dia, s.hoje = int(s.agora()) // 86400, 0
        for p in [p for p in s.pessoas.values() if s.agora() - p.visto > PASSA_S]:
            s.tirar(p)


async def rodar(porta, segredo):
    _, p = await asyncio.get_running_loop().create_datagram_endpoint(lambda: AoVivo(segredo), local_addr=("0.0.0.0", porta))
    print("ao vivo na porta", porta, flush=True)
    while True:
        await asyncio.sleep(5)
        p.varrer()


if __name__ == "__main__":
    asyncio.run(rodar(int(sys.argv[1]) if len(sys.argv) > 1 else 7777, os.environ["AOVIVO_SEGREDO"].encode()))
