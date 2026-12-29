"""O mesmo servidor rodando neste computador, para testar o jogo sem a AWS. Nada fica guardado.
Uso: pip install "moto>=5" boto3 websockets; python3 local.py [porta]       senha da página de métricas: senha-de-teste
Para trocar a senha: /painel#codigo-de-teste
Com AWS_ENDPOINT_URL_DYNAMODB, usa um DynamoDB local em vez do simulado."""
import hashlib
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
    from moto.dynamodb.responses import DynamoHandler
    mock_aws().start()
    # o DynamoDB faz cada pedido inteiro, sem outro no meio; o simulado se atrapalha com vários ao mesmo tempo
    fila, faz = threading.RLock(), DynamoHandler.call_action

    def um_por_vez(s):
        with fila:
            return faz(s)
    DynamoHandler.call_action = um_por_vez
import funcao
import tabela

tabela.criar()
funcao.criar_senha({"nova": "senha-de-teste"})
if os.environ.get("EXIGE"):      # a versão do jogo que o servidor pede
    funcao.tabela.put_item(Item={"pk": "SITE", "sk": "A", "url": "https://site.exemplo", "versao": os.environ["EXIGE"]})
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
        if u.path == "/teste/acesso":      # faz o papel do site: cria a conta e o acesso de um computador, ou tira
            d = json.loads(corpo)
            chave = {"pk": "ACESSO#" + hashlib.sha256(d["acesso"].encode()).hexdigest(), "sk": "A"}
            if "conta" in d:
                if not funcao.pegar("CONTA#" + d["conta"]):
                    funcao.tabela.put_item(Item={"pk": "CONTA#" + d["conta"], "sk": "A", "email": d["conta"]})
                funcao.tabela.put_item(Item={**chave, "conta": d["conta"], "computador": "teste", "expira": int(funcao.agora()) + 90 * 86400})
            else:
                funcao.tabela.delete_item(Key=chave)
            funcao._lembra.clear()
            corpo, u = "", urlsplit("/site")
            self.command = "GET"
        try:
            r = funcao.handler({"requestContext": {"http": {"method": self.command, "sourceIp": self.client_address[0]}}, "rawPath": u.path, "headers": {k.lower(): v for k, v in self.headers.items()}, "queryStringParameters": dict(parse_qsl(u.query)), "body": corpo})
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
