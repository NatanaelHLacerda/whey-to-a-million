"""O site do Whey to a Million. Um programa só, sem nada além do boto3.

Neste computador ou em qualquer Docker, atende na porta PORTA (8080). Na AWS, a mesma imagem roda no Lambda:
quando existe AWS_LAMBDA_RUNTIME_API, em vez de abrir uma porta, ele busca os pedidos na fila do Lambda.
"""
import base64
import gzip
import hashlib
import json
import mimetypes
import os
import re
import time
import traceback
import urllib.request
from http.cookies import CookieError, SimpleCookie
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qsl, quote, urlsplit

import boto3
from botocore.config import Config

import loja
import paginas

AQUI = os.path.dirname(os.path.abspath(__file__))
HTML = "text/html; charset=utf-8"
JSON = "application/json; charset=utf-8"
SEGURO = {"content-security-policy": "default-src 'none'; style-src 'self'; script-src 'self'; font-src 'self'; img-src 'self' data:; connect-src 'self'; form-action 'self'; base-uri 'none'; frame-ancestors 'none'",
          "x-content-type-options": "nosniff", "referrer-policy": "same-origin", "strict-transport-security": "max-age=31536000", "permissions-policy": "camera=(), microphone=(), geolocation=(), payment=()"}


def ler(nome):
    with open(os.path.join(AQUI, nome), encoding="utf-8") as f:
        return f.read()


def _json(nome, padrao):
    try:
        return json.loads(ler(nome))
    except FileNotFoundError:
        return padrao


VERSAO = _json("versao.json", {})            # posto pela fabricação: que arquivos esta versão do jogo tem
paginas.VERSAO = VERSAO
paginas.NOVIDADES = _json("novidades.json", [])
ARQUIVOS = {a["arquivo"]: a for g in ("lancador", "motor") for a in VERSAO.get(g, {}).values()}
if VERSAO:
    ARQUIVOS[VERSAO["jogo"]["arquivo"]] = VERSAO["jogo"]

ESTATICO = {}
for raiz, _, nomes in os.walk(os.path.join(AQUI, "estatico")):
    for n in nomes:
        with open(os.path.join(raiz, n), "rb") as f:
            b = f.read()
        caminho = os.path.relpath(os.path.join(raiz, n), AQUI).replace(os.sep, "/")
        ESTATICO["/" + caminho] = (b, {".woff2": "font/woff2", ".webp": "image/webp"}.get(os.path.splitext(n)[1]) or mimetypes.guess_type(n)[0] or "application/octet-stream")
        paginas.MARCA["/" + caminho] = hashlib.sha256(b).hexdigest()[:10]


class Resposta:
    def __init__(s, corpo=b"", codigo=200, tipo=HTML, **cab):
        s.corpo, s.codigo, s.biscoitos = corpo.encode() if isinstance(corpo, str) else corpo, codigo, []
        s.cab = {"content-type": tipo, "cache-control": "no-store", **SEGURO, **{k.replace("_", "-"): v for k, v in cab.items()}}


def ir(para):
    return Resposta(codigo=303, location=para)


class Pedido:
    def __init__(s, metodo, caminho, q, cab, corpo, https):
        s.metodo, s.caminho, s.q, s.cab, s.corpo, s.https = metodo, caminho, q, cab, corpo, https
        s.nome = "__Host-sessao" if https else "sessao"
        try:
            b = SimpleCookie(cab.get("cookie", ""))
        except CookieError:
            b = {}
        s.sessao = b[s.nome].value if s.nome in b else ""

    def campos(s):
        return dict(parse_qsl(s.corpo.decode("utf-8", "replace"), keep_blank_values=True)) if len(s.corpo) < 20_000 else {}

    def daqui(s):
        """O formulário veio de uma página nossa, e não de outro site."""
        return urlsplit(s.cab.get("origin", "")).netloc == s.cab.get("host", "-")


# ------------------------------------------------------------------ baixar

_s3 = None


