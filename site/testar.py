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
import funcao as jogo
import loja
import paginas

T = [1_800_000_000.0]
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
        pks = list(chaves(d)) or [v["S"] for v in d.get("ExpressionAttributeValues", {}).values() if re.match("JOG#", v.get("S", ""))]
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

    def pedir(s, metodo, caminho, corpo=None, cab=None, origem=SITE):
        c, _, q = caminho.partition("?")
        h = {"host": "site.exemplo", **({"origin": origem} if metodo == "POST" else {}), **(cab or {})}
        ev = {"requestContext": {"http": {"method": metodo}}, "rawPath": c, "rawQueryString": q, "headers": h, "cookies": [s.sessao] if s.sessao else []}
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

    def ver(s, c="/vip"):
        s.pedir("GET", c)
        return s.texto

    def manda(s, c, **d):
        return s.pedir("POST", c, d)


class Jogador:
    def __init__(s, nome):
        s.chave = os.urandom(32).hex()
        s.jog = jogo.quem({"chave": s.chave})
        jogo.dar_nome({"chave": s.chave, "nome": nome})

    def entra(s):
        n = Navegador()
        s.codigo = jogo.vip({"chave": s.chave, "entrar": True})["codigo"]
        assert n.manda("/vip/entrar", codigo=s.codigo) == 303, n.texto
        return n

    def vip(s):
        return max(0, jogo.vip({"chave": s.chave})["vip"] - T[0])


CPF = "529.982.247-25"
PAGA = dict(nome="Maria da Silva", cpf=CPF, aceito="sim")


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


def paginas_do_site():
    print("Páginas")
    n = Navegador()
    ok(all(n.pedir("GET", c) == 200 for c in app.SOLTAS) and n.pedir("GET", "/vip") == 200 and n.pedir("GET", "/versao.json") == 200, "todas abrem")
    ok(n.pedir("GET", "/nada") == 404 and n.pedir("GET", "/../loja.py") == 404 and n.pedir("GET", "/estatico/../app.py") == 404 and n.pedir("DELETE", "/") == 405, "o resto não existe")
    n.ver("/")
    links = set(re.findall(r'(?:href|src)="(/[^"#]*)"', "".join(n.ver(c) for c in [*app.SOLTAS, "/vip"])))
    ok(len(links) > 12 and all(n.pedir("GET", x.replace("&amp;", "&")) in (200, 303) for x in links), f"os {len(links)} endereços das páginas funcionam")
    n.ver("/")
    ok("script-src 'self'" in n.cab["content-security-policy"] and "<script>" not in n.texto and " style=" not in n.texto and "onclick" not in n.texto, "a regra contra código estranho vale para todas")
    ok(n.cab["referrer-policy"] == "same-origin", "o navegador conta a origem dos formulários para o próprio site")
    css = [c for c in app.ESTATICO if c.endswith(".css")][0]
    ok(n.pedir("GET", f"{css}?v={paginas.MARCA[css]}") == 200 and "immutable" in n.cab["cache-control"] and n.pedir("GET", css) == 200 and "immutable" not in n.cab["cache-control"], "arquivos fixos ficam guardados no navegador")
    n.pedir("GET", "/", cab={"accept-encoding": "gzip"})
    ok(n.cab.get("content-encoding") == "gzip" and len(n.bruto) < 6000, "páginas comprimidas")
    ok(all(re.search(r"<title>.{5,}</title>", n.ver(c)) and n.texto.count("<h1") == 1 for c in [*app.SOLTAS, "/vip"]), "cada página tem título")


def entrada():
    print("Entrar pelo jogo")
    a = Jogador("Ana")
    n = a.entra()
    ok("Olá, Ana" in n.ver() and all(x in n.biscoito for x in ("__Host-sessao=", "HttpOnly", "Secure", "SameSite=Lax")), "o código do jogo abre a conta certa")
    m = Navegador()
    ok(m.manda("/vip/entrar", codigo=a.codigo) == 400 and "já foi usado" in m.texto, "o código vale uma vez só")
    c = jogo.vip({"chave": a.chave, "entrar": True})["codigo"]
    ok(m.manda("/vip/entrar", codigo=f" {c[:4].lower()}-{c[4:].lower()} ") == 303 and "Olá, Ana" in m.ver(), "digitado com traço e minúsculas também entra")
    c = jogo.vip({"chave": a.chave, "entrar": True})["codigo"]
    T[0] += 901
    ok(Navegador().manda("/vip/entrar", codigo=c) == 400, "depois de 15 minutos o código não vale")
    ok(Navegador().pedir("POST", "/vip/entrar", {"codigo": "x"}, origem="https://outro.site") == 403 and Navegador().pedir("POST", "/vip/comprar", PAGA, origem="") == 403, "outro site não consegue mandar formulários")
    n.manda("/vip/sair")
    ok("Olá, Ana" not in n.ver() and not n.sessao, "Sair fecha a conta")
    T[0] += loja.DIA
    ok("Olá, Ana" not in m.ver(), "a sessão acaba em 1 dia")
    ok(not re.search(m.sessao.split("=")[1], json.dumps(loja.tabela.scan()["Items"], default=repr)), "o segredo da sessão não fica escrito no banco")
    ok(Navegador().manda("/vip/comprar", **PAGA) == 303 and not banco_asaas.cobrancas, "sem entrar, ninguém compra")


