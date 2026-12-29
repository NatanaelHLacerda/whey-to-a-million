"""A conta do jogador (ficha 09): nome de usuário e senha. Nenhum e-mail é pedido nem enviado.

O que fica na mesma tabela da loja:
  CONTA#<número>   / A   o nome de usuário (no campo `email`: é por ele que o servidor do jogo sabe que a conta existe), a senha
                         embaralhada, quando foi criada, os pedidos e os cupons dela
  EMAIL#<resumo>   / A   de que conta é o nome de usuário
  ACESSO#<resumo>  / A   um computador que entrou pelo lançador. Quem renova o prazo é o servidor do jogo, a cada uso

Quem esquece a senha entra com o código de recuperação, mostrado uma vez no cadastro.
Para fechar as contas (na Steam, o login é dela), basta LIGADA = False: nada disto aparece mais no site nem no lançador.
"""
import hashlib
import hmac
import json
import os
import re
import secrets
import unicodedata
import urllib.request

from boto3.dynamodb.conditions import Attr
from botocore.exceptions import ClientError

import loja
from loja import Erro, pegar

LIGADA = True
HORA = 3600
ACESSO_DIAS = 90
COMPUTADORES = 10
SENHA_MIN, SENHA_MAX = 8, 100
CRIAR_POR_LUGAR, ENTRAR_POR_LUGAR, ENTRAR_POR_CONTA, NO_DIA = 10, 30, 20, 1000      # por hora do mesmo lugar, por hora na mesma conta, e cadastros por dia no site inteiro
COMUNS = {"12345678", "123456789", "1234567890", "87654321", "11111111", "00000000", "password", "password1", "senha123", "senha1234", "minhasenha", "qwertyui", "qwerty123", "abcd1234", "abc12345", "wheytoamillion"}
VOLTAS = ("/conta", "/baixar", "/comprar", "/comprar?para=presente")


def ligada():
    return LIGADA


def usuario_certo(texto):
    x = str(texto).strip().lower()
    return x if re.fullmatch(r"[a-z0-9][a-z0-9_.-]{2,19}", x) else ""


def _embaralhar(senha, sal):
    return hashlib.scrypt(unicodedata.normalize("NFKC", senha).encode("utf-8", "replace"), salt=sal, n=2 ** 14, r=8, p=5, dklen=32)


def _senha_nova(usuario, senha):
    """O que o banco guarda de uma senha. Recusa as que outra pessoa acertaria de primeira."""
    if not SENHA_MIN <= len(senha) <= SENHA_MAX:
        raise Erro(f"A senha precisa ter de {SENHA_MIN} a {SENHA_MAX} letras, números ou sinais.")
    if senha.lower() in COMUNS or len(set(senha)) < 3 or usuario in senha.lower():
        raise Erro("Esta senha é fácil de adivinhar. Escolha outra, sem o seu nome de usuário.")
    sal = secrets.token_bytes(16)
    return sal.hex() + _embaralhar(senha, sal).hex()


def _confere(guardada, senha):
    """Sem conta, faz a mesma conta e demora o mesmo: assim ninguém descobre pelo tempo quem existe."""
    b = bytes.fromhex(guardada or "00" * 48)
    igual = hmac.compare_digest(b[16:], _embaralhar(senha[:SENHA_MAX + 1], b[:16]))
    return igual and bool(guardada)


def _codigo_novo():
    """O código de recuperação, que a pessoa vê uma vez, e o que o banco guarda dele."""
    n = loja._codigo()
    return "CONTA-" + loja.bonito(n), loja._resumo("recuperar/" + n)


def _de(usuario):
    """O número da conta deste usuário, ou vazio."""
    return (pegar("EMAIL#" + loja._resumo(usuario)) or {}).get("conta", "")


def _limite(de_onde, usuario):
    """Conta a tentativa antes de conferir: muitas ao mesmo tempo não passam do limite."""
    r = loja._resumo
    if not (loja._cabe("entrar/" + r(loja.segredos()["aviso"] + de_onde)[:24], ENTRAR_POR_LUGAR, HORA) and loja._cabe("conta/" + r(usuario)[:24], ENTRAR_POR_CONTA, HORA)):
        raise Erro("Foram muitas tentativas. Espere uma hora e tente de novo.")


