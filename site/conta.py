"""A conta do jogador (ficha 09): cadastro e entrada pelo e-mail, com um código de 6 números. Não existe senha.

O que fica na mesma tabela da loja:
  CONTA#<número>   / A   o e-mail, quando foi criada, os pedidos e os cupons dela
  EMAIL#<resumo>   / A   de que conta é o e-mail
  ENTRAR#<passe>   / A   um código pedido. Vale 10 minutos, uma vez, e só no navegador ou no lançador que pediu
  ACESSO#<resumo>  / A   um computador que entrou pelo lançador. Quem renova o prazo é o servidor do jogo, a cada uso

Sem REMETENTE, o endereço que envia os códigos, nada disto aparece no site.
"""
import hmac
import json
import os
import random
import re
import secrets
import time
import urllib.request
from html import escape

import boto3
from boto3.dynamodb.conditions import Attr
from botocore.config import Config
from botocore.exceptions import BotoCoreError, ClientError

import loja
from loja import Erro, pegar

MINUTOS = 10
TENTATIVAS = 5
HORA = 3600
ACESSO_DIAS = 90
COMPUTADORES = 10
POR_EMAIL, POR_LUGAR, NO_DIA = 5, 20, 1000      # códigos por hora para o mesmo e-mail, por hora do mesmo lugar e por dia no site inteiro
VOLTAS = ("/conta", "/baixar", "/comprar", "/comprar?para=presente")
espera = lambda: time.sleep(random.uniform(0.1, 0.3))
_ses = None


def ligada():
    return bool(os.environ.get("REMETENTE"))


def email_certo(texto):
    x = str(texto).strip().lower()
    return x if len(x) <= 254 and re.fullmatch(r"[^@\s<>\"'(),:;\[\]\\]{1,64}@([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}", x) else ""


def enviar(para, codigo):
    global _ses
    _ses = _ses or boto3.client("sesv2", config=Config(connect_timeout=3, read_timeout=8, retries={"total_max_attempts": 2}))
    texto = f"O seu código é {codigo}. Ele vale por {MINUTOS} minutos.\n\nDigite só no site ou no lançador do Whey to a Million. Nunca passe este código para ninguém, nem para quem disser que é do suporte.\n\nSe não foi você que pediu, ignore esta mensagem."
    html = "".join(f"<p>{escape(p)}</p>" for p in texto.split("\n\n")).replace(codigo, f'<b style="font-size:24px;letter-spacing:3px">{codigo}</b>')
    conteudo = lambda t: {"Data": t, "Charset": "UTF-8"}
    contato = os.environ.get("CONTATO", "")
    _ses.send_email(FromEmailAddress=os.environ["REMETENTE"], Destination={"ToAddresses": [para]}, **({"ReplyToAddresses": [contato]} if contato else {}),
                    Content={"Simple": {"Subject": conteudo("Código para entrar no Whey to a Million"), "Body": {"Text": conteudo(texto), "Html": conteudo(html)}}})


def _de(email):
    """O número da conta deste e-mail, ou vazio."""
    return (pegar("EMAIL#" + loja._resumo(email)) or {}).get("conta", "")


def pedir(passe, de_onde, email, criar=False, volta=""):
    """Manda um código. Devolve o passe, que só o navegador que pediu conhece.

    Para entrar com um e-mail sem conta, tudo parece igual, mas nada é enviado: assim ninguém descobre aqui quem tem conta.
    """
    email = email_certo(email)
    if not email:
        raise Erro("Este e-mail não está certo. Confira se faltou alguma letra.")
    r = loja._resumo
    if not (loja._cabe("lugar/" + r(loja.segredos()["aviso"] + de_onde)[:24], POR_LUGAR, HORA) and loja._cabe("email/" + r(email)[:24], POR_EMAIL, HORA)):
        raise Erro("Foram muitos códigos pedidos. Espere uma hora e tente de novo.")
    if not loja._cabe("codigos", NO_DIA):
        raise Erro("O site já enviou todos os códigos de hoje. Tente de novo amanhã.")
    passe = passe if re.fullmatch(r"[\w-]{43}", passe or "") else secrets.token_urlsafe(32)
    codigo, vai = f"{secrets.randbelow(10 ** 6):06}", criar or bool(_de(email))
    loja.tabela.put_item(Item={"pk": "ENTRAR#" + r(passe), "sk": "A", "email": email, "codigo": r(passe + codigo) if vai else "nenhum", "criar": criar, "vezes": 0,
                               "volta": volta if volta in VOLTAS else VOLTAS[0], "expira": int(loja.agora()) + MINUTOS * 60})
    if not vai:
        espera()
        return passe
    try:
        enviar(email, codigo)
    except (ClientError, BotoCoreError) as e:
        print("ERRO ao enviar código:", type(e).__name__, e.response["Error"]["Code"] if isinstance(e, ClientError) else "", flush=True)      # sem o e-mail da pessoa
        raise Erro("Não consegui enviar o e-mail agora. Tente de novo em alguns minutos.") from None
    return passe