def compra():
    print("Compra em modo de teste")
    a = Jogador("Caio")
    n = a.entra()
    ok("modo de teste" in n.ver() and "R$ 29,90" in n.texto, "a página diz o preço e que é teste")
    for d, erro in ((dict(cpf="111.111.111-11"), "CPF"), (dict(cpf="529.982.247-26"), "CPF"), (dict(nome="Maria"), "nome completo"), (dict(nome="<b>Oi Oi</b>"), "nome completo"), (dict(aceito=""), "Marque a caixa")):
        ok(n.manda("/vip/comprar", **{**PAGA, **d}) == 400 and erro in n.texto and "<b>Oi" not in n.texto, f"recusa {d}")
    ok(not banco_asaas.cobrancas, "nada disso chega ao Asaas")
    ok(n.manda("/vip/comprar", **PAGA) == 303 and "Pague R$ 29,90" in n.ver() and "data:image/png;base64," in n.texto, "o Pix aparece no próprio site")
    c, cli = ultima(), list(banco_asaas.clientes.values())[-1]
    ok(c["value"] == 29.9 and c["billingType"] == "PIX" and cli["cpfCnpj"] == "52998224725" and cli["notificationDisabled"] is True, "cobrança certa, sem os avisos pagos do Asaas")
    tudo = json.dumps(loja.tabela.scan()["Items"], default=repr)
    ok("52998224725" not in tudo and "Maria" not in tudo and CPF not in tudo, "nome e CPF não ficam guardados")
    n.manda("/vip/comprar", **PAGA)
    ok(len(banco_asaas.cobrancas) == 1, "clicar duas vezes não cria outro Pix")
    ok(a.vip() == 0 and json.loads(n.ver("/api/pedido")) == {"estado": "aberto"}, "antes de pagar não há VIP")
    ok(n.manda("/vip/simular") == 303 and a.vip() == loja.DIA and "Você é VIP até" in n.ver(), "simular paga e dá 1 dia de VIP")
    ok(json.loads(n.ver("/api/pedido"))["estado"] is None, "e a página para de esperar")
    ok(jogo.pegar("JOG#" + a.jog)["nome"] == "Caio", "o jogador continua inteiro")


