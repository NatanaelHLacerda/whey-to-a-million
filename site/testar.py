"""Testes do site e da loja. Uso: pip install "moto>=5" boto3 websockets; python3 testar.py"""
import base64
import hashlib
import json
import os
import re
import sys
import threading
import urllib.parse

import local  # noqa: F401  (banco, jogo e Asaas de mentira)
import app
import asaas_falso as banco_asaas
import conta
import funcao as jogo
import loja
import paginas

T = [1_800_000_000.0]
conta.LIGADA = False      # os testes de antes da conta seguem como eram; `contas` liga
# anota o que o site pede ao banco, para comparar com o que a AWS vai deixar (modelo.yaml)
USOU, _site = set(), threading.local()


def _anota(params, model, **k):
    if getattr(_site, "dentro", False):
        d = json.loads(params["body"])
        def chaves(x):
            if isinstance(x, dict):
                if isinstance(x.get("pk"), dict) and "S" in x["pk"]:
                    yield x["pk"]["S"]
                for y in x.values():
                    yield from chaves(y)
            elif isinstance(x, list):
                for y in x:
                    yield from chaves(y)
        pks = list(chaves(d))
        nomes = [{"Put": "PutItem", "Update": "UpdateItem", "Delete": "DeleteItem", "ConditionCheck": "ConditionCheckItem"}[n] for i in d["TransactItems"] for n in i] if "TransactItems" in d else [model.name]
        USOU.update((n, re.sub("#.*", "#*", p)) for n in nomes for p in pks or ["?"])


loja.banco.meta.client.meta.events.register("before-call.dynamodb", _anota)
loja.agora = jogo.agora = lambda: T[0]
certos = erros = 0
SITE = "https://site.exemplo"


def ok(c, nome):
    global certos, erros
    certos, erros = certos + bool(c), erros + (not c)
    print("  ok     " if c else "  FALHOU ", nome, sep="")


class Navegador:
    """Fala com o site do jeito que a AWS fala."""

    def __init__(s):
        s.sessao = ""

    def pedir(s, metodo, caminho, corpo=None, cab=None, origem=SITE, ip="1.1.1.1"):
        c, _, q = caminho.partition("?")
        h = {"host": "site.exemplo", **({"origin": origem} if metodo == "POST" else {}), **(cab or {})}
        ev = {"requestContext": {"http": {"method": metodo, "sourceIp": ip}}, "rawPath": c, "rawQueryString": q, "headers": h, "cookies": [s.sessao] if s.sessao else []}
        if corpo is not None:
            ev.update(body=base64.b64encode((corpo if isinstance(corpo, str) else urllib.parse.urlencode(corpo)).encode()).decode(), isBase64Encoded=True)
        _site.dentro = True
        r = app.evento(ev)
        _site.dentro = False
        for b in r["cookies"]:
            s.biscoito = b
            s.sessao = b.split(";")[0] if "Max-Age=0" not in b else ""
        s.cab, s.bruto = r["headers"], base64.b64decode(r["body"])
        s.texto = s.bruto.decode("utf-8", "replace")
        return r["statusCode"]

    def ver(s, c="/baixar"):
        s.pedir("GET", c)
        return s.texto

    def manda(s, c, **d):
        return s.pedir("POST", c, d)


CPF = "529.982.247-25"
PAGA = dict(tipo="jogo", nome="Maria da Silva", cpf=CPF, aceito="sim")


def pix(tipo="jogo", n=None):
    """Alguém abre um pedido. Devolve o navegador e a cobrança no Asaas."""
    n = n or Navegador()
    antes = len(banco_asaas.cobrancas)
    assert n.pedir("POST", "/comprar", {**PAGA, "tipo": tipo}, ip=os.urandom(4).hex()) == 303 and len(banco_asaas.cobrancas) == antes + 1, n.texto
    return n, ultima()


def abre(chave):
    """A resposta do site ao lançador: a chave vale?"""
    n = Navegador()
    return n.pedir("POST", "/api/baixar", json.dumps({"chave": chave}), origem="") == 200


def aviso(c, evento="PAYMENT_RECEIVED", senha="senha-do-aviso-de-teste", **k):
    return Navegador().pedir("POST", "/asaas/aviso", json.dumps({"id": "evt_1", "event": evento, "payment": {**c, **k}}), {"asaas-access-token": senha, "content-type": "application/json"}, origem="")


def ultima():
    return list(banco_asaas.cobrancas.values())[-1]


def recebe(c, como="RECEIVED"):
    c["status"] = como
    return aviso(c)


def de_verdade(liga):
    """Troca o ambiente de testes pelo de venda real."""
    k = banco_asaas.CHAVE = "$aact_prod_teste" if liga else "$aact_hmlg_teste"
    loja._segredos["asaas"] = k
    os.environ.update({"VENDEDOR": "Loja Exemplo, CNPJ 00", "CONTATO": "oi@exemplo.com"} if liga else {"VENDEDOR": "", "CONTATO": ""})
    os.environ["PRECO_JOGO"] = "19.90"


def paginas_do_site():
    print("Páginas")
    n = Navegador()
    todas = [*app.SOLTAS, "/baixar", "/comprar"]
    ok(all(n.pedir("GET", c) == 200 for c in [*todas, "/versao.json"]) and n.pedir("GET", "/vip") == 303, "todas abrem, e a do VIP leva ao começo")
    ok(n.pedir("GET", "/nada") == 404 and n.pedir("GET", "/../loja.py") == 404 and n.pedir("GET", "/estatico/../app.py") == 404 and n.pedir("DELETE", "/") == 405, "o resto não existe")
    texto = "".join(n.ver(c) for c in todas)
    links = set(re.findall(r'(?:href|src)="(/[^"#]*)"', texto))
    ok(len(links) > 12 and all(n.pedir("GET", x.replace("&amp;", "&")) in (200, 303) for x in links), f"os {len(links)} endereços das páginas funcionam")
    ok(not re.search(r"\bVIP\b|coroa|grátis|29,90", texto) and "R$ 19,90" in texto, "nada fala de VIP, e o preço é R$ 19,90")
    n.ver("/")
    ok("script-src 'self'" in n.cab["content-security-policy"] and "<script>" not in n.texto and " style=" not in n.texto and "onclick" not in n.texto, "a regra contra código estranho vale para todas")
    ok(n.cab["referrer-policy"] == "same-origin", "o navegador conta a origem dos formulários para o próprio site")
    css = [c for c in app.ESTATICO if c.endswith(".css")][0]
    ok(n.pedir("GET", f"{css}?v={paginas.MARCA[css]}") == 200 and "immutable" in n.cab["cache-control"] and n.pedir("GET", css) == 200 and "immutable" not in n.cab["cache-control"], "arquivos fixos ficam guardados no navegador")
    n.pedir("GET", "/", cab={"accept-encoding": "gzip"})
    ok(n.cab.get("content-encoding") == "gzip" and len(n.bruto) < 6000, "páginas comprimidas")
    ok(all(re.search(r"<title>.{5,}</title>", n.ver(c)) and n.texto.count("<h1") == 1 for c in todas), "cada página tem título")


