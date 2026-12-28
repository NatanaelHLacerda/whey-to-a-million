#!/bin/bash
# Baixa o Godot e os moldes de exportação, confere as somas oficiais e guarda em PASTA. Uso: preparar_godot.sh PASTA
set -euo pipefail
V=4.7.2; P=$(mkdir -p "$1" && cd "$1" && pwd); B=https://github.com/godotengine/godot/releases/download/$V-stable
M="$HOME/.local/share/godot/export_templates/$V.stable"
SOMA_G=9aa00f7a605200940bce3027a567b782f49bd8e940dd06ae9e987bd65aee1b1467edd56ed84fcdcbdd44354bf613bdbb4e5d2913e925850368e150c59ed54c65
SOMA_M=ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079
pegar() { curl -fsSL --retry 5 --retry-all-errors -o "$P/$3" "$B/$1"; echo "$2  $P/$3" | sha512sum -c --quiet; }
if [ ! -x "$P/godot" ]; then
  pegar "Godot_v$V-stable_linux.x86_64.zip" $SOMA_G g.zip
  python3 -Ic 'import sys,zipfile; z=zipfile.ZipFile(sys.argv[1]); open(sys.argv[2],"wb").write(z.read(sys.argv[3]))' "$P/g.zip" "$P/godot" "Godot_v$V-stable_linux.x86_64"
  chmod +x "$P/godot"; rm "$P/g.zip"
fi
if [ ! -f "$M/windows_release_x86_64.exe" ]; then
  mkdir -p "$M"; pegar "Godot_v$V-stable_export_templates.tpz" $SOMA_M m.zip
  python3 -I - "$P/m.zip" "$M" <<'PY'
import shutil, sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
for n in ("version.txt", "linux_release.x86_64", "windows_release_x86_64.exe"):
    with z.open("templates/" + n) as de, open(sys.argv[2] + "/" + n, "wb") as para:
        shutil.copyfileobj(de, para)
PY
  chmod +x "$M/linux_release.x86_64"; rm "$P/m.zip"
fi
echo "Godot $V pronto"
