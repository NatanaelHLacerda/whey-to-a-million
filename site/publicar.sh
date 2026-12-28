#!/bin/bash
# Roda dentro da fábrica (CodeBuild), a partir do código do GitHub. Monta a versão, a imagem do site, confere e publica.
# Recebe: BALDE, REPO_IMAGEM, FUNCAO, SITE. Se algo falhar no caminho, o site que está no ar continua como estava.
set -euo pipefail
cd "$(dirname "$0")/.."
V=$(sed -n 's/^config\/version="\([0-9.]*\)"$/\1/p' project.godot); N=$(tr -dc 0-9 < site/versao.txt); [ -n "$V" ] && [ -n "$N" ]
etapa() { echo "ETAPA $*"; }

if aws s3 cp --only-show-errors "s3://$BALDE/versoes/$V/versao.json" site/versao.json 2>/dev/null; then
  etapa "o jogo $V já está guardado"
else
  etapa "baixando o Godot"; bash ferramentas/preparar_godot.sh /tmp/godot
  etapa "baixando o montador do instalador"; command -v makensis >/dev/null || { apt-get update -qq && apt-get install -y -qq nsis; } >/tmp/nsis.log 2>&1 || { tail -20 /tmp/nsis.log; exit 1; }
  etapa "montando o jogo $V e os instaladores"; GODOT=/tmp/godot/godot bash ferramentas/lancar.sh /tmp/saida
  etapa "guardando os arquivos"
  aws s3 cp --only-show-errors --recursive /tmp/saida/motor "s3://$BALDE/motor/"
  aws s3 cp --only-show-errors --recursive "/tmp/saida/versoes/$V" "s3://$BALDE/versoes/$V/"
  aws s3 cp --only-show-errors /tmp/saida/versao.json "s3://$BALDE/versoes/$V/versao.json"      # por último: só existe se o resto subiu
  cp /tmp/saida/versao.json site/versao.json
fi

etapa "montando a imagem do site"
IMAGEM="$REPO_IMAGEM:v$V-s$N-${CODEBUILD_BUILD_NUMBER:-$(date +%s)}"
BUILDX_NO_DEFAULT_ATTESTATIONS=1 docker build -q ${BASE:+--build-arg BASE="$BASE"} -t "$IMAGEM" site

etapa "conferindo a imagem"
C=$(docker run -d -p 127.0.0.1:8099:8080 -e TABELA=nenhuma -e AWS_REGION=sa-east-1 -e AWS_DEFAULT_REGION=sa-east-1 "$IMAGEM"); trap 'docker rm -f "$C" >/dev/null' EXIT
certo() {      # endereço do site: a versão é a nova e as páginas abrem?
  for i in $(seq "$2"); do
    [ "$(curl -fsS -m 25 "$1/versao.json" 2>/dev/null | python3 -Ic 'import json,sys; d=json.load(sys.stdin); print(d["versao"], d["site"])' 2>/dev/null)" = "$V $N" ] &&
      for p in / /baixar /comprar /novidades; do curl -fsS -m 25 -o /dev/null "$1$p" || return 1; done && return 0
    sleep 3
  done; return 1
}
certo http://127.0.0.1:8099 10 || { docker logs "$C" | tail -20; echo "A imagem nova não funcionou. Nada foi publicado."; exit 1; }
aws ecr get-login-password | docker login -u AWS --password-stdin "${REPO_IMAGEM%%/*}" >/dev/null 2>&1
docker push -q "$IMAGEM"

if ANTES=$(aws lambda get-function --function-name "$FUNCAO" --query Code.ImageUri --output text 2>/dev/null); then
  etapa "trocando o site"
  trocar() { aws lambda update-function-code --function-name "$FUNCAO" --image-uri "$1" --query LastUpdateStatus --output text && aws lambda wait function-updated-v2 --function-name "$FUNCAO"; }
  trocar "$IMAGEM"
  if ! certo "$SITE" 20; then
    echo "O site novo não respondeu certo. Voltando para o anterior."; trocar "$ANTES"
    aws ecr batch-delete-image --repository-name "${REPO_IMAGEM#*/}" --image-ids imageTag="${IMAGEM##*:}" >/dev/null
    exit 1
  fi
  # só agora, com a versão nova pronta para baixar, os jogos antigos param e pedem para atualizar
  aws lambda invoke --function-name "$FUNCAO" --cli-binary-format raw-in-base64-out --payload '{"tarefa":"exigir"}' /tmp/exige >/dev/null && grep -q '"exige"' /tmp/exige &&
    etapa "os jogos antigos agora pedem a versão $V" || echo "Não consegui avisar o servidor do jogo. Rode site/criar.sh de novo."
fi
etapa "pronto: jogo $V, site $N"