def compra():
    print("Compra em modo de teste")
    n = Navegador()
    ok("modo de teste" in n.ver("/comprar") and "R$ 19,90" in n.texto, "a página diz o preço e que é teste")
    for d, erro in ((dict(cpf="111.111.111-11"), "CPF"), (dict(cpf="529.982.247-26"), "CPF"), (dict(nome="Maria"), "nome completo"), (dict(nome="<b>Oi Oi</b>"), "nome completo"), (dict(aceito=""), "Marque a caixa"), (dict(tipo="x"), "para presente")):
        ok(n.manda("/comprar", **{**PAGA, **d}) == 400 and erro in n.texto and "<b>Oi" not in n.texto, f"recusa {d}")
    ok(not banco_asaas.cobrancas, "nada disso chega ao Asaas")
    ok(Navegador().pedir("POST", "/comprar", PAGA, origem="https://outro.site") == 403 and Navegador().pedir("POST", "/baixar/codigo", {"codigo": "x"}, origem="") == 403, "outro site não consegue mandar formulários")
    vai = lambda origem, **cab: Navegador().pedir("POST", "/baixar/codigo", {"codigo": "x"}, {k.replace("_", "-"): v for k, v in cab.items()}, origem) == 400
    ok(vai("null", sec_fetch_site="same-origin") and vai("", sec_fetch_site="same-origin") and vai("", referer=SITE + "/baixar"), "se uma extensão apaga a origem, o próprio site ainda é reconhecido")
    ok(not any((vai("null"), vai("null", sec_fetch_site="cross-site"), vai("", sec_fetch_site="cross-site", referer=SITE + "/"), vai("", sec_fetch_site="same-site"), vai("", referer="https://outro.site/?site.exemplo"), vai("https://outro.site", sec_fetch_site="same-origin", referer=SITE + "/"))), "e outro site continua de fora")
    ok(n.manda("/comprar", **PAGA) == 303 and "Pague R$ 19,90" in n.ver("/comprar") and "data:image/png;base64," in n.texto, "o Pix aparece no próprio site")
    ok(all(x in n.biscoito for x in ("__Host-sessao=", "HttpOnly", "Secure", "SameSite=Lax", "Path=/")), "o cookie é protegido")
    c, cli = ultima(), list(banco_asaas.clientes.values())[-1]
    ok(c["value"] == 19.9 and c["billingType"] == "PIX" and cli["cpfCnpj"] == "52998224725" and cli["notificationDisabled"] is True, "cobrança certa, sem os avisos pagos do Asaas")
    tudo = json.dumps(loja.tabela.scan()["Items"], default=repr)
    ok("52998224725" not in tudo and "Maria" not in tudo and CPF not in tudo and "1.1.1.1" not in tudo and n.sessao.split("=")[1] not in tudo, "nome, CPF, endereço de internet e sessão não ficam guardados")
    n.manda("/comprar", **PAGA)
    ok(len(banco_asaas.cobrancas) == 1, "clicar duas vezes não cria outro Pix")
    ok(json.loads(n.ver("/api/pedido")) == {"estado": "aberto"} and "esperando pagamento" in n.ver() and not abre(c["externalReference"]), "antes de pagar, o cupom não vale")
    ok(n.manda("/comprar/simular") == 303 and "O jogo é seu" in n.ver() and loja.bonito(c["externalReference"]) in n.texto, "simular paga e mostra o cupom")
    ok(json.loads(n.ver("/api/pedido"))["estado"] is None and "Pague R$" not in n.ver("/comprar"), "e a página para de esperar")
    ok(abre(c["externalReference"]), "o lançador aceita o cupom de teste")
    de_verdade(True)
    ok(not abre(c["externalReference"]) and "O jogo é seu" not in n.ver(), "na venda de verdade ele não vale mais")
    de_verdade(False)
    n, c = pix()
    ok(n.manda("/comprar/cancelar") == 303 and c.get("deleted") and "Gerar Pix" in n.ver("/comprar"), "dá para cancelar o Pix e escolher de novo")
    n, c = pix(n=n)
    c["status"] = "RECEIVED"
    ok(n.manda("/comprar/cancelar") == 303 and n.cab["location"] == "/baixar" and "O jogo é seu" in n.ver() and not c.get("deleted"), "se o pagamento chegou antes do cancelar, ele vale")


def venda():
    print("Venda de verdade")
    de_verdade(True)
    del os.environ["VENDEDOR"]
    n = Navegador()
    ok(n.manda("/comprar", **PAGA) == 400 and "ainda não abriu" in n.texto and "Comprar por" not in n.ver("/"), "sem os dados do vendedor, a loja não abre")
    de_verdade(True)
    del os.environ["PRECO_JOGO"]
    ok(not loja.aberta(), "nem antes de o dono rodar o comando novo")
    de_verdade(True)
    ok("Comprar por R$ 19,90" in n.ver("/"), "com tudo certo, abre")
    n, c = pix()
    k = c["externalReference"]
    ok("modo de teste" not in n.ver("/comprar") and n.manda("/comprar/simular") == 400 and not abre(k), "não dá para simular na venda de verdade")
    ok(aviso(c, senha="errada") == 401 and aviso(c, senha="") == 401 and aviso({**c, "status": "RECEIVED"}) == 200 and not abre(k), "aviso falso não libera nada: quem decide é a cobrança no Asaas")
    c["value"] = 0.01
    ok(recebe(c) == 200 and not abre(k), "valor menor não libera")
    c["value"] = 19.9
    ok(recebe(c) == 200 and abre(k) and "O jogo é seu" in n.ver(), "Pix recebido libera")
    ts = [threading.Thread(target=aviso, args=(c,)) for _ in range(5)]
    [x.start() for x in ts], [x.join() for x in ts]
    p = loja.pegar("PEDIDO#" + k)
    ok(p["estado"] == "pago" and "expira" not in p and "qr" not in p and "expira" not in loja.pegar("CHAVE#" + k), "aviso repetido não muda nada, e o cupom não vence")

    m = Navegador()
    ok("Digite o seu cupom" in m.ver() and "Baixar para Windows" not in m.texto, "outro navegador não vê a compra")
    ok(m.manda("/baixar/codigo", codigo="AAAA") == 400 and "16 letras" in m.texto and m.manda("/baixar/codigo", codigo="A" * 16) == 400 and "não vale" in m.texto, "código errado é recusado")
    ok(m.manda("/baixar/codigo", codigo=f" {loja.bonito(k).lower()} ") == 303 and "O jogo é seu" in m.ver(), "com o cupom, em minúsculas e com traços, ele abre")
    m.manda("/baixar/sair")
    ok("O jogo é seu" not in m.ver() and not m.sessao, "Sair esquece o cupom neste navegador")
    x, d = pix()
    ok(x.manda("/baixar/devolver", n=k, certeza="sim") == 400 and abre(k), "ninguém devolve a compra de outro")
    ok(n.manda("/baixar/devolver", n=k) == 400 and c["status"] == "RECEIVED", "devolver pede confirmação")
    ok(n.manda("/baixar/devolver", n=k, certeza="sim") == 303 and c["status"] == "REFUNDED" and not abre(k), "desistir devolve o dinheiro e desliga o cupom")
    ok("Dinheiro devolvido" in n.ver() and "O jogo é seu" not in n.texto, "e aparece na lista")
    recebe(d, "CONFIRMED")
    j = d["externalReference"]
    ok(abre(j), "cobrança confirmada também libera")
    recebe(d, "CHARGEBACK_REQUESTED")
    ok(not abre(j), "compra contestada desliga o cupom")
    recebe(d)
    ok(abre(j), "se a contestação for negada, ela volta")
    T[0] += 8 * loja.DIA
    ok("Desistir da compra" not in x.ver() and x.manda("/baixar/devolver", n=j, certeza="sim") == 400, "depois de 7 dias não dá para desistir pelo site")
    T[0] += 31 * loja.DIA
    ok("O jogo é seu" not in x.ver() and abre(j), "o navegador esquece em 30 dias, mas o cupom continua valendo")
    loja.tabela.put_item(Item={"pk": "PEDIDO#" + "V" * 16, "sk": "A", "jog": "a", "estado": "aberto", "cobranca": "pay_v", "teste": False})
    ok(aviso({"id": "pay_v", "externalReference": "V" * 16}) == 200, "aviso de um pedido de VIP antigo não quebra nada")


