"""Um site de mentira, para testar a atualização de dentro do jogo. Uso: python3 site_falso.py PORTA VERSAO"""
import gzip
import hashlib
import json
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer

PORTA, VERSAO = int(sys.argv[1]), sys.argv[2]
JOGO, MOTOR = b"jogo novo" * 50_000, b"motor novo" * 50_000
ARQUIVOS = {"jogo.pck": JOGO, "motor.gz": gzip.compress(MOTOR), "torto.pck": b"x" + JOGO[1:]}
estado = {"torto": False, "pedidos": [], "saiu": []}


def versao():
    motor = {"arquivo": "motor.gz", "sha256": hashlib.sha256(MOTOR).hexdigest(), "tamanho": len(MOTOR), "baixar": len(ARQUIVOS["motor.gz"])}
    return {"versao": VERSAO, "motor": {"linux": motor, "windows": motor},
            "jogo": {"arquivo": "torto.pck" if estado["torto"] else "jogo.pck", "sha256": hashlib.sha256(JOGO).hexdigest(), "tamanho": len(JOGO)}}


class Site(BaseHTTPRequestHandler):
    def _diz(self, codigo, corpo):
        b = corpo if isinstance(corpo, bytes) else json.dumps(corpo).encode()
        self.send_response(codigo)
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def do_GET(self):
        c = self.path.strip("/")
        if c in ("torto", "certo"):
            estado["torto"] = c == "torto"
        if c == "pedidos":
            return self._diz(200, {"pedidos": estado["pedidos"], "saiu": estado["saiu"]})
        self._diz(200, ARQUIVOS[c] if c in ARQUIVOS else versao())

    def do_POST(self):
        d = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if self.path == "/api/sair":
            estado["saiu"].append(d["acesso"])
            return self._diz(200, {})
        if d["chave"] != "ABCD2345EFGH6789" or len(d.get("semente", "")) != 64:
            return self._diz(403, {"erro": "Este cupom não vale. Confira as letras.", "chave": False})
        estado["pedidos"].append(d["arquivo"])
        self._diz(200, {"chave": True, "url": f"http://127.0.0.1:{PORTA}/{d['arquivo']}"})

    def log_message(self, *a):
        pass


HTTPServer(("127.0.0.1", PORTA), Site).serve_forever()
