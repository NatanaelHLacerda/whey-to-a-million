#!/bin/bash
# Monta uma versão para o site: jogo, motor e instaladores do lançador (Windows, Ubuntu e outros Linux), com as somas em versao.json.
# Uso: GODOT=/caminho/do/godot ferramentas/lancar.sh SAIDA   (antes: ferramentas/preparar_godot.sh e apt install nsis)
set -euo pipefail
R=$(cd "$(dirname "$0")/.." && pwd); G=${GODOT:-godot}; S=$(mkdir -p "$1" && cd "$1" && pwd); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
V=$(sed -n 's/^config\/version="\([0-9.]*\)"$/\1/p' "$R/project.godot"); [ -n "$V" ]
grep -q "$(sed -n 's/^const SERVIDOR := //p' "$R/scripts/dados.gd")" "$R/lancador/lancador.gd" || { echo "O lançador e o jogo falam com servidores diferentes"; exit 1; }
godot() { ( cd "$1"; shift; timeout 600 "$G" --headless "$@" > "$T/log" 2>&1 ) || { tail -40 "$T/log"; exit 1; }; }

mkdir -p "$T/jogo" "$T/s"
( cd "$R"; tar c --exclude=./.git --exclude=./.godot --exclude=./site --exclude=./lancador --exclude=./servidor --exclude=./aws --exclude=./docs --exclude=./testes . ) | tar x -C "$T/jogo"
cp -r "$R/lancador" "$T/lancador"; rm -rf "$T/lancador/.godot"
for p in jogo lancador; do
  cp "$R/ferramentas/exportar/$p.cfg" "$T/$p/export_presets.cfg"; cp "$R/ferramentas/exportar/vaca.ico" "$T/$p/"
  godot "$T/$p" --import
  mkdir "$T/s/$p"
done
godot "$T/jogo" --export-release Linux "$T/s/jogo/WheyToAMillion.x86_64"
mkdir "$T/s/win"; godot "$T/jogo" --export-release Windows "$T/s/win/WheyToAMillion.exe"
godot "$T/lancador" --export-release Linux "$T/s/lancador/WheyToAMillion-Lancador.x86_64"
godot "$T/lancador" --export-release Windows "$T/s/lancador/WheyToAMillion-Lancador.exe"

# o jogo montado precisa abrir sozinho, sem erro, antes de sair daqui
( cd "$T"; HOME="$T/casa" timeout 60 "$T/s/jogo/WheyToAMillion.x86_64" --headless --quit-after 90 ) > "$T/log" 2>&1 || { cat "$T/log"; exit 1; }
if grep -E "SCRIPT ERROR|Parse Error|Failed loading" "$T/log"; then exit 1; fi

