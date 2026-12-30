"""Testes do servidor. Uso: pip install "moto>=5" boto3; python3 testar.py [grupos]
Com AWS_ENDPOINT_URL_DYNAMODB, usa um DynamoDB local em vez do simulado."""
import json
import os
import re
import secrets
import sys
import threading

import local  # noqa: F401  (prepara o banco)
import funcao as f
import montar
import tabela

T = [1_800_000_000.0]
f.agora = lambda: T[0]
certos = erros = 0


def ok(c, nome):
    global certos, erros
    certos, erros = certos + bool(c), erros + (not c)
    print("  ok     " if c else "  FALHOU ", nome, sep="")


def pedir(caminho, corpo=None, metodo="POST", ip="1.1.1.1", tem=None, **q):
    r = f.handler({**({"headers": {"x-jogo": tem}} if tem is not None else {}), "requestContext": {"http": {"method": metodo, "sourceIp": ip}}, "rawPath": caminho, "queryStringParameters": q or None, "body": json.dumps(corpo) if corpo is not None else None})
    return r["statusCode"], json.loads(r["body"]) if "json" in r["headers"]["content-type"] else r["body"]


COMECO = [0, -1, 10, 0, 3, 0, 4, 0, 4, 0, 1, 0, 5, 0, -1, 0, 7, 0, -2, 1]
PLANTA = COMECO + [n for x in range(8) for tipo in (2, 4, 5) for n in (tipo, 5 + 3 * x, 5 * tipo, 0)]      # uma fábrica que chega a $ 1 milhão
SK = ["pasto", "reguladas", "coleta", "lote", "negociador", "transporte", "obra", "maxima"]


class Jogo:
    """Um jogador que fatura no ritmo de uma partida simulada e manda um sinal por minuto."""

    def __init__(s, minutos=150, chave=None, metrica=None):
        s.chave, s.partida, s.dura = chave or secrets.token_hex(32), secrets.token_hex(16), minutos * 60.0
        s.t, s.crono, s.metrica, s.versao, s.r = 0.0, 0.0, metrica, "0.2.0", None      # t: fazenda andando; crono: tempo de verdade

    def fat(s):
        return min(1e6, 1e6 * (s.t / s.dura) ** 3) // 130 * 130 + (130 if s.t >= s.dura else 0)

    def corpo(s, **k):
        d = dict(chave=s.chave, partida=s.partida, versao=s.versao, tempo=round(s.crono * 1000), jogo=round(s.t * 1000), fat=s.fat())
        if s.metrica is not None:
            d["metrica"] = {"gargalo": "leite", "fps": 58.5, "produtos": 120, "skills": SK[:sum(s.fat() >= p for p in f.PONTOS_EM)], **s.metrica}
        return {**d, **k}

    def sinal(s, **k):
        c, s.r = pedir("/sinal", s.corpo(**k))
        return s.r

    def andar(s, seg, real=None):
        s.t += seg
        T[0] += seg if real is None else real
        s.crono += seg if real is None else real

    def ate(s, seg):
        while s.t < seg:
            s.andar(min(60, seg - s.t))
            s.sinal()
        return s

    def fim(s, **k):
        c, s.r = pedir("/fim", s.corpo(**{"skills": SK, "planta": PLANTA, **k}))
        return c, s.r

    def nome(s, n):
        return pedir("/nome", {"chave": s.chave, "nome": n})

    def inteira(s, **k):
        s.sinal()
        s.ate(s.dura - 1)
        s.andar(1)
        return s.fim(**k)


def limpar():
    tabela.criar()
    f.criar_senha({"nova": "senha-de-teste"})


def ranking():
    print("Ranking")
    limpar()
    a, b, c = Jogo(150), Jogo(130), Jogo(150)
    ok([x.nome(n)[0] for x, n in ((a, "Ana"), (b, "João-Zé"), (c, "Caio"))] == [200] * 3, "três jogadores escolhem nome")
    ok(a.inteira() == (200, {"vale": True, "melhor": True, "tempo": 9_000_000, "posicao": 1}), "partida de 2h30 entra em 1º")
    ok(b.inteira()[1]["posicao"] == 1 and c.inteira()[1]["posicao"] == 3, "2h10 passa à frente; no empate, fica atrás de quem fez primeiro")
    l = pedir("/ranking", metodo="GET", versao="0.2.0", jogador=f.quem({"chave": a.chave}))[1]
    ok([i["nome"] for i in l["lista"]] == ["João-Zé", "Ana", "Caio"] and l["meu"]["tempo"] == 9_000_000, "a lista vem em ordem, com o meu melhor tempo")
    r = pedir("/registro", metodo="GET", reg=l["lista"][1]["reg"])[1]
    ok(r == {"skills": SK, "planta": PLANTA}, "o registro traz as skills em ordem e a planta igual")
    ok(a.fim()[1]["posicao"] == 2 and len(pedir("/ranking", metodo="GET", versao="0.2.0")[1]["lista"]) == 3, "enviar de novo a mesma partida não duplica")
    a2 = Jogo(120, a.chave)
    ok(a2.inteira()[1]["posicao"] == 1, "um tempo melhor substitui o anterior")
    a3 = Jogo(160, a.chave)
    x = a3.inteira()[1]
    ok(x["vale"] and not x["melhor"] and x["tempo"] == 7_200_000, "um tempo pior não muda nada")
    l = pedir("/ranking", metodo="GET", versao="0.2.0")[1]["lista"]
    ok([i["nome"] for i in l] == ["Ana", "João-Zé", "Caio"] and pedir("/registro", metodo="GET", reg=r and f"{f.quem({'chave': a.chave})}.{a.partida}")[0] == 404, "só o melhor de cada jogador fica guardado")
    d = Jogo(140)
    d.versao = "0.3.0"
    d.nome("Duda")
    ok(d.inteira()[1]["posicao"] == 1 and len(pedir("/ranking", metodo="GET", versao="0.2.0")[1]["lista"]) == 3, "cada versão tem a sua lista")
    e = Jogo(140)
    ok(e.inteira()[1] == {"vale": False, "motivo": "nome"}, "sem nome, o tempo espera")
    e.nome("Eva")
    ok(e.fim()[1]["posicao"] == 3, "ao escolher o nome, o tempo entra")