def presente():
    print("Presente")
    n, c = pix("presente")
    v = c["externalReference"]
    ok("O cupom do presente aparece" in n.ver("/comprar") and Navegador().manda("/baixar/codigo", codigo=v) == 400, "antes de pagar, o cupom não vale")
    recebe(c)
    ok("Cupom do presente" in n.ver() and loja.bonito(v) in n.texto and "O jogo é seu" not in n.texto and int(loja.pegar("VALE#" + v)["usos"]) == 0, "quem compra recebe o cupom para mandar, ainda sem uso")
    m = Navegador()
    ok(m.manda("/baixar/codigo", codigo=v) == 303 and "Cupom aceito" in m.ver("/baixar?aviso=cupom") and "O jogo é seu" in m.texto, "quem ganhou digita o cupom e baixa sem pagar")
    k = re.search(r'value="([A-Z0-9-]{19})"', m.texto)[1]
    ok(k == loja.bonito(v) and abre(k), "o código é o mesmo do começo ao fim, no site e no lançador")
    ok("já foi usado" in n.ver() and Navegador().manda("/baixar/codigo", codigo=v) == 303, "quem deu vê que foi usado, e quem ganhou instala de novo em outro lugar")
    ok("As suas compras" not in m.ver(), "quem ganhou não vê a compra")
    ok("Desistir da compra" not in m.ver() and m.manda("/baixar/devolver", n=v, certeza="sim") == 400, "quem ganhou não pede o dinheiro")
    ok(n.manda("/baixar/devolver", n=v, certeza="sim") == 303 and not abre(k) and "O jogo é seu" not in m.ver(), "se quem deu desiste, o cupom do presente deixa de valer")
    n, c = pix("presente")
    recebe(c)
    r = []
    ts = [threading.Thread(target=lambda: r.append(Navegador().manda("/baixar/codigo", codigo=c["externalReference"]))) for _ in range(6)]
    [x.start() for x in ts], [x.join() for x in ts]
    ok(r.count(303) == 6 and int(loja.pegar("VALE#" + c["externalReference"])["usos"]) == 1 and abre(c["externalReference"]), "seis pedidos ao mesmo tempo não atrapalham o cupom")
    # o caminho dos testadores, para quando o dono do jogo criar os cupons
    loja.tabela.put_item(Item={"pk": "VALE#" + "T" * 16, "sk": "A", "usos": 0, "limite": 2, "ate": int(T[0]) + 60})
    a, b, d = Navegador(), Navegador(), Navegador()
    de = lambda i: Navegador().pedir("POST", "/api/baixar", json.dumps({"chave": "T" * 16, "semente": str(i) * 32}), origem="")
    ok([x.manda("/baixar/codigo", codigo="T" * 16) for x in (a, b, d)] == [303] * 3 and [de(i) for i in (1, 2, 3, 1)] == [200, 200, 403, 200] and "O jogo é seu" in b.ver(), "um cupom de graça serve para várias pessoas, até o limite")
    ok(Navegador().manda("/baixar/codigo", codigo="T" * 16) == 400, "depois do limite, o site avisa")


def problemas():
    print("Quando algo falha")
    n = Navegador()
    antes = len(banco_asaas.cobrancas)
    banco_asaas.falhar["/customers"] = (400, "O CPF informado é <inválido>.")
    ok(n.manda("/comprar", **{**PAGA, "tipo": "presente"}) == 400 and "O CPF informado é &lt;inválido&gt;." in n.texto and 'value="Maria da Silva"' in n.texto and 'value="presente" checked' in n.texto, "o motivo do Asaas aparece, sem virar código, e o que foi digitado não se perde")
    banco_asaas.falhar = {"/customers": (500, "")}
    ok(n.manda("/comprar", **PAGA) == 400 and "Nada foi cobrado" in n.texto and len(banco_asaas.cobrancas) == antes, "Asaas fora do ar")
    banco_asaas.falhar.clear()
    n, c = pix()
    c["status"] = "RECEIVED"
    banco_asaas.falhar["/payments/"] = (503, "")
    ok(aviso(c) == 500 and not abre(c["externalReference"]), "se não der para conferir, o Asaas é avisado para tentar de novo")
    ok(json.loads(n.ver("/api/pedido"))["estado"] == "aberto" and n.manda("/comprar/cancelar") == 400, "e a página continua esperando")
    banco_asaas.falhar.clear()
    T[0] += 16
    ok(json.loads(n.ver("/api/pedido"))["estado"] == "pago" and abre(c["externalReference"]), "sem nenhum aviso, a página descobre o pagamento sozinha")
    banco_asaas.falhar["/refund"] = (400, "Saldo insuficiente")
    ok(n.manda("/baixar/devolver", n=c["externalReference"], certeza="sim") == 400 and "oi@exemplo.com" in n.texto and abre(c["externalReference"]), "sem saldo para devolver, a pessoa recebe o contato e não perde o cupom")
    banco_asaas.falhar.clear()
    r = [Navegador().pedir("POST", "/comprar", PAGA, ip="9.9.9.9") for _ in range(loja.PEDIDOS_POR_DIA + 1)]
    ok(r[-2:] == [303, 400] and Navegador().pedir("POST", "/comprar", PAGA, ip="8.8.8.8") == 303, f"do mesmo lugar, no máximo {loja.PEDIDOS_POR_DIA} pedidos por dia")
    T[0] += loja.DIA
    ok(Navegador().pedir("POST", "/comprar", PAGA, ip="9.9.9.9") == 303, "no dia seguinte volta")
    ok(Navegador().pedir("POST", "/asaas/aviso", "{torto", {"asaas-access-token": "senha-do-aviso-de-teste"}) == 200 and aviso({"id": "pay_x", "externalReference": "nada"}) == 200, "aviso que não é nosso é ignorado")
    loja._segredos["aviso"] = ""
    ok(aviso(c, senha="") == 401, "sem senha configurada, nenhum aviso passa")
    loja._segredos["aviso"] = "senha-do-aviso-de-teste"


