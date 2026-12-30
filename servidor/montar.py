"""Junta funcao.py e painel.html em modelo.yaml, o arquivo único que vai para a AWS. Uso: python3 montar.py"""
import base64
import os
import zlib

os.chdir(os.path.dirname(os.path.abspath(__file__)))


def montar():
    ler = lambda n: open(n, encoding="utf-8").read()
    marca = "PAINEL = None      # montar.py coloca aqui o conteúdo de painel.html\n"
    codigo, base = ler("funcao.py"), ler("modelo_base.yaml")
    assert codigo.count(marca) == 1 and base.count("@@CODIGO@@\n") == 1
    codigo = codigo.replace(marca, "PAINEL = " + ascii(ler("painel.html")) + "\n")
    # comprimido, e em linhas longas (cada uma custa 11 letras), porque a AWS só aceita modelos de até 51.200 letras
    pacote = base64.b64encode(zlib.compress(codigo.encode(), 9)).decode()
    linhas = ["# Gerado por servidor/montar.py a partir de servidor/funcao.py e servidor/painel.html, que estão no GitHub.",
              "import base64, zlib", 'exec(compile(zlib.decompress(base64.b64decode("""']
    linhas += [pacote[i:i + 2000] for i in range(0, len(pacote), 2000)] + ['""")), "funcao.py", "exec"))']
    return base.replace("@@CODIGO@@\n", "".join("          " + l + "\n" for l in linhas))


if __name__ == "__main__":
    with open("modelo.yaml", "w", encoding="utf-8") as f:
        print(f.write(montar()), "letras em servidor/modelo.yaml")
