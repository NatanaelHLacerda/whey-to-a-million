"""A loja do jogo: pedidos, Pix pelo Asaas, cupons.

O site usa a mesma tabela do servidor do jogo (veja servidor/funcao.py), mas não enxerga nada dos jogadores. O que ele guarda:
  SESSAO#<código>  / A   as compras e as chaves deste navegador, ou a conta em que ele entrou (site/conta.py). Vale 30 dias
  PEDIDO#<código>  / A   cada compra: `tipo` é "jogo" ou "presente"
  CHAVE#<código>   / A   um cupom que já libera o download. `pedido`: a compra que o pagou. `vale`: o cupom de presente ou de graça de onde veio
  VALE#<código>    / A   um cupom de presente ou de graça. `limite`: quantas pessoas podem usar. Sem `pedido`, é de graça
  LIMITE#<...>     / A   quantos pedidos vieram do mesmo lugar hoje

Para o jogador só existe um código, o cupom. "Chave" e "vale" são nomes daqui de dentro.
O pedido, o cupom que ele libera e a referência no Asaas têm o mesmo código. Nome e CPF vão direto para o
Asaas e não são guardados aqui. Quem decide se um pedido está pago é sempre o Asaas, perguntado na hora: o aviso que
chega e a página do comprador só servem para fazer a pergunta. O cupom só abre o download se o pedido dele está pago agora.
"""
import hashlib
import hmac
import json
import os
import re
import secrets
import time
import urllib.error
import urllib.request
from datetime import datetime, timedelta, timezone

import boto3
from boto3.dynamodb.conditions import Attr, ConditionExpressionBuilder
from botocore.exceptions import ClientError

DIA = 86400
LETRAS = "23456789ABCDEFGHJKMNPQRSTVWXYZ"
NUMERO = r"[%s]{16}" % LETRAS
PAGO = {"RECEIVED", "CONFIRMED"}
DEVOLVIDO = {"REFUNDED", "REFUND_REQUESTED", "REFUND_IN_PROGRESS", "CHARGEBACK_REQUESTED", "CHARGEBACK_DISPUTE", "AWAITING_CHARGEBACK_REVERSAL"}
AVISOS = ["PAYMENT_CONFIRMED", "PAYMENT_RECEIVED", "PAYMENT_REFUNDED", "PAYMENT_REFUND_IN_PROGRESS", "PAYMENT_REFUND_DENIED", "PAYMENT_CHARGEBACK_REQUESTED",
          "PAYMENT_CHARGEBACK_DISPUTE", "PAYMENT_AWAITING_CHARGEBACK_REVERSAL"]
ARREPENDER = 7 * DIA                  # Código de Defesa do Consumidor, art. 49
TIPOS = {"jogo": "Whey to a Million", "presente": "Whey to a Million, presente"}
TODOS = "Este cupom já foi usado por todas as pessoas que podiam usar."
PEDIDOS_POR_DIA, PEDIDOS_NO_TOTAL = 10, 500      # por lugar e no site inteiro: contra quem quer encher o Asaas de pedidos
BAIXAR_POR_CHAVE = 30                 # arquivos grandes por mês. Uma instalação usa 2
DIAS_SESSAO = 30
BRASILIA = timezone(timedelta(hours=-3))

banco = boto3.resource("dynamodb")
tabela = banco.Table(os.environ["TABELA"])
agora = time.time


class Erro(Exception):
    """Algo que o jogador precisa saber."""


# ------------------------------------------------------------------ segredos e configuração

_segredos = {"t": -1e9, "asaas": "", "aviso": ""}


def segredos():
    """A chave do Asaas e a senha dos avisos ficam no cofre da AWS (Parameter Store). Relidas a cada 5 minutos."""
    caminho = os.environ.get("COFRE")
    if caminho and agora() - _segredos["t"] > 300:
        r = boto3.client("ssm").get_parameters(Names=[caminho + "/asaas", caminho + "/aviso"], WithDecryption=True)["Parameters"]
        d = {p["Name"].rsplit("/", 1)[1]: p["Value"].strip() for p in r}
        _segredos.update(asaas=d.get("asaas", ""), aviso=d.get("aviso", ""), t=agora())
    return _segredos


