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
import secrets
import time
import traceback
import urllib.request
from http.cookies import CookieError, SimpleCookie
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qsl, urlsplit

import boto3
from botocore.config import Config

import conta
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
    def __init__(s, metodo, caminho, q, cab, corpo, https, de_onde):
        s.metodo, s.caminho, s.q, s.cab, s.corpo, s.https, s.de_onde = metodo, caminho, q, cab, corpo, https, de_onde
        s.nome = "__Host-sessao" if https else "sessao"
        try:
            b = SimpleCookie(cab.get("cookie", ""))
        except CookieError:
            b = {}
        s.sessao = b[s.nome].value if s.nome in b else ""

    def campos(s):
        return dict(parse_qsl(s.corpo.decode("utf-8", "replace"), keep_blank_values=True)) if len(s.corpo) < 20_000 else {}

    def daqui(s):
        """O formulário veio de uma página nossa, e não de outro site.

        Algumas extensões de privacidade apagam a origem. Aí vale o Sec-Fetch-Site, que nenhuma página consegue inventar, e, sem ele, o Referer.
        """
        o, f = s.cab.get("origin", ""), s.cab.get("sec-fetch-site", "")
        if o not in ("", "null"):
            return urlsplit(o).netloc == s.cab.get("host", "-")
        return f in ("same-origin", "none") if f else urlsplit(s.cab.get("referer", "")).netloc == s.cab.get("host", "-")


# ------------------------------------------------------------------ baixar

_s3 = None
_passes = {}      # fora da AWS: endereços de uso curto, como os que o S3 dá