def venda():
    print("Venda de verdade")
    de_verdade(True)
    del os.environ["VENDEDOR"]
    a = Jogador("Davi")
    n = a.entra()
    ok(n.manda("/vip/comprar", **PAGA) == 400 and "ainda não está aberta" in n.texto, "sem os dados do vendedor, a loja não abre")
    de_verdade(True)
    n.manda("/vip/comprar", **PAGA)
    c = ultima()
    ok("modo de teste" not in n.ver() and n.manda("/vip/simular") == 400 and a.vip() == 0, "não dá para simular na venda de verdade")
    ok(aviso(c, senha="errada") == 401 and aviso(c, senha="") == 401 and aviso({**c, "status": "RECEIVED"}) == 200 and a.vip() == 0, "aviso falso não dá VIP: quem decide é a cobrança no Asaas")
    c["value"] = 0.01
    ok(recebe(c) == 200 and a.vip() == 0, "valor menor não dá VIP")
    c["value"] = 29.9
    ok(recebe(c) == 200 and a.vip() == 30 * loja.DIA, "Pix recebido dá 30 dias")
    T[0] += 60
    [aviso(c) for _ in range(3)]
    ts = [threading.Thread(target=aviso, args=(c,)) for _ in range(5)]
    [t.start() for t in ts], [t.join() for t in ts]
    ok(a.vip() == 30 * loja.DIA - 60, "aviso repetido não soma de novo")
    codigo = c["externalReference"]
    ok(paginas.codigo(codigo) in n.ver(), "a página mostra o código da compra")
    n.manda("/vip/comprar", **PAGA)
    recebe(ultima(), "CONFIRMED")
    ok(a.vip() == 60 * loja.DIA - 60, "comprar antes do fim soma mais 30 dias")
    ok("Dinheiro devolvido" not in n.ver() and n.texto.count("Desistir da compra") == 2, "duas compras na lista")

    b = Jogador("Eva")
    m = b.entra()
    ok(m.manda("/vip/devolver", n=codigo, certeza="sim") == 400 and a.vip() > 0, "ninguém devolve a compra de outro")
    ok(n.manda("/vip/devolver", n=codigo) == 400 and c["status"] == "RECEIVED", "devolver pede confirmação")
    ok(n.manda("/vip/devolver", n=codigo, certeza="sim") == 303 and c["status"] == "REFUNDED" and a.vip() == 30 * loja.DIA, "desistir devolve o dinheiro e tira só aqueles dias")
    ok("Dinheiro devolvido" in n.ver(), "e aparece na lista")
    d = ultima()
    ok(m.manda("/vip/resgatar", codigo=paginas.codigo(codigo)) == 400, "compra devolvida não passa para outro computador")
    ok(m.manda("/vip/resgatar", codigo=paginas.codigo(d["externalReference"]).lower()) == 303 and b.vip() == 30 * loja.DIA and a.vip() == 0, "o código leva o VIP para o jogador novo, e o antigo perde")
    ok(m.manda("/vip/resgatar", codigo=d["externalReference"]) == 400 and m.manda("/vip/resgatar", codigo="AAAA") == 400 and b.vip() == 30 * loja.DIA, "repetir não soma")
    recebe(d, "CHARGEBACK_REQUESTED")
    ok(b.vip() == 0, "compra contestada desliga o VIP")
    recebe(d)
    ok(b.vip() == 30 * loja.DIA, "se a contestação for negada, ele volta")
    T[0] += 8 * loja.DIA
    m = b.entra()
    ok("Desistir da compra" not in m.ver() and m.manda("/vip/devolver", n=d["externalReference"], certeza="sim") == 400, "depois de 7 dias não dá para desistir pelo site")
    jogo.apagar({"chave": b.chave})
    ok(aviso(d) == 200 and not jogo.pegar("JOG#" + b.jog), "aviso de quem apagou os dados não recria o jogador")
    f = Jogador("Fabi")
    k = f.entra()
    ok(k.manda("/vip/resgatar", codigo=d["externalReference"]) == 303 and f.vip() == 22 * loja.DIA, "com o código, a compra ainda pode ser recuperada, com os dias que faltam")


def problemas():
    print("Quando algo falha")
    a = Jogador("Gil")
    n = a.entra()
    antes = len(banco_asaas.cobrancas)
    banco_asaas.falhar["/customers"] = (400, "O CPF informado é <inválido>.")
    ok(n.manda("/vip/comprar", **PAGA) == 400 and "O CPF informado é &lt;inválido&gt;." in n.texto and 'value="Maria da Silva"' in n.texto, "o motivo do Asaas aparece, sem virar código, e o nome não se perde")
    banco_asaas.falhar = {"/customers": (500, "")}
    ok(n.manda("/vip/comprar", **PAGA) == 400 and "Nada foi cobrado" in n.texto and len(banco_asaas.cobrancas) == antes, "Asaas fora do ar")
    banco_asaas.falhar.clear()
    n.manda("/vip/comprar", **PAGA)
    c = ultima()
    c["status"] = "RECEIVED"
    banco_asaas.falhar["/payments/"] = (503, "")
    ok(aviso(c) == 500 and a.vip() == 0, "se não der para conferir, o Asaas é avisado para tentar de novo")
    ok(json.loads(n.ver("/api/pedido"))["estado"] == "aberto", "e a página continua esperando")
    banco_asaas.falhar.clear()
    T[0] += 16
    ok(json.loads(n.ver("/api/pedido"))["estado"] == "pago" and a.vip() > 0, "sem nenhum aviso, a página descobre o pagamento sozinha")
    n.manda("/vip/comprar", **PAGA)
    d = ultima()
    recebe(d)
    banco_asaas.falhar["/refund"] = (400, "Saldo insuficiente")
    antes = a.vip()
    ok(n.manda("/vip/devolver", n=d["externalReference"], certeza="sim") == 400 and "oi@exemplo.com" in n.texto and a.vip() == antes, "sem saldo para devolver, a pessoa recebe o contato e não perde o VIP")
    banco_asaas.falhar.clear()
    for _ in range(4):
        T[0] += 3601
        n.manda("/vip/comprar", **PAGA)
    ok("muitos pedidos hoje" in n.texto, "no máximo 5 pedidos por dia")
    ok(Navegador().pedir("POST", "/asaas/aviso", "{torto", {"asaas-access-token": "senha-do-aviso-de-teste"}) == 200 and aviso({"id": "pay_x", "externalReference": "nada"}) == 200, "aviso que não é nosso é ignorado")
    loja._segredos["aviso"] = ""
    ok(aviso(d, senha="") == 401, "sem senha configurada, nenhum aviso passa")
    loja._segredos["aviso"] = "senha-do-aviso-de-teste"
    de_verdade(False)
    ok(loja.acertar(d["externalReference"]) == "pago" and a.vip() > 0, "voltar ao modo de teste não mexe nas compras de verdade")


