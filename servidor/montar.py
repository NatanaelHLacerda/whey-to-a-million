"""Junta funcao.py e painel.html em modelo.yaml, o arquivo único que vai para a AWS. Uso: python3 montar.py"""
import os

os.chdir(os.path.dirname(os.path.abspath(__file__)))


def montar():
    ler = lambda n: open(n, encoding="utf-8").read()
    marca = "PAINEL = None      # montar.py coloca aqui o conteúdo de painel.html\n"
    codigo, base = ler("funcao.py"), ler("modelo_base.yaml")
    assert codigo.count(marca) == 1 and base.count("@@CODIGO@@\n") == 1
    codigo = codigo.replace(marca, "PAINEL = " + ascii(ler("painel.html")) + "\n")
    return base.replace("@@CODIGO@@\n", "".join("          " + l + "\n" if l else "\n" for l in codigo.split("\n")[:-1]))


if __name__ == "__main__":
    with open("modelo.yaml", "w", encoding="utf-8") as f:
        print(f.write(montar()), "letras em servidor/modelo.yaml")
