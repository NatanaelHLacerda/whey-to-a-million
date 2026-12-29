"""O jogo e o site juntos neste computador, com um Asaas de mentira. Nada fica guardado.
Uso: pip install "moto>=5" boto3 websockets; python3 local.py [porta do site] [porta do jogo]"""
import os
import sys
import threading

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [AQUI, os.path.join(AQUI, "..", "servidor")]
os.environ.setdefault("TABELA", "local")
from importlib.util import module_from_spec, spec_from_file_location

_s = spec_from_file_location("jogo_local", os.path.join(AQUI, "..", "servidor", "local.py"))      # prepara o banco
jogo = module_from_spec(_s)
_s.loader.exec_module(jogo)
import asaas_falso
import loja

os.environ["ASAAS"] = asaas_falso.ligar()
os.environ.setdefault("PRECO_JOGO", "19.90")
loja._segredos.update(asaas=asaas_falso.CHAVE, aviso="senha-do-aviso-de-teste")
import app

if __name__ == "__main__":
    import conta
    os.environ.setdefault("REMETENTE", "local@exemplo.com")      # aqui nenhum e-mail sai: o código aparece nesta janela
    conta.enviar = lambda para, codigo: print(f"código para {para}: {codigo}", flush=True)
    ps, pj = (int(x) for x in (sys.argv[1:] + ["8080", "8787"][len(sys.argv) - 1:])[:2])
    j = jogo.Servidor(("127.0.0.1", pj), jogo.Porta)
    threading.Thread(target=j.serve_forever, daemon=True).start()
    os.environ["JOGO"] = f"http://127.0.0.1:{pj}"
    loja.configurar(f"http://127.0.0.1:{ps}", "eu@exemplo.com")
    print(f"site em http://127.0.0.1:{ps}   jogo em http://127.0.0.1:{pj}", flush=True)
    app.ThreadingHTTPServer(("127.0.0.1", ps), app.Porta).serve_forever()