def falsos():
    print("Tempo falso")
    limpar()
    j = Jogo().ate(3600)
    j.t -= 9
    ok(j.sinal()["vale"], "queda de luz (9 s atrás) continua valendo")
    j.andar(60)
    j.t -= 95
    ok(j.sinal()["motivo"] == "voltou", "arquivo antigo copiado de volta sai do ranking")
    j.ate(j.dura - 1)
    j.andar(1)
    ok(j.fim()[1] == {"vale": False, "motivo": "voltou"}, "e não volta a valer no fim")
    j = Jogo()
    j.sinal()
    j.andar(540)
    ok(j.sinal()["vale"], "9 minutos sem internet continuam valendo")
    j.andar(60)
    j.sinal()
    j.andar(180)
    ok(j.sinal()["motivo"] == "internet", "mais de 10 minutos somados, não")
    j = Jogo()
    j.t = 700
    ok(j.sinal()["motivo"] == "internet", "partida que só aparece depois de 10 minutos não vale")
    j = Jogo().ate(3600)
    j.andar(0, 86400)
    ok(j.sinal() == {"vale": True, "motivo": "", "tempo": 90_000_000}, "pausar ou fechar por um dia vale, mas o cronômetro anda o dia inteiro")
    j.crono = 3600
    j.andar(60)
    ok(j.sinal()["tempo"] == 90_060_000, "relógio do computador atrasado não engana: o servidor diz o tempo certo")
    j = Jogo().ate(3600)
    fat = j.fat()
    j.andar(3600)
    ok(j.sinal(ausente=3_600_000, fat=fat + 130 * 300) == {"vale": True, "motivo": "", "tempo": 7_200_000}, "a fazenda que andou 1 hora com o jogo fechado continua valendo")
    j.andar(60)
    ok(j.sinal(fat=fat + 130 * 310)["vale"] and int(f.pegar("JOG#" + f.quem({"chave": j.chave}), "PAR#" + j.partida)["fora_ms"]) == 0, "e essa hora não conta como jogo sem internet")
    j = Jogo().ate(3600)
    j.andar(3600)
    j.sinal(ausente=3_600_000, fat=fat)
    j.andar(60)
    ok(j.sinal(ausente=3_600_000, fat=fat)["vale"], "a resposta do sinal se perdeu e a mesma ausência vai de novo: não conta duas vezes")
    j.andar(1800)
    ok(j.sinal(ausente=5_400_000, fat=fat)["vale"], "a ausência vem somada desde o começo da partida: só o que cresceu é novo")
    j = Jogo().ate(3600)
    j.andar(3600)
    ok(j.sinal(fat=fat + 130 * 300)["motivo"] == "internet", "sem dizer que o jogador estava fora, 1 hora sem sinal é jogo sem internet")
    j = Jogo().ate(3600)
    j.andar(700)
    ok(j.sinal(ausente=720_000, fat=fat + 130)["vale"], "20 segundos a mais de ausência que de tempo andado são só o intervalo entre salvar e fechar")
    j = Jogo().ate(3600)
    j.andar(3600, 10)
    ok(j.sinal(ausente=3_600_000, fat=fat)["motivo"] == "relogio", "a fazenda ausente também não anda mais que o relógio")
    j = Jogo().ate(3600)
    j.andar(0, 3600)      # o jogo de antes parava a fazenda; o de agora pode estar esperando para alcançar
    j.sinal()
    j.andar(3660, 60)
    ok(j.sinal(ausente=3_600_000, fat=fat + 130 * 300)["vale"], "a fazenda que ficou para trás pode alcançar o relógio da corrida depois")
    j.andar(300, 10)
    ok(j.sinal(fat=fat + 130 * 300)["motivo"] == "relogio", "mas não passar dele")
    j = Jogo().ate(3600)
    j.andar(60)
    ok(j.sinal(ausente=39_000)["vale"], "queda de luz no jogo novo: a fazenda refaz os segundos perdidos e continua valendo")
    j.andar(60)
    ok(j.sinal(ausente=399_000)["motivo"] == "voltou", "arquivo de 5 minutos antes do último sinal: alcança o relógio, mas sai do ranking")
    j = Jogo().ate(1200)
    perto, longe = j.fat() + 130 * f.ppm_maximo(f.CAPITAL + j.fat(), 0) * 60, 600_000
    j.andar(3600)
    ok(j.sinal(ausente=3_600_000, fat=longe)["motivo"] == "faturamento", "ausente, ninguém constrói: a fábrica pequena não fatura $ 600 mil em 1 hora")
    j = Jogo().ate(1200)
    j.andar(3600)
    ok(j.sinal(ausente=3_600_000, fat=perto // 130 * 130)["vale"], f"mas fatura o que ela mesma consegue ($ {int(perto)})")
    ok(all(pedir("/sinal", {**Jogo().corpo(), "ausente": x})[0] == 400 for x in (-1, "1", True)) and pedir("/site", metodo="GET")[1].get("ausente") is True, "ausência inválida é recusada, e o jogo fica sabendo que este servidor a confere")
    j = Jogo().ate(3600)
    j.andar(300, 10)
    ok(j.sinal()["motivo"] == "relogio", "tempo que anda mais que o relógio não vale")
    j = Jogo().ate(1200)
    j.andar(60)
    ok(j.sinal(fat=300_000)["motivo"] == "faturamento", "$ 300 mil em 21 minutos é impossível")
    j = Jogo(43)
    ok(j.inteira()[1].get("motivo") == "faturamento", "nem $ 1 milhão em 43 minutos")
    fat = seg = 0
    while fat < 1e6:
        fat, seg = fat + f.ppm_maximo(f.CAPITAL + fat, f.pontos_com(fat)) * f.POTE / 60, seg + 1
    ok(4200 < seg < 5400, f"quem mente no limite de tudo não faz menos de {seg // 60} minutos")
    j = Jogo()
    j.nome("Planta")
    ok(j.inteira(planta=COMECO)[1].get("motivo") == "faturamento", "a fábrica do começo não faz $ 1 milhão em 2h30")
    j = Jogo()
    j.nome("Planta")
    ok(j.inteira(planta=PLANTA + [n for x in range(90) for n in (4, x % 40, -40 + x // 40 * 4, 0)])[1].get("motivo") == "faturamento", "nem 90 máquinas a mais cabem no dinheiro da partida")
    ok(Jogo(100).inteira()[1]["motivo"] == "nome", "uma partida de 1h40, melhor que qualquer uma simulada, não é acusada")
    j = Jogo().ate(600)
    j.versao = "0.2.1"
    j.andar(60)
    ok(j.sinal()["motivo"] == "versao", "trocar de versão no meio não vale")
    j = Jogo().ate(600)
    ok(j.fim()[0] == 400, "terminar sem bater a meta é recusado")

    def acaba(antes, depois, diz=None):
        """Para por `antes` segundos no meio, e o fim só chega `depois` segundos após a meta."""
        j = Jogo()
        j.nome("J" + secrets.token_hex(4))
        j.sinal()
        j.ate(4000)
        j.andar(0, antes)
        j.sinal()
        j.ate(j.dura - 60)
        j.andar(60)
        T[0] += depois
        return j.fim(**({"tempo": diz} if diz is not None else {}))[1]
    ok(acaba(7200, 0)["tempo"] == 16_200_000, "2h30 jogando com 2 horas de pausa no meio: o ranking marca 4h30")
    ok(acaba(0, 7200)["tempo"] == 9_000_000, "a meta batida sem internet vale pelo tempo dela, mesmo chegando 2 horas depois")
    ok(acaba(7200, 0, 9_000_000)["tempo"] == 16_170_000, "dizer só o tempo jogado não esconde a pausa")
    ok(acaba(0, 0, 10 ** 12)["tempo"] == 9_000_000, "nem o tempo passa do relógio do servidor")
    b = Jogo().corpo(skills=SK, planta=PLANTA)
    ruins = [{"chave": "x"}, {"partida": "../a"}, {"versao": "1"}, {"tempo": -1}, {"tempo": True}, {"fat": "1"}]
    ok(all(pedir("/sinal", {**b, **r})[0] == 400 for r in ruins), "campos inválidos são recusados")
    ruins = [{"skills": ["obra"]}, {"skills": SK + ["firme"]}, {"skills": ["pasto", "pasto"]}, {"skills": "pasto"}, {"skills": [{}]}, {"planta": []}, {"planta": [99, 0, 0, 0]}, {"planta": [0, 50, 0, 0]}, {"planta": [0, 0, 0]}, {"planta": [True, 0, 0, 0]}]
    ok(all(pedir("/fim", {**b, "fat": 1_000_090, **r})[0] == 400 for r in ruins), "skills fora de ordem e planta impossível são recusadas")
    na_casa = lambda *peca: PLANTA + [f.PECAS.index(peca[0]), *peca[1:]]
    for peca, cabe in ((("maquina", 0, -48, 0), False), (("maquina", 0, -45, 0), True), (("maquina", 0, -47, 1), False), (("vaga", 17, -50, 0), True), (("vaga", 14, -46, 1), False), (("tubo", -17, -46, 0), False), (("tubo", -18, -50, 0), True), (("cruzamento", 16, -46, 5), False)):
        ok(f.planta_certa(na_casa(*peca), {"versao": "0.29.0"}) is cabe and f.planta_certa(na_casa(*peca), {"versao": "0.28.0"}) and f.planta_certa(na_casa(*peca), {}), f"lugar da casa: {peca} {'cabe' if cabe else 'é recusada'}, e o jogo de antes não é barrado")
    velha = Jogo().corpo(skills=["coleta", "firme", "manutencao", "concentrado"], planta=PLANTA)
    ok(pedir("/fim", {**velha, "fat": 1_000_090})[0] == 200 and f.skills_certas(["coleta", "firme", "concentrado"]) and pedir("/site", metodo="GET")[1].get("sem_manutencao") is True, "o jogo de antes, com a skill Manutenção, ainda é aceito")
    cruz, tubo = f.PECAS.index("cruzamento"), f.PECAS.index("tubo")
    ok(f.planta_certa([cruz, 0, 0, 7]) and not f.planta_certa([cruz, 0, 0, 8]) and not f.planta_certa([tubo, 0, 0, 4]), "o cruzamento é aceito, e só ele guarda até 7 no lugar do giro")
    ok(f.handler({"requestContext": {"http": {"method": "POST"}}, "rawPath": "/sinal", "body": "[1"})["statusCode"] == 400 and pedir("/outro", {})[0] == 404, "pedido estragado não derruba o servidor")


def nomes():
    print("Nome e dados do jogador")
    limpar()
    a, b = Jogo(), Jogo(140)
    ok(a.nome("  Zé   da Vaca ")[1] == {"nome": "Zé da Vaca"}, "o nome aceita acento e espaço")
    ok(a.nome("Zé da Vaca")[0] == 200 and b.nome("ze-da vaca")[0] == 409, "o mesmo nome só para o dono")
    ok(all(b.nome(n)[0] == 400 for n in ("ab", "x" * 17, "<b>oi</b>", "...", 5, "a\nbcd!")), "nomes inválidos são recusados")
    feios = ("Hitler", "H1tler", "nazista", "Filho da Puta", "P u t a", "caralhooo", "F0da", "admin", "4dmin", "Suporte", "Whey Oficial", "Moderador 1")
    ok(all("não pode ser usado" in b.nome(n)[1].get("erro", "") for n in feios), "palavrões e nomes de quem cuida do jogo são recusados, mesmo disfarçados")
    ok(all(not f.nome_proibido(n) for n in ("Cunha", "Computador", "Curitiba", "Ricardo", "Putin", "Bia do Whey", "Rolando", "Macumba", "Pikachu", "Sexta", "Viaduto")), "nomes comuns que contêm uma delas passam")
    ok(b.nome("Zé d\u0430 Vaca")[0] == 400 and b.nome("小明小明")[0] == 400, "letra de outro alfabeto, igual aos olhos, é recusada")
    c = Jogo()
    ok(c.nome("Alice Gil")[0] == 200 and [b.nome(n)[0] for n in ("AIice Gil", "A1ice GiI", "ALICE GIL")] == [409] * 3, "nem I maiúsculo no lugar de l serve para imitar alguém")
    ok(c.nome("Outra")[0] == 200 and b.nome("AIice Gil")[0] == 200 and c.nome("Alice Gil")[0] == 409, "e o nome trocado libera os dois jeitos")
    f.tabela.put_item(Item={"pk": "JOG#" + f.quem({"chave": c.chave}), "sk": "A", "nome": "admin", "miolo": "admin"})
    ok(c.nome("admin")[0] == 200 and c.nome("Outra")[0] == 200, "quem já tinha um nome antes desta regra não é travado")
    ok(pedir("/recuperar", {"chave": c.chave})[1] == {"nome": "Outra", "porta": 0} and pedir("/recuperar", {"chave": "0" * 64})[0] == 404, "o código do jogador devolve o nome em outro computador")
    pedir("/apagar", {"chave": c.chave})
    b.nome("Bia")
    b.inteira()
    ok(b.nome("Beatriz")[0] == 200 and pedir("/ranking", metodo="GET", versao="0.2.0")[1]["lista"][0]["nome"] == "Beatriz", "trocar o nome muda a lista")
    ok(a.nome("Bia")[0] == 200, "o nome antigo fica livre")
    ok(pedir("/apagar", {"chave": b.chave})[1]["apagados"] == 3, "o jogador apaga os próprios dados")
    sobra = [i for i in f.tabela.scan()["Items"] if f.quem({"chave": b.chave}) in json.dumps(i, default=str)]
    ok(not sobra and pedir("/ranking", metodo="GET", versao="0.2.0")[1]["lista"] == [], "e não sobra nada dele no banco")
    ok(b.chave not in json.dumps(f.tabela.scan()["Items"], default=str), "a chave do jogador nunca é guardada")


def metricas():
    print("Métricas")
    limpar()
    Jogo(150).inteira()
    ok(pedir("/painel/dados", {"senha": "senha-de-teste"})[1]["versoes"] == [], "quem recusou não entra em nenhuma soma")
    j = Jogo(150)
    j.ate(300)
    j.metrica = {}
    j.ate(360)
    ok([v["versao"] for v in pedir("/painel/dados", {"senha": "senha-de-teste"})[1]["versoes"]] == ["0.2.0"], "quem aceita no meio da partida aparece")
    limpar()
    a = Jogo(150, metrica={})
    a.nome("Ana")
    a.inteira()
    Jogo(150, metrica={"gargalo": "máquinas", "fps": 41, "produtos": 350}).ate(3000)
    Jogo(150, metrica={"gargalo": "<script>", "fps": "x", "skills": ["obra"]}).ate(120)
    v = pedir("/painel/dados", {"senha": "senha-de-teste"})[1]["versoes"][0]
    s = v["soma"]
    ok((s["comecou"], s["terminou"], s["t_final"]) == (3, 1, 9000), "começadas, terminadas e tempo")
    ok(s["p0_n"] == 2 and s["p7_n"] == 1 and s["p0_t"] == 2 * 1560, "faturamento de cada ponto e quanto levou")
    ok((s["s_pasto"], s["s_maxima"], s["g_leite"], s["g_máquinas"], s["f2"], s["c1"]) == (2, 1, 152, 50, 152, 50), "skills, gargalo e velocidade")
    ok(not any("script" in k for k in s) and v["ranking"][0]["nome"] == "Ana", "texto inventado é ignorado")
    ident = [i for i in f.tabela.scan()["Items"] if i["pk"].startswith("MET#")]
    ok(not re.search(r"[0-9a-f]{24}", json.dumps(ident, default=str)), "as somas não apontam para nenhum jogador")
    ok(pedir("/painel", metodo="GET")[1].startswith("<!doctype html>"), "a página abre")
    reg = v["ranking"][0]["reg"]
    ok(pedir("/painel/remover", {"senha": "errada", "versao": "0.2.0", "reg": reg})[0] == 403, "sem a senha, ninguém remove")
    pedir("/painel/remover", {"senha": "senha-de-teste", "versao": "0.2.0", "jogador": reg[:24], "so_nome": True})
    n = pedir("/ranking", metodo="GET", versao="0.2.0")[1]["lista"][0]["nome"]
    ok(n.startswith("Fazendeiro ") and Jogo().nome("Ana")[0] == 409, "trocar nome ofensivo por um neutro, e ninguém mais o usa")
    ok(pedir("/painel/remover", {"senha": "senha-de-teste", "versao": "0.2.0", "reg": reg})[1] == {"removido": True} and pedir("/ranking", metodo="GET", versao="0.2.0")[1]["lista"] == [], "remover um tempo")
    ok(a.fim()[1]["motivo"] == "removido", "e ele não volta se o jogo enviar de novo")
    ok(pedir("/painel/senha", {"codigo": "chute", "nova": "invasor-invasor"}, ip="5.5.5.5")[0] == 403 and pedir("/painel/senha", {"nova": "invasor-invasor"}, ip="5.5.5.5")[0] == 403 and pedir("/painel/dados", {"senha": "senha-de-teste"})[0] == 200, "sem o código da AWS, ninguém troca a senha")
    ok(pedir("/painel/senha", {"codigo": "codigo-de-teste", "nova": "curta"})[0] == 400, "senha curta é recusada")
    ok(pedir("/painel/senha", {"codigo": "codigo-de-teste", "nova": "outra senha é"})[0] == 200 and pedir("/painel/dados", {"senha": "senha-de-teste"})[0] == 403 and pedir("/painel/dados", {"senha": "outra senha é"})[0] == 200, "com o código, a senha é trocada")
    ok("outra senha" not in json.dumps(f.tabela.scan()["Items"], default=str, ensure_ascii=False), "a senha nunca é guardada como foi escrita")
    f.tabela.delete_item(Key={"pk": "SENHA", "sk": "A"})
    ok(pedir("/painel/dados", {"senha": ""})[0] == 409 and pedir("/painel/dados", {"senha": "senha-de-teste"})[0] == 409, "antes de criar a senha, ninguém entra")
    f.criar_senha({"nova": "senha-de-teste"})
    for _ in range(10):
        pedir("/painel/dados", {"senha": "chute"}, ip="6.6.6.6")
    ok(pedir("/painel/dados", {"senha": "senha-de-teste"}, ip="6.6.6.6")[0] == 429 and pedir("/painel/dados", {"senha": "senha-de-teste"})[0] == 200, "10 senhas erradas bloqueiam só aquele endereço")
    T[0] += 601
    ok(pedir("/painel/dados", {"senha": "senha-de-teste"}, ip="6.6.6.6")[0] == 200, "depois de 10 minutos, libera")


def visitas():
    print("Fazendas e visitas")
    limpar()
    ana, bia, caio = Jogo(), Jogo(), Jogo()
    ida, idb = (f.quem({"chave": x.chave}) for x in (ana, bia))
    boa = {"aberta": True, "planta": PLANTA, "vacas": [0, 2, 0, 1], "skills": ["pasto"], "fat": 1_200_000, "missao": 4}
    abrir = lambda x, **k: pedir("/fazenda", {"chave": x.chave, **boa, **k})
    ver = lambda j: pedir("/fazenda", metodo="GET", jogador=j)
    lista = lambda **q: pedir("/fazendas", metodo="GET", **q)[1]["lista"]
    ir = lambda x, dono, **k: pedir("/sala", {"chave": x.chave, "dono": dono, "passos": [0, 100, 0, -250, 90], "cara": 3, "fala": 0, "vez": 0, "v": 0, **k})
    ok(lista() == [] and abrir(ana)[0] == 409, "sem nome, ninguém abre a fazenda")
    ana.nome("Ana"), bia.nome("Bia do Whey"), caio.nome("Caio")
    ok(ver(ida)[0] == 404 and ir(bia, ida)[0] == 404, "fazenda que não foi aberta não aparece nem recebe visita")
    v = abrir(ana)[1]["v"]
    r = ver(ida)[1]
    ok([r[k] for k in ("nome", "fat", "missao", "v", "planta", "vacas", "skills")] == ["Ana", 1_200_000, 4, v, PLANTA, [0, 2, 0, 1], ["pasto"]], "quem visita recebe a planta, as vacas e as skills")
    T[0] += 5
    abrir(bia, fat=0)
    ok([i["nome"] for i in lista()] == ["Bia do Whey", "Ana"], "a mais recente vem primeiro")
    ok(ir(ana, idb)[1]["espera"] == 6, "sozinho na fazenda, o jogo pergunta menos vezes")
    r = ir(bia, idb, v=77)[1]
    ok(r["espera"] == 1 and r["gente"] == [{"jogador": ida, "nome": "Ana", "t": int(T[0] * 1000), "cara": 3, "fala": 0, "vez": 0, "passos": [0, 100, 0, -250, 90]}], "o dono vê quem chegou e por onde anda")
    r = ir(ana, idb, fala=2, vez=1)[1]
    ok(r["gente"][0]["nome"] == "Bia do Whey" and r["v"] == 77, "a visita vê o dono e sabe se a fazenda mudou")
    ok(ir(bia, idb)[1]["gente"][0]["fala"] == 2, "a fala chega")
    ok([(i["nome"], i["gente"], i["dono"]) for i in lista()] == [("Bia do Whey", 2, True), ("Ana", 0, False)], "a lista mostra quanta gente há em cada uma")
    ir(ana, idb, sair=True)
    ok(ir(bia, idb)[1]["gente"] == [] and lista()[0]["gente"] == 1, "quem sai some na hora")
    ir(ana, idb)
    T[0] += 16
    ok(ir(bia, idb)[1]["gente"] == [], "quem cai some em 15 segundos")
    T[0] += 60
    ir(bia, idb)
    ok(len(f.tudo_de("SALA#" + idb)) == 1, "e não deixa rastro no banco")
    T[0] += 60
    ok(all(i["gente"] == 0 for i in lista()), "fazenda vazia deixa de contar gente")
    cheia = [Jogo() for _ in range(11)]
    for i, x in enumerate(cheia):
        x.nome(f"Visita {i}")
    ok([ir(x, ida)[0] for x in cheia] == [200] * 11 and ir(caio, ida)[0] == 409 and ir(ana, ida)[0] == 200 and ir(caio, ida)[0] == 409, "cabem 12, com o lugar do dono guardado")
    ok(lista(nome="bia-do whey")[0]["jogador"] == idb and lista(nome="ninguém") == [] and lista(nome="!") == [], "procurar pelo nome")
    T[0] += 700
    abrir(ana)
    ok([i["nome"] for i in lista()] == ["Ana", "Bia do Whey"] and len(f.tudo_de("FAZENDAS")) == 2, "quem atualiza sobe na lista sem repetir")
    ana.nome("Ana Maria")
    ok(lista()[0]["nome"] == ver(ida)[1]["nome"] == "Ana Maria", "trocar o nome muda a fazenda")
    vivo = {"tempo": 90, "curvas": 3, "pecas": [0, 0, 0, 0, 2, 1, 25_000, 0, 0, 1], "leite": [120, 0], "potes": [150, 21, -950, 90, 0], "soltas": [2, 1500, 20, 4400, 0], "caminhoes": [7, 0, 0]}
    ok("vivo" not in r and abrir(ana, vivo=vivo)[0] == 200 and ir(bia, ida)[0] == 200 and pedir("/entrar", {"chave": bia.chave, "dono": ida})[1]["vivo"] == vivo, "a visita recebe a produção como o dono a deixou")
    ok(all(abrir(ana, vivo={**vivo, **x})[0] == 400 for x in ({"pecas": [999, 0, 0, 0, 0]}, {"leite": [1] * 9}, {"potes": [1]}, {"potes": [0] * 3005}, {"caminhoes": [101, 0, 0]}, {"caminhoes": [1, 2, 0]}, {"soltas": [9, 0, 0, 0, 0]}, {"tempo": -1}, {"leite": "x"})) and abrir(ana, vivo=[])[0] == 400, "produção impossível é recusada")
    abrir(ana)
    ruins = [{"vacas": [1, 0]}, {"vacas": [0, 5]}, {"vacas": [0, 0] * 3}, {"vacas": [0]}, {"vacas": [99, 0]}, {"planta": []}, {"skills": ["obra"]}, {"fat": -1}, {"missao": 17}]
    ok(all(abrir(ana, **r)[0] == 400 for r in ruins), "vaca fora da plataforma e planta impossível são recusadas")
    ruins = [{"passos": [1, 2]}, {"passos": [0, 1e9, 0, 0, 0]}, {"passos": [0] * 105}, {"passos": "x"}, {"cara": 20}, {"fala": 10}, {"fala": "oi"}, {"vez": -1}]
    ok(all(ir(bia, ida, **r)[0] == 400 for r in ruins) and ir(bia, "../")[0] == 400, "só passam posições e falas prontas, nunca texto")
    ir(bia, ida), ir(ana, ida)
    ok(pedir("/fazenda", {"chave": ana.chave, "aberta": False})[1] == {"fechada": True} and ir(bia, ida)[0] == 404 and ver(ida)[0] == 404 and [i["nome"] for i in lista()] == ["Bia do Whey"], "fechar tira todo mundo e some da lista")
    d = pedir("/painel/dados", {"senha": "senha-de-teste"})[1]["fazendas"]
    pedir("/painel/remover", {"senha": "senha-de-teste", "jogador": d[0]["jogador"], "so_nome": True})
    ok(lista()[0]["nome"].startswith("Fazendeiro "), "o dono do jogo troca um nome ofensivo")
    ir(bia, idb)
    pedir("/apagar", {"chave": bia.chave})
    ok(not [i for i in f.tabela.scan()["Items"] if idb in json.dumps(i, default=str)] and lista() == [], "apagar os dados apaga a fazenda também")
    ok(all(int(i.get("expira", 0)) > 0 for i in f.tabela.scan()["Items"] if i["pk"].split("#")[0] in ("SALA", "GENTE", "FAZENDAS")), "tudo das visitas tem prazo para sumir")


def porta():
    print("Campainha e senha")
    limpar()
    ana, bia, caio = Jogo(), Jogo(), Jogo()
    ida, idb = (f.quem({"chave": x.chave}) for x in (ana, bia))
    for x, n in ((ana, "Ana"), (bia, "Bia"), (caio, "Caio")):
        x.nome(n)
    boa = {"aberta": True, "planta": PLANTA, "vacas": [0, 2], "skills": [], "fat": 0, "missao": 0}
    abrir = lambda **k: pedir("/fazenda", {"chave": ana.chave, **boa, **k})
    bate = lambda x, ip="1.1.1.1", **k: pedir("/entrar", {"chave": x.chave, "dono": ida, **k}, ip=ip)
    ir = lambda x, **k: pedir("/sala", {"chave": x.chave, "dono": ida, "passos": [0, 100, 0, -250, 90], "cara": 3, "fala": 0, "vez": 0, "v": 0, **k})
    atende = lambda x, deixa: pedir("/atender", {"chave": ana.chave, "jogador": f.quem({"chave": x.chave}), "deixa": deixa})
    cartao = lambda: pedir("/fazendas", metodo="GET")[1]["lista"][0]
    velha = lambda: pedir("/fazenda", metodo="GET", jogador=ida)[0]
    ok(bate(bia)[0] == 404, "fazenda que não existe")
    abrir()
    ok(bate(bia)[1]["planta"] == PLANTA and cartao()["porta"] == 0 and velha() == 200 and ir(bia)[0] == 200, "sem dizer nada, a porta fica aberta")
    ir(bia, sair=True)

    abrir(porta=1)
    ok(cartao()["porta"] == 1 and velha() == 403 and ir(bia)[0] == 403, "com campainha, ninguém entra direto, nem com um jogo antigo")
    ok(bate(bia)[0] == 409 and "não está na fazenda" in bate(bia)[1]["erro"], "sem o dono lá, a campainha não toca")
    ok(ir(ana, porta=1)[1]["toca"] == [] and bate(bia) == (200, {"toca": True}), "com ele lá, toca")
    r = ir(ana, porta=1)[1]
    ok(r["toca"] == [{"jogador": idb, "nome": "Bia"}] and r["espera"] == 1 and "toca" not in str(ir(caio)[1]), "e só o dono fica sabendo")
    ok(ir(bia)[0] == 403 and pedir("/atender", {"chave": bia.chave, "jogador": idb, "deixa": True})[0] == 404 and ir(bia)[0] == 403, "quem toca não abre a própria porta")
    ok(atende(bia, True)[0] == 200 and bate(bia)[1]["planta"] == PLANTA and ir(bia)[0] == 200 and ir(caio)[0] == 403, "o dono abre só para quem ele quis")
    ok(ir(ana, porta=1)[1]["toca"] == [] and atende(bia, True)[0] == 404, "e a campainha para")
    for _ in range(20):
        T[0] += 10
        ir(bia), ir(ana)
    ok(ir(bia)[0] == 200 and bate(bia)[0] == 200, "quem está dentro continua e vê as mudanças")
    T[0] += 30
    ok(ir(bia)[0] == 200, "se a internet dela piscar, ela volta sem tocar de novo")
    ir(ana), bate(caio)
    ok(atende(caio, False)[0] == 200 and bate(caio)[0] == 403 and "não abriu" in bate(caio)[1]["erro"] and ir(ana, porta=1)[1]["toca"] == [], "recusado, não toca de novo logo em seguida")
    T[0] += 61
    ir(ana), bate(caio)
    ok(len(ir(ana, porta=1)[1]["toca"]) == 1, "um minuto depois pode tentar outra vez")
    T[0] += 9
    ok(ir(ana, porta=1)[1]["toca"] == [], "quem desiste some da campainha")

    ok(abrir(porta=2)[0] == 409 and abrir(porta=2, senha="ab")[0] == 400 and abrir(porta=2, senha=7)[0] == 400 and abrir(porta=3)[0] == 400, "senha é preciso escolher, com 3 letras ou mais")
    abrir(porta=2, senha=" vaca 1 ")
    T[0] += 700
    ok("vaca 1" not in repr(f.tabela.scan()["Items"]) and "trava" not in str(cartao()), "a senha fica embaralhada no banco e não aparece na lista")
    ok(bate(caio)[0] == 403 and "pede uma senha" in bate(caio)[1]["erro"] and bate(caio, senha="vaca")[1]["erro"] == "Senha errada" and ir(caio)[0] == 403, "sem a senha certa, ninguém entra")
    ok(bate(caio, senha="vaca 1")[1]["planta"] == PLANTA and ir(caio)[0] == 200, "com ela, entra, mesmo sem o dono")
    ok(abrir(porta=2)[0] == 200 and bate(bia, senha="vaca 1")[0] == 200, "o dono não precisa mandar a senha de novo a cada notícia")
    r = [bate(bia, "7.7.7.7", senha="x")[0] for _ in range(3)]
    ok(r == [200] * 3, "quem já entrou não é testado de novo")
    d = Jogo()
    d.nome("Davi")
    r = [bate(d, "7.7.7.7", senha=f"x{i}")[0] for i in range(11)]
    ok(r == [403] * 10 + [429] and bate(d, "8.8.8.8", senha="vaca 1")[0] == 200, "depois de 10 erros, é preciso esperar; os outros não são afetados")
    abrir(porta=0)
    ok(bate(Jogo())[0] == 409 and velha() == 200, "voltar a abrir libera todos os que têm nome")
    bate(caio), pedir("/apagar", {"chave": ana.chave})
    ok(not f.tudo_de("PORTA#" + ida), "apagar os dados apaga a porta também")


def atualizar():
    print("Atualização obrigatória")
    limpar()
    exige = lambda v: (f.tabela.put_item(Item={"pk": "SITE", "sk": "A", "url": "https://site.exemplo", "versao": v}), f._exigida.update(t=-1e9))
    j = Jogo()
    lista = lambda tem=None: pedir("/fazendas", metodo="GET", tem=tem)
    ok(lista()[0] == 200 and pedir("/site", metodo="GET")[1] == {"site": "", "versao": "", "ausente": True, "sem_manutencao": True, "passos": True, "modos": True}, "antes de o site ter uma versão, ninguém é barrado")
    exige("0.16.0")
    c, r = lista("0.15.0")
    ok(c == 426 and r["atualizar"] == "0.16.0" and "Atualize o jogo" in r["erro"], "jogo antigo é barrado e fica sabendo a versão")
    ok(lista()[0] == 426 and lista("vaca")[0] == 426 and pedir("/nome", {"chave": j.chave, "nome": "Ana"}, tem="0.9.9")[0] == 426 and pedir("/sinal", {}, tem="0.2.0")[0] == 426, "quem não diz a versão, ou diz qualquer coisa, também")
    ok([lista(v)[0] for v in ("0.16.0", "0.16.1", "0.100.0", "1.0.0")] == [200] * 4, "a versão pedida e as mais novas entram")
    ok(pedir("/site", metodo="GET")[1] == {"site": "https://site.exemplo", "versao": "0.16.0", "ausente": True, "sem_manutencao": True, "passos": True, "modos": True} and pedir("/fim", {}, tem="0.15.0")[0] == 400 and pedir("/apagar", {"chave": j.chave})[0] == 200, "o antigo ainda acha o site, entrega um tempo já feito e apaga os seus dados")
    ok(pedir("/painel", metodo="GET")[0] == 200, "a página de métricas não é afetada")
    exige("")
    ok(lista()[0] == 200, "sem versão exigida, volta ao normal")


def voz():
    print("Voz")
    limpar()
    f.voz_perto.clear()
    os.environ["VOZ"] = "wss://voz"
    caixa, certa = {}, f.mandar
    f.mandar = lambda con, dados: con != "morta" and caixa.setdefault(con, []).append(json.loads(dados)) is None
    a, b, c = Jogo(), Jogo(), Jogo()
    ia, ib, ic = (f.quem({"chave": x.chave}) for x in (a, b, c))
    for x, n in ((a, "Ana"), (b, "Bia"), (c, "Caio")):
        x.nome(n)
    pedir("/fazenda", {"chave": a.chave, "aberta": True, "planta": PLANTA, "vacas": [], "skills": [], "fat": 0, "missao": 0})
    ir = lambda x, m, **k: pedir("/sala", {"chave": x.chave, "dono": ia, "passos": [900, 0, 0, 0, 0, 0, round(m * 100), 0, 0, 0], "cara": 3, "fala": 0, "vez": 0, "v": 0, **k})[1]
    manda = lambda con, corpo: f.handler({"requestContext": {"connectionId": con}, "body": corpo if isinstance(corpo, str) else json.dumps(corpo)})["statusCode"]
    entra = lambda x, con, **k: manda(con, {"chave": x.chave, "dono": ia, **k})

    def fala(con, **k):
        caixa.clear()
        manda(con, {"dono": ia, "n": 7, "a": "QUJDREVGR0g=", **k})
        return sorted(caixa)
    ok(ir(a, 0)["voz"] == "" and ir(b, 9)["voz"] == "wss://voz", "o endereço da voz só vai quando há com quem falar")
    ir(c, 13)
    entra(a, "A"), entra(b, "B"), entra(c, "C")
    ok(all(caixa[x] == [{"voz": 1}] for x in "ABC"), "quem está na fazenda entra na voz")
    ok(fala("A") == ["B"] and caixa["B"] == [{"j": ia, "n": 7, "a": "QUJDREVGR0g="}], "a voz chega a quem está perto, e só a ele")
    ok(fala("B") == ["A", "C"], "cada um é ouvido por quem está perto dele")
    ir(c, 40)
    T[0] += 1.1
    ok(fala("B") == ["A"], "quem se afasta deixa de receber")
    entra(b, "B", mudos=[ia, "lixo", 5])
    ok(fala("A") == [] and fala("B") == ["A"], "silenciar alguém para a voz dele no servidor, e só para quem silenciou")
    entra(b, "B")
    ok(fala("A") == ["B"], "e dá para voltar atrás")
    ok(fala("Z") == [] and fala("A", dono=ib) == [], "ligação que não se apresentou não fala com ninguém")
    d = Jogo()
    caixa.clear()
    ok(entra(d, "D") == 200 and caixa["D"] == [{"voz": 0}] and fala("D") == [], "quem não está na fazenda não entra na voz")
    ruins = ["", "oi", "[]", "{}", {"dono": ia}, {"dono": ia, "n": 1, "a": "<b>"}, {"dono": ia, "n": 1, "a": "A" * 4001}, {"dono": ia, "n": -1, "a": "QUJDREVGR0g="}, {"dono": "x", "chave": a.chave}, {"dono": ia, "chave": "x"}]
    caixa.clear()
    ok(all(manda("A", r) == 200 for r in ruins) and not caixa, "mensagem torta é ignorada sem erro")
    entra(b, "morta")
    f.voz_perto.clear()
    fala("A")
    ok(not f.pegar("VOZ#" + ia, ib), "ligação que caiu sai da lista")
    entra(b, "B")
    ir(b, 9, sair=True)
    ok(not f.pegar("VOZ#" + ia, ib), "sair da fazenda desliga a voz")
    ir(b, 9), entra(b, "B")
    f.voz_dia["total"] = f.VOZ_POR_DIA
    ok(fala("A") == [] and ir(b, 9)["voz"] == "", "no limite do dia, a voz para e as visitas continuam")
    T[0] += 86400
    ir(a, 0), ir(b, 9), entra(a, "A"), entra(b, "B")
    ok(fala("A") == ["B"], "no dia seguinte ela volta")
    [fala("A") for _ in range(300)]
    ok(int(f.pegar("VOZ", str(int(T[0] // 86400)))["n"]) >= 500, "a conta do dia vai para o banco")
    ok(all(int(i.get("expira", 0)) > 0 for i in f.tabela.scan()["Items"] if i["pk"].startswith("VOZ")) and "QUJDREVG" not in json.dumps(f.tabela.scan()["Items"], default=repr), "a voz não é gravada, e as ligações têm prazo para sumir")
    f.mandar = certa
    del os.environ["VOZ"]


def juntos():
    print("Ao mesmo tempo")
    limpar()
    j = Jogo(150, metrica={})
    r = []
    ts = [threading.Thread(target=lambda: r.append(pedir("/sinal", j.corpo())[0])) for _ in range(8)]
    [t.start() for t in ts], [t.join() for t in ts]
    ok(set(r) <= {200, 503} and pedir("/painel/dados", {"senha": "senha-de-teste"})[1]["versoes"][0]["soma"]["comecou"] == 1, "8 sinais repetidos ao mesmo tempo contam uma partida")

    def ao_mesmo_tempo(fazer):
        r = [None] * len(fazer)

        def um(i):
            r[i] = fazer[i]()
        ts = [threading.Thread(target=um, args=(i,)) for i in range(len(fazer))]
        [t.start() for t in ts], [t.join() for t in ts]
        return r
    dona = Jogo()
    dona.nome("Dona")
    ido = f.quem({"chave": dona.chave})
    casa = {"chave": dona.chave, "aberta": True, "planta": COMECO, "vacas": [0, 0], "skills": [], "fat": 1, "missao": 0}
    pedir("/fazenda", casa)
    gente = [Jogo() for _ in range(20)]
    for i, x in enumerate(gente):
        x.nome(f"Junto {i}")
    sala = lambda x: pedir("/sala", {"chave": x.chave, "dono": ido, "passos": [0, 0, 0, 0, 0], "cara": 0, "fala": 0, "vez": 0, "v": 0})[0]
    r = ao_mesmo_tempo([lambda x=x: sala(x) for x in gente])
    dentro = len(f.tudo_de("SALA#" + ido))
    ok(dentro == r.count(200) == 11 and set(r) <= {200, 409, 503} and sala(dona) == 200, f"20 pessoas chegando juntas: entram 11, e o dono ({dentro})")
    pedir("/fazenda", {**casa, "porta": 2, "senha": "queijo"})
    conferidas, certa = [], f.embaralhar
    f.embaralhar = lambda senha, sal: conferidas.append(senha) or certa(senha, sal)
    chuta = lambda n, ip="8.8.8.8": pedir("/entrar", {"chave": gente[19 - r[::-1].index(409)].chave, "dono": ido, "senha": f"chute{n}"}, ip=ip)[0]
    r2 = ao_mesmo_tempo([lambda n=n: chuta(n) for n in range(60)])
    f.embaralhar = certa
    ok(len(conferidas) == r2.count(403) == 10 and r2.count(429) == 50, f"60 senhas ao mesmo tempo: só 10 são conferidas ({len(conferidas)})")
    fora = gente[r.index(409)]
    entra = lambda: pedir("/entrar", {"chave": fora.chave, "dono": ido, "senha": "queijo"}, ip="9.9.9.9")[0]
    f.tabela.delete_item(Key={"pk": "PORTA#" + ido, "sk": f.quem({"chave": fora.chave})})
    [chuta(n, "9.9.9.9") for n in range(9)]
    ok(entra() == 200 and chuta(1, "9.9.9.9") == 403 and chuta(2, "9.9.9.9") == 429, "acertar a senha não gasta uma tentativa")
    js, r = [Jogo() for _ in range(8)], []
    ts = [threading.Thread(target=lambda x=x: r.append(x.nome("Disputado")[0])) for x in js]
    [t.start() for t in ts], [t.join() for t in ts]
    ok(sorted(r) == [200] + [409] * 7, "8 pessoas pedindo o mesmo nome: só uma leva")


def mapas():
    print("Mapas para o mentor")
    limpar()
    def fabrica(n):
        return [x for i in range(n) for x in (0, i, 0, 0, 2, i, 5, 0, 4, i, 10, 0, 5, i, 15, 0)]
    def manda(j, n=1, ppm=0, passou=3600, **k):
        T[0] += passou
        d = {"chave": j.chave, "versao": "0.14.1", "fat": 1_234_567, "ppm": ppm, "missao": 2, "gargalo": "leite", "planta": fabrica(n), "vacas": [x for i in range(n) for x in (i * 4, 4)], "skills": ["pasto"]}
        return pedir("/mapa", {**d, **k})
    acha = lambda j: pedir("/parecidas", {"chave": j.chave})
    ana, bia, caio, longe = Jogo(), Jogo(), Jogo(), Jogo()
    ana.nome("Ana do Leite")
    ok(acha(ana)[0] == 404 and manda(ana, 4, 10)[1] == {"guardado": True}, "o mapa chega sem precisar abrir a fazenda")
    r = acha(ana)[1]
    ok(r["eu"]["cabe"] == {"leite": 28.8, "coleta": 40.0, "maquinas": 40.0, "embaladoras": 60.0} and r["eu"]["teto"] == 28.8 and r["eu"]["ppm"] == 10 and r["melhores"] == [], "ficha: o que cada etapa aguenta e quanto ela rende")
    ok(manda(ana, 4, 20, passou=600)[1] == {"guardado": False} and acha(ana)[1]["eu"]["ppm"] == 10, "antes de 1 hora, um mapa repetido não é gravado")
    manda(bia, 5, 25), manda(caio, 4, 9000), manda(longe, 40, 300)
    r = acha(ana)[1]
    ok([x["ppm"] for x in r["melhores"]] == [28.8, 25] and r["comparadas"] == 2, "acha as parecidas que rendem mais, e o ritmo não passa do que a fábrica aguenta")
    ok(all(not set(x) & {"planta", "vacas", "nome", "jogador", "mapa"} for x in r["melhores"]) and r["melhores"][0]["fat"] == 1_000_000, "a resposta não tem nome nem planta, e o faturamento vem arredondado")
    ok(acha(caio)[1]["melhores"] == [], "quem já é o melhor não recebe comparação pior")
    ida = f.quem({"chave": ana.chave})
    soltos = [i for i in f.tabela.scan()["Items"] if i["pk"].startswith("MAPA")]
    ok(len(soltos) == 8 and not any(ida in repr(i) or "Ana" in repr(i) for i in soltos), "as fichas e as plantas ficam sem o jogador")
    ok(pedir("/painel/dados", {"senha": "senha-de-teste"})[1]["mapas"] == 4, "o painel conta os mapas")
    manda(ana, 20)
    ok(len([i for i in f.tabela.scan()["Items"] if i["pk"].startswith("MAPAS#")]) == 4, "a fazenda que cresce muda de faixa sem ficar repetida")
    ok([manda(bia, **k)[0] for k in ({"planta": [99, 0, 0, 0]}, {"vacas": [1, 0]}, {"skills": ["x"]}, {"gargalo": "x"}, {"fat": -1}, {"ppm": "9"})] == [400] * 6, "mapa inválido é recusado")
    ok(manda(bia, 1, planta=[4, 0, 0, 0], vacas=[])[0] == 200, "fazenda sem vacas também vale")
    ok(pedir("/mapa", {"chave": bia.chave, "tirar": True})[1] == {"tirado": True} and acha(bia)[0] == 404 and pedir("/mapa", {"chave": bia.chave, "tirar": True})[0] == 200, "desligar apaga o mapa")
    for j in (ana, caio, longe):
        pedir("/apagar", {"chave": j.chave})
    ok(not [i for i in f.tabela.scan()["Items"] if "MAPA" in i["pk"] + i["sk"]], "apagar os dados apaga o mapa também")


def contas():
    print("Contas")
    limpar()
    import hashlib
    r = lambda x: hashlib.sha256(x.encode()).hexdigest()
    esquece = f._lembra.clear
    def nova(n, dias=90):
        """O site cria a conta e o acesso; aqui, só o que ele deixa no banco."""
        a = secrets.token_hex(32)
        if not f.pegar("CONTA#" + n):
            f.tabela.put_item(Item={"pk": "CONTA#" + n, "sk": "A", "email": n + "@exemplo.com"})
        f.tabela.put_item(Item={"pk": "ACESSO#" + r(a), "sk": "A", "conta": n, "computador": "PC", "expira": int(T[0]) + dias * f.DIA})
        return a
    ana, a1 = secrets.token_hex(32), nova("ana")
    pedir("/nome", {"chave": ana, "nome": "Ana Clara"})
    ok(pedir("/nome", {"acesso": a1, "nome": "Outra"})[0] == 409, "antes de ligar o jogador, o acesso ainda não faz nada")
    c, d = pedir("/conta", {"acesso": a1, "chave": ana})
    ok(c == 200 and d == {"jogador": r(ana)[:24], "nome": "Ana Clara", "porta": 0}, "o jogador do computador passa a ser o da conta, com o nome")
    ok(pedir("/conta", {"acesso": a1, "chave": ana})[1] == d, "e repetir não muda nada")
    c, d = pedir("/nome", {"chave": ana, "nome": "Ladra"})
    ok(c == 401 and d["conta"] and pedir("/recuperar", {"chave": ana})[0] == 401, "a chave antiga não abre mais este jogador")
    ok(pedir("/nome", {"acesso": a1, "nome": "Ana Maria"})[0] == 200 and f.pegar("JOG#" + r(ana)[:24])["nome"] == "Ana Maria" and pedir("/nome", {"chave": ana, "nome": "Ladra"})[0] == 401, "quem entrou na conta muda o nome, e a chave continua sem abrir")
    novo, a2 = secrets.token_hex(32), nova("ana")
    ok(pedir("/conta", {"acesso": a2, "chave": novo})[1] == {"jogador": r(ana)[:24], "nome": "Ana Maria", "porta": 0}, "em outro computador, volta o mesmo jogador")
    beto = secrets.token_hex(32)
    pedir("/nome", {"chave": beto, "nome": "Beto"})
    d = pedir("/conta", {"acesso": a2, "chave": beto})[1]
    ok(d["nome"] == "Ana Maria" and d["outro"] == "Beto" and pedir("/nome", {"chave": beto, "nome": "Beto"})[0] == 200, "se o computador tem outro jogador, a pessoa é avisada e nada muda sozinho")
    esquece()
    d = pedir("/conta", {"acesso": a2, "chave": beto, "usar": "este"})[1]
    ok(d["nome"] == "Beto" and "outro" not in d and pedir("/nome", {"acesso": a1, "nome": "Beto"})[0] == 200 and f.pegar("JOG#" + r(ana)[:24])["nome"] == "Ana Maria", "ela pode trocar, e o jogador de antes não é apagado")
    z = nova("zeca")
    ok(pedir("/conta", {"acesso": z, "chave": beto})[1]["nome"] == "" and pedir("/conta", {"acesso": z, "chave": beto, "usar": "este"})[0] == 409, "outra conta no mesmo computador não leva o jogador da primeira")
    ok(pedir("/nome", {"acesso": z, "nome": "Zeca"})[0] == 200 and f.pegar("JOG#" + r(beto)[:24])["nome"] == "Beto", "e ganha um jogador só dela")
    y = nova("yuri")
    pedir("/conta", {"acesso": y, "chave": secrets.token_hex(32)})
    ok(pedir("/conta", {"acesso": y, "chave": ana, "usar": "este"})[1]["nome"] == "Ana Maria", "um jogador que a outra conta deixou fica com quem tem a chave dele")
    ok(r(ana)[:24] not in f.pegar("CONTA#ana")["jogadores"] and f.pegar("JOG#" + r(ana)[:24], "CONTA")["conta"] == "yuri", "e sai da lista dela: apagar aquela conta não leva mais este jogador")
    ok(pedir("/conta", {"acesso": a2, "chave": ana, "usar": "este"})[0] == 409 and pedir("/nome", {"acesso": a2, "nome": "Beto"})[0] == 200, "e a conta de antes não o toma de volta")
    antiga = f.lembrar("a" + r(y), lambda: 0)
    pedir("/conta", {"acesso": y, "chave": secrets.token_hex(32), "usar": "este"})
    f._lembra["a" + r(y)] = (f.time.monotonic(), antiga)      # outra cópia do servidor ainda se lembra do jogador de antes
    ok(pedir("/nome", {"acesso": y, "nome": "Yuri"})[0] == 200 and f.pegar("JOG#" + r(ana)[:24])["nome"] == "Ana Maria", "quem trocou de jogador não muda nada no de antes, nem no primeiro minuto")
    ruins = [secrets.token_hex(32), nova("ana", -1), nova("sumiu")]
    f.tabela.delete_item(Key={"pk": "CONTA#sumiu", "sk": "A"})
    ok(all(pedir("/nome", {"acesso": x, "nome": "X Y Z"})[0] == 401 and pedir("/conta", {"acesso": x, "chave": novo})[0] == 401 for x in ruins), "acesso inventado, vencido ou de conta apagada não entra")
    ok(pedir("/nome", {"acesso": "x", "nome": "abc"})[0] == 400 and pedir("/nome", {"acesso": z, "chave": ana, "nome": "Zeca"})[1]["nome"] == "Zeca", "acesso torto é recusado, e com os dois vale o acesso")
    f.tabela.delete_item(Key={"pk": "ACESSO#" + r(a1), "sk": "A"})
    esquece()      # na AWS, isto leva até 1 minuto
    ok(pedir("/nome", {"acesso": a1, "nome": "Beto"})[0] == 401 and pedir("/nome", {"acesso": a2, "nome": "Beto"})[0] == 200, "computador desconectado perde o acesso, e o outro continua")
    T[0] += 40 * f.DIA
    esquece()
    pedir("/nome", {"acesso": a2, "nome": "Beto"})
    ok(int(f.pegar("ACESSO#" + r(a2))["expira"]) == int(T[0]) + 90 * f.DIA, "jogar renova o prazo do computador")
    j = Jogo(chave=secrets.token_hex(32))
    j.nome("Corredor")
    corre = nova("corre")
    pedir("/conta", {"acesso": corre, "chave": j.chave})
    corpo = j.corpo
    def da_conta(**k):
        d = corpo(**k)
        d.pop("chave")
        return {**d, "acesso": corre}
    j.corpo = da_conta
    c, d = j.ate(j.dura).fim()
    ok(c == 200 and d["vale"] and any(x["nome"] == "Corredor" for x in ranking_de(j.versao)), "uma partida inteira pela conta entra no ranking")
    ok(pedir("/apagar", {"acesso": corre})[0] == 200 and not f.pegar("JOG#" + r(j.chave)[:24]) and pedir("/nome", {"chave": j.chave, "nome": "Corredor"})[0] == 401 and pedir("/nome", {"acesso": corre, "nome": "Corredor"})[0] == 200, "apagar os dados pela conta não devolve o jogador à chave antiga")
    pedir("/apagar", {"acesso": corre, "tudo": True})
    ok(not f.tudo_de("JOG#" + r(j.chave)[:24]), "ao apagar a conta, não sobra nada do jogador")


def fantasmas():
    print("Fazendas sem dono e partidas fantasmas")
    limpar()
    import hashlib
    r = lambda x: hashlib.sha256(x.encode()).hexdigest()
    def nova(n):
        a = secrets.token_hex(32)
        if not f.pegar("CONTA#" + n):
            f.tabela.put_item(Item={"pk": "CONTA#" + n, "sk": "A", "email": n})
        f.tabela.put_item(Item={"pk": "ACESSO#" + r(a), "sk": "A", "conta": n, "computador": "PC", "expira": int(T[0]) + 90 * f.DIA})
        return a
    boa = {"aberta": True, "planta": COMECO, "vacas": [0, 0], "skills": [], "fat": 0, "missao": 0}
    nomes = lambda: sorted(x["nome"] for x in pedir("/fazendas", metodo="GET")[1]["lista"])
    # como aconteceu de verdade: a conta jogava com o jogador do computador, abriu a fazenda e depois passou a jogar com outro
    velho, a = secrets.token_hex(32), nova("natan")
    pedir("/nome", {"chave": velho, "nome": "Natanael"})
    pedir("/conta", {"acesso": a, "chave": velho})
    pedir("/fazenda", {"acesso": a, **boa})
    ok(nomes() == ["Natanael"], "a fazenda do primeiro jogador da conta está na lista")
    novo = secrets.token_hex(32)
    pedir("/nome", {"chave": novo, "nome": "Natan"})
    f._lembra.clear()
    ok(pedir("/conta", {"acesso": a, "chave": novo, "usar": "este"})[1]["nome"] == "Natan" and nomes() == [], "a conta passa a jogar com outro: a fazenda do de antes fecha na hora")
    ok(f.pegar("JOG#" + r(velho)[:24])["nome"] == "Natanael" and pedir("/fazenda", {"acesso": a, **boa})[0] == 200 and nomes() == ["Natan"], "o jogador de antes continua existindo, e o novo abre a dele")
    # a que já estava assim antes desta versão: some da lista sozinha, depois de um dia parada
    orfa = r(velho)[:24]
    def deixar(ha_ms):
        ms = int(T[0] * 1000) - ha_ms
        f.tabela.put_item(Item={"pk": "JOG#" + orfa, "sk": "FAZ", "nome": "Natanael", "fat": 0, "missao": 0, "v": ms, "ordem": f"{ms:013d}#{orfa}", "expira": int(T[0]) + 180 * f.DIA, "porta": 0})
        f.tabela.put_item(Item={"pk": "JOG#" + orfa, "sk": "PLA", "tudo": b"x"})
        f.tabela.put_item(Item={"pk": "FAZENDAS", "sk": f"{ms:013d}#{orfa}"})
        f._lembra.clear()
    deixar(1_800_000)
    ok(nomes() == ["Natan", "Natanael"], "fazenda sem dono parada há meia hora ainda aparece: só as de mais de uma hora são conferidas")
    f.fechar(orfa)
    deixar(18 * 3_600_000)
    ok(nomes() == ["Natan"] and not f.pegar("JOG#" + orfa, "FAZ") and not f.pegar("JOG#" + orfa, "PLA") and len(f.tudo_de("FAZENDAS")) == 1, "parada há 18 horas e sem dono: sai da lista e é apagada do servidor")
    ok(f.pegar("JOG#" + orfa)["nome"] == "Natanael", "o jogador e as partidas dele não são apagados, só a fazenda aberta")
    T[0] += 3 * f.DIA
    f._lembra.clear()
    ok(nomes() == ["Natan"], "a fazenda de quem tem conta e só está fora há 3 dias continua na lista")
    sozinho = Jogo()
    sozinho.nome("Sem Conta")
    pedir("/fazenda", {"chave": sozinho.chave, **boa})
    T[0] += 3 * f.DIA
    f._lembra.clear()
    ok(nomes() == ["Natan", "Sem Conta"], "nem a de um jogador de antes das contas, que a primeira conta daquele computador ainda pode assumir")
    f.tabela.delete_item(Key={"pk": "CONTA#natan", "sk": "A"})
    f._lembra.clear()
    ok(nomes() == ["Sem Conta"], "conta apagada por fora: a fazenda dela também sai")

    # o jogador que a conta deixou de usar não tem cadastro: 12 horas depois da troca, some por inteiro
    limpar()
    velho, novo, a = Jogo(chave=secrets.token_hex(32)), secrets.token_hex(32), nova("natan")
    velho.nome("Natanael")
    velho.ate(velho.dura).fim()
    pedir("/conta", {"acesso": a, "chave": velho.chave})
    ido = r(velho.chave)[:24]
    pedir("/nome", {"chave": novo, "nome": "Natan"})
    T[0] += 5 * f.DIA
    abre = lambda: (f._lembra.clear(), pedir("/conta", {"acesso": a, "chave": novo}))[1]
    pedir("/conta", {"acesso": a, "chave": novo, "usar": "este"})
    T[0] += 11 * 3600
    ok(abre()[1]["nome"] == "Natan" and f.pegar("JOG#" + ido)["nome"] == "Natanael" and len(ranking_de(velho.versao)) == 1, "11 horas depois da troca, o jogador de antes ainda está lá, mesmo parado há dias: dá tempo de voltar atrás")
    ok(pedir("/conta", {"acesso": a, "chave": velho.chave, "usar": "este"})[1]["nome"] == "Natanael" and pedir("/conta", {"acesso": a, "chave": novo, "usar": "este"})[1]["nome"] == "Natan", "e a pessoa pode voltar para ele")
    T[0] += 13 * 3600
    ok(abre()[1]["nome"] == "Natan" and not f.tudo_de("JOG#" + ido) and ranking_de(velho.versao) == [] and not f.pegar("NOME#natanael"), "depois de 12 horas ele some por inteiro: nome, partidas e ranking")
    ok(f.pegar("CONTA#natan")["jogadores"] == {r(novo)[:24]} and abre()[0] == 200, "sai da lista da conta, e o jogador que ela usa fica intacto")
    ok(pedir("/nome", {"chave": secrets.token_hex(32), "nome": "Natanael"})[0] == 200, "e o nome fica livre")
    b, livre = nova("yuri"), secrets.token_hex(32)
    pedir("/nome", {"chave": livre, "nome": "Sem Conta"})
    T[0] += 30 * f.DIA
    f._lembra.clear()
    pedir("/conta", {"acesso": nova("yuri"), "chave": livre})
    ok(f.pegar("JOG#" + r(livre)[:24])["nome"] == "Sem Conta" and pedir("/conta", {"acesso": nova("natan"), "chave": livre})[0] == 200 and f.pegar("JOG#" + r(livre)[:24])["nome"] == "Sem Conta", "o jogador de outra conta nunca é tocado")

    # partidas fantasmas: um sinal só, com a fazenda de um vizinho, mandado ao sair da visita pelos jogos até a 0.27.1
    limpar()
    j, a = Jogo(chave=secrets.token_hex(32)), nova("lia")
    j.nome("Lia")
    pedir("/conta", {"acesso": a, "chave": j.chave})
    eu = f.quem({"acesso": a})
    corpo = j.corpo
    def da_conta(**k):
        d = corpo(**k)
        d.pop("chave")
        return {**d, "acesso": a}
    j.corpo = da_conta
    j.ate(600)
    import base64
    guardar = lambda: pedir("/nuvem", {"acesso": a, "guardar": base64.b64encode(secrets.token_bytes(100)).decode(), "antes": int((f.pegar("JOG#" + eu, "NUV") or {"vez": 0})["vez"]), "partida": j.partida, "tempo": 600.0, "fat": 0, "fim": False})
    def fantasma(fat=0):
        p = secrets.token_hex(16)
        pedir("/sinal", {"acesso": a, "partida": p, "versao": j.versao, "tempo": 75_000, "jogo": 75_000, "fat": fat})
        return p
    tem = lambda: sorted(i["sk"][4:] for i in f.tudo_de("JOG#" + eu) if i["sk"].startswith("PAR#"))
    f1, f2 = fantasma(), fantasma()
    T[0] += 2 * 3600
    f._lembra.clear()
    pedir("/conta", {"acesso": a, "chave": j.chave})
    ok(len(tem()) == 3, "sem partida guardada na conta, não dá para saber qual é a de verdade: nada é apagado")
    ok(guardar()[0] == 200, "a partida de verdade é guardada na conta")
    com_venda, nova_agora = fantasma(130), fantasma()
    T[0] += 600
    pedir("/conta", {"acesso": a, "chave": j.chave})
    ok(tem() == sorted([j.partida, com_venda, nova_agora]), "ao abrir o jogo, as partidas de um sinal só, sem venda e paradas há mais de 1 hora são apagadas")
    T[0] += 2 * 3600
    pedir("/conta", {"acesso": a, "chave": j.chave})
    ok(tem() == sorted([j.partida, com_venda]) and int(f.pegar("JOG#" + eu, "PAR#" + j.partida)["vez"]) > 1, "a guardada na conta e a que faturou ficam")
    j.andar(60)
    ok(j.sinal()["vale"], "e a partida de verdade segue valendo no ranking")


def nuvem():
    print("Partida na conta")
    limpar()
    import base64
    import hashlib
    r = lambda x: hashlib.sha256(x.encode()).hexdigest()
    def nova(n):
        a = secrets.token_hex(32)
        if not f.pegar("CONTA#" + n):
            f.tabela.put_item(Item={"pk": "CONTA#" + n, "sk": "A", "email": n})
        f.tabela.put_item(Item={"pk": "ACESSO#" + r(a), "sk": "A", "conta": n, "computador": "PC", "expira": int(T[0]) + 90 * f.DIA})
        return a
    j = Jogo(chave=secrets.token_hex(32))
    a, b, z = nova("lia"), nova("lia"), nova("zeca")
    j.nome("Lia")
    pedir("/conta", {"acesso": a, "chave": j.chave})
    pedir("/conta", {"acesso": z, "chave": secrets.token_hex(32)})
    b64 = lambda x: base64.b64encode(x).decode()
    p1, p2 = "a" * 32, "b" * 32
    guarda = lambda quem, antes, dados, partida=p1, tempo=10.5, **k: pedir("/nuvem", {"acesso": quem, "guardar": b64(dados), "antes": antes, "partida": partida, "tempo": tempo, "fat": 130, "fim": False, **k})
    um, dois = secrets.token_bytes(3000), secrets.token_bytes(3000)
    ok(pedir("/nuvem", {"chave": secrets.token_hex(32)})[0] == 403 and pedir("/nuvem", {"acesso": secrets.token_hex(32)})[0] == 401, "só quem tem conta guarda partida")
    ok(pedir("/nuvem", {"acesso": a}) == (200, {"tem": None}), "no começo não há nada")
    ok(guarda(a, 0, um) == (200, {"vez": 1}), "a primeira cópia entra")
    d = pedir("/nuvem", {"acesso": b})[1]["tem"]
    ok(d == {"vez": 1, "partida": p1, "tempo": 10.5, "fat": 130, "fim": False, "quando": int(T[0] * 1000)}, "o outro computador vê o resumo")
    ok(base64.b64decode(pedir("/nuvem", {"acesso": b, "pegar": 1})[1]["dados"]) == um, "e traz a partida igual, byte por byte")
    ok(pedir("/nuvem", {"acesso": z}) == (200, {"tem": None}) and pedir("/nuvem", {"acesso": z, "pegar": 1})[0] == 409, "outra conta não vê nem traz")
    c, d = guarda(b, 0, dois)
    ok(c == 409 and d["tem"]["vez"] == 1 and guarda(b, 5, dois)[0] == 409, "quem não viu a última cópia não passa por cima dela")
    ok(guarda(b, 1, dois) == (200, {"vez": 2}) and guarda(a, 1, um)[0] == 409 and pedir("/nuvem", {"acesso": a, "pegar": 1})[0] == 409, "quem viu, passa; e o primeiro computador é que fica para trás")
    ruins = [dict(guardar="@@@"), dict(guardar=5), dict(guardar=b64(b"x")), dict(guardar=b64(b"x" * 250_001)), dict(partida="x"), dict(tempo="1"), dict(tempo=-1), dict(tempo=True), dict(fat="a"), dict(antes="2")]
    ok(all(pedir("/nuvem", {"acesso": a, "guardar": b64(um), "antes": 2, "partida": p1, "tempo": 1, "fat": 1, **k})[0] == 400 for k in ruins), "cópia torta ou grande demais é recusada")
    ok(pedir("/nuvem", {"acesso": a})[1]["tem"]["vez"] == 2, "e a boa continua lá")
    v = pedir("/nuvem", {"acesso": a})[1]["tem"]["vez"]
    ultimo = base64.b64decode(pedir("/nuvem", {"acesso": a, "pegar": v})[1]["dados"])
    guarda(a, v, dois, partida=p2)
    antes = f.pegar("JOG#" + r(j.chave)[:24], "NUV#antes")
    ok(antes and antes["dados"].value == ultimo, "uma partida nova não apaga a de antes")
    for i in range(6):
        guarda(a, v + 1 + i, secrets.token_bytes(3000), partida=p2)
    copias = [i for i in f.tudo_de("JOG#" + r(j.chave)[:24]) if i["sk"].startswith("NUV#")]
    ok(len(copias) == 4 and sorted(int(i["vez"]) for i in copias if i["sk"] != "NUV#antes") == [v + 5, v + 6, v + 7] and f.pegar("JOG#" + r(j.chave)[:24], "NUV#antes") == antes, "ficam só as 3 últimas, e a de antes")
    res = []
    vez = pedir("/nuvem", {"acesso": a})[1]["tem"]["vez"]
    ts = [threading.Thread(target=lambda: res.append(guarda(a, vez, um)[0])) for _ in range(6)]
    [t.start() for t in ts], [t.join() for t in ts]
    ok(sorted(res) == [200] + [409] * 5, "com vários ao mesmo tempo, só um entra")
    # o computador desligou sem avisar: a cópia está 2 minutos atrás do último sinal
    corpo = j.corpo
    def da_conta(**k):
        d = corpo(**k)
        d.pop("chave")
        return {**d, "acesso": a}
    j.corpo = da_conta
    j.ate(1200)
    vez = pedir("/nuvem", {"acesso": a})[1]["tem"]["vez"]
    guarda(a, vez, um, partida=j.partida, tempo=1200.0)
    j.ate(1320)
    T[0] += 600
    j.crono += 600
    pedir("/nuvem", {"acesso": b, "pegar": vez + 1})
    j.t = 1201.0
    ok(j.sinal()["vale"], "continuar de uma cópia um pouco atrasada não tira a corrida do ranking")
    cr = f.pegar("JOG#" + r(j.chave)[:24], "PAR#" + j.partida)
    ok(int(cr["visto"]) - int(cr["inicio"]) >= 1920_000, "e o cronômetro não volta")
    j.ate(1800)
    pedir("/nuvem", {"acesso": b, "pegar": vez + 1})
    j.t = 1201.0
    ok(j.sinal()["motivo"] == "voltou", "mas voltar 10 minutos ainda tira")
    pedir("/apagar", {"acesso": a})
    ok(pedir("/nuvem", {"acesso": a})[1]["tem"] and not f.pegar("JOG#" + r(j.chave)[:24]), "apagar os dados do ranking não apaga a partida")
    novo = secrets.token_hex(32)
    pedir("/nome", {"chave": novo, "nome": "Lia Dois"})
    pedir("/conta", {"acesso": a, "chave": novo, "usar": "este"})
    ok(pedir("/nuvem", {"acesso": a}) == (200, {"tem": None}), "outro jogador na mesma conta tem a partida dele")
    pedir("/apagar", {"acesso": a, "tudo": True})
    ok(not f.tudo_de("JOG#" + r(j.chave)[:24]) and not f.tudo_de("JOG#" + r(novo)[:24]), "apagar a conta leva os jogadores que ela já teve e todas as cópias")


def ranking_de(versao):
    return pedir("/ranking", metodo="GET", versao=versao)[1]["lista"]


def registro():
    print("Registro das ações")
    limpar()
    ex = json.load(open("../testes/passos.json", encoding="utf-8"))      # o jogo usa o mesmo arquivo nos testes dele
    ok({e["a"] for e in ex} == set(f.ACOES), "toda ação tem exemplo")
    erradas = [(f.frase("4f3a9c00", f.passo_certo({"q": 1, **e})), e["frase"]) for e in ex if f.frase("4f3a9c00", f.passo_certo({"q": 1, **e})) != "Usuário (ID 4f3a9c) " + e["frase"]]
    ok(not erradas, f"cada ação vira a frase certa em português {erradas or ''}")
    j, o = Jogo(), Jogo()
    jog, ms = f.hashlib.sha256(j.chave.encode()).hexdigest()[:24], int(T[0] * 1000)
    dia = lambda t: f.dia_de(t * 1000)
    ver = lambda **k: pedir("/painel/passos", {"senha": "senha-boa-123", "de": dia(T[0] - 6 * 86400), "ate": dia(T[0]), "id": "", "acao": "", **k})
    f.criar_senha({"nova": "senha-boa-123"})
    lote = {"chave": j.chave, "versao": "0.30.0", "lote": "a" * 16, "passos": [{**{k: v for k, v in e.items() if k != "frase"}, "q": ms - 60_000 + n, "j": "0123abcd"} for n, e in enumerate(ex)]}
    ok(pedir("/passos", lote) == (200, {"guardados": len(ex)}), "o lote é guardado")
    pedir("/passos", lote)
    c, r = ver()
    ok(c == 200 and len(r["passos"]) == len(ex) and r["jogadores"] == 1 and r["passos"][0]["id"] == jog, "mandar o mesmo lote de novo não repete nada")
    ok(re.fullmatch(r"\d\d/\d\d/\d{4} \d\d:\d\d:\d\d", r["passos"][0]["quando"]) and r["passos"][-1]["frase"] == f"Usuário (ID {jog[:6]}) entrou no jogo", "a tela mostra a hora de Brasília e a frase, da mais nova para a mais antiga")
    ruins = [{"a": "inventada", "q": ms}, {"a": "comprou", "i": "<script>", "q": ms}, {"a": "skill", "k": "nada", "q": ms}, {"a": "missao", "k": "99", "q": ms}, {"a": "entrou"}, {"a": "entrou", "q": ms + 10 ** 9}, {"a": "entrou", "q": ms - 91 * 86_400_000}, {"a": "entrou", "q": "x"}, {"a": "saiu", "v": -1, "q": ms}, 7, None, [], {"a": ["x"], "q": ms}]
    ok(pedir("/passos", {**lote, "lote": "b" * 16, "passos": ruins + [{"a": "entrou", "q": ms, "nome": "Fulano"}]}) == (200, {"guardados": 1}) and "Fulano" not in str(f.tabela.scan()["Items"]), "o que não tem frase cai fora, sem perder o resto do lote, e nenhum texto livre entra")
    ok([pedir("/passos", {**lote, **k})[0] for k in ({"passos": [{}] * 201}, {"passos": "x"}, {"lote": "../x"}, {"chave": "x"})] == [400] * 4, "pedido grande demais ou torto é recusado")
    pedir("/passos", {**lote, "chave": o.chave, "lote": "c" * 16, "passos": [{"a": "chat", "k": "0", "q": ms - 3 * 86_400_000}, {"a": "chat", "k": "1", "q": ms}]})
    ok(len(ver(acao="chat")[1]["passos"]) == 3 and len(ver(id=jog[:6], acao="chat")[1]["passos"]) == 1 and len(ver(de=dia(T[0]), acao="chat")[1]["passos"]) == 2, "filtra por ação, por jogador e por período")
    ok([ver(**k)[0] for k in ({"de": "2020-01-01"}, {"de": "2027-02-31"}, {"id": "zz"}, {"senha": "errada-123"})] == [400, 400, 400, 403], "período longo, data que não existe, ID torto e senha errada são recusados")
    itens = [i for i in f.tabela.scan()["Items"] if i["pk"].startswith("PASSOS#")]
    ok(itens and all(0 < int(i["expira"]) - T[0] <= 90 * 86400 for i in itens), "tudo some sozinho em 90 dias")
    ok(pedir("/passos", {"chave": o.chave, "tirar": True}) == (200, {"tirados": 2}) and ver()[1]["jogadores"] == 1, "desligar o registro apaga o que já foi, só de quem pediu")
    ok(pedir("/apagar", {"chave": j.chave})[0] == 200 and not [i for i in f.tabela.scan()["Items"] if i["pk"].startswith("PASSOS#")], "Apagar meus dados apaga também as ações")
    f.PASSOS_LOTES_DIA, antes = 2, f.PASSOS_LOTES_DIA
    ok([pedir("/passos", {**lote, "lote": x * 16})[0] for x in "def"] == [200, 200, 429], "há um limite de pedidos por dia")
    f.PASSOS_LOTES_DIA = antes


def iguais_ao_jogo():
    print("Mesmos números do jogo")
    g = open("../scripts/dados.gd", encoding="utf-8").read()
    ok([float(x) for x in re.search(r"PONTOS_EM := \[(.*?)\]", g)[1].split(",")] == f.PONTOS_EM and f"PRECO_POTE := {f.POTE}.0" in g and f"SALDO_INICIAL := {f.CAPITAL}.0" in g, "meta, pote, saldo e pontos")
    ok(re.findall(r'\{"id": "(\w+)"', g) == f.SKILLS, "skills")
    ok(re.findall(r'"(\w+)"', re.search(r"PLANTA := \[(.*?)\]", g)[1]) == f.PECAS, "peças")
    m = re.search(r"^func gargalo.*?(?=^func|\Z)", open("../scripts/mundo.gd", encoding="utf-8").read(), re.S | re.M)[0]
    ditos = re.findall(r'return "([^"]+)"', m) + re.findall(r'"([^"]+)": ', m) + re.findall(r'caps\["([^"]+)"\]', m)
    ok(set(ditos) == set(f.GARGALOS), "gargalos")
    ok(len(open("modelo.yaml", "rb").read()) <= 51_200, "modelo.yaml cabe no limite de tamanho da AWS")
    d = lambda n: int(re.search(rf"^const {n} := (\d+)", g, re.M)[1])
    conta = lambda n: len(re.findall(r'^\t"', re.search(rf"^const {n} := \[\n(.*?)^\]", g, re.S | re.M)[1], re.M))
    ok((len(re.findall(r'^\t"\w+": \{"nome"', re.search(r"^const RACAS := \{\n(.*?)^\}", g, re.S | re.M)[1], re.M)), conta("FALAS"), d("PERSONAGENS"), open("../scripts/missoes.gd", encoding="utf-8").read().count('"premio":')) == (f.RACAS_VACA, f.FALAS, f.PERSONAGENS, f.MISSOES), "raças, falas, personagens e missões")
    ok([float(x) for x in re.findall(r'"lps": ([\d.]+)', g)] == f.LEITE and [float(re.search(rf'"{p}": \{{.*?"ppm": ([\d.]+)', g)[1]) for p in ("posto", "maquina", "embaladora")] == [10, 10, 15], "leite das raças e potes por minuto das máquinas")
    ok([re.search(rf"^const {n} := ([\d.]+)", g, re.M)[1] for n in ("SK_LEITE", "SK_CAPACIDADE", "SK_LITROS", "LITROS_POTE")] == ["1.2", "1.25", "120.0", "150.0"], "skills que mudam o leite e a capacidade")
    ok({p: (int(a), int(b)) for p, a, b in re.findall(r'"(\w+)": \{"nome": [^}]*?"tam": Vector2i\((\d+), (\d+)\)', g) if (a, b) != ("1", "1")} == {k: v for k, v in f.TAMANHO.items() if k != "encaixotadora"}
       and "const CASA := Rect2i(-17, -50, 34, 5)" in open("../scripts/mundo.gd", encoding="utf-8").read(), "o tamanho das peças e o lugar da casa")
    b = lambda n, a="dados": re.search(rf"^const {n} := [\[{{]\n(.*?)^[\]}}]", open(f"../scripts/{a}.gd", encoding="utf-8").read(), re.S | re.M)[1]
    ok(re.findall(r'^\t"(.*?)",', b("FALAS"), re.M) == f.NOME_FALA and re.findall(r'\{"nome": "(.*?)"', b("LISTA", "missoes")) == f.NOME_MISSAO and re.findall(r'\{"nome": "(.*?)"', b("PATENTES")) == f.NOME_PATENTE
       and dict(re.findall(r'\{"id": "(\w+)", "nome": "(.*?)"', g)) == f.NOME_SKILL and set(re.findall(r'^\t"(\w+)": \{"nome"', b("RACAS") + b("PECAS"), re.M)) - {"encaixotadora"} == set(f.ITENS) - {"pote"}, "nomes que aparecem nas frases do registro")
    tabela = open("modelo.yaml", encoding="utf-8").read().split("  Tabela:")[1].split("  Permissao:")[0]
    ok("DeletionPolicy: Retain" in tabela and "DeletionProtectionEnabled: true" in tabela, "apagar a pilha não apaga o banco")
    ok(open("../aws/modelo.yaml", encoding="utf-8").read() == open("modelo.yaml", encoding="utf-8").read(), "o que a AWS lê é o mesmo modelo")
    ok(open("modelo.yaml", encoding="utf-8").read() == montar.montar(), "modelo.yaml está em dia (se não, rode montar.py)")
    pacote = open("modelo.yaml", encoding="utf-8").read().split("        ZipFile: |\n")[1]
    pacote = "".join(linha[10:] for linha in pacote.splitlines(True) if linha.startswith(" " * 10)).split("exec(compile(")[1].split(', "funcao.py", "exec")')[0]
    aberto = eval(pacote, {"lzma": __import__("lzma"), "base64": __import__("base64")}).decode()
    ok(aberto.replace("PAINEL = " + ascii(open("painel.html", encoding="utf-8").read()), "PAINEL = None      # montar.py coloca aqui o conteúdo de painel.html") == open("funcao.py", encoding="utf-8").read(), "o código que vai para a AWS abre e é igual a funcao.py")


def modos():
    print("Dois modos: uma partida guardada para cada")
    limpar()
    import base64
    import hashlib
    r = lambda x: hashlib.sha256(x.encode()).hexdigest()
    b64 = lambda x: base64.b64encode(x).decode()
    def nova(n):
        a = secrets.token_hex(32)
        if not f.pegar("CONTA#" + n):
            f.tabela.put_item(Item={"pk": "CONTA#" + n, "sk": "A", "email": n})
        f.tabela.put_item(Item={"pk": "ACESSO#" + r(a), "sk": "A", "conta": n, "computador": "PC", "expira": int(T[0]) + 90 * f.DIA})
        return a
    def jogador(n):
        j, a = Jogo(chave=secrets.token_hex(32)), nova(n)
        j.nome(n.capitalize())
        pedir("/conta", {"acesso": a, "chave": j.chave})
        return j, a, "JOG#" + r(j.chave)[:24]
    def guarda(a, antes, dados, partida, fat=130, fim=False, **k):
        return pedir("/nuvem", {"acesso": a, "guardar": b64(dados), "antes": antes, "partida": partida, "tempo": 50.5, "fat": fat, "fim": fim, **k})
    ver = lambda a, modo, **k: pedir("/nuvem", {"acesso": a, "modo": modo, **k})
    traz = lambda a, modo, vez: base64.b64decode(ver(a, modo, pegar=vez)[1]["dados"])
    p1, p2, p3 = "a" * 32, "b" * 32, "c" * 32
    um, dois, tres = (secrets.token_bytes(3000) for _ in range(3))
    ok(pedir("/site", metodo="GET")[1]["modos"] is True, "o servidor avisa que conhece os dois modos")

    j, a, pk = jogador("ana")
    ok(ver(a, "corrida") == (200, {"tem": None, "modo": "corrida", "outro": None}) and ver(a, "outra")[0] == 400 and ver(a, None)[0] == 400 and ver(a, ["livre"])[0] == 400, "no começo as duas vagas estão vazias, e modo que não existe é recusado")
    ok(guarda(a, 0, um, p1, modo="corrida") == (200, {"vez": 1}) and guarda(a, 0, dois, p2, fat=900, modo="livre") == (200, {"vez": 1}), "cada modo guarda a sua")
    d = ver(a, "livre")[1]
    ok(d["tem"]["partida"] == p2 and d["outro"]["partida"] == p1 and d["outro"]["fat"] == 130, "quem pergunta por uma vê também o resumo da outra")
    ok(traz(a, "corrida", 1) == um and traz(a, "livre", 1) == dois, "e cada uma volta igual, byte por byte")
    for i in range(5):
        guarda(a, 1 + i, tres, p2, modo="livre")
    ok(ver(a, "livre")[1]["tem"]["vez"] == 6 and traz(a, "corrida", 1) == um, "guardar em um modo não mexe no outro")

    # Nova partida, ou a corrida que foi para o Modo livre
    ok(ver(a, "corrida", esvaziar=True, antes=7)[0] == 409, "só esvazia quem viu a última cópia")
    ok(ver(a, "corrida", esvaziar=True, antes=1) == (200, {"vez": 2}), "a pessoa esvazia a vaga de um modo")
    t = ver(a, "corrida")[1]["tem"]
    ok(t["vazia"] and t["vez"] == 2 and t["fat"] == 0 and ver(a, "corrida", pegar=2)[0] == 409, "o outro computador fica sabendo que ela está vazia, e não há o que trazer")
    ok(f.pegar(pk, "NUV#antes")["dados"].value == um and ver(a, "livre")[1]["tem"]["vez"] == 6, "a última cópia fica à parte, e o outro modo segue igual")
    ok(ver(a, "corrida", esvaziar=True, antes=2) == (200, {"vez": 2}), "esvaziar de novo não faz nada")
    ok(guarda(a, 1, um, p1, modo="corrida")[0] == 409 and guarda(a, 2, dois, p3, modo="corrida") == (200, {"vez": 3}) and f.pegar(pk, "NUV#antes")["dados"].value == um, "a cópia velha não volta sozinha, e uma corrida nova entra")
    ok(ver(a, "livre", esvaziar="sim")[1]["tem"]["vez"] == 6, "só esvazia com o pedido certo")

    # quem já jogava, com a meta batida: passa para o Modo livre
    j, a, pk = jogador("bia")
    guarda(a, 0, um, p1, fat=900_000)
    guarda(a, 1, dois, p1, fat=2_000_000, fim=True)
    ok(pedir("/nuvem", {"acesso": a}) == (200, {"tem": {"vez": 2, "partida": p1, "tempo": 50.5, "fat": 2_000_000, "fim": True, "quando": int(T[0] * 1000)}}), "o jogo de antes continua vendo a partida dele como sempre")
    d = ver(a, "corrida")[1]
    ok(d["tem"]["vazia"] and d["tem"]["vez"] == 2 and d["outro"]["fat"] == 2_000_000, "a fazenda que já tinha batido a meta passa para o Modo livre, e a vaga da corrida fica livre")
    ok(ver(a, "livre")[1]["tem"]["vez"] == 2 and traz(a, "livre", 2) == dois, "com o mesmo número e a mesma cópia")
    ok(guarda(a, 2, tres, p2, modo="corrida") == (200, {"vez": 3}) and guarda(a, 2, tres, p1, fat=2_000_500, modo="livre") == (200, {"vez": 3}), "e as duas seguem daí")
    guarda(a, 3, um, p2, fat=1_000_100, fim=True, modo="corrida")
    ok(ver(a, "corrida")[1]["tem"]["fat"] == 1_000_100, "uma corrida nova que termina fica na vaga dela: quem escolhe o destino é a pessoa")

    # quem já jogava, ainda correndo
    j, a, pk = jogador("caio")
    guarda(a, 0, um, p1, fat=400_000)
    d = ver(a, "livre")[1]
    ok(d["tem"] is None and d["outro"]["partida"] == p1 and traz(a, "corrida", 1) == um, "a que ainda corre é a do Speed run, e o Modo livre começa vazio")
    vez, res = 1, []
    j, a, pk = jogador("davi")
    guarda(a, 0, um, p1, fat=3_000_000, fim=True)
    ts = [threading.Thread(target=lambda m=m: res.append(ver(a, m)[0])) for m in ("livre", "corrida") * 3]
    [t.start() for t in ts], [t.join() for t in ts]
    ok(res == [200] * 6 and ver(a, "livre")[1]["tem"]["fat"] == 3_000_000 and ver(a, "corrida")[1]["tem"]["vazia"], "vários pedidos ao mesmo tempo não perdem nem dobram a fazenda")

    # o ranking é só do Speed run
    j, a, pk = jogador("eva")
    ok(pedir("/sinal", j.corpo(modo="livre"))[0] == 400 and pedir("/fim", j.corpo(modo="livre", skills=[], planta=COMECO))[0] == 400 and not [i for i in f.tudo_de(pk) if i["sk"].startswith("PAR#")], "nada do Modo livre entra na conta do ranking")

    # partidas de um sinal só: as guardadas nos dois modos ficam
    j, a, pk = jogador("fia")
    for p in (p1, p2, p3):
        pedir("/sinal", {"acesso": a, "partida": p, "versao": j.versao, "tempo": 75_000, "jogo": 75_000, "fat": 0})
    guarda(a, 0, um, p1, modo="corrida")
    guarda(a, 0, dois, p2, modo="livre")
    T[0] += 2 * 3600
    f._lembra.clear()
    pedir("/conta", {"acesso": a, "chave": j.chave})
    ok(sorted(i["sk"] for i in f.tudo_de(pk) if i["sk"].startswith("PAR#")) == ["PAR#" + p1, "PAR#" + p2], "a limpeza das partidas mortas poupa a guardada em cada modo")

    # apagar os dados do ranking não apaga as fazendas; apagar a conta apaga tudo
    pedir("/apagar", {"acesso": a})
    ok(traz(a, "corrida", 1) == um and traz(a, "livre", 1) == dois, "apagar os dados do ranking não apaga as fazendas")
    pedir("/apagar", {"acesso": a, "tudo": True})
    ok(not f.tudo_de(pk), "apagar a conta apaga as duas")

    # o modo aparece na lista de fazendas
    j, a, pk = jogador("gil")
    abre = lambda **k: pedir("/fazenda", {"acesso": a, "aberta": True, "planta": COMECO, "vacas": [], "skills": [], "missao": 0, "fat": 5, **k})
    lista = lambda: pedir("/fazendas", metodo="GET")[1]["lista"][0]["modo"]
    vistos = []
    for k in ({}, {"modo": "livre"}, {"modo": "corrida"}, {"modo": "x"}, {"modo": [1]}):
        c = abre(**k)[0]
        vistos.append((c, lista()))
    ok(vistos == [(200, ""), (200, "livre"), (200, "corrida"), (200, ""), (200, "")], "a lista de fazendas diz o modo da que o dono jogou por último")


for t in (ranking, falsos, nomes, metricas, visitas, porta, atualizar, voz, mapas, registro, contas, fantasmas, nuvem, modos, juntos, iguais_ao_jogo):
    if not sys.argv[1:] or t.__name__ in sys.argv[1:]:
        t()
print(f"\n{certos} de {certos + erros} verificações do servidor passaram")
raise SystemExit(bool(erros))