def baixar():
    print("Downloads")
    n = Navegador()
    os.environ["ARQUIVOS"] = pasta = os.path.join(os.environ.get("TMPDIR", "/tmp"), f"whey_{os.getpid()}")
    os.makedirs(pasta + "/versoes/9.9.9")
    x = {"arquivo": "versoes/9.9.9/L.zip", "nome": "L.zip", "tamanho": 38_000_000, "sha256": "ab" * 32}
    with open(pasta + "/" + x["arquivo"], "wb") as f:
        f.write(b"vaca")
    antes = dict(app.VERSAO), dict(app.ARQUIVOS)
    app.VERSAO.clear()
    app.VERSAO.update(versao="9.9.9", lancador={"windows": x, "linux": x}, jogo=x)
    app.ARQUIVOS.clear()
    app.ARQUIVOS[x["arquivo"]] = x
    ok("Windows 38 MB" in n.ver("/baixar") and "9.9.9" in n.texto and "abab" in n.texto, "a página mostra a versão, o tamanho e a conferência")
    ok(n.pedir("GET", "/baixar/windows") == 303 and n.pedir("GET", n.cab["location"]) == 200 and n.bruto == b"vaca" and "L.zip" in n.cab["content-disposition"], "o botão entrega o arquivo")
    ok(n.pedir("GET", "/arquivo/versoes/9.9.9/outro") == 404 and n.pedir("GET", "/arquivo/../app.py") == 404, "só os arquivos desta versão")
    os.environ["BALDE"] = "balde-do-jogo"
    ok(n.pedir("GET", "/arquivo/" + x["arquivo"]) == 302 and n.cab["location"].startswith("https://balde-do-jogo.s3.") and "X-Amz-Expires=300" in n.cab["location"], "na AWS, um endereço que vale 5 minutos")
    os.environ["BAIXAR_POR_DIA"] = "3"
    r = [n.pedir("GET", "/arquivo/" + x["arquivo"]) for _ in range(3)]
    ok(r[-1] == 503 and "Muitos downloads" in n.texto, "o limite do dia segura a conta")
    T[0] += loja.DIA
    ok(n.pedir("GET", "/arquivo/" + x["arquivo"]) == 302, "no dia seguinte volta")
    del os.environ["BALDE"], os.environ["BAIXAR_POR_DIA"]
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
    ok(f() == {"loja": "sem chave"} and "ainda não está aberta" in Jogador("Hugo").entra().ver(), "sem chave, o site abre e a loja espera")
    loja._segredos["asaas"] = banco_asaas.CHAVE
    ok(jogo.site() == {"site": SITE}, "o jogo já sabe o endereço do site")
    ok(Navegador().pedir("POST", "/", json.dumps({"tarefa": "configurar", "url": "https://mau"})) == 404 and jogo.site() == {"site": SITE}, "pela internet ninguém muda isso")


def permissoes():
    print("Permissões na AWS")
    m = open(os.path.join(local.AQUI, "modelo.yaml"), encoding="utf-8").read().split("PolicyName: so-o-que-o-site-usa")[1].split("  Pagina:")[0]
    deixa = set(re.findall(r"dynamodb:(\w+Item)", m)) | {"Query"}
    onde = set(re.findall(r"(\w+#\*|SITE)", m.split("LeadingKeys")[1].split("]")[0]))
    print("   ", sorted(USOU))
    ok(USOU and {a for a, _ in USOU} <= deixa and {b for _, b in USOU} <= onde, "tudo o que o site faz no banco está permitido")


loja.configurar(SITE, "")
for t in (paginas_do_site, entrada, compra, venda, problemas, baixar, cofre, ligar, permissoes):
    t()
print(f"\n{certos} de {certos + erros} verificações do site passaram")
sys.exit(bool(erros))