def baixar():
    print("Downloads")
    os.environ["ARQUIVOS"] = pasta = os.path.join(os.environ.get("TMPDIR", "/tmp"), f"whey_{os.getpid()}")
    os.makedirs(pasta + "/versoes/9.9.9")
    x = {"arquivo": "versoes/9.9.9/L.zip", "nome": "L.zip", "tamanho": 38_000_000, "sha256": "ab" * 32}
    y = {"arquivo": "versoes/9.9.9/J.pck", "nome": "J.pck", "tamanho": 3_000_000, "sha256": "cd" * 32}
    for a in (x, y):
        with open(pasta + "/" + a["arquivo"], "wb") as f:
            f.write(b"vaca")
    antes = dict(app.VERSAO), dict(app.ARQUIVOS)
    ok("casca" in antes[0] or Navegador().pedir("GET", "/lancador.pck") == 404, "sem o arquivo do lançador, o endereço dele não existe")
    app.VERSAO.clear()
    app.VERSAO.update(versao="9.9.9", lancador={"windows": x, "linux": x, "outro": x}, jogo=y)
    app.ARQUIVOS.clear()
    app.ARQUIVOS.update({x["arquivo"]: x, y["arquivo"]: y})
    app.VERSAO["casca"] = {"arquivo": "versoes/9.9.9/Lancador.pck", "nome": "Lancador.pck", "tamanho": 4, "sha256": "ef" * 32, "versao": 9, "motor": "4.7"}
    with open(pasta + "/versoes/9.9.9/Lancador.pck", "wb") as f:
        f.write(b"casca")
    s = Navegador()
    ok(s.pedir("GET", "/lancador.pck") == 302 and s.pedir("GET", s.cab["location"]) == 200 and "casca" in s.texto, "o lançador se atualiza sem conta e sem cupom")
    ok(json.loads(s.ver("/versao.json"))["casca"]["versao"] == 9, "e sabe pelo site qual é a versão dele")
    ok(s.pedir("GET", "/baixar/windows") == 303 and s.cab["location"] == "/baixar" and "Baixar para Windows" not in s.ver(), "sem cupom não há download")
    ok(all(s.pedir("GET", "/arquivo/" + a) == 404 for a in (x["arquivo"], y["arquivo"], "../app.py", "")), "nem pelo endereço direto do arquivo")
    lanca = lambda chave, arq=x["arquivo"]: (s.pedir("POST", "/api/baixar", json.dumps({"chave": chave, "arquivo": arq}), origem=""), json.loads(s.texto))
    ok(lanca("A" * 16)[0] == 403 and lanca("A" * 16)[1]["chave"] is False and lanca(None)[0] == 403 and s.pedir("POST", "/api/baixar", "[1", origem="") == 400 and s.pedir("POST", "/api/baixar", "[1]", origem="") == 400, "nem pelo lançador")
    varios = "C" * 16
    loja.tabela.put_item(Item={"pk": "VALE#" + varios, "sk": "A", "usos": 0, "limite": 2, "criado": 1})
    cupom = lambda semente, cod=varios, arq=y["arquivo"]: (s.pedir("POST", "/api/baixar", json.dumps({"chave": cod, "arquivo": arq, "semente": semente}), origem=""), json.loads(s.texto))
    usos = lambda cod=varios: int(loja.pegar("VALE#" + cod)["usos"])
    m = Navegador()
    ok(m.manda("/baixar/codigo", codigo=varios) == 303 and loja.bonito(varios) in m.ver() and m.pedir("GET", "/baixar/windows") == 302 and usos() == 0, "cupom de várias pessoas: o site mostra o próprio cupom, entrega o instalador e não gasta o uso")
    ok(cupom("s" * 32)[0] == 200 and usos() == 1 and cupom("s" * 32)[0] == 200 and usos() == 1, "o primeiro computador gasta um uso, e só um")
    ok(cupom("t" * 32, arq="versoes/9.9.9/outro")[0] == 409 and usos() == 2 and cupom("t" * 32)[0] == 200 and usos() == 2, "se o arquivo falha, o uso não se perde")
    e, d = cupom("u" * 32)
    ok(e == 403 and d["chave"] is False and "já foi usado" in d["erro"] and usos() == 2 and cupom("s" * 32)[0] == 200, "o terceiro não entra, e os dois primeiros continuam")
    um = "D" * 16
    loja.tabela.put_item(Item={"pk": "VALE#" + um, "sk": "A", "usos": 0, "limite": 1, "criado": 1})
    ok(lanca(um, y["arquivo"])[0] == 200 and usos(um) == 1 and lanca(um, y["arquivo"])[0] == 200, "cupom de uma pessoa abre direto no jogo, mesmo no antigo, e continua valendo")
    m = Navegador()
    ok(m.manda("/baixar/codigo", codigo=um) == 303 and loja.bonito(um) in m.ver(), "e o mesmo código serve no site")
    gasto = "E" * 16
    loja.tabela.put_item(Item={"pk": "VALE#" + gasto, "sk": "A", "usos": 1, "limite": 1, "criado": 1})
    ok(lanca(gasto, y["arquivo"])[0] == 200, "cupom já trocado por chave no site antigo volta a valer")
    n, c = pix()
    k = c["externalReference"]
    ok(n.pedir("GET", "/baixar/windows") == 303 and lanca(k)[0] == 403, "com o Pix esperando, também não")
    recebe(c)
    ok("Windows 38 MB" in n.ver() and "9.9.9" in n.texto and "abab" in n.texto, "depois de pagar, a página mostra os botões, a versão e a conferência")
    ok(n.pedir("GET", "/baixar/windows") == 302 and n.pedir("GET", n.cab["location"]) == 200 and n.bruto == b"vaca" and "L.zip" in n.cab["content-disposition"], "o botão entrega o arquivo")
    ok("Baixar para Ubuntu" in n.ver() and n.pedir("GET", "/baixar/outro") == 302 and s.pedir("GET", "/baixar/outro") == 303, "outro Linux também baixa, e só com o cupom")
    e, d = lanca(k)
    ok(e == 200 and d["url"].startswith("https://site.exemplo/arquivo/") and s.pedir("GET", d["url"][20:]) == 200 and s.bruto == b"vaca", "o lançador também recebe")
    ok(lanca(k, "versoes/9.9.9/outro")[0] == 409 and lanca(k, "../app.py")[0] == 409, "só os arquivos desta versão")
    os.environ["BALDE"] = "balde-do-jogo"
    ok(n.pedir("GET", "/baixar/linux") == 302 and n.cab["location"].startswith("https://balde-do-jogo.s3.") and "X-Amz-Expires=300" in n.cab["location"], "na AWS, um endereço que vale 5 minutos")
    os.environ["BAIXAR_POR_DIA"] = "6"
    ok(lanca(k)[0] == 200 and lanca(k)[0] == 409 and "tente de novo amanhã" in s.texto and lanca(k, y["arquivo"])[0] == 200, "o limite do dia segura a conta, sem travar as atualizações pequenas")
    del os.environ["BAIXAR_POR_DIA"]
    T[0] += loja.DIA
    r = [lanca(k)[0] for _ in range(loja.BAIXAR_POR_CHAVE)]
    ok(r[0] == 200 and r[-1] == 409 and "muitas vezes" in s.texto and n.pedir("GET", "/baixar/linux") == 409, "um cupom espalhado para de baixar")
    T[0] += 32 * loja.DIA
    ok(lanca(k)[0] == 200, "no mês seguinte volta")
    recebe(c, "REFUNDED")
    ok(lanca(k)[0] == 403, "devolvida, não baixa mais")
    de_verdade(False)
    n, c = pix()
    n.manda("/comprar/simular")
    ok(n.pedir("GET", "/baixar/windows") == 409 and "só um teste" in n.texto and lanca(c["externalReference"])[0] == 409, "compra de teste não libera o arquivo")
    del os.environ["BALDE"]
    app.VERSAO.clear(), app.VERSAO.update(antes[0]), app.ARQUIVOS.clear(), app.ARQUIVOS.update(antes[1])


