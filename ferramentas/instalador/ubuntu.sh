#!/bin/bash
# O instalador do Ubuntu, do Debian e do Mint: um pacote .deb com o lançador, os ícones e as licenças. O lançador baixa e atualiza o jogo.
# Uso: ubuntu.sh VERSAO PASTA SAIDA.deb   (PASTA tem o lançador e as licenças)
set -euo pipefail
V=$1; DE=$2; PARA=$3; R=$(cd "$(dirname "$0")/../.." && pwd); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
N=whey-to-a-million; P=$T/$N; chmod 755 "$T"
install -Dm755 "$DE/WheyToAMillion-Lancador.x86_64" "$P/opt/$N/WheyToAMillion-Lancador.x86_64"
install -Dm644 -t "$P/usr/share/doc/$N" "$DE"/licencas/*.txt
install -Dm644 "$R/lancador/vaca.svg" "$P/usr/share/icons/hicolor/scalable/apps/$N.svg"
install -Dm644 "$R/lancador/vaca.png" "$P/usr/share/icons/hicolor/256x256/apps/$N.png"
mkdir -p "$P/usr/bin" "$P/usr/share/applications" "$P/DEBIAN"
ln -s "/opt/$N/WheyToAMillion-Lancador.x86_64" "$P/usr/bin/$N"
atalho() {      # arquivo, nome da janela, mais uma linha
  printf '[Desktop Entry]\nType=Application\nName=Whey to a Million\nComment=Monte a sua fábrica de whey\nExec=/usr/bin/%s\nIcon=%s\nCategories=Game;Simulation;\nTerminal=false\nStartupWMClass=%s\n%s' "$N" "$N" "$2" "$3" > "$P/usr/share/applications/$1.desktop"
}
atalho $N-lancador "Whey to a Million - Lançador" ""
atalho $N-jogo "Whey to a Million" $'NoDisplay=true\n'      # só para a janela do jogo ter a vaquinha na barra
cat > "$P/DEBIAN/control" <<FIM
Package: $N
Version: $V
Section: games
Priority: optional
Architecture: amd64
Maintainer: Whey to a Million <jogo@whey-to-a-million.invalid>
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
