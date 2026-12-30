#!/bin/bash
# O instalador do Ubuntu, do Debian e do Mint: um pacote .deb com o lançador, os ícones e as licenças. O lançador baixa e atualiza o jogo.
# Uso: ubuntu.sh VERSAO PASTA SAIDA.deb   (PASTA tem o lançador e as licenças)
set -euo pipefail
V=$1; DE=$2; PARA=$3; R=$(cd "$(dirname "$0")/../.." && pwd); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
N=whey-to-a-million; ID=io.github.natanaelhlacerda.whey_to_a_million; P=$T/$N; chmod 755 "$T"
install -Dm755 "$DE/WheyToAMillion-Lancador.x86_64" "$P/opt/$N/WheyToAMillion-Lancador.x86_64"
install -Dm644 -t "$P/usr/share/doc/$N" "$DE"/licencas/*.txt
install -Dm644 "$R/lancador/vaca.svg" "$P/usr/share/icons/hicolor/scalable/apps/$N.svg"
install -Dm644 "$R/lancador/vaca.png" "$P/usr/share/icons/hicolor/256x256/apps/$N.png"
mkdir -p "$P/usr/bin" "$P/usr/share/applications" "$P/DEBIAN"
ln -s "/opt/$N/WheyToAMillion-Lancador.x86_64" "$P/usr/bin/$N"
atalho() {      # arquivo, nome da janela, mais linhas
  printf '[Desktop Entry]\nType=Application\nName=Whey to a Million\nComment=Monte a sua fábrica de whey\nExec=/usr/bin/%s\nIcon=%s\nCategories=Game;Simulation;\nKeywords=fazenda;vaca;leite;whey;jogo;\nTerminal=false\nStartupWMClass=%s\n%s' "$N" "$N" "$2" "$3" > "$P/usr/share/applications/$1.desktop"
}
atalho $N-lancador "Whey to a Million - Lançador" "Actions=jogar;reparar;

[Desktop Action jogar]
Name=Jogar
Exec=/usr/bin/$N -- --jogar

[Desktop Action reparar]
Name=Reparar o jogo
Exec=/usr/bin/$N -- --reparar
"      # o menu do botão direito no ícone
atalho $N-jogo "Whey to a Million" $'NoDisplay=true\n'      # só para a janela do jogo ter a vaquinha na barra
# a ficha para a loja de aplicativos: descrição, fotos e o que mudou
mkdir -p "$P/usr/share/metainfo"
python3 -I - "$R/site/novidades.json" "$V" > "$P/usr/share/metainfo/$ID.metainfo.xml" <<'PY'
import json, sys
from xml.sax.saxutils import escape as e
n = [x for x in json.load(open(sys.argv[1], encoding="utf-8")) if x.get("data")][:3]
G = "https://github.com/NatanaelHLacerda/whey-to-a-million"
F = "https://raw.githubusercontent.com/NatanaelHLacerda/whey-to-a-million/main/"
fotos = [("lancador/capa.webp", "A fábrica no fim da tarde"), ("site/estatico/img/fabrica.webp", "Do cercado até a esteira"), ("site/estatico/img/visita.webp", "Visitas na fazenda")]
print(f"""<?xml version="1.0" encoding="UTF-8"?>
<component type="desktop-application">
  <id>io.github.natanaelhlacerda.whey_to_a_million</id>
  <name>Whey to a Million</name>
  <summary>Monte a sua fábrica de whey</summary>
  <metadata_license>CC0-1.0</metadata_license>
  <project_license>LicenseRef-proprietary</project_license>
  <developer id="io.github.natanaelhlacerda"><name>Whey to a Million</name></developer>
  <description>
    <p>Jogo de fazenda em primeira pessoa: comece com uma vaca, monte a sua fábrica de whey e bata o seu tempo até o primeiro milhão.</p>
    <p>O lançador baixa o jogo e o mantém atualizado. Para jogar, é preciso ter uma conta no site.</p>
  </description>
  <launchable type="desktop-id">whey-to-a-million-lancador.desktop</launchable>
  <icon type="stock">whey-to-a-million</icon>
  <url type="homepage">{G}</url>
  <url type="bugtracker">{G}/issues</url>
  <categories><category>Game</category><category>Simulation</category></categories>
  <content_rating type="oars-1.1"><content_attribute id="social-chat">moderate</content_attribute><content_attribute id="social-audio">moderate</content_attribute></content_rating>
  <screenshots>""")
for i, (f, t) in enumerate(fotos):
    print(f'    <screenshot{" type=" + chr(34) + "default" + chr(34) if i == 0 else ""}><caption>{t}</caption><image type="source">{F}{f}</image></screenshot>')
print("  </screenshots>\n  <releases>")
for x in n:
    print(f'    <release version="{e(x["versao"])}" date="{e(x["data"])}"><description><ul>' + "".join(f"<li>{e(i)}</li>" for i in x["itens"]) + "</ul></description></release>")
print("  </releases>\n</component>")
PY
cat > "$P/DEBIAN/control" <<FIM
Package: $N
Version: $V
Section: games
Priority: optional
Architecture: amd64
Maintainer: Whey to a Million <NatanaelHLacerda@users.noreply.github.com>
Homepage: https://github.com/NatanaelHLacerda/whey-to-a-million
Installed-Size: $(du -sk "$P" | cut -f1)
Depends: libc6, libx11-6, libxcursor1, libxext6, libxi6, libxinerama1, libxrandr2, libgl1, libfontconfig1
Recommends: pkexec | policykit-1, libasound2t64 | libasound2
Description: Whey to a Million
 Jogo de fazenda em primeira pessoa: comece com uma vaca, monte a sua
 fábrica de whey e bata o seu tempo até o primeiro milhão.
 .
 Este pacote instala o lançador, que baixa o jogo e o mantém atualizado.
FIM
find "$P" -type d -exec chmod 755 {} +
dpkg-deb --root-owner-group -Zxz --build "$P" "$PARA" >/dev/null