def arquivo(chave):
    """Os arquivos ficam guardados na AWS e saem por um endereço que vale 5 minutos. Há um limite por dia, contra conta alta."""
    global _s3
    a = ARQUIVOS.get(chave)
    if not a:
        return None
    if a["tamanho"] > 10_000_000:
        dia = int(loja.agora() // loja.DIA)
        n = loja.tabela.update_item(Key={"pk": "SITE", "sk": f"BAIXAR#{dia}"}, UpdateExpression="ADD n :u SET expira = :e", ReturnValues="ALL_NEW",
                                    ExpressionAttributeValues={":u": 1, ":e": (dia + 60) * loja.DIA})["Attributes"]["n"]
        if n > int(os.environ.get("BAIXAR_POR_DIA") or 1000):
            return Resposta(paginas.recado("Muitos downloads hoje", "O limite de downloads de hoje acabou. Tente de novo amanhã."), 503)
    if not os.environ.get("BALDE"):      # fora da AWS
        with open(os.path.join(os.environ.get("ARQUIVOS", "arquivos"), chave), "rb") as f:
            return Resposta(f.read(), tipo="application/octet-stream", content_disposition=f'attachment; filename="{a["nome"]}"')
    _s3 = _s3 or boto3.client("s3", config=Config(signature_version="s3v4", s3={"addressing_style": "virtual"}))
    return Resposta(codigo=302, location=_s3.generate_presigned_url("get_object", ExpiresIn=300, Params={
        "Bucket": os.environ["BALDE"], "Key": chave, "ResponseContentDisposition": f'attachment; filename="{a["nome"]}"'}))


# ------------------------------------------------------------------ quem está com a fazenda aberta

_faz = {"t": -1e9, "lista": []}


def fazendas():
    if time.time() - _faz["t"] > 30 and os.environ.get("JOGO"):
        _faz["t"] = time.time()
        try:
            with urllib.request.urlopen(os.environ["JOGO"] + "/fazendas", timeout=3) as r:
                _faz["lista"] = [{"nome": str(f["nome"])[:16], "fat": int(f["fat"]), "gente": int(f["gente"]), "vip": f.get("vip") is True} for f in json.load(r)["lista"][:8]]
        except Exception as e:
            print("ERRO na lista de fazendas:", type(e).__name__, flush=True)
    return _faz["lista"]


# ------------------------------------------------------------------ entrada

SOLTAS = {"/": paginas.inicio, "/baixar": paginas.baixar, "/novidades": paginas.novidades, "/ajuda": paginas.ajuda, "/termos": paginas.termos, "/privacidade": paginas.privacidade}


def atender(p):
    c = p.caminho
    if c in ESTATICO and p.metodo == "GET":
        b, tipo = ESTATICO[c]
        return Resposta(b, tipo=tipo, cache_control="public, max-age=31536000, immutable" if p.q.get("v") == paginas.MARCA[c] else "public, max-age=3600")
    if p.metodo == "GET":
        if c in SOLTAS:
            return Resposta(SOLTAS[c]())
        if c == "/vip":
            eu = loja.jogador(p.sessao)
            return Resposta(paginas.vip(eu, loja.pedidos(eu["jog"]) if eu else [], p.q.get("aviso", "")))
        if c == "/versao.json":
            return Resposta(json.dumps({**VERSAO, "novidades": paginas.NOVIDADES[:3], "site": ler("versao.txt").strip()}, ensure_ascii=False), tipo=JSON)
        if c.startswith("/arquivo/"):
            return arquivo(c[9:]) or nada()
        if c in ("/baixar/windows", "/baixar/linux"):
            x = VERSAO.get("lancador", {}).get(c[8:])
            return ir("/arquivo/" + quote(x["arquivo"])) if x else nada()
        if c == "/api/fazendas":
            return Resposta(json.dumps(fazendas(), ensure_ascii=False), tipo=JSON)
        if c == "/api/pedido":
            eu = loja.jogador(p.sessao)
            return Resposta(json.dumps({"estado": loja.olhar(eu) if eu else None}), tipo=JSON)
        if c == "/robots.txt":
            return Resposta("User-agent: *\nDisallow: /arquivo/\nDisallow: /api/\n", tipo="text/plain")
        if c == "/favicon.ico":
            return ir("/estatico/img/vaca.svg")
        return nada()
    if p.metodo != "POST":
        return Resposta(paginas.recado("Pedido estranho", "O site não entendeu este pedido."), 405)
    if c == "/asaas/aviso":
        bom = loja.aviso(p.cab.get("asaas-access-token", ""), p.corpo)
        return Resposta("{}", 200 if bom else 401, JSON)
    if not p.daqui():
        return Resposta(paginas.recado("Pedido recusado", "Este pedido não veio de uma página do site."), 403)
    return loja_post(p, c, p.campos())


def loja_post(p, c, d):
    if c == "/vip/entrar":
        try:
            s = loja.entrar(d.get("codigo", ""))
        except loja.Erro as e:
            return Resposta(paginas.vip(None, [], str(e), True), 400)
        r = ir("/vip")
        r.biscoitos.append(f"{p.nome}={s}; Path=/; Max-Age={loja.DIA}; HttpOnly; SameSite=Lax" + ("; Secure" if p.https else ""))
        return r
    if c == "/vip/sair":
        loja.sair(p.sessao)
        r = ir("/vip")
        r.biscoitos.append(f"{p.nome}=; Path=/; Max-Age=0; HttpOnly; SameSite=Lax" + ("; Secure" if p.https else ""))
        return r
    if c not in ("/vip/comprar", "/vip/devolver", "/vip/resgatar", "/vip/simular"):
        return nada()
    eu = loja.jogador(p.sessao)
    if not eu:
        return ir("/vip")
    try:
        if c == "/vip/comprar":
            if d.get("aceito") != "sim":
                raise loja.Erro("Marque a caixa para continuar.")
            loja.comprar(eu, d.get("nome", "")[:200], d.get("cpf", "")[:30])
        elif c == "/vip/devolver":
            if d.get("certeza") != "sim":
                raise loja.Erro("Marque a caixa para confirmar a devolução.")
            loja.devolver(eu, d.get("n", ""))
        elif c == "/vip/resgatar":
            loja.resgatar(eu, d.get("codigo", ""))
        else:
            loja.simular(eu)
    except loja.Erro as e:
        return Resposta(paginas.vip(loja.jogador(p.sessao) or eu, loja.pedidos(eu["jog"]), str(e), True, d if c == "/vip/comprar" else {}), 400)
    return ir("/vip?aviso=" + c[5:])


def nada():
    return Resposta(paginas.recado("Página não encontrada", "Este endereço não existe no site."), 404)


def responder(p):
    """Nunca deixa um erro sem resposta, e o motivo fica só no registro."""
    try:
        r = atender(p)
    except Exception:
        print("ERRO em", p.metodo, p.caminho, traceback.format_exc().replace("\n", " | "), flush=True)
        r = Resposta(paginas.recado("Algo deu errado", "O site não conseguiu responder agora. Tente de novo em um minuto."), 500)
    if len(r.corpo) > 1400 and "gzip" in p.cab.get("accept-encoding", "") and re.match(r"text/|application/(json|javascript)|image/svg", r.cab["content-type"]):
        r.corpo = gzip.compress(r.corpo, 6, mtime=0)
        r.cab.update({"content-encoding": "gzip", "vary": "accept-encoding"})
    return r


# ------------------------------------------------------------------ na AWS

def evento(ev):
    if ev.get("tarefa") == "configurar":       # só quem tem acesso à conta da AWS consegue mandar isto
        return loja.configurar(ev["url"], ev.get("email", ""))
    corpo = ev.get("body") or ""
    corpo = base64.b64decode(corpo) if ev.get("isBase64Encoded") else corpo.encode()
    cab = {k.lower(): v for k, v in (ev.get("headers") or {}).items()}
    if ev.get("cookies"):
        cab["cookie"] = "; ".join(ev["cookies"])
    r = responder(Pedido(ev["requestContext"]["http"]["method"], ev["rawPath"], dict(parse_qsl(ev.get("rawQueryString") or "")), cab, corpo, True))
    return {"statusCode": r.codigo, "headers": r.cab, "cookies": r.biscoitos, "body": base64.b64encode(r.corpo).decode(), "isBase64Encoded": True}


def fila():
    base = "http://" + os.environ["AWS_LAMBDA_RUNTIME_API"] + "/2018-06-01/runtime/invocation/"

    def manda(caminho, dado):
        urllib.request.urlopen(urllib.request.Request(base + caminho, data=json.dumps(dado).encode(), headers={"Content-Type": "application/json"})).read()

    while True:
        with urllib.request.urlopen(base + "next") as r:
            quem, ev = r.headers["Lambda-Runtime-Aws-Request-Id"], json.load(r)
        try:
            resposta = evento(ev)
        except Exception as e:
            traceback.print_exc()
            manda(quem + "/error", {"errorMessage": str(e)[:300], "errorType": type(e).__name__})
        else:
            manda(quem + "/response", resposta)


# ------------------------------------------------------------------ em qualquer outro lugar

class Porta(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def fazer(self):
        u = urlsplit(self.path)
        n = int(self.headers.get("Content-Length") or 0)
        if n > 1_000_000:
            self.close_connection = True
            return self.send_error(413)
        cab = {k.lower(): v for k, v in self.headers.items()}
        r = responder(Pedido(self.command, u.path, dict(parse_qsl(u.query)), cab, self.rfile.read(n), cab.get("x-forwarded-proto") == "https"))
        self.send_response(r.codigo)
        for k, v in r.cab.items():
            self.send_header(k, v)
        for b in r.biscoitos:
            self.send_header("set-cookie", b)
        self.send_header("content-length", str(len(r.corpo)))
        self.end_headers()
        self.wfile.write(r.corpo)

    do_GET = do_POST = do_PUT = do_DELETE = fazer

    def log_message(self, *a):
        pass


if __name__ == "__main__":
    if os.environ.get("AWS_LAMBDA_RUNTIME_API"):
        fila()
    s = ThreadingHTTPServer(("0.0.0.0", int(os.environ.get("PORTA") or 8080)), Porta)
    s.daemon_threads = True
    print("site na porta", s.server_address[1], flush=True)
    s.serve_forever()