def em_teste():
    return segredos()["asaas"].startswith("$aact_hmlg_")


def aberta():
    """Venda de verdade só com o vendedor e o contato na página: é o que a lei pede (Decreto 7.962/2013)."""
    s = segredos()
    if not s["asaas"] or not s["aviso"] or not os.environ.get("PRECO_JOGO"):      # sem o preço, a pilha ainda é a de antes
        return False
    return em_teste() or bool(os.environ.get("VENDEDOR") and os.environ.get("CONTATO"))


def preco():
    return round(float(os.environ.get("PRECO_JOGO") or 19.9), 2)


# ------------------------------------------------------------------ Asaas

class FalhaAsaas(Exception):
    def __init__(self, codigo, texto):
        super().__init__(f"{codigo} {texto}")
        self.codigo, self.texto = codigo, texto


def asaas(metodo, rota, corpo=None):
    base = os.environ.get("ASAAS") or ("https://api-sandbox.asaas.com/v3" if em_teste() else "https://api.asaas.com/v3")
    p = urllib.request.Request(base + rota, method=metodo, data=None if corpo is None else json.dumps(corpo).encode(),
                               headers={"access_token": segredos()["asaas"], "User-Agent": "WheyToAMillion", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(p, timeout=8) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        try:
            texto = json.load(e)["errors"][0]["description"]
        except Exception:
            texto = ""
        raise FalhaAsaas(e.code, texto) from None
    except (OSError, ValueError) as e:
        raise FalhaAsaas(0, type(e).__name__) from None


# ------------------------------------------------------------------ banco

def pegar(pk, sk="A"):
    return tabela.get_item(Key={"pk": pk, "sk": sk}, ConsistentRead=True).get("Item")


def tudo_ou_nada(*acoes):
    lista = []
    for tipo, a in acoes:
        a = {"TableName": tabela.name, **a}
        if not isinstance(a.get("ConditionExpression", ""), str):
            valores, nomes = a.pop("ExpressionAttributeValues", {}), a.pop("ExpressionAttributeNames", {})
            c = ConditionExpressionBuilder().build_expression(a["ConditionExpression"])
            a["ConditionExpression"] = c.condition_expression
            a["ExpressionAttributeNames"] = {**nomes, **c.attribute_name_placeholders}
            valores = {**valores, **c.attribute_value_placeholders}
            if valores:
                a["ExpressionAttributeValues"] = valores
        lista.append({tipo: a})
    try:
        tabela.meta.client.transact_write_items(TransactItems=lista)
        return True
    except ClientError as e:
        if e.response["Error"]["Code"] in ("TransactionCanceledException", "TransactionConflictException"):
            return False
        raise


def mudar(pk, condicao, **campos):
    """Muda os campos se a condição ainda vale. Falso se não valia mais."""
    try:
        tabela.update_item(Key={"pk": pk, "sk": "A"}, ConditionExpression=condicao, UpdateExpression="SET " + ", ".join(f"#c{i} = :c{i}" for i in range(len(campos))),
                           ExpressionAttributeNames={f"#c{i}": k for i, k in enumerate(campos)}, ExpressionAttributeValues={f":c{i}": v for i, v in enumerate(campos.values())})
        return True
    except ClientError as e:
        if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
            return False
        raise


def _resumo(x):
    return hashlib.sha256(x.encode()).hexdigest()


def _codigo():
    return "".join(secrets.choice(LETRAS) for _ in range(16))


def limpo(texto):
    """O código como está no banco, ou vazio se não for um."""
    n = re.sub(r"[^A-Z0-9]", "", str(texto).upper()[:60])
    return n if re.fullmatch(NUMERO, n) else ""


# ------------------------------------------------------------------ este navegador

def _sessao(sessao):
    s = pegar("SESSAO#" + _resumo(sessao)) if sessao and len(sessao) <= 100 else None
    if not s or int(s["expira"]) <= agora():
        return None
    if "conta" in s:      # dentro de uma conta, é ela que guarda as compras. `vez` muda quando a pessoa sai de todos os lugares
        s["dono"] = pegar("CONTA#" + s["conta"])
        if not s["dono"] or s["dono"]["vez"] != s["vez"]:
            return None
    return s


def juntar(conta, **conjuntos):
    tabela.update_item(Key={"pk": "CONTA#" + conta, "sk": "A"}, UpdateExpression="ADD " + ", ".join(f"{k} :{k}" for k in conjuntos), ConditionExpression=Attr("email").exists(),
                       ExpressionAttributeValues={f":{k}": {v} for k, v in conjuntos.items()})


def reservar(n, conta, prefixo="CHAVE#"):
    """O cupom, ou a compra, passa a ser desta conta. Falso se já é de outra."""
    x = pegar(prefixo + n)
    if not x:      # compra ainda sem pagar: o cupom nasce com a conta do pedido
        return prefixo == "CHAVE#" and reservar(n, conta, "PEDIDO#")
    return mudar(prefixo + n, Attr("pk").exists() & (Attr("conta").not_exists() | Attr("conta").eq(conta)), conta=conta)


def soltar(n, conta, prefixo="CHAVE#"):
    try:
        tabela.update_item(Key={"pk": prefixo + n, "sk": "A"}, UpdateExpression="REMOVE conta", ConditionExpression=Attr("conta").eq(conta))
    except ClientError as e:
        if e.response["Error"]["Code"] != "ConditionalCheckFailedException":
            raise


def _anotar(sessao, **conjuntos):
    """Junta pedidos e chaves a este navegador, ou à conta em que ele entrou. Devolve a sessão, nova se não havia."""
    s = _sessao(sessao)
    if s and "conta" in s:
        if "chaves" in conjuntos and not reservar(conjuntos["chaves"], s["conta"]):
            raise Erro("Este cupom já está em outra conta. Entre com o e-mail dela.")
        if "pedidos" in conjuntos and not reservar(conjuntos["pedidos"], s["conta"], "PEDIDO#"):
            raise Erro("Esta compra já está em outra conta. Entre com o e-mail dela.")
        juntar(s["conta"], **conjuntos)
        return sessao
    if not s:
        sessao = secrets.token_urlsafe(32)
    nomes = list(conjuntos)
    tabela.update_item(Key={"pk": "SESSAO#" + _resumo(sessao), "sk": "A"}, UpdateExpression="SET expira = :e ADD " + ", ".join(f"{k} :{k}" for k in nomes),
                       ExpressionAttributeValues={":e": int(agora()) + DIAS_SESSAO * DIA, **{f":{k}": {conjuntos[k]} for k in nomes}})
    return sessao


def sair(sessao):
    if sessao:
        tabela.delete_item(Key={"pk": "SESSAO#" + _resumo(sessao), "sk": "A"})


def _varios(prefixo, codigos):
    codigos = sorted(codigos)[:50]
    if not codigos:
        return {}
    r = banco.batch_get_item(RequestItems={tabela.name: {"Keys": [{"pk": prefixo + n, "sk": "A"} for n in codigos], "ConsistentRead": True}})
    return {i["pk"][len(prefixo):]: {**i, "n": i["pk"][len(prefixo):]} for i in r["Responses"].get(tabela.name, [])}


def meus(sessao):
    """O que este navegador comprou e pode baixar: {"pedidos": [...], "chaves": [...]}, do mais novo para o mais antigo."""
    s = _sessao(sessao) or {}
    return tem(s.get("dono", s))


def tem(s):
    """O mesmo, de uma sessão ou de uma conta."""
    ps = _varios("PEDIDO#", s.get("pedidos", ()))
    cs = _varios("CHAVE#", s.get("chaves", ()))
    vs = _varios("VALE#", [n for n, p in ps.items() if p["tipo"] == "presente"])
    for p in ps.values():
        p["usado"] = int(vs.get(p["n"], {}).get("usos", 0)) > 0
    pagos = _varios("PEDIDO#", {c["pedido"] for c in cs.values() if "pedido" in c})
    boas = [c for c in cs.values() if _paga(c, pagos.get(c.get("pedido")))]
    return {"pedidos": sorted(ps.values(), key=lambda p: -p["criado"]), "chaves": sorted(boas, key=lambda c: -c["criado"])}


# ------------------------------------------------------------------ chaves e vales

def _paga(c, p):
    """A chave vale se é de graça ou se o pedido dela está pago. Em venda de verdade, compra de teste não vale."""
    return "pedido" not in c or bool(p and p["estado"] == "pago" and (not p["teste"] or em_teste()))


def chave(codigo):
    """A chave, se ela abre o download agora."""
    n = limpo(codigo)
    c = pegar("CHAVE#" + n) if n else None
    if not c:
        return None
    p = pegar("PEDIDO#" + c["pedido"]) if "pedido" in c else None
    return {**c, "n": n, "teste": bool(p and p["teste"])} if _paga(c, p) else None


def _vale(n):
    """O cupom de presente ou de graça, se existe, está pago e não venceu. Pode já ter sido usado."""
    v = pegar("VALE#" + n) if n else None
    return v if v and _paga(v, pegar("PEDIDO#" + v["pedido"]) if "pedido" in v else None) and int(v.get("ate", 1 << 40)) >= agora() else None


def abrir(codigo, semente):
    """O que o jogo e o lançador fazem com o cupom digitado. Devolve o que libera o download, ou nada.

    Cupom de uma pessoa: depois do primeiro uso, o mesmo código continua valendo, para ela instalar de novo quando quiser.
    Cupom de várias pessoas: cada computador gasta um uso. A `semente` diz qual é o computador, e ele não gasta outro ao voltar.
    """
    n = limpo(codigo)
    c = chave(n)
    if c:
        return c
    v = _vale(n)
    if not v:
        return None
    if int(v["limite"]) == 1:
        return _estrear(n, v)
    h = hashlib.sha256(f"{n}/{semente}".encode()).digest()
    nova = "".join(LETRAS[b % len(LETRAS)] for b in h[:16])
    if not pegar("CHAVE#" + nova) and not tudo_ou_nada(
            ("Update", {"Key": {"pk": "VALE#" + n, "sk": "A"}, "UpdateExpression": "SET usos = :novo", "ExpressionAttributeValues": {":novo": int(v["usos"]) + 1},
                        "ConditionExpression": Attr("usos").eq(v["usos"]) & Attr("usos").lt(v["limite"])}),
            ("Put", {"Item": _libera(nova, n, v), "ConditionExpression": Attr("pk").not_exists()})):
        raise Erro(TODOS if int(v["usos"]) >= int(v["limite"]) else "Não consegui usar o cupom agora. Tente de novo.")
    return chave(nova)


def _libera(codigo, n, v):
    return {"pk": "CHAVE#" + codigo, "sk": "A", "criado": int(agora()), "vale": n, **({"pedido": v["pedido"]} if "pedido" in v else {})}


def _estrear(n, v):
    """Dois ao mesmo tempo não faz mal: o segundo não muda nada, e o código vale do mesmo jeito."""
    tudo_ou_nada(("Update", {"Key": {"pk": "VALE#" + n, "sk": "A"}, "UpdateExpression": "SET usos = :um", "ExpressionAttributeValues": {":um": 1}, "ConditionExpression": Attr("pk").exists()}),
                 ("Put", {"Item": _libera(n, n, v), "ConditionExpression": Attr("pk").not_exists()}))
    return chave(n)


def usar(sessao, codigo):
    """O campo único do site. Devolve a sessão."""
    n = limpo(codigo)
    if not n:
        raise Erro("O cupom tem 16 letras e números, como ABCD-2345-EFGH-6789. Confira e tente de novo.")
    c = chave(n)
    if c:
        # o pedido vem junto só para quem comprou: quem ganhou de presente não vê a compra nem pode desistir dela
        return _anotar(sessao, chaves=n, **({"pedidos": n} if c.get("pedido") == n and "vale" not in c else {}))
    v = _vale(n)
    if not v:
        raise Erro("Este cupom não vale. Confira as letras. Se for uma compra nova, espere o Pix ser confirmado.")
    if int(v["limite"]) == 1:
        _estrear(n, v)
        return _anotar(sessao, chaves=n)
    if int(v["usos"]) >= int(v["limite"]):
        raise Erro(TODOS)
    # o site só entrega o instalador, que não tem o jogo dentro. Quem gasta o uso é o computador, no lançador
    passe = _codigo()
    tabela.put_item(Item={**_libera(passe, n, v), "mostra": n})
    return _anotar(sessao, chaves=passe)


def contar_download(c):
    """Falso se a chave já baixou demais neste mês: sinal de que ela circulou por aí."""
    mes = datetime.fromtimestamp(agora(), BRASILIA).strftime("%Y-%m")
    n = int(c["baixou"]) if c.get("mes") == mes else 0
    if n >= BAIXAR_POR_CHAVE:
        return False
    tabela.update_item(Key={"pk": "CHAVE#" + c["n"], "sk": "A"}, UpdateExpression="SET mes = :m, baixou = :n", ExpressionAttributeValues={":m": mes, ":n": n + 1})
    return True


# ------------------------------------------------------------------ pedidos

def cpf_certo(texto):
    d = [int(c) for c in re.sub(r"\D", "", texto)]
    if len(d) != 11 or len(set(d)) == 1:
        return ""
    for n in (9, 10):
        if sum(a * b for a, b in zip(d[:n], range(n + 1, 1, -1))) * 10 % 11 % 10 != d[n]:
            return ""
    return "".join(map(str, d))


def _cabe(quem, maximo, janela=DIA):
    vez = int(agora() // janela)
    n = tabela.update_item(Key={"pk": f"LIMITE#{vez}#{quem}", "sk": "A"}, UpdateExpression="ADD n :u SET expira = :e", ReturnValues="ALL_NEW",
                           ExpressionAttributeValues={":u": 1, ":e": (vez + 2) * janela})["Attributes"]["n"]
    return n <= maximo


def aberto(sessao):
    """O pedido que este navegador ainda não pagou."""
    return next((p for p in meus(sessao)["pedidos"] if p["estado"] == "aberto" and int(p["criado"]) > agora() - DIA), None)


def comprar(sessao, de_onde, tipo, nome, cpf):
    """Cria o pedido e o Pix. Se já há um esperando pagamento, continua nele. Devolve a sessão."""
    if not aberta():
        raise Erro("A venda ainda não abriu.")
    if aberto(sessao):
        return sessao
    if tipo not in TIPOS:
        raise Erro("Escolha se o jogo é para você ou para presente.")
    nome = " ".join(nome.split())
    if not re.fullmatch(r"[^\W\d_][\w .'\-]{4,99}", nome) or " " not in nome:
        raise Erro("Escreva o nome completo de quem vai pagar.")
    cpf = cpf_certo(cpf)
    if not cpf:
        raise Erro("Este CPF não está certo. Confira os números.")
    if not _cabe(_resumo(segredos()["aviso"] + de_onde)[:24], PEDIDOS_POR_DIA) or not _cabe("todos", PEDIDOS_NO_TOTAL):
        raise Erro("Foram muitos pedidos hoje. Tente de novo amanhã.")
    t, n = int(agora()), _codigo()
    tabela.put_item(Item={"pk": "PEDIDO#" + n, "sk": "A", "tipo": tipo, "estado": "criando", "valor": str(preco()), "teste": em_teste(), "criado": t, "expira": t + 400 * DIA},
                    ConditionExpression=Attr("pk").not_exists())
    try:
        cliente = asaas("POST", "/customers", {"name": nome, "cpfCnpj": cpf, "notificationDisabled": True, "externalReference": n})
        # o código fica na descrição para o vendedor achá-lo no Asaas se o comprador o perder. Ele só vale depois de pago
        cobranca = asaas("POST", "/payments", {"customer": cliente["id"], "billingType": "PIX", "value": preco(), "dueDate": datetime.fromtimestamp(t, BRASILIA).strftime("%Y-%m-%d"),
                                               "description": f"{TIPOS[tipo]}. Código {bonito(n)}", "externalReference": n})
        # guardada antes do QR: daqui em diante ela já pode ser paga
        mudar("PEDIDO#" + n, Attr("estado").eq("criando"), cobranca=cobranca["id"])
        qr = asaas("GET", f"/payments/{cobranca['id']}/pixQrCode")
        if not re.fullmatch(r"[A-Za-z0-9+/=\s]{50,200000}", qr["encodedImage"]):
            raise FalhaAsaas(0, "QR Code torto")
        mudar("PEDIDO#" + n, Attr("estado").eq("criando"), estado="aberto", copia=qr["payload"], qr="".join(qr["encodedImage"].split()))
    except (FalhaAsaas, KeyError) as e:
        print("ERRO ao criar cobrança:", type(e).__name__, e, flush=True)
        mudar("PEDIDO#" + n, Attr("estado").eq("criando"), estado="falhou")
        if isinstance(e, FalhaAsaas) and e.codigo == 400 and e.texto:
            raise Erro("O Asaas não aceitou: " + e.texto) from None
        raise Erro("O Asaas não respondeu. Nada foi cobrado. Tente de novo em um minuto.") from None
    return _anotar(sessao, pedidos=n, **({"chaves": n} if tipo == "jogo" else {}))


def bonito(n):
    return "-".join(n[i:i + 4] for i in range(0, len(n), 4))


def acertar(n):
    """Pergunta ao Asaas como está a cobrança e deixa o pedido igual. Pode repetir à vontade."""
    p = pegar("PEDIDO#" + n)
    if not p or not p.get("cobranca") or "tipo" not in p:
        return None
    if p["teste"] != em_teste():
        return p["estado"]      # compra feita no outro ambiente do Asaas
    c = asaas("GET", "/payments/" + p["cobranca"])
    if c.get("externalReference") != n or c.get("id") != p["cobranca"]:
        raise RuntimeError("a cobrança não é deste pedido")
    velho, s = p["estado"], c["status"]
    novo = "pago" if s in PAGO and round(float(c["value"]), 2) >= float(p["valor"]) else "devolvido" if s in DEVOLVIDO and velho in ("pago", "devolvido") else velho
    if novo == velho:
        return velho
    t = int(agora())
    if novo == "pago" and "pago_em" not in p:
        # o pagamento e o que ele libera entram juntos, uma vez só. Daqui em diante o pedido não expira: a chave depende dele
        chave = {"pk": ("CHAVE#" if p["tipo"] == "jogo" else "VALE#") + n, "sk": "A", "criado": t, "pedido": n,
                 **(({"conta": p["conta"]} if "conta" in p else {}) if p["tipo"] == "jogo" else {"usos": 0, "limite": 1})}
        tudo_ou_nada(("Update", {"Key": {"pk": "PEDIDO#" + n, "sk": "A"}, "UpdateExpression": "SET estado = :p, pago_em = :t, mudou = :t REMOVE expira, qr, copia",
                                 "ExpressionAttributeValues": {":p": "pago", ":t": t}, "ConditionExpression": Attr("estado").eq(velho)}), ("Put", {"Item": chave}))
    else:
        mudar("PEDIDO#" + n, Attr("estado").eq(velho), estado=novo, mudou=t)
    return pegar("PEDIDO#" + n)["estado"]


def olhar(sessao):
    """A página pergunta a cada poucos segundos. Se o aviso do Asaas falhar, isto resolve sozinho."""
    meu = aberto(sessao)
    if not meu:
        return None
    t = int(agora())
    if t - int(meu.get("olhado", 0)) >= 15 and mudar("PEDIDO#" + meu["n"], Attr("olhado").eq(meu["olhado"]) if "olhado" in meu else Attr("olhado").not_exists(), olhado=t):
        try:
            return acertar(meu["n"])
        except FalhaAsaas as e:
            print("ERRO ao olhar pedido:", e, flush=True)
    return "aberto"


def cancelar(sessao):
    """Desiste do Pix que ainda não foi pago. Se o pagamento chegou no meio, ele vale: devolve "pago"."""
    p = aberto(sessao)
    if not p:
        return ""
    try:
        s = acertar(p["n"])
        if s != "aberto":
            return s
        asaas("DELETE", "/payments/" + p["cobranca"])
    except FalhaAsaas as e:
        print("ERRO ao cancelar:", e, flush=True)
        raise Erro("Não consegui cancelar agora. Tente de novo em um minuto.") from None
    mudar("PEDIDO#" + p["n"], Attr("estado").eq("aberto"), estado="cancelado")
    return "cancelado"


def aviso(senha, corpo):
    """O Asaas avisa que algo mudou. Falso se o aviso não veio dele."""
    certa = segredos()["aviso"]
    if not certa or not hmac.compare_digest(senha.encode(), certa.encode()):
        return False
    try:
        c = json.loads(corpo)["payment"]
        n = c["externalReference"]
    except (ValueError, KeyError, TypeError):
        return True      # não é de uma venda nossa
    if isinstance(n, str) and re.fullmatch(NUMERO, n) and (pegar("PEDIDO#" + n) or {}).get("cobranca") == c.get("id"):
        try:
            acertar(n)
        except FalhaAsaas as e:
            if e.codigo in (0, 429) or e.codigo >= 500:
                raise      # o Asaas manda o aviso de novo
            print("ERRO no aviso:", e, flush=True)
    return True


def pode_devolver(p):
    return p["estado"] == "pago" and agora() - int(p["pago_em"]) <= ARREPENDER


def devolver(sessao, n):
    """Arrependimento em até 7 dias: devolve tudo pelo mesmo Pix. O cupom deixa de valer."""
    p = next((p for p in meus(sessao)["pedidos"] if p["n"] == n), None)
    if not p:
        raise Erro("Não achei este pedido.")
    if not pode_devolver(p):
        raise Erro("O prazo de 7 dias deste pedido já passou.")
    try:
        asaas("POST", f"/payments/{p['cobranca']}/refund", {"description": "Arrependimento em até 7 dias"})
        acertar(n)
    except FalhaAsaas as e:
        print("ERRO ao devolver:", n[:4], e, flush=True)
        contato = os.environ.get("CONTATO", "")
        raise Erro("Não consegui devolver agora. " + (f"Escreva para {contato} com o código da compra." if contato else "Tente de novo mais tarde.")) from None


def simular(sessao):
    """Só no ambiente de testes: paga o Pix de mentira."""
    p = aberto(sessao)
    if not em_teste() or not p:
        raise Erro("Não há pedido de teste aberto.")
    try:
        asaas("POST", f"/sandbox/payment/{p['cobranca']}/confirm", {})
        acertar(p["n"])
    except FalhaAsaas as e:
        print("ERRO ao simular:", e, flush=True)
        raise Erro("O Asaas não confirmou o teste: " + (e.texto or "sem resposta")) from None


# ------------------------------------------------------------------ chamado pelo criar.sh depois de publicar

def exigir(versao):
    """Diz ao servidor do jogo que esta versão já dá para baixar. As mais velhas param e pedem para atualizar."""
    tabela.update_item(Key={"pk": "SITE", "sk": "A"}, UpdateExpression="SET versao = :v", ExpressionAttributeValues={":v": versao})
    return {"exige": versao}


def configurar(url, email, versao=""):
    """Grava o endereço do site para o jogo e liga os avisos do Asaas. Devolve o que o dono do jogo precisa saber."""
    tabela.put_item(Item={"pk": "SITE", "sk": "A", "url": url, "versao": versao})
    _segredos["t"] = -1e9
    s = segredos()
    if not s["asaas"]:
        return {"loja": "sem chave"}
    try:
        meus = [w for w in asaas("GET", "/webhooks?limit=100")["data"] if w["name"] == "Whey to a Million"]
        d = {"name": "Whey to a Million", "url": url + "/asaas/aviso", "sendType": "SEQUENTIALLY", "enabled": True, "interrupted": False, "authToken": s["aviso"], "events": AVISOS}
        if meus:
            asaas("PUT", "/webhooks/" + meus[0]["id"], d)
        elif email:
            asaas("POST", "/webhooks", {**d, "email": email, "apiVersion": 3})
        else:
            return {"loja": "sem e-mail"}
    except FalhaAsaas as e:
        return {"loja": "erro", "motivo": f"{e.codigo} {e.texto}"}
    return {"loja": "teste" if em_teste() else "aberta" if aberta() else "falta vendedor"}