def liberar(c, chave):
    """O endereço de um arquivo do jogo, para quem tem um cupom que vale. Dura 5 minutos. Quem recusa explica com loja.Erro."""
    a = ARQUIVOS.get(chave)
    if not a:
        raise loja.Erro("Este arquivo não é da versão de hoje. Atualize a página.")
    if c["teste"]:
        raise loja.Erro("Esta compra foi só um teste, sem dinheiro de verdade, e por isso não libera o arquivo. Todo o resto funcionou.")
    if a["tamanho"] > 10_000_000:
        if not loja.contar_download(c):
            raise loja.Erro("Este cupom já baixou o jogo muitas vezes neste mês. Tente de novo no mês que vem.")
        dia = int(loja.agora() // loja.DIA)
        n = loja.tabela.update_item(Key={"pk": "SITE", "sk": f"BAIXAR#{dia}"}, UpdateExpression="ADD n :u SET expira = :e", ReturnValues="ALL_NEW",
                                    ExpressionAttributeValues={":u": 1, ":e": (dia + 60) * loja.DIA})["Attributes"]["n"]
        if n > int(os.environ.get("BAIXAR_POR_DIA") or 1000):
            raise loja.Erro("O limite de downloads de hoje acabou. O seu cupom continua valendo: tente de novo amanhã.")
    return _endereco(a)


def _endereco(a):
    global _s3
    chave = a["arquivo"]
    if not os.environ.get("BALDE"):      # fora da AWS
        passe = secrets.token_urlsafe(24)
        _passes[passe] = (chave, time.time() + 300)
        return "/arquivo/" + passe
    _s3 = _s3 or boto3.client("s3", config=Config(signature_version="s3v4", s3={"addressing_style": "virtual"}))
    return _s3.generate_presigned_url("get_object", ExpiresIn=300, Params={"Bucket": os.environ["BALDE"], "Key": chave, "ResponseContentDisposition": f'attachment; filename="{a["nome"]}"'})


def arquivo(passe):
    chave, ate = _passes.get(passe, ("", 0))
    if ate < time.time():
        return None
    with open(os.path.join(os.environ.get("ARQUIVOS", "arquivos"), chave), "rb") as f:
        return Resposta(f.read(), tipo="application/octet-stream", content_disposition=f'attachment; filename="{os.path.basename(chave)}"')


def _cupom_errado(motivo, **mais):
    return Resposta(json.dumps({**mais, "erro": motivo, "chave": False}, ensure_ascii=False), 403, JSON)


def _semente(p, d):
    s = d.get("semente")      # jogo de antes do 0.16.6 não manda: vale o lugar de onde ele fala
    return s if isinstance(s, str) and 16 <= len(s) <= 100 else "ip/" + p.de_onde


def conta_do_lancador(p):
    """O lançador entra na conta. Nada disto usa cookie: quem prova quem é são a senha e, depois, o acesso."""
    diz = lambda d, codigo=200: Resposta(json.dumps(d, ensure_ascii=False), codigo, JSON)
    try:
        d = json.loads(p.corpo[:2000])
        if p.caminho == "/api/entrar":
            acesso, c = conta.conectar(p.de_onde, d["usuario"], str(d["senha"]), d.get("computador", ""))
            return diz({"acesso": acesso, "usuario": c["email"]})
        if p.caminho == "/api/sair":
            conta.desligar(d["acesso"])
            return diz({})
        c = conta.do_computador(d["acesso"])      # /api/conta
        if not c:
            return diz({"erro": "Este computador saiu da conta. Entre de novo.", "acesso": False}, 401)
        try:
            conta.trazer(c, d.get("chave"), _semente(p, d))
        except loja.Erro:
            pass      # um cupom que não vale mais não impede de entrar
        return diz({"usuario": c["email"], "jogo": bool(conta.cupom_de(conta.do_computador(d["acesso"]) or c))})
    except loja.Erro as e:
        return diz({"erro": str(e)}, 400)
    except (ValueError, KeyError, TypeError):
        return diz({"erro": "pedido torto"}, 400)


def lancador(p):
    """O jogo e o lançador mostram o cupom e o arquivo que querem. No pedido, o cupom se chama `chave`: é o nome que os jogos antigos usam."""
    r = {"chave": True}
    try:
        d = json.loads(p.corpo[:2000])
        if not isinstance(d, dict):
            raise TypeError
        eu = conta.do_computador(d["acesso"]) if conta.ligada() and "acesso" in d else None
        if "acesso" in d:
            r["acesso"] = bool(eu)
        try:
            c = conta.cupom_de(eu) if eu else None
            if not c and (d.get("chave") or "acesso" not in d):
                c = conta.trazer(eu, d["chave"], _semente(p, d)) if eu else loja.abrir(d["chave"], _semente(p, d))
        except loja.Erro as e:
            return _cupom_errado(str(e), **r)
        if not c:
            return _cupom_errado("Este cupom não vale. Confira as letras." if d.get("chave") else "Esta conta ainda não tem o jogo. Compre no site ou use um cupom." if eu else "Este computador saiu da conta. Entre de novo.", **r)
        if d.get("arquivo"):
            url = liberar(c, d["arquivo"])
            r["url"] = url if url.startswith("https://") else ("https://" if p.https else "http://") + p.cab.get("host", "") + url
    except loja.Erro as e:
        return Resposta(json.dumps({"erro": str(e)}, ensure_ascii=False), 409, JSON)
    except (ValueError, KeyError, TypeError):
        return Resposta('{"erro": "pedido torto"}', 400, JSON)
    return Resposta(json.dumps(r), tipo=JSON)


# ------------------------------------------------------------------ quem está com a fazenda aberta

_faz = {"t": -1e9, "lista": []}


def fazendas():
    if time.time() - _faz["t"] > 30 and os.environ.get("JOGO"):
        _faz["t"] = time.time()
        try:
            with urllib.request.urlopen(urllib.request.Request(os.environ["JOGO"] + "/fazendas", headers={"X-Jogo": VERSAO.get("versao", "")}), timeout=3) as r:
                _faz["lista"] = [{"nome": str(f["nome"])[:16], "fat": int(f["fat"]), "gente": int(f["gente"])} for f in json.load(r)["lista"][:8]]
        except Exception as e:
            print("ERRO na lista de fazendas:", type(e).__name__, flush=True)
    return _faz["lista"]


# ------------------------------------------------------------------ entrada

SOLTAS = {"/": paginas.inicio, "/novidades": paginas.novidades, "/ajuda": paginas.ajuda, "/termos": paginas.termos, "/privacidade": paginas.privacidade}


def atender(p):
    c = p.caminho
    if c in ESTATICO and p.metodo == "GET":
        b, tipo = ESTATICO[c]
        return Resposta(b, tipo=tipo, cache_control="public, max-age=31536000, immutable" if p.q.get("v") == paginas.MARCA[c] else "public, max-age=3600")
    if p.metodo == "GET":
        if c in SOLTAS:
            return Resposta(SOLTAS[c]())
        if c == "/comprar":
            return Resposta(paginas.comprar(loja.aberto(p.sessao), {"tipo": p.q.get("para", "")}, entre=_falta_entrar(p)))
        if conta.ligada() and c in CONTAS:
            return conta_get(p, c)
        if c == "/baixar":
            return Resposta(paginas.baixar(loja.meus(p.sessao), p.q.get("aviso", "")))
        if c == "/vip":      # quem tem um jogo antigo ainda pode clicar no botão que saiu
            return ir("/")
        if c == "/versao.json":
            return Resposta(json.dumps({**VERSAO, "novidades": paginas.NOVIDADES[:3], "site": ler("versao.txt").strip(), "login": conta.ligada()}, ensure_ascii=False), tipo=JSON)
        if c == "/lancador.pck" and "casca" in VERSAO:      # aberto a todos: o lançador se atualiza antes de a pessoa entrar, e o jogo não vai dentro
            return Resposta(codigo=302, location=_endereco(VERSAO["casca"]))
        if c.startswith("/arquivo/"):
            return arquivo(c[9:]) or nada()
        if c in ("/baixar/windows", "/baixar/linux", "/baixar/outro"):
            x, cs = VERSAO.get("lancador", {}).get(c[8:]), loja.meus(p.sessao)["chaves"]
            if not x or not cs:
                return ir("/baixar")
            try:
                return Resposta(codigo=302, location=liberar(loja.chave(cs[0]["n"]), x["arquivo"]))
            except loja.Erro as e:
                return Resposta(paginas.baixar(loja.meus(p.sessao), str(e), True), 409)
        if c == "/api/fazendas":
            return Resposta(json.dumps(fazendas(), ensure_ascii=False), tipo=JSON)
        if c == "/api/pedido":
            return Resposta(json.dumps({"estado": loja.olhar(p.sessao)}), tipo=JSON)
        if c == "/robots.txt":
            return Resposta("User-agent: *\nDisallow: /baixar/\nDisallow: /api/\nDisallow: /conta\nDisallow: /entrar\n", tipo="text/plain")
        if c == "/favicon.ico":
            return ir("/estatico/img/vaca.svg")
        return nada()
    if p.metodo != "POST":
        return Resposta(paginas.recado("Pedido estranho", "O site não entendeu este pedido."), 405)
    if c == "/asaas/aviso":
        bom = loja.aviso(p.cab.get("asaas-access-token", ""), p.corpo)
        return Resposta("{}", 200 if bom else 401, JSON)
    if c == "/api/baixar":
        return lancador(p)
    if conta.ligada() and c in ("/api/entrar", "/api/conta", "/api/sair"):
        return conta_do_lancador(p)
    if not p.daqui():
        print("RECUSADO", c, "origem:", (p.cab.get("origin") or "nenhuma")[:80], "sec-fetch-site:", p.cab.get("sec-fetch-site", "nenhum")[:20], "referer:", "tem" if p.cab.get("referer") else "nenhum", flush=True)
        return Resposta(paginas.recado("Pedido recusado", "O seu navegador não confirmou que este pedido saiu do nosso site, e nada foi feito. Abra a página de novo e repita. Se continuar, desligue as extensões de privacidade para este site ou use uma janela anônima."), 403)
    return loja_post(p, c, p.campos())


CONTAS = ("/criar-conta", "/entrar", "/entrar/senha", "/conta", "/conta/dados")


def _falta_entrar(p):
    """Com a conta ligada, a compra é feita dentro dela. Quem já tem um Pix aberto termina como começou."""
    return conta.ligada() and not conta.minha(p.sessao) and not loja.aberto(p.sessao)


def conta_get(p, c):
    eu = conta.minha(p.sessao)
    if c in ("/criar-conta", "/entrar"):
        return ir("/conta") if eu else Resposta(paginas.entrar(c == "/criar-conta", volta=p.q.get("volta", "")))
    if c == "/entrar/senha":
        return Resposta(paginas.esqueci())
    if not eu:
        return ir("/entrar")
    if c == "/conta/dados":
        return Resposta(json.dumps(conta.dados(p.sessao), ensure_ascii=False, indent=1), tipo=JSON, content_disposition='attachment; filename="whey-to-a-million-meus-dados.json"')
    return Resposta(paginas.minha_conta(eu, loja.meus(p.sessao), p.q.get("aviso", "")))


def conta_post(p, c, d):
    u, senha, volta = d.get("usuario", "")[:60], d.get("senha", ""), d.get("volta", "")
    volta = volta if volta in conta.VOLTAS else "/conta"
    try:
        if c == "/criar-conta":
            if d.get("aceito") != "sim":
                raise loja.Erro("Marque a caixa para continuar.")
            sessao, codigo = conta.criar(p.sessao, p.de_onde, u, senha)
            return _com_sessao(p, volta, sessao, paginas.guarde(codigo, "Conta criada", volta))
        if c == "/entrar":
            return _com_sessao(p, volta, conta.entrar(p.sessao, p.de_onde, u, senha))
        if c == "/entrar/senha":
            sessao, codigo = conta.recuperar(p.sessao, p.de_onde, u, d.get("codigo", "")[:60], senha)
            return _com_sessao(p, volta, sessao, paginas.guarde(codigo, "Senha trocada"))
    except loja.Erro as e:
        return Resposta(paginas.esqueci(u, str(e)) if c == "/entrar/senha" else paginas.entrar(c == "/criar-conta", u, str(e), volta), 400)
    eu = conta.minha(p.sessao)
    if not eu:
        return ir("/entrar")
    if c == "/conta/senha":
        try:
            sessao, codigo = conta.trocar_senha(p.sessao, p.de_onde, d.get("atual", ""), d.get("senha", ""))
            return _com_sessao(p, "/conta", sessao, paginas.guarde(codigo, "Senha trocada"))
        except loja.Erro as e:
            return Resposta(paginas.minha_conta(eu, loja.meus(p.sessao), str(e), True), 400)
    if c == "/conta/sair":
        loja.sair(p.sessao)
        return _com_sessao(p, "/", "")
    if c == "/conta/sair-de-todos":
        conta.sair_de_todos(p.sessao)
        return _com_sessao(p, "/entrar", "")
    if c == "/conta/desconectar":
        conta.desconectar(p.sessao, d.get("n", ""))
        return ir("/conta")
    if c == "/conta/apagar":
        try:
            if d.get("certeza") != "sim":
                raise loja.Erro("Marque a caixa para confirmar.")
            conta.apagar(p.sessao)
            return _com_sessao(p, "/", "")
        except loja.Erro as e:
            return Resposta(paginas.minha_conta(eu, loja.meus(p.sessao), str(e), True), 400)
    return nada()


def _com_sessao(p, para, sessao, pagina=""):
    r = Resposta(pagina) if pagina else ir(para)
    fim = ("; Secure" if p.https else "") + "; HttpOnly; SameSite=Lax; Path=/; Max-Age="
    r.biscoitos.append(f"{p.nome}={sessao}{fim}{loja.DIAS_SESSAO * loja.DIA if sessao else 0}")
    return r


def loja_post(p, c, d):
    if conta.ligada() and (c in CONTAS or c.startswith("/conta/")):
        return conta_post(p, c, d)
    try:
        if c == "/comprar":
            if _falta_entrar(p):
                raise loja.Erro("Entre na sua conta para comprar.")
            if d.get("aceito") != "sim":
                raise loja.Erro("Marque a caixa para continuar.")
            return _com_sessao(p, "/comprar", loja.comprar(p.sessao, p.de_onde, d.get("tipo", ""), d.get("nome", "")[:200], d.get("cpf", "")[:30]))
        if c == "/comprar/cancelar":
            return ir("/baixar" if loja.cancelar(p.sessao) == "pago" else "/comprar")
        if c == "/comprar/simular":
            loja.simular(p.sessao)
            return ir("/baixar?aviso=simular")
    except loja.Erro as e:
        return Resposta(paginas.comprar(loja.aberto(p.sessao), d, str(e), _falta_entrar(p)), 400)
    try:
        if c == "/baixar/codigo":
            return _com_sessao(p, "/baixar?aviso=cupom", loja.usar(p.sessao, d.get("codigo", "")))
        if c == "/baixar/devolver":
            if d.get("certeza") != "sim":
                raise loja.Erro("Marque a caixa para confirmar a devolução.")
            loja.devolver(p.sessao, d.get("n", ""))
            return ir("/baixar?aviso=devolver")
        if c == "/baixar/sair":
            loja.sair(p.sessao)
            return _com_sessao(p, "/baixar", "")
    except loja.Erro as e:
        return Resposta(paginas.baixar(loja.meus(p.sessao), str(e), True), 400)
    return nada()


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
        return loja.configurar(ev["url"], ev.get("email", ""), VERSAO.get("versao", ""))
    if ev.get("tarefa") == "exigir":
        return loja.exigir(VERSAO["versao"])
    corpo = ev.get("body") or ""
    corpo = base64.b64decode(corpo) if ev.get("isBase64Encoded") else corpo.encode()
    cab = {k.lower(): v for k, v in (ev.get("headers") or {}).items()}
    if ev.get("cookies"):
        cab["cookie"] = "; ".join(ev["cookies"])
    r = responder(Pedido(ev["requestContext"]["http"]["method"], ev["rawPath"], dict(parse_qsl(ev.get("rawQueryString") or "")), cab, corpo, True, ev["requestContext"]["http"].get("sourceIp", "")))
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
        r = responder(Pedido(self.command, u.path, dict(parse_qsl(u.query)), cab, self.rfile.read(n), cab.get("x-forwarded-proto") == "https", self.client_address[0]))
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