def cofre():
    print("Cofre da AWS")
    import boto3
    c, velho = boto3.client("ssm"), dict(loja._segredos)
    os.environ["COFRE"] = "/whey-site"
    loja._segredos["t"] = -1e9
    ok(not loja.aberta(), "cofre vazio: loja fechada")
    c.put_parameter(Name="/whey-site/asaas", Value="$aact_hmlg_nova\n", Type="SecureString")
    c.put_parameter(Name="/whey-site/aviso", Value="outra", Type="SecureString")
    T[0] += 301
    ok(loja.em_teste() and loja.segredos()["asaas"] == "$aact_hmlg_nova" and loja.segredos()["aviso"] == "outra", "chave nova vale em até 5 minutos, sem publicar de novo")
    del os.environ["COFRE"]
    loja._segredos.update(velho)


def ligar():
    print("Ligação com o Asaas e com o jogo")
    f = lambda **k: app.evento({"tarefa": "configurar", "url": SITE, **k})
    banco_asaas.avisos.clear()
    ok(f() == {"loja": "sem e-mail"} and f(email="dono@exemplo.com") == {"loja": "teste"}, "cria os avisos")
    a = list(banco_asaas.avisos.values())
    ok(len(a) == 1 and a[0]["url"] == SITE + "/asaas/aviso" and len(a[0]["authToken"]) > 10 and "PAYMENT_RECEIVED" in a[0]["events"], "no endereço certo, com senha")
    ok(f() == {"loja": "teste"} and len(banco_asaas.avisos) == 1, "rodar de novo só atualiza")
    loja._segredos["asaas"] = "$aact_hmlg_errada"
    ok(f()["loja"] == "erro", "chave errada é avisada")
    loja._segredos["asaas"] = ""
    ok(f() == {"loja": "sem chave"} and "ainda não abriu" in Navegador().ver("/comprar"), "sem chave, o site abre e a loja espera")
    loja._segredos["asaas"] = banco_asaas.CHAVE
    ok(jogo.site()["site"] == SITE, "o jogo já sabe o endereço do site")
    app.VERSAO, antes = {**app.VERSAO, "versao": "9.9.9"}, app.VERSAO
    ok(app.evento({"tarefa": "exigir"}) == {"exige": "9.9.9"} and jogo.site() == {"site": SITE, "versao": "9.9.9", "ausente": True, "sem_manutencao": True, "passos": True, "modos": True}, "publicada a versão nova, o servidor passa a pedir ela")
    f()
    ok(jogo.site()["versao"] == "9.9.9", "rodar o comando de novo mantém")
    ok(Navegador().pedir("POST", "/", json.dumps({"tarefa": "exigir"})) == 404, "pela internet ninguém exige nada")
    app.VERSAO = antes
    f()
    ok(Navegador().pedir("POST", "/", json.dumps({"tarefa": "configurar", "url": "https://mau"})) == 404 and jogo.site()["site"] == SITE, "pela internet ninguém muda isso")


def vigia():
    print("O vigia, que publica depois de cada push")
    import datetime
    import textwrap
    import types
    m = open(os.path.join(local.AQUI, "modelo.yaml"), encoding="utf-8").read()
    fonte = textwrap.dedent(m.split("  Vigia:\n")[1].split("ZipFile: |\n")[1].split("  VigiaRelogio:")[0])
    a, b = "a" * 40, "b" * 40
    mundo = {"commit": a, "jogo": "1.0.1", "site": "3", "no_ar": {"versao": "1.0.0", "site": "3"}, "montagens": []}
    lidos = []

    class Fabrica:
        def list_builds_for_project(s, projectName, sortOrder):
            return {"ids": [str(i) for i in range(len(mundo["montagens"]))][::-1]}

        def batch_get_builds(s, ids):
            return {"builds": [mundo["montagens"][int(i)] for i in ids]}

        def start_build(s, projectName, environmentVariablesOverride):
            mundo["montagens"].append({"buildStatus": "IN_PROGRESS", "startTime": datetime.datetime.now(datetime.timezone.utc), "environment": {"environmentVariables": environmentVariablesOverride}})

    def ler(url):
        lidos.append(url)
        if "info/refs" in url:
            return f"001e# service=git-upload-pack\n0000015a{b} HEAD\0multi_ack\n003f{b} refs/heads/mainha\n003d{mundo['commit']} refs/heads/main\n0000"
        if url.endswith("project.godot"):
            return f'[application]\nconfig/version="{mundo["jogo"]}"\n'
        return mundo["site"] + "\n" if url.endswith("versao.txt") else json.dumps(mundo["no_ar"])

    antes = dict(os.environ)
    os.environ.update(CODIGO="dono/jogo", FABRICA="fabrica", SITE=SITE)
    v = types.ModuleType("vigia")
    exec(fonte, v.__dict__)
    v.ler, v.boto3 = ler, types.SimpleNamespace(client=lambda n: Fabrica())
    f = lambda: v.vigiar({}, None)
    n = lambda: len(mundo["montagens"])
    ok(f() == "publicando" and n() == 1, "versão nova no GitHub começa a montar")
    ok(mundo["montagens"][0]["environment"]["environmentVariables"][0]["value"] == a and any(f"/{a}/project.godot" in u for u in lidos), "monta exatamente o commit que ele viu")
    ok(f() == "montando" and n() == 1, "no minuto seguinte não começa outra")
    mundo["montagens"][0]["buildStatus"] = "SUCCEEDED"
    mundo["no_ar"]["versao"] = "1.0.1"
    ok(f() == "igual" and n() == 1, "publicada, ele para")
    mundo.update(commit=b)
    ok(f() == "igual" and n() == 1, "commit sem versão nova não publica")
    mundo["site"] = "4"
    ok(f() == "publicando" and n() == 2, "mudança só do site também publica")
    mundo["montagens"][1]["buildStatus"] = "FAILED"
    ok([f() for _ in range(5)] == ["falhou ha pouco"] * 5 and n() == 2, "montagem que falhou não se repete a cada minuto")
    mundo["montagens"][1]["startTime"] -= datetime.timedelta(hours=7)
    ok(f() == "publicando" and n() == 3, "depois de 6 horas tenta de novo")
    mundo["montagens"][2]["buildStatus"] = "FAILED"
    mundo["commit"] = a
    ok(f() == "publicando" and n() == 4, "um commit novo publica na hora, mesmo depois de uma falha")
    p = m.split("PolicyName: so-ligar-a-fabrica")[1].split("  Vigia:")[0]
    ok(set(re.findall(r"codebuild:(\w+)", p)) == {"StartBuild", "ListBuildsForProject", "BatchGetBuilds"} and "rate(1 minute)" in m and "tar.gz/$COMMIT" in m, "pode só o que usa, e roda a cada minuto")
    ok(len(fonte.encode()) < 4096, "cabe no modelo da AWS")
    os.environ.clear()
    os.environ.update(antes)