# o lançador sozinho: quem já o instalou recebe este arquivo, e ele precisa abrir por cima do instalado
L=$(sed -n 's/^config\/version="\([0-9]*\)"$/\1/p' "$R/lancador/project.godot"); [ -n "$L" ]
M=$("$G" --version | cut -d. -f1,2)
godot "$T/lancador" --export-pack Linux "$T/s/lancador.pck"
D="$T/casa/.local/share/WheyToAMillion"; mkdir -p "$D"; cp "$T/s/lancador.pck" "$D/"
echo "{\"versao\": 999, \"sha256\": \"$(sha256sum "$T/s/lancador.pck" | cut -d' ' -f1)\"}" > "$D/lancador.json"
( cd "$T"; env -u XDG_DATA_HOME HOME="$T/casa" timeout 60 "$T/s/lancador/WheyToAMillion-Lancador.x86_64" --headless --quit-after 90 -- --site=http://127.0.0.1:9 ) > "$T/log" 2>&1 || { cat "$T/log"; exit 1; }
if grep -E "SCRIPT ERROR|Parse Error|Failed loading" "$T/log" || ! grep -q "lancador: versao 999" "$T/log" || ! grep -q '"tentou":0' "$D/lancador.json"; then cat "$T/log" "$D/lancador.json"; exit 1; fi

# os instaladores: o do Windows (.exe) e o do Ubuntu (.deb)
mkdir "$T/s/lancador/licencas" "$T/s/inst"
cp "$R/ferramentas/exportar/LICENCAS.txt" "$T/s/lancador/licencas/godot.txt"      # a licença do Godot manda o aviso ir junto
cp "$R/prototipo/fontes/OFL.txt" "$T/s/lancador/licencas/bricolage-grotesque.txt"
for f in bowlby-one instrument-sans; do cp "$R/site/estatico/fontes/LICENCA-$f.txt" "$T/s/lancador/licencas/$f.txt"; done
makensis -V2 -WX -INPUTCHARSET UTF8 "-DVERSAO=$V" "-DDE=$T/s/lancador" "-DRAIZ=$R" "-DSAIDA=$T/s/inst/WheyToAMillion-Instalador.exe" "$R/ferramentas/instalador/windows.nsi" > "$T/nsis" 2>&1 & WIN=$!
bash "$R/ferramentas/instalador/ubuntu.sh" "$V" "$T/s/lancador" "$T/s/inst/WheyToAMillion-Instalador.deb" || { kill $WIN; exit 1; }
wait $WIN || { cat "$T/nsis"; exit 1; }

python3 -I - "$T/s" "$S" "$V" "$R" "$L" "$M" <<'PY'
import datetime, gzip, hashlib, json, os, shutil, sys, zipfile
de, para, v, raiz, casca, motor = sys.argv[1:]
ler = lambda c: open(c, "rb").read()
soma = lambda b: hashlib.sha256(b).hexdigest()
def por(caminho, b):
    os.makedirs(os.path.dirname(f"{para}/{caminho}"), exist_ok=True)
    open(f"{para}/{caminho}", "wb").write(b)
m = {"versao": v, "data": datetime.date.today().isoformat(), "lancador": {}, "motor": {}}
for s, exe in (("windows", "win/WheyToAMillion.exe"), ("linux", "jogo/WheyToAMillion.x86_64")):
    b = ler(f"{de}/{exe}")
    z, n = gzip.compress(b, 9, mtime=0), soma(b)
    por(f"motor/{n[:24]}.gz", z)
    m["motor"][s] = {"arquivo": f"motor/{n[:24]}.gz", "sha256": n, "tamanho": len(b), "baixar": len(z), "nome": os.path.basename(exe) + ".gz"}
b = ler(f"{de}/jogo/WheyToAMillion.pck")
por(f"versoes/{v}/WheyToAMillion.pck", b)
m["jogo"] = {"arquivo": f"versoes/{v}/WheyToAMillion.pck", "sha256": soma(b), "tamanho": len(b), "nome": "WheyToAMillion.pck"}
b = ler(f"{de}/lancador.pck")
por(f"versoes/{v}/Lancador.pck", b)
m["casca"] = {"versao": int(casca), "motor": motor, "arquivo": f"versoes/{v}/Lancador.pck", "sha256": soma(b), "tamanho": len(b), "nome": "Lancador.pck"}
def oferecer(s, nome):
    b = ler(f"{para}/versoes/{v}/{nome}")
    m["lancador"][s] = {"arquivo": f"versoes/{v}/{nome}", "sha256": soma(b), "tamanho": len(b), "nome": nome}
for s, fim in (("windows", "exe"), ("linux", "deb")):
    nome = f"WheyToAMillion-Instalador.{fim}"
    por(f"versoes/{v}/{nome}", ler(f"{de}/inst/{nome}"))
    oferecer(s, nome)
# para os Linux que não usam .deb: o mesmo lançador, sem instalador
exe, nome = "WheyToAMillion-Lancador.x86_64", "WheyToAMillion-linux.zip"
with zipfile.ZipFile(f"{para}/versoes/{v}/{nome}", "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    i = zipfile.ZipInfo("WheyToAMillion/" + exe, datetime.datetime.now().timetuple()[:6])
    i.create_system, i.external_attr, i.compress_type = 3, 0o100755 << 16, zipfile.ZIP_DEFLATED
    z.writestr(i, ler(f"{de}/lancador/{exe}"))
    z.writestr("WheyToAMillion/LEIA-ME.txt", "Clique com o botão direito em WheyToAMillion-Lancador.x86_64 e escolha 'Executar como um programa'.\nNo lançador, Criar atalho põe o jogo no menu do sistema.\n")
    for f in sorted(os.listdir(f"{de}/lancador/licencas")):
        z.write(f"{de}/lancador/licencas/{f}", f"WheyToAMillion/licencas/{f}")
oferecer("outro", nome)
open(f"{para}/versao.json", "w").write(json.dumps(m, ensure_ascii=False, indent=1))
print(json.dumps(m, indent=1))
PY
