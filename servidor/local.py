"""O mesmo servidor rodando neste computador, para testar o jogo sem a AWS. Nada fica guardado.
Uso: pip install "moto>=5" boto3 websockets; python3 local.py [porta]       senha da página de métricas: senha-de-teste
Para trocar a senha: /painel#codigo-de-teste
Com AWS_ENDPOINT_URL_DYNAMODB, usa um DynamoDB local em vez do simulado."""
import json
import os
import secrets
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qsl, urlsplit

os.environ.update({"TABELA": os.environ.get("TABELA", "local"), "CODIGO": "codigo-de-teste", "AWS_DEFAULT_REGION": "sa-east-1", "AWS_ACCESS_KEY_ID": "teste", "AWS_SECRET_ACCESS_KEY": "teste"})
if "AWS_ENDPOINT_URL_DYNAMODB" not in os.environ:
    from moto import mock_aws
    mock_aws().start()
import funcao
import tabela

tabela.criar()
funcao.criar_senha({"nova": "senha-de-teste"})
hora = threading.local()
funcao.agora = lambda: getattr(hora, "v", None) or time.time()      # os testes do jogo andam mais rápido que o relógio


ligacoes = {}      # a voz: na AWS, quem guarda as ligações é o API Gateway


def mandar(con, dados):
    try:
        ligacoes[con].send(dados)
        return True
    except Exception:
        return False


funcao.mandar = mandar


def ouvir(ws):
    con = secrets.token_hex(8)
    ligacoes[con] = ws
    try:
        for m in ws:
            funcao.handler({"requestContext": {"connectionId": con}, "body": m})
    except Exception as e:
        if type(e).__name__ != "ConnectionClosedError":
            raise
    finally:
        del ligacoes[con]


class Porta(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def fazer(self):
        u = urlsplit(self.path)
        hora.v = float(self.headers.get("X-Agora") or 0)
        corpo = self.rfile.read(int(self.headers.get("Content-Length") or 0)).decode()
        if u.path == "/teste":      # só aqui: põe o site no ar e dá VIP, para testar o jogo sem o site
            d = json.loads(corpo)
            funcao.tabela.put_item(Item={"pk": "SITE", "sk": "A", "url": d["site"]})
            if d.get("jogador"):
                funcao.tabela.update_item(Key={"pk": "JOG#" + d["jogador"], "sk": "A"}, UpdateExpression="SET vip = :v", ExpressionAttributeValues={":v": int(funcao.agora()) + int(d["segundos"])})
        try:
            r = funcao.handler({"requestContext": {"http": {"method": self.command, "sourceIp": self.client_address[0]}}, "rawPath": u.path, "queryStringParameters": dict(parse_qsl(u.query)), "body": corpo})
        except Exception:
            import traceback
            traceback.print_exc()
            r = {"statusCode": 500, "headers": {}, "body": "{}"}
        b = r["body"].encode()
        self.send_response(r["statusCode"])
        for k, v in r["headers"].items():
            self.send_header(k, v)
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    do_GET = do_POST = fazer

    def log_message(self, *a):
        pass


class Servidor(ThreadingHTTPServer):
    request_queue_size = 512
    daemon_threads = True


if __name__ == "__main__":
    s = Servidor(("127.0.0.1", int(sys.argv[1]) if len(sys.argv) > 1 else 8787), Porta)
    from websockets.sync.server import serve
    v = serve(ouvir, "127.0.0.1", 0)
    os.environ["VOZ"] = "ws://127.0.0.1:%d" % v.socket.getsockname()[1]
    threading.Thread(target=v.serve_forever, daemon=True).start()
    print("servidor em http://127.0.0.1:%d" % s.server_address[1], flush=True)
    s.serve_forever()