def criar(sessao, de_onde, usuario, senha):
    """Cadastro. Devolve a sessão, já dentro da conta, e o código de recuperação."""
    u = usuario_certo(usuario)
    if not u:
        raise Erro("O nome de usuário precisa ter de 3 a 20 letras sem acento e números. Também vale ponto, traço e _, menos no começo.")
    if not loja._cabe("cadastro/" + loja._resumo(loja.segredos()["aviso"] + de_onde)[:24], CRIAR_POR_LUGAR, HORA):
        raise Erro("Foram muitos cadastros daqui. Espere uma hora e tente de novo.")
    guardada = _senha_nova(u, senha)
    if _de(u):
        raise Erro("Este nome de usuário já existe. Escolha outro.")
    if not loja._cabe("cadastros", NO_DIA):
        raise Erro("O site já fez todos os cadastros de hoje. Tente de novo amanhã.")
    n, t, (codigo, resumo) = secrets.token_hex(12), int(loja.agora()), _codigo_novo()
    c = {"pk": "CONTA#" + n, "sk": "A", "email": u, "senha": guardada, "recuperar": resumo, "criada": t, "aceitou": t, "vez": 0}
    if not loja.tudo_ou_nada(("Put", {"Item": {"pk": "EMAIL#" + loja._resumo(u), "sk": "A", "conta": n}, "ConditionExpression": Attr("pk").not_exists()}),
                             ("Put", {"Item": c, "ConditionExpression": Attr("pk").not_exists()})):
        raise Erro("Este nome de usuário já existe. Escolha outro.")
    return _entrar(sessao, n, c), codigo


def _conferir(de_onde, usuario, senha):
    """O número da conta e a conta, se o usuário e a senha estão certos. O erro não diz qual dos dois está errado."""
    u = usuario_certo(usuario)
    _limite(de_onde, u or "?")
    n = _de(u) if u else ""
    c = pegar("CONTA#" + n) if n else None
    if not _confere(c and c.get("senha"), senha):
        raise Erro("O usuário ou a senha não está certo.")
    return n, c


def entrar(sessao, de_onde, usuario, senha):
    return _entrar(sessao, *_conferir(de_onde, usuario, senha))


def recuperar(sessao, de_onde, usuario, codigo, senha):
    """Senha nova com o código de recuperação. Tudo o que estava conectado sai, porque a senha pode ter vazado. Devolve a sessão e o código novo."""
    u = usuario_certo(usuario)
    _limite(de_onde, u or "?")
    n = _de(u) if u else ""
    c = pegar("CONTA#" + n) if n else None
    dado = loja._resumo("recuperar/" + re.sub(r"[^A-Z0-9]", "", codigo.upper())[-16:])
    if not hmac.compare_digest((c or {}).get("recuperar", "-" * 64), dado):
        raise Erro("O usuário ou o código não está certo.")
    c, novo = _trocar(c, senha, Attr("recuperar").eq(dado))
    for r in c.get("acessos", ()):
        _soltar(n, r)
    return _entrar(sessao, n, c), novo


def trocar_senha(sessao, de_onde, atual, senha):
    """Pela Minha conta. Os outros navegadores saem; os computadores com o jogo continuam. Devolve a sessão e o código novo."""
    c = minha(sessao)
    n, c = _conferir(de_onde, c["email"], atual)
    c, novo = _trocar(c, senha, Attr("senha").eq(c["senha"]))
    return _entrar(sessao, n, c), novo


def _trocar(c, senha, se):
    guardada, (codigo, resumo) = _senha_nova(c["email"], senha), _codigo_novo()
    try:
        c = loja.tabela.update_item(Key={"pk": c["pk"], "sk": "A"}, UpdateExpression="SET senha = :s, recuperar = :r ADD vez :u", ExpressionAttributeValues={":s": guardada, ":r": resumo, ":u": 1},
                                    ConditionExpression=se, ReturnValues="ALL_NEW")["Attributes"]
    except ClientError as e:
        if e.response["Error"]["Code"] == "ConditionalCheckFailedException":      # o mesmo código usado duas vezes ao mesmo tempo
            raise Erro("A senha já foi trocada. Entre com a nova.") from None
        raise
    return c, codigo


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

def conectar(de_onde, usuario, senha, computador):
    """O usuário e a senha digitados no lançador. Devolve o acesso, que só aquele computador guarda, e a conta."""
    n, c = _conferir(de_onde, usuario, senha)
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
    return {"usuario": c["email"], "conta_criada_em": int(c["criada"]), "termos_aceitos_em": int(c["aceitou"]),
            "compras": [{"tipo": p["tipo"], "valor": p["valor"], "situacao": p["estado"], "criada_em": int(p["criado"]), **({"paga_em": int(p["pago_em"])} if "pago_em" in p else {})} for p in m["pedidos"]],
            "computadores": [{"nome": a["computador"], "entrou_em": int(a["criado"])} for a in computadores(c)],
            "cupons": [loja.bonito(k.get("mostra", k["n"])) for k in m["chaves"]]}


def apagar(sessao):
    """Some com a conta, o nome de usuário e o jogador dela. Os cupons continuam valendo para quem os anotou, e a compra fica pelo prazo dos impostos."""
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
