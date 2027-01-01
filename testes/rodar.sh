#!/bin/sh
# Roda os grupos de teste ao mesmo tempo. Uso: GODOT=/caminho/do/godot sh testes/rodar.sh
cd "$(dirname "$0")/.." || exit 1
G="${GODOT:-godot}"; T=$(mktemp -d); R=0; PS=""
for g in prototipo som agrupado qualidade aovivo registro casa porta_casa praca mapa ceu semquebra quadrados mira leite ausente atualizar vista longe menu porta cronometro compra economia manual mouse canos cruzamento ponta lotes encaixes linha terreno falhas curvas skills quedas docas salvamento reabrir alimentador rapida caminhoes brechas duplas missoes ranking visitas vizinha voz consertos janelas codigo conta contas nuvem modos modosnuvem; do
  "$G" --headless --fixed-fps 60 --quit-after 80000 res://testes/teste.tscn -- $g > "$T/$g" 2>&1 & PS="$PS $!"
done
for p in $PS; do wait "$p" || R=1; done
grep -hvE '^Godot Engine|^\s*$' "$T"/*; rm -rf "$T"; exit $R