def pedido(passe):
    """O código que este navegador está esperando, se ainda vale."""
    p = pegar("ENTRAR#" + loja._resumo(passe)) if passe and len(passe) <= 100 else None
    return p if p and int(p["expira"]) > loja.agora() else None


def confirmar(passe, codigo):
    """O código digitado no site. Devolve a sessão nova, já dentro da conta, e para onde ir."""
    n, c, volta = _conferir(passe, codigo)
    return _entrar(passe, n, c), volta


def _conferir(passe, codigo):
    velho = Erro("Este código venceu ou já foi usado. Peça outro.")
    if not pedido(passe):
        raise velho
    pk = "ENTRAR#" + loja._resumo(passe)
    try:      # a tentativa é contada antes de conferir: muitas ao mesmo tempo não passam do limite
        p = loja.tabela.update_item(Key={"pk": pk, "sk": "A"}, UpdateExpression="ADD vezes :u", ExpressionAttributeValues={":u": 1}, ReturnValues="ALL_NEW",
                                    ConditionExpression=Attr("codigo").exists() & Attr("vezes").lt(TENTATIVAS))["Attributes"]
    except ClientError as e:
        if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
            raise Erro("Foram muitas tentativas. Peça outro código.") from None
        raise
    if not hmac.compare_digest(p["codigo"], loja._resumo(passe + re.sub(r"\D", "", str(codigo)[:20]))):
        raise Erro("O código não é este. Confira o e-mail mais recente." if int(p["vezes"]) < TENTATIVAS else "O código não é este, e as tentativas acabaram. Peça outro.")
    try:
        loja.tabela.delete_item(Key={"pk": pk, "sk": "A"}, ConditionExpression=Attr("codigo").eq(p["codigo"]))
    except ClientError as e:
        if e.response["Error"]["Code"] == "ConditionalCheckFailedException":
            raise velho from None
        raise
    n = _de(p["email"]) or (_criar(p["email"]) if p["criar"] else "")
    c = pegar("CONTA#" + n) if n else None
    if not c:
        raise velho      # a conta foi apagada enquanto o código estava no caminho
    return n, c, p["volta"]


def _criar(email):
    n, t = secrets.token_hex(12), int(loja.agora())
    loja.tudo_ou_nada(("Put", {"Item": {"pk": "EMAIL#" + loja._resumo(email), "sk": "A", "conta": n}, "ConditionExpression": Attr("pk").not_exists()}),
                      ("Put", {"Item": {"pk": "CONTA#" + n, "sk": "A", "email": email, "criada": t, "aceitou": t, "vez": 0}, "ConditionExpression": Attr("pk").not_exists()}))
    return _de(email)      # se dois cadastros chegaram juntos, vale o primeiro


def _entrar(velha, n, c):
    """Uma sessão com número novo: quem conhecia o de antes não entra junto. O que o navegador tinha passa para a conta."""
    s = loja._sessao(velha) or {}
    nova = secrets.token_urlsafe(32)
    loja.tabela.put_item(Item={"pk": "SESSAO#" + loja._resumo(nova), "sk": "A", "conta": n, "vez": c["vez"], "expira": int(loja.agora()) + loja.DIAS_SESSAO * loja.DIA})
    if "conta" not in s:
        for k in s.get("chaves", ()):
            if loja.reservar(k, n):
                loja.juntar(n, chaves=k)
        for k in s.get("pedidos", ()):
            if loja.reservar(k, n, "PEDIDO#"):
                loja.juntar(n, pedidos=k)
    loja.sair(velha)
    return nova


def minha(sessao):
    """A conta deste navegador, ou nada."""
    s = loja._sessao(sessao)
    return s["dono"] if s and "conta" in s else None


# ------------------------------------------------------------------ os computadores que entraram pelo lançador

def conectar(passe, codigo, computador):
    """O código digitado no lançador. Devolve o acesso, que só aquele computador guarda, e a conta."""
    n, c, _ = _conferir(passe, codigo)
    acesso, t = secrets.token_hex(32), int(loja.agora())
    r = loja._resumo(acesso)
    antigos = computadores(c)
    for a in antigos[COMPUTADORES - 1:]:      # o que entrou há mais tempo dá o lugar
        _soltar(n, a["n"])
    loja.tabela.put_item(Item={"pk": "ACESSO#" + r, "sk": "A", "conta": n, "computador": " ".join(re.sub(r"[^\w .\-]", " ", str(computador)).split())[:40] or "Computador", "criado": t, "expira": t + ACESSO_DIAS * loja.DIA})
    loja.juntar(n, acessos=r)
    return acesso, c