def permissoes():
    print("Permissões na AWS")
    m = open(os.path.join(local.AQUI, "modelo.yaml"), encoding="utf-8").read().split("PolicyName: so-o-que-o-site-usa")[1].split("  Pagina:")[0]
    deixa = set(re.findall(r"dynamodb:(\w+Item)", m))
    onde = set(re.findall(r"(\w+#\*|SITE)", m.split("LeadingKeys")[1].split("]")[0]))
    print("   ", sorted(USOU))
    ok("ses:" not in m, "o site não envia e-mail")
    docker = open(os.path.join(local.AQUI, "Dockerfile"), encoding="utf-8").read()
    vao = re.search(r"^COPY (.+) \./$", docker, re.M)[1].replace("*", "").split() + ["estatico"]
    deixados = open(os.path.join(local.AQUI, ".dockerignore"), encoding="utf-8").read().split()
    ok(all(f in vao for f in ("app.py", "loja.py", "conta.py", "paginas.py")) and deixados[0] == "*" and {"!" + f for f in vao} == set(deixados[1:]), "a imagem leva todos os arquivos do site, e o Docker enxerga cada um")
    ok(USOU and {a for a, _ in USOU} <= deixa and {b for _, b in USOU} <= onde, "tudo o que o site faz no banco está permitido")


