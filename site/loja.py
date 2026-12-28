"""A loja do VIP: quem é o jogador, os pedidos e o Pix pelo Asaas.

O site usa a mesma tabela do servidor do jogo (veja servidor/funcao.py). O que ele guarda:
  SESSAO#<código>  / A                 quem está usando o site neste navegador. Vale 1 dia
  PEDIDO#<número>  / A                 cada compra. O número é também o código que leva o VIP para outro computador
  JOG#<jogador>    / PED#<hora>#<nº>   as compras de cada jogador
  JOG#<jogador>    / A                 campo `vip`: a hora em que o VIP acaba

Nome e CPF vão direto para o Asaas e não são guardados aqui. Quem decide se um pedido está pago é sempre o
Asaas, perguntado na hora: o aviso que chega e a página do jogador só servem para fazer a pergunta.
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
from boto3.dynamodb.conditions import Attr, ConditionExpressionBuilder, Key
from botocore.exceptions import ClientError

DIA = 86400
LETRAS = "23456789ABCDEFGHJKMNPQRSTVWXYZ"
NUMERO = r"[%s]{16}" % LETRAS
PAGO = {"RECEIVED", "CONFIRMED"}
DEVOLVIDO = {"REFUNDED", "REFUND_REQUESTED", "REFUND_IN_PROGRESS", "CHARGEBACK_REQUESTED", "CHARGEBACK_DISPUTE", "AWAITING_CHARGEBACK_REVERSAL"}
AVISOS = ["PAYMENT_CONFIRMED", "PAYMENT_RECEIVED", "PAYMENT_REFUNDED", "PAYMENT_REFUND_IN_PROGRESS", "PAYMENT_REFUND_DENIED", "PAYMENT_CHARGEBACK_REQUESTED",
          "PAYMENT_CHARGEBACK_DISPUTE", "PAYMENT_AWAITING_CHARGEBACK_REVERSAL"]
DIAS_VIP, DIAS_TESTE = 30, 1          # no ambiente de testes do Asaas o VIP dura só 1 dia
ARREPENDER = 7 * DIA                  # Código de Defesa do Consumidor, art. 49
PEDIDOS_POR_DIA = 5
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
    if not s["asaas"] or not s["aviso"]:
        return False
    return em_teste() or bool(os.environ.get("VENDEDOR") and os.environ.get("CONTATO"))


def preco():
    return round(float(os.environ.get("PRECO") or 29.9), 2)


def dias():
    return DIAS_TESTE if em_teste() else DIAS_VIP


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


def mudar(pk, sk, condicao, **campos):
    """Muda os campos se a condição ainda vale. Falso se não valia mais."""
    try:
        tabela.update_item(Key={"pk": pk, "sk": sk}, ConditionExpression=condicao, UpdateExpression="SET " + ", ".join(f"#c{i} = :c{i}" for i in range(len(campos))),
                           ExpressionAttributeNames={f"#c{i}": k for i, k in enumerate(campos)}, ExpressionAttributeValues={f":c{i}": v for i, v in enumerate(campos.values())})
        return True
    except ClientError as e:
        if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
            return False
        raise


# ------------------------------------------------------------------ quem é o jogador

def _resumo(x):
    return hashlib.sha256(x.encode()).hexdigest()


def entrar(codigo):
    """Troca o código do jogo, que vale uma vez, por uma sessão neste navegador."""
    codigo = re.sub(r"[^A-Z0-9]", "", codigo.upper()[:40])
    if not re.fullmatch(r"[%s]{8}" % LETRAS, codigo):
        raise Erro("O código tem 8 letras e números, como ABCD-2345. Ele aparece no jogo, no botão VIP.")
    velho = tabela.delete_item(Key={"pk": "ENTRA#" + _resumo(codigo), "sk": "A"}, ReturnValues="ALL_OLD").get("Attributes")
    if not velho or int(velho["expira"]) < agora():
        raise Erro("Este código venceu ou já foi usado. Clique de novo em VIP, no jogo, para receber outro.")
    sessao = secrets.token_urlsafe(32)
    tabela.put_item(Item={"pk": "SESSAO#" + _resumo(sessao), "sk": "A", "jog": velho["jog"], "expira": int(agora()) + DIA})
    return sessao


def jogador(sessao):
    """{"jog", "nome", "vip"} de quem está no site, ou nada."""
    if not sessao or len(sessao) > 100:
        return None
    s = pegar("SESSAO#" + _resumo(sessao))
    if not s or int(s["expira"]) < agora():
        return None
    eu = pegar("JOG#" + s["jog"])
    return {"jog": s["jog"], "nome": eu["nome"], "vip": int(eu.get("vip", 0))} if eu else None


def sair(sessao):
    if sessao:
        tabela.delete_item(Key={"pk": "SESSAO#" + _resumo(sessao), "sk": "A"})


# ------------------------------------------------------------------ pedidos

def pedidos(jog):
    """As compras do jogador, da mais nova para a mais antiga."""
    q = {"KeyConditionExpression": Key("pk").eq("JOG#" + jog) & Key("sk").begins_with("PED#"), "ScanIndexForward": False, "ConsistentRead": True, "Limit": 100}
    ns = [i["sk"].rsplit("#", 1)[1] for i in tabela.query(**q)["Items"]]
    if not ns:
        return []
    r = banco.batch_get_item(RequestItems={tabela.name: {"Keys": [{"pk": "PEDIDO#" + n, "sk": "A"} for n in ns], "ConsistentRead": True}})
    achei = {i["pk"][7:]: i for i in r["Responses"].get(tabela.name, [])}
    return [{**achei[n], "n": n} for n in ns if n in achei and achei[n]["jog"] == jog]


def refazer_vip(jog):
    """O fim do VIP é sempre recalculado a partir das compras pagas. Por isso, repetir não soma duas vezes."""
    for _ in range(6):
        eu = pegar("JOG#" + jog)
        if not eu:
            return 0
        fim = 0
        for p in sorted((p for p in pedidos(jog) if p["estado"] == "pago"), key=lambda p: p["pago_em"]):
            fim = max(fim, int(p["pago_em"])) + int(p["dias"]) * DIA
        if mudar("JOG#" + jog, "A", Attr("vip").eq(eu["vip"]) if "vip" in eu else Attr("pk").exists() & Attr("vip").not_exists(), vip=fim):
            mudar("JOG#" + jog, "FAZ", Attr("pk").exists(), vip=fim)      # o cartão da lista de fazendas
            return fim
    raise RuntimeError("o VIP mudou várias vezes ao mesmo tempo")


def cpf_certo(texto):
    d = [int(c) for c in re.sub(r"\D", "", texto)]
    if len(d) != 11 or len(set(d)) == 1:
        return ""
    for n in (9, 10):
        if sum(a * b for a, b in zip(d[:n], range(n + 1, 1, -1))) * 10 % 11 % 10 != d[n]:
            return ""
    return "".join(map(str, d))


def comprar(eu, nome, cpf):
    """Cria o pedido e o Pix. Um pedido aberto há menos de 1 hora é aproveitado."""
    if not aberta():
        raise Erro("A loja ainda não está aberta.")
    t = int(agora())
    meus = pedidos(eu["jog"])
    if any(p["estado"] == "aberto" and int(p["criado"]) > t - 3600 for p in meus):
        return
    if sum(int(p["criado"]) > t - DIA for p in meus) >= PEDIDOS_POR_DIA:
        raise Erro("Você já abriu muitos pedidos hoje. Tente de novo amanhã.")
    nome = " ".join(nome.split())
    if not re.fullmatch(r"[^\W\d_][\w .'\-]{4,99}", nome) or " " not in nome:
        raise Erro("Escreva o nome completo de quem vai pagar.")
    cpf = cpf_certo(cpf)
    if not cpf:
        raise Erro("Este CPF não está certo. Confira os números.")
    n = "".join(secrets.choice(LETRAS) for _ in range(16))
    p = {"pk": "PEDIDO#" + n, "sk": "A", "jog": eu["jog"], "estado": "criando", "valor": str(preco()), "dias": dias(), "teste": em_teste(), "criado": t, "expira": t + 400 * DIA}
    if not tudo_ou_nada(("Put", {"Item": p}), ("Put", {"Item": {"pk": "JOG#" + eu["jog"], "sk": f"PED#{t:011d}#{n}"}}),
                        ("ConditionCheck", {"Key": {"pk": "JOG#" + eu["jog"], "sk": "A"}, "ConditionExpression": Attr("pk").exists()})):
        raise Erro("Não consegui criar o pedido. Tente de novo.")
    try:
        cliente = asaas("POST", "/customers", {"name": nome, "cpfCnpj": cpf, "notificationDisabled": True, "externalReference": n})
        cobranca = asaas("POST", "/payments", {"customer": cliente["id"], "billingType": "PIX", "value": preco(), "dueDate": datetime.fromtimestamp(t, BRASILIA).strftime("%Y-%m-%d"),
                                               "description": f"Whey to a Million: VIP de {dias()} dia{'s' if dias() > 1 else ''}", "externalReference": n})
        # guardada antes do QR: daqui em diante ela já pode ser paga
        mudar("PEDIDO#" + n, "A", Attr("estado").eq("criando"), cobranca=cobranca["id"])
        qr = asaas("GET", f"/payments/{cobranca['id']}/pixQrCode")
        if not re.fullmatch(r"[A-Za-z0-9+/=\s]{50,200000}", qr["encodedImage"]):
            raise FalhaAsaas(0, "QR Code torto")
        mudar("PEDIDO#" + n, "A", Attr("estado").eq("criando"), estado="aberto", copia=qr["payload"], qr="".join(qr["encodedImage"].split()))
    except (FalhaAsaas, KeyError) as e:
        print("ERRO ao criar cobrança:", type(e).__name__, e, flush=True)
        mudar("PEDIDO#" + n, "A", Attr("estado").eq("criando"), estado="falhou")
        if isinstance(e, FalhaAsaas) and e.codigo == 400 and e.texto:
            raise Erro("O Asaas não aceitou: " + e.texto) from None
        raise Erro("O Asaas não respondeu. Nada foi cobrado. Tente de novo em um minuto.") from None


def acertar(n):
    """Pergunta ao Asaas como está a cobrança e deixa o pedido e o VIP iguais. Pode repetir à vontade."""
    p = pegar("PEDIDO#" + n)
    if not p or not p.get("cobranca"):
        return None
    if p["teste"] != em_teste():
        return p["estado"]      # compra feita no outro ambiente do Asaas
    c = asaas("GET", "/payments/" + p["cobranca"])
    if c.get("externalReference") != n or c.get("id") != p["cobranca"]:
        raise RuntimeError("a cobrança não é deste pedido")
    velho, s = p["estado"], c["status"]
    novo = "pago" if s in PAGO and round(float(c["value"]), 2) >= float(p["valor"]) else "devolvido" if s in DEVOLVIDO and velho in ("pago", "devolvido") else velho
    if novo != velho:
        campos = {"estado": novo, "mudou": int(agora())}
        if novo == "pago" and "pago_em" not in p:
            campos.update(pago_em=int(agora()), expira=int(agora()) + 6 * 365 * DIA)      # guardado pelo prazo dos impostos
        mudar("PEDIDO#" + n, "A", Attr("estado").eq(velho), **campos)
    p = pegar("PEDIDO#" + n)
    if p["estado"] in ("pago", "devolvido"):
        refazer_vip(p["jog"])
    return p["estado"]


def olhar(eu):
    """A página pergunta a cada poucos segundos. Se o aviso do Asaas falhar, isto resolve sozinho."""
    meu = next((p for p in pedidos(eu["jog"]) if p["estado"] == "aberto"), None)
    if not meu:
        return None
    t = int(agora())
    if t - int(meu.get("olhado", 0)) >= 15 and mudar("PEDIDO#" + meu["n"], "A", Attr("olhado").eq(meu["olhado"]) if "olhado" in meu else Attr("olhado").not_exists(), olhado=t):
        try:
            return acertar(meu["n"])
        except FalhaAsaas as e:
            print("ERRO ao olhar pedido:", e, flush=True)
    return "aberto"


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


def _meu(eu, n):
    p = next((p for p in pedidos(eu["jog"]) if p["n"] == n), None)
    if not p:
        raise Erro("Não achei este pedido.")
    return p


def pode_devolver(p):
    return p["estado"] == "pago" and agora() - int(p["pago_em"]) <= ARREPENDER


def devolver(eu, n):
    """Arrependimento em até 7 dias: devolve tudo pelo mesmo Pix e tira o VIP."""
    p = _meu(eu, n)
    if not pode_devolver(p):
        raise Erro("O prazo de 7 dias deste pedido já passou.")
    try:
        asaas("POST", f"/payments/{p['cobranca']}/refund", {"description": "Arrependimento em até 7 dias"})
        acertar(n)
    except FalhaAsaas as e:
        print("ERRO ao devolver:", n[:4], e, flush=True)
        contato = os.environ.get("CONTATO", "")
        raise Erro("Não consegui devolver agora. " + (f"Escreva para {contato} com o código do pedido." if contato else "Tente de novo mais tarde.")) from None


def simular(eu):
    """Só no ambiente de testes: paga o Pix de mentira."""
    p = next((p for p in pedidos(eu["jog"]) if p["estado"] == "aberto"), None)
    if not em_teste() or not p:
        raise Erro("Não há pedido de teste aberto.")
    try:
        asaas("POST", f"/sandbox/payment/{p['cobranca']}/confirm", {})
        acertar(p["n"])
    except FalhaAsaas as e:
        print("ERRO ao simular:", e, flush=True)
        raise Erro("O Asaas não confirmou o teste: " + (e.texto or "sem resposta")) from None


def resgatar(eu, codigo):
    """Leva para este jogador o VIP comprado em outro computador."""
    n = re.sub(r"[^A-Z0-9]", "", codigo.upper()[:60])
    p = pegar("PEDIDO#" + n) if re.fullmatch(NUMERO, n) else None
    if not p or p["estado"] != "pago":
        raise Erro("Não achei uma compra paga com este código.")
    velho = p["jog"]
    if velho == eu["jog"]:
        raise Erro("Este VIP já está neste jogador.")
    leva = {q["n"]: q for q in pedidos(velho) if q["estado"] == "pago"}
    leva[n] = {**p, "n": n}
    acoes = [("ConditionCheck", {"Key": {"pk": "JOG#" + eu["jog"], "sk": "A"}, "ConditionExpression": Attr("pk").exists()})]
    for q in list(leva.values())[:30]:
        sk = f"PED#{int(q['criado']):011d}#{q['n']}"
        acoes += [("Update", {"Key": {"pk": "PEDIDO#" + q["n"], "sk": "A"}, "UpdateExpression": "SET jog = :novo", "ExpressionAttributeValues": {":novo": eu["jog"]}, "ConditionExpression": Attr("jog").eq(velho)}),
                  ("Delete", {"Key": {"pk": "JOG#" + velho, "sk": sk}}), ("Put", {"Item": {"pk": "JOG#" + eu["jog"], "sk": sk}})]
    if not tudo_ou_nada(*acoes):
        raise Erro("Não consegui trazer o VIP agora. Tente de novo.")
    refazer_vip(velho)
    refazer_vip(eu["jog"])


# ------------------------------------------------------------------ chamado pelo criar.sh depois de publicar

def configurar(url, email):
    """Grava o endereço do site para o jogo e liga os avisos do Asaas. Devolve o que o dono do jogo precisa saber."""
    tabela.put_item(Item={"pk": "SITE", "sk": "A", "url": url})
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