def computadores(c):
    """Os que ainda valem, do mais novo para o mais antigo."""
    return sorted((a for a in loja._varios("ACESSO#", c.get("acessos", ())).values() if int(a["expira"]) > loja.agora()), key=lambda a: -a["criado"])


def do_computador(acesso):
    """A conta deste computador, ou nada."""
    a = pegar("ACESSO#" + loja._resumo(acesso)) if isinstance(acesso, str) and re.fullmatch(r"[0-9a-f]{64}", acesso) else None
    return pegar("CONTA#" + a["conta"]) if a and int(a["expira"]) > loja.agora() else None


def _soltar(n, r):
    loja.tabela.delete_item(Key={"pk": "ACESSO#" + r, "sk": "A"})
    loja.tabela.update_item(Key={"pk": "CONTA#" + n, "sk": "A"}, UpdateExpression="DELETE acessos :r", ExpressionAttributeValues={":r": {r}}, ConditionExpression=Attr("email").exists())


def desconectar(sessao, r):
    c = minha(sessao)
    if c and r in c.get("acessos", ()):
        _soltar(c["pk"][6:], r)


def desligar(acesso):
    """O lançador saiu da conta."""
    c = do_computador(acesso)
    if c:
        _soltar(c["pk"][6:], loja._resumo(acesso))


def trazer(c, cupom, semente):
    """O cupom que este computador já usava entra na conta. Se é de outra, continua valendo, mas fica com ela. Devolve o cupom."""
    k = loja.abrir(cupom, semente) if cupom else None
    if k and loja.reservar(k["n"], c["pk"][6:]):
        loja.juntar(c["pk"][6:], chaves=k["n"])
    return k


def cupom_de(c):
    """O cupom da conta que baixa o jogo agora, ou nada. Um de teste só serve se não houver outro."""
    ks = [loja.chave(k["n"]) for k in loja.tem(c)["chaves"]]
    return next(iter(sorted(filter(None, ks), key=lambda k: k["teste"])), None)


def no_jogo(rota, corpo):
    """Fala com o servidor do jogo, o único que mexe nos dados dos jogadores."""
    p = urllib.request.Request(os.environ["JOGO"] + rota, data=json.dumps(corpo).encode(), headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(p, timeout=10) as r:
        return json.load(r)


def sair_de_todos(sessao):
    c = minha(sessao)
    if c:
        loja.tabela.update_item(Key={"pk": c["pk"], "sk": "A"}, UpdateExpression="ADD vez :u", ExpressionAttributeValues={":u": 1}, ConditionExpression=Attr("email").exists())


def dados(sessao):
    """Tudo o que o site guarda desta pessoa."""
    c, m = minha(sessao), loja.meus(sessao)
    return {"email": c["email"], "conta_criada_em": int(c["criada"]), "termos_aceitos_em": int(c["aceitou"]),
            "compras": [{"tipo": p["tipo"], "valor": p["valor"], "situacao": p["estado"], "criada_em": int(p["criado"]), **({"paga_em": int(p["pago_em"])} if "pago_em" in p else {})} for p in m["pedidos"]],
            "computadores": [{"nome": a["computador"], "entrou_em": int(a["criado"])} for a in computadores(c)],
            "cupons": [loja.bonito(k.get("mostra", k["n"])) for k in m["chaves"]]}


def apagar(sessao):
    """Some com a conta, o e-mail e o jogador dela. Os cupons continuam valendo para quem os anotou, e a compra fica pelo prazo dos impostos."""
    c = minha(sessao)
    if not c:
        return
    if "jogador" in c:      # primeiro o jogo: se ele não responder, nada é apagado e a pessoa tenta de novo
        passe = secrets.token_hex(32)
        pk = "ACESSO#" + loja._resumo(passe)
        loja.tabela.put_item(Item={"pk": pk, "sk": "A", "conta": c["pk"][6:], "expira": int(loja.agora()) + 120})
        try:
            no_jogo("/apagar", {"acesso": passe, "tudo": True})
        except (OSError, ValueError) as e:
            print("ERRO ao apagar o jogador:", type(e).__name__, flush=True)
            raise Erro("Não consegui apagar agora. Tente de novo em um minuto.") from None
        finally:
            loja.tabela.delete_item(Key={"pk": pk, "sk": "A"})
    if not loja.tudo_ou_nada(("Delete", {"Key": {"pk": c["pk"], "sk": "A"}}), ("Delete", {"Key": {"pk": "EMAIL#" + loja._resumo(c["email"]), "sk": "A"}})):
        raise Erro("Não consegui apagar agora. Tente de novo em um minuto.")
    for r in c.get("acessos", ()):
        loja.tabela.delete_item(Key={"pk": "ACESSO#" + r, "sk": "A"})
    for k in c.get("chaves", ()):
        loja.soltar(k, c["pk"][6:])
    for k in c.get("pedidos", ()):
        loja.soltar(k, c["pk"][6:], "PEDIDO#")
    loja.sair(sessao)