def contas():
    print("Contas")
    n = Navegador()
    conta.LIGADA = False
    ok(all(n.pedir("GET", c) == 404 for c in app.CONTAS) and n.manda("/entrar", usuario="ana") == 404 and "/conta" not in n.ver("/") and "/conta" not in n.ver("/privacidade"), "com a conta desligada, ela não existe no site")
    ok(n.pedir("POST", "/api/entrar", "{}", origem="") in (403, 404) and json.loads(n.ver("/versao.json"))["login"] is False, "nem para o lançador")
    conta.LIGADA = True
    ok(json.loads(n.ver("/versao.json"))["login"] is True and "contas" not in json.loads(n.texto), "ligada, só o lançador novo oferece a conta: o antigo pediria um código que não existe mais")
    SENHA = "vaca-malhada-7"
    codigos = {}

    def pede(n, usuario, criar=False, ip=None, senha=SENHA, **k):
        r = n.pedir("POST", "/criar-conta" if criar else "/entrar", {"usuario": usuario, "senha": senha, **({"aceito": "sim"} if criar else {}), **k}, ip=ip or os.urandom(4).hex())
        m = re.search(r"CONTA(-[A-Z0-9]{4}){4}", n.texto)
        if r == 200 and m:
            codigos[usuario] = m[0]
        return r

    def entra(usuario, criar=False, n=None, **k):
        n = n or Navegador()
        assert pede(n, usuario, criar, **k) == (200 if criar else 303), n.texto
        return n

    banco = lambda pk: loja.pegar(pk)
    sem_conta = lambda: not any(i["pk"].startswith(("CONTA#", "EMAIL#")) for i in loja.tabela.scan()["Items"])
    a = Navegador()
    ok(a.pedir("GET", "/conta") == 303 and a.cab["location"] == "/entrar" and a.pedir("GET", "/entrar") == a.pedir("GET", "/criar-conta") == a.pedir("GET", "/entrar/senha") == 200, "sem entrar, a conta leva à entrada")
    ok(pede(a, "ana", True, aceito="") == 400 and sem_conta(), "sem aceitar os termos, nada é criado")
    ok(all(pede(a, r, True) == 400 for r in ("", "an", "ana@exemplo.com", "a na", "aná", "-ana", "a" * 21, "<b>ana</b>", "an\r\na")) and sem_conta(), "nome de usuário torto não passa")
    ok(all(pede(a, "ana", True, senha=r) == 400 for r in ("", "curta12", "12345678", "Senha123", "aaaaaaaaaa", "minha-ANA-7", "x" * 101)) and sem_conta() and "CONTA-" not in a.texto, "senha curta, comum ou com o nome não passa")
    ok('type="password"' in a.ver("/criar-conta") and a.pedir("POST", "/criar-conta", {"usuario": "ana", "senha": SENHA, "aceito": "sim"}, origem="https://mal.exemplo") == 403 and sem_conta(), "outro site não cria conta")
    velha = a.sessao
    ok(pede(a, "  Ana ", True, volta="/comprar") == 200 and "Guarde este código" in a.texto and 'href="/comprar">Já guardei' in a.texto, "o cadastro mostra o código de recuperação e volta para onde a pessoa estava")
    codigos["ana"] = codigos.pop("  Ana ")
    ok("HttpOnly" in a.biscoito and "Secure" in a.biscoito and a.sessao != velha and a.pedir("GET", "/conta") == 200 and "<b>ana</b>" in a.texto and codigos["ana"] not in a.texto, "já entra na conta, e o código não aparece de novo")
    tudo = str(loja.tabela.scan()["Items"])
    ok(SENHA not in tudo and codigos["ana"] not in tudo and codigos["ana"][6:].replace("-", "") not in tudo, "o banco não guarda a senha nem o código às claras")
    b = Navegador()
    ok(pede(b, "ANA", True, senha="outra-senha-9") == 400 and "já existe" in b.texto and pede(b, "ana") == 303 and b.pedir("GET", "/conta") == 200, "o mesmo nome não se cadastra duas vezes, e quem já existe continua com a sua senha")
    x, y = Navegador(), Navegador()
    ok(pede(x, "ana", senha="errada-mesmo") == 400 and pede(y, "ninguem") == 400 and x.texto == y.texto.replace('value="ninguem"', 'value="ana"') and "errada-mesmo" not in x.texto and x.pedir("GET", "/conta") == 303, "senha errada e usuário que não existe recebem a mesma resposta")
    vezes, certa = [], conta._embaralhar
    conta._embaralhar = lambda *k: vezes.append(1) or certa(*k)
    pede(y, "ninguem")
    pede(y, "ana", senha="errada-mesmo")
    conta._embaralhar = certa
    ok(len(vezes) == 2, "e o site faz a mesma conta nos dois casos, para o tempo não contar quem existe")
    ok(pede(Navegador(), "ana", volta="https://mal.exemplo") == 303 and (lambda n: (pede(n, "ana", volta="//mal.exemplo"), n.cab["location"])[1])(Navegador()) == "/conta", "a volta nunca leva para outro site")
    ok(pede(Navegador(), "zoe", True, senha="cafe\u0301-da-manha") == 200 and pede(Navegador(), "zoe", senha="caf\u00e9-da-manha") == 303, "acento digitado de outro jeito é a mesma senha")

    # esqueci a senha
    muda = lambda n, usuario, codigo, senha, ip=None: n.pedir("POST", "/entrar/senha", {"usuario": usuario, "codigo": codigo, "senha": senha}, ip=ip or os.urandom(4).hex())
    T[0] += 7200
    n = Navegador()
    ok(muda(n, "ana", "CONTA-" + "-".join(["2222"] * 4), "senha-nova-1") == 400 and muda(n, "ninguem", codigos["ana"], "senha-nova-1") == 400 and muda(n, "ana", "", "senha-nova-1") == 400 and muda(n, "ana", codigos["ana"], "curta") == 400 and pede(Navegador(), "ana") == 303, "código errado ou senha nova ruim não mudam nada")
    ok(muda(n, " Ana", codigos["ana"].lower().replace("-", " "), "senha-nova-1") == 200 and n.pedir("GET", "/conta") == 200 and a.pedir("GET", "/conta") == 303 and pede(Navegador(), "ana") == 400 and pede(Navegador(), "ana", senha="senha-nova-1") == 303, "o certo troca a senha, entra e derruba quem estava dentro")
    muda(m := Navegador(), "ana", codigos["ana"], "senha-nova-2")
    ok("não está certo" in m.texto, "o código só serve uma vez")
    ok(n.manda("/conta/senha", atual="errada-mesmo", senha=SENHA) == 400 and n.manda("/conta/senha", atual="senha-nova-1", senha="12345678") == 400 and n.pedir("GET", "/conta") == 200, "trocar a senha pede a atual e recusa a fácil")
    m = entra("ana", senha="senha-nova-1")
    ok(n.manda("/conta/senha", atual="senha-nova-1", senha=SENHA) == 200 and "CONTA-" in n.texto and n.pedir("GET", "/conta") == 200 and m.pedir("GET", "/conta") == 303, "trocada, os outros navegadores saem e este continua")
    ok(Navegador().pedir("POST", "/conta/senha", {"atual": SENHA, "senha": "senha-nova-3"}) == 303 and pede(Navegador(), "ana") == 303, "sem entrar, ninguém troca a senha")

    T[0] += 7200
    ok([pede(Navegador(), "ana", senha="chute-%d-x" % i) for i in range(20)] == [400] * 20 and (lambda n: (pede(n, "ana"), n.texto)[1])(Navegador()).count("muitas tentativas") == 1, "são 20 tentativas por hora na mesma conta: depois, nem a senha certa entra")
    ok(n.pedir("GET", "/conta") == 200, "quem já estava dentro não é afetado")
    T[0] += 7200
    ok([pede(Navegador(), f"p{i}", ip="9.9.9.9") for i in range(32)] == [400] * 32 and "muitas tentativas" in (lambda n: (pede(n, "ana", ip="9.9.9.9"), n.texto)[1])(Navegador()) and pede(Navegador(), "ana", ip="8.8.8.8") == 303, "e 30 do mesmo lugar")
    ok([pede(Navegador(), f"casa{i}", True, ip="7.7.7.7") for i in range(12)] == [200] * 10 + [400] * 2, "são 10 cadastros por hora do mesmo lugar")
    teto, conta.NO_DIA = conta.NO_DIA, 0
    ok(pede(Navegador(), "zilda", True) == 400 and "amanhã" in (lambda n: (pede(n, "zilda", True), n.texto)[1])(Navegador()), "e há um teto por dia no site inteiro")
    conta.NO_DIA = teto
    T[0] += 7200

    # compra dentro da conta
    ok("Criar conta" in Navegador().ver("/comprar") and Navegador().pedir("POST", "/comprar", PAGA) == 400, "sem conta, a compra pede para entrar")
    a, c = pix(n=entra("ana"))
    ok(recebe(c) == 200 and "O jogo é seu" in a.ver(), "a compra feita na conta libera o jogo")
    cupom = c["externalReference"]
    numero = banco("EMAIL#" + loja._resumo("ana"))["conta"]
    ok(banco("CHAVE#" + cupom)["conta"] == numero, "o cupom nasce ligado à conta")
    outro = entra("ana")
    ok(loja.bonito(cupom) in outro.ver() and "As suas compras" in outro.texto and "guardado" in outro.ver("/conta"), "em outro navegador, a mesma conta mostra a compra e o cupom")
    ok(abre(cupom), "e o cupom continua abrindo o lançador")
    bia = entra("bia", True)
    ok(bia.manda("/baixar/codigo", codigo=cupom) == 400 and "outra conta" in bia.texto and loja.bonito(cupom) not in bia.ver(), "o cupom de uma conta não entra em outra")
    ok("<b>ana</b>" not in bia.ver("/conta") and cupom not in bia.ver("/conta/dados"), "uma conta não vê nada da outra")
    ok(bia.manda("/baixar/devolver", n=cupom, certeza="sim") == 400 and c["status"] == "RECEIVED", "nem devolve a compra dela")

    # quem já tinha comprado sem conta
    conta.LIGADA = False
    d, c2 = pix()
    e_, c3 = pix()
    recebe(c2)
    conta.LIGADA = True
    ok(d.pedir("GET", "/entrar") == 200 and loja.bonito(c2["externalReference"]) in entra("davi", True, d).ver(), "a compra feita antes de existir conta entra nela no cadastro")
    ok("Pix copia e cola" in e_.ver("/comprar"), "quem tem um Pix aberto termina de pagar sem conta")
    entra("eva", True, e_)
    recebe(c3)
    ok("O jogo é seu" in e_.ver() and "conta" in banco("CHAVE#" + c3["externalReference"]), "e se entrar no meio, o cupom nasce na conta")
    z = Navegador()
    loja.tabela.put_item(Item={"pk": "CHAVE#" + "Z" * 16, "sk": "A", "criado": 1})
    z.manda("/baixar/codigo", codigo="Z" * 16)
    y = Navegador()
    y.manda("/baixar/codigo", codigo="Z" * 16)
    ok("Z" * 4 in entra("zeca", True, z).ver() and "O jogo é seu" not in entra("yuri", True, y).ver(), "o mesmo cupom em dois navegadores fica só com a primeira conta")

    # sair, dados e apagar
    m = json.loads(outro.ver("/conta/dados"))
    ok(m["usuario"] == "ana" and m["cupons"] == [loja.bonito(cupom)] and len(m["compras"]) == 1 and "attachment" in outro.cab["content-disposition"], "a pessoa baixa os dados dela")
    ok(outro.manda("/conta/sair") == 303 and outro.pedir("GET", "/conta") == 303 and a.pedir("GET", "/conta") == 200, "sair vale só para aquele navegador")
    outro = entra("ana")
    ok(outro.manda("/conta/sair-de-todos") == 303 and a.pedir("GET", "/conta") == 303 and "O jogo é seu" not in a.ver() and entra("ana").pedir("GET", "/conta") == 200, "sair de todos derruba os outros, e dá para entrar de novo")
    T[0] += 7200
    a = entra("ana")
    ok(a.pedir("POST", "/conta/apagar", {"certeza": "sim"}, origem="https://mal.exemplo") == 403 and a.manda("/conta/apagar") == 400 and a.pedir("GET", "/conta") == 200, "outro site não apaga a conta, e é preciso confirmar")
    ok(a.manda("/conta/apagar", certeza="sim") == 303 and not banco("CONTA#" + numero) and not banco("EMAIL#" + loja._resumo("ana")) and a.pedir("GET", "/conta") == 303, "apagar some com a conta e o nome de usuário")
    ok("conta" not in banco("CHAVE#" + cupom) and "conta" not in banco("PEDIDO#" + cupom) and abre(cupom) and bia.manda("/baixar/codigo", codigo=cupom) == 303, "o cupom continua valendo e fica livre para outra conta")
    tudo = loja.tabela.scan()["Items"]
    ok(not any(i.get("email") == "ana" or i.get("conta") == numero for i in tudo if not i["pk"].startswith("SESSAO#")), "e nada dela sobra em outro lugar")
    ok(pede(Navegador(), "ana", True, senha="outra-pessoa-5") == 200 and "O jogo é seu" not in entra("ana", senha="outra-pessoa-5").ver(), "o nome fica livre, e quem o pega começa do zero")

    # o lançador
    T[0] += 7200
    conta.no_jogo = lambda rota, corpo: json.loads(jogo.handler({"requestContext": {"http": {"method": "POST", "sourceIp": "1.1.1.1"}}, "rawPath": rota, "body": json.dumps(corpo)})["body"])

    def fala(rota, **k):
        n = Navegador()
        return n.pedir("POST", rota, json.dumps(k), origem="", ip=os.urandom(4).hex()), json.loads(n.texto)

    def lancador_entra(usuario, computador="PC da sala"):
        return fala("/api/entrar", usuario=usuario, senha=SENHA, computador=computador)[1]["acesso"]

    lia, c = pix(n=entra("lia", True))
    recebe(c)
    cupom = c["externalReference"]
    ok(fala("/api/entrar", usuario="lia", senha="errada-mesmo")[0] == fala("/api/entrar", usuario="ninguem", senha=SENHA)[0] == 400 and fala("/api/entrar", usuario="lia", senha="errada-mesmo") == fala("/api/entrar", usuario="ninguem", senha=SENHA), "no lançador, senha errada não entra, e ele não diz se o usuário existe")
    ok([fala("/api/entrar", **k)[0] for k in ({}, {"usuario": "lia"}, {"usuario": 5, "senha": 5}, {"usuario": ["lia"], "senha": None}, {"email": "lia"})] == [400] * 5, "pedido torto é recusado")
    s, d = fala("/api/entrar", usuario=" Lia", senha=SENHA, computador="PC <b>da</b> sala")
    acesso = d["acesso"]
    ok(s == 200 and re.fullmatch(r"[0-9a-f]{64}", acesso) and d["usuario"] == "lia", "a certa entra")
    ok(acesso not in str(loja.tabela.scan()["Items"]), "o banco não guarda o acesso às claras")
    ok(fala("/api/conta", acesso=acesso) == (200, {"usuario": "lia", "jogo": True}) and fala("/api/conta", acesso="0" * 64)[0] == 401 and fala("/api/conta", acesso=5)[0] == 401, "o lançador sabe se a conta tem o jogo")
    s, d = fala("/api/baixar", acesso=acesso)
    ok(s == 200 and d == {"chave": True, "acesso": True}, "com a conta, baixa sem cupom")
    ok("PC b da b sala" in lia.ver("/conta") and "<b>da</b>" not in lia.texto, "o computador aparece em Minha conta")
    sem = lancador_entra((entra("sem", True), "sem")[1])
    s, d = fala("/api/baixar", acesso=sem)
    ok(s == 403 and d["acesso"] and "ainda não tem o jogo" in d["erro"], "conta sem o jogo não baixa")
    ok(fala("/api/baixar", acesso=sem, chave=cupom)[0] == 200 and fala("/api/conta", acesso=sem)[1]["jogo"] is False, "o cupom de outra conta ainda baixa, mas não muda de dono")
    loja.tabela.put_item(Item={"pk": "CHAVE#" + "W" * 16, "sk": "A", "criado": 1})
    ok(fala("/api/conta", acesso=sem, chave="W" * 16)[1]["jogo"] and fala("/api/baixar", acesso=sem)[0] == 200, "o cupom que o computador já usava entra na conta")
    s, d = fala("/api/baixar", acesso="0" * 64)
    ok(s == 403 and d["acesso"] is False and fala("/api/baixar", acesso="0" * 64, chave=cupom) == (200, {"chave": True, "acesso": False}), "sem acesso que valha, só o cupom baixa, e o lançador fica sabendo")
    r = loja._resumo(acesso)
    bia.manda("/conta/desconectar", n=r)
    ok(fala("/api/conta", acesso=acesso)[0] == 200, "uma conta não desconecta o computador de outra")
    ok(lia.manda("/conta/desconectar", n=r) == 303 and fala("/api/conta", acesso=acesso)[0] == 401 and not banco("ACESSO#" + r) and "PC b da b" not in lia.ver("/conta"), "desconectar em Minha conta corta o computador")
    acesso = lancador_entra("lia")
    ok(lia.manda("/conta/senha", atual=SENHA, senha="lia-nao") == 400 and lia.manda("/conta/senha", atual=SENHA, senha="outra-vaca-8") == 200 and fala("/api/conta", acesso=acesso)[0] == 200, "trocar a senha não tira o computador da conta")
    muda(lia, "lia", re.search(r"CONTA(-[A-Z0-9]{4}){4}", lia.texto)[0], SENHA)
    ok(fala("/api/conta", acesso=acesso)[0] == 401 and "Nenhum ainda" in lia.ver("/conta"), "recuperar a senha tira")
    acesso = lancador_entra("lia")
    ok(fala("/api/sair", acesso=acesso)[0] == 200 and fala("/api/conta", acesso=acesso)[0] == 401 and fala("/api/sair", acesso=acesso)[0] == 200, "sair pelo lançador também")
    todos = []
    for i in range(12):
        T[0] += 3600
        todos.append(lancador_entra("lia", f"PC {i}"))
    ok([fala("/api/conta", acesso=x)[0] for x in todos] == [401] * 2 + [200] * 10, "são 10 computadores por conta; o mais antigo dá o lugar")
    jog = json.loads(jogo.handler({"requestContext": {"http": {"method": "POST", "sourceIp": "1"}}, "rawPath": "/conta", "body": json.dumps({"acesso": todos[-1], "chave": "d" * 64})})["body"])["jogador"]
    conta.no_jogo("/nome", {"acesso": todos[-1], "nome": "Lia"})
    lia = entra("lia")
    ok(jogo.pegar("JOG#" + jog)["nome"] == "Lia" and json.loads(lia.ver("/conta/dados"))["computadores"][0]["nome"] == "PC 11", "o jogo liga o jogador à conta feita no site")
    bom, conta.no_jogo = conta.no_jogo, lambda *a: (_ for _ in ()).throw(OSError())
    ok(lia.manda("/conta/apagar", certeza="sim") == 400 and lia.pedir("GET", "/conta") == 200 and jogo.pegar("JOG#" + jog), "se o servidor do jogo não responde, a conta não é apagada pela metade")
    conta.no_jogo = bom
    ok(lia.manda("/conta/apagar", certeza="sim") == 303 and not jogo.tudo_de("JOG#" + jog) and not jogo.pegar("NOME#lia") and fala("/api/conta", acesso=todos[-1])[0] == 401, "apagar a conta leva o jogador, o nome e os computadores")
    ok(not any(i["pk"].startswith("ACESSO#") and i["conta"] not in {x["pk"][6:] for x in loja.tabela.scan()["Items"] if x["pk"].startswith("CONTA#")} for i in loja.tabela.scan()["Items"]), "e nenhum acesso fica sobrando")

    texto = "".join(Navegador().ver(c) for c in ("/privacidade", "/ajuda"))
    ok("nome de usuário" in texto and "Esqueci a senha da conta" in texto and "/conta" in Navegador().ver("/"), "a privacidade, a ajuda e o menu falam da conta")
    conta.LIGADA = False


loja.configurar(SITE, "")
de_verdade(False)
for t in (paginas_do_site, compra, venda, presente, problemas, baixar, cofre, ligar, vigia, contas, permissoes):
    t()
print(f"\n{certos} de {certos + erros} verificações do site passaram")
sys.exit(bool(erros))
