"""Um Asaas de mentira, com as mesmas rotas e respostas da documentação (docs.asaas.com). Só para testes."""
import json
import re
import secrets
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PNG = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
cobrancas, clientes, avisos, pedidos = {}, {}, {}, []
falhar = {}           # rota -> (código, texto), para simular o Asaas com problema
CHAVE = "$aact_hmlg_teste"


def imagem(texto):
    try:
        import segno      # opcional: um QR Code de verdade para ver na tela
    except ImportError:
        return PNG
    return segno.make(texto).png_data_uri(scale=6, border=0).split(",")[1]


def atender(metodo, rota, corpo, chave):
    pedidos.append((metodo, rota, corpo))
    for r, (c, t) in falhar.items():
        if r in rota:
            return c, {"errors": [{"code": "x", "description": t}]}
    if chave != CHAVE:
        return 401, {"errors": [{"code": "invalid_access_token", "description": "A chave de API é inválida"}]}
    if (metodo, rota) == ("POST", "/customers"):
        i = "cus_" + secrets.token_hex(6)
        clientes[i] = corpo
        return 200, {"id": i, **corpo}
    if (metodo, rota) == ("POST", "/payments"):
        i = "pay_" + secrets.token_hex(8)
        cobrancas[i] = {"id": i, "status": "PENDING", **corpo}
        return 200, cobrancas[i]
    if rota.startswith("/webhooks"):
        if metodo == "GET":
            return 200, {"object": "list", "totalCount": len(avisos), "data": [{"id": k, **v} for k, v in avisos.items()]}
        i = rota.split("/")[2] if metodo == "PUT" else secrets.token_hex(8)
        avisos[i] = {**avisos.get(i, {}), **corpo}
        return 200, {"id": i, **avisos[i]}
    m = re.fullmatch(r"(?:/sandbox)?/payments?/(pay_\w+)(/\w+)?", rota)
    c = cobrancas.get(m[1]) if m else None
    if not c:
        return 404, {"errors": [{"code": "not_found", "description": "não encontrado"}]}
    acao = (metodo, m[2])
    if acao == ("GET", None):
        return 200, c
    if acao == ("DELETE", None):
        c["deleted"] = True
        return 200, {"deleted": True, "id": c["id"]}
    if acao == ("GET", "/pixQrCode"):
        copia = "00020101021226" + c["id"] * 6
        return 200, {"encodedImage": imagem(copia), "payload": copia, "expirationDate": "2027-12-28 23:59:59"}
    if acao == ("POST", "/confirm") and rota.startswith("/sandbox"):
        c["status"] = "RECEIVED"
        return 200, c
    if acao == ("POST", "/refund"):
        if c["status"] not in ("RECEIVED", "CONFIRMED"):
            return 400, {"errors": [{"code": "invalid_action", "description": "Só cobranças recebidas"}]}
        c["status"] = "REFUNDED"
        return 200, c
    return 404, {}


class Porta(BaseHTTPRequestHandler):
    def fazer(self):
        n = int(self.headers.get("Content-Length") or 0)
        c, r = atender(self.command, self.path.removeprefix("/v3"), json.loads(self.rfile.read(n) or b"null"), self.headers.get("access_token"))
        b = json.dumps(r).encode()
        self.send_response(c)
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    do_GET = do_POST = do_PUT = do_DELETE = fazer

    def log_message(self, *a):
        pass


def ligar(porta=0):
    s = ThreadingHTTPServer(("127.0.0.1", porta), Porta)
    threading.Thread(target=s.serve_forever, daemon=True).start()
    return "http://127.0.0.1:%d/v3" % s.server_address[1]
