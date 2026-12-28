#!/bin/bash
# Instala o jogo no Ubuntu só para este usuário, com ícone em Mostrar aplicativos. Não pede senha e não mexe na partida.
# Dentro da pasta do jogo:  bash instalar.sh
# Sem a pasta, usa o zip mais novo da pasta Downloads.
set -euo pipefail
E=WheyToAMillion.x86_64; P=WheyToAMillion.pck
DADOS=${XDG_DATA_HOME:-$HOME/.local/share}; PARA=$DADOS/whey-to-a-million; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT

DE=$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || true)
if [ ! -f "$DE/$E" ]; then
  B=$(xdg-user-dir DOWNLOAD 2>/dev/null || true); [ -d "$B" ] && [ "$B" != "$HOME" ] || B=$HOME/Downloads
  Z=$(find "$B" -maxdepth 1 -name 'Whey_to_a_Million_linux*.zip' 2>/dev/null | sort -V | tail -1)
  if [ -n "$Z" ]; then
    echo "Usando $(basename "$Z")"
    unzip -q "$Z" -d "$T"; DE=$T/Whey_to_a_Million_linux
  else
    DE=$B/Whey_to_a_Million_linux
  fi
fi
if [ ! -f "$DE/$E" ] || [ ! -f "$DE/$P" ]; then
  echo "Não achei o jogo na pasta Downloads. Baixe o zip mais novo para lá e rode de novo."; exit 1
fi

mkdir -p "$PARA" "$DADOS/applications"
for f in "$E" "$P" LEIA-ME.txt LICENCAS.txt; do      # troca de uma vez: funciona até com o jogo aberto
  [ -f "$DE/$f" ] || continue
  cp "$DE/$f" "$PARA/$f.novo"; mv -f "$PARA/$f.novo" "$PARA/$f"
done
chmod 755 "$PARA/$E"
cat > "$PARA/vaca.svg" <<'SVG'
<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256">
<rect width="256" height="256" rx="56" fill="#4aa63c"/>
<path d="M0 176q64-26 128-10t128-6v40q0 56-56 56H56q-56 0-56-56z" fill="#3a8a2f"/>
<g stroke="#2a1c17" stroke-width="7" stroke-linejoin="round" stroke-linecap="round">
<path d="M84 74q-28-6-30-38 26 2 44 26M172 74q28-6 30-38-26 2-44 26" fill="#f4dfae"/>
<path d="M72 92Q30 74 14 98q10 32 56 26zM184 92q42-18 58 6-10 32-56 26z" fill="#2a1c17"/>
<path d="M128 52c42 0 62 26 60 62l-8 66c-6 34-26 50-52 50s-46-16-52-50l-8-66c-2-36 18-62 60-62z" fill="#fff"/>
</g>
<path d="M124 56c-34 2-54 24-52 56l3 22c20 6 42-4 46-24 4-22-8-34 3-54z" fill="#2a1c17"/>
<path d="M172 70c10 10 13 24 12 40-14 2-24-8-24-20 0-10 5-16 12-20z" fill="#2a1c17"/>
<ellipse cx="128" cy="190" rx="50" ry="36" fill="#f6a5ad" stroke="#2a1c17" stroke-width="7"/>
<ellipse cx="109" cy="184" rx="8" ry="10" fill="#8d3f4b"/><ellipse cx="147" cy="184" rx="8" ry="10" fill="#8d3f4b"/>
<path d="M112 207q16 11 32 0" fill="none" stroke="#8d3f4b" stroke-width="6" stroke-linecap="round"/>
<ellipse cx="99" cy="124" rx="11" ry="14" fill="#fff"/><ellipse cx="100" cy="126" rx="7" ry="10" fill="#2a1c17"/><circle cx="103" cy="121" r="3" fill="#fff"/>
<ellipse cx="157" cy="126" rx="7" ry="10" fill="#2a1c17"/><circle cx="160" cy="121" r="3" fill="#fff"/>
<g stroke="#2a1c17" stroke-width="5" stroke-linejoin="round"><path d="M206 108l24-3 6 34-24 4z" fill="#ffc93c"/></g><circle cx="218" cy="113" r="3.5" fill="#2a1c17"/>
</svg>
SVG
cat > "$DADOS/applications/whey-to-a-million.desktop" <<FIM
[Desktop Entry]
Type=Application
Name=Whey to a Million
Comment=Monte a sua fábrica de whey
Exec="$PARA/$E"
Icon=$PARA/vaca.svg
Categories=Game;
Terminal=false
StartupWMClass=Whey to a Million
FIM
command -v update-desktop-database >/dev/null && update-desktop-database "$DADOS/applications" 2>/dev/null || true
echo "Instalado. Abra Mostrar aplicativos e procure Whey to a Million."
