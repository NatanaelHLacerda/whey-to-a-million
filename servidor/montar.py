"""Junta funcao.py e painel.html em modelo.yaml, o arquivo único que vai para a AWS. Uso: python3 montar.py"""
import base64
import lzma
import os

os.chdir(os.path.dirname(os.path.abspath(__file__)))


def montar():
    ler = lambda n: open(n, encoding="utf-8").read()
    marca = "PAINEL = None      # montar.py coloca aqui o conteúdo de painel.html\n"
    codigo, base = ler("funcao.py"), ler("modelo_base.yaml")
    assert codigo.count(marca) == 1 and base.count("@@CODIGO@@\n") == 1
    codigo = codigo.replace(marca, "PAINEL = " + ascii(ler("painel.html")) + "\n")
    # comprimido, porque a AWS só aceita modelos de até 51.200 letras
    pacote = base64.b85encode(lzma.compress(codigo.encode(), lzma.FORMAT_ALONE, preset=9 | lzma.PRESET_EXTREME)).decode()
    linhas = ["# Gerado por servidor/montar.py a partir de servidor/funcao.py e servidor/painel.html, que estão no GitHub.",
              "import base64, lzma", 'exec(compile(lzma.decompress(base64.b85decode("""']
    linhas += [pacote[i:i + 160] for i in range(0, len(pacote), 160)] + ['""".replace("\\n", ""))), "funcao.py", "exec"))']
    return base.replace("@@CODIGO@@\n", "".join("          " + l + "\n" for l in linhas))


if __name__ == "__main__":
    with open("modelo.yaml", "w", encoding="utf-8") as f:
        print(f.write(montar()), "letras em servidor/modelo.yaml")
