#!/bin/bash
# Cria ou atualiza o site do jogo na sua conta da AWS e liga o Asaas. Feito para o CloudShell, o terminal do console:
#   curl -fsSLO https://raw.githubusercontent.com/NatanaelHLacerda/whey-to-a-million/main/site/criar.sh && bash criar.sh
# Pode rodar quantas vezes quiser. Só precisa rodar de novo se site/modelo.yaml ou o servidor do jogo mudarem.
set -u
REGIAO=sa-east-1 PILHA=whey-site JOGO=whey-ranking
CODIGO="${CODIGO:-https://raw.githubusercontent.com/NatanaelHLacerda/whey-to-a-million/main}"
export AWS_DEFAULT_REGION=$REGIAO AWS_PAGER=""
umask 077; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
sair() { echo; echo "$*"; exit 1; }
estado() { aws cloudformation describe-stacks --stack-name "$1" --query 'Stacks[0].StackStatus' --output text 2>/dev/null; }
saida() { aws cloudformation describe-stacks --stack-name "$1" --query "Stacks[0].Outputs[?OutputKey=='$2'].OutputValue" --output text 2>/dev/null; }
param() { aws cloudformation describe-stacks --stack-name "$PILHA" --query "Stacks[0].Parameters[?ParameterKey=='$1'].ParameterValue" --output text 2>/dev/null; }
montar() {
  local d; d=$(aws cloudformation deploy --stack-name "$PILHA" --template-file "$T/modelo.yaml" --capabilities CAPABILITY_IAM --no-fail-on-empty-changeset --parameter-overrides "$@" 2>&1) && return 0
  [[ $d == *"No updates"* ]] && return 0
  echo; echo "Não deu certo. O motivo:"; echo "$d" | tail -3
  aws cloudformation describe-stack-events --stack-name "$PILHA" --query "StackEvents[?contains(ResourceStatus,'FAILED')].[LogicalResourceId,ResourceStatusReason]" --output text 2>/dev/null | head -5
  exit 1
}
cofre() { aws ssm get-parameter --name "/$PILHA/$1" --query Parameter.Version --output text 2>/dev/null; }
# o segredo vai por um arquivo que só você lê e que some no fim: assim ele não aparece na lista de comandos
guardar() { python3 -Ic 'import json,sys; json.dump({"Name": sys.argv[1], "Type": "SecureString", "Overwrite": True, "Value": sys.stdin.read().strip()}, open(sys.argv[2], "w"))' "/$PILHA/$1" "$T/s" && aws ssm put-parameter --cli-input-json "file://$T/s" >/dev/null; local r=$?; rm -f "$T/s"; return $r; }

conta=$(aws sts get-caller-identity --query Account --output text) || sair "Não consegui entrar na AWS. Abra o CloudShell pelo console, já com a sua conta."
e=$(estado "$PILHA")
case "$e" in *IN_PROGRESS) sair "A AWS ainda está trabalhando nesta pilha ($e). Espere 5 minutos e rode de novo.";; esac
echo
echo "Conta: $conta    Região: São Paulo ($REGIAO)"
echo "Vou fazer 4 coisas:"
echo "  1. Atualizar o servidor do jogo e, se você quiser, criar a máquina do movimento ao vivo (US\$ 5 por mês). O ranking continua lá."
echo "  2. Criar ou atualizar o site e a fábrica que monta o jogo."
echo "  3. Montar a versão mais nova do jogo e publicar. Depois a AWS confere o GitHub a cada minuto e publica sozinha."
echo "  4. Ligar o Asaas, que recebe o Pix de quem compra o jogo, se você já tiver a chave."
echo "Leva uns 15 minutos. Deixe esta tela aberta."
read -rp "Digite SIM para continuar: " r; [ "${r^^}" = SIM ] || { echo "Cancelado. Nada mudou."; exit 0; }

echo; echo "1 de 4. Servidor do jogo"
curl -fsSL "$CODIGO/servidor/criar.sh" -o "$T/jogo.sh" && curl -fsSL "$CODIGO/site/modelo.yaml" -o "$T/modelo.yaml" || sair "Não consegui baixar os arquivos do GitHub."
SO_ATUALIZAR=1 MODELO="$CODIGO/aws/modelo.yaml" bash "$T/jogo.sh" || sair "Parei aqui: o site precisa do servidor do jogo funcionando."
echo; echo "Movimento ao vivo"
curl -fsSL "$CODIGO/servidor/ao_vivo.sh" -o "$T/vivo.sh" && CODIGO="$CODIGO" bash "$T/vivo.sh" || echo "Sem o movimento ao vivo por enquanto: o jogo continua no caminho de antes. Vou seguir com o resto."
tabela=$(aws cloudformation describe-stack-resource --stack-name "$JOGO" --logical-resource-id Tabela --query StackResourceDetail.PhysicalResourceId --output text); jogo=$(saida "$JOGO" Servidor)
[ -n "$tabela" ] && [[ $jogo == https://* ]] || sair "Não achei o banco do servidor do jogo."

echo; echo "2 de 4. Site"
aws cloudformation validate-template --template-body "file://$T/modelo.yaml" >/dev/null || sair "O arquivo do site não passou na conferência da AWS. Nada foi criado."
if [ "$e" = ROLLBACK_COMPLETE ]; then      # sobra de uma criação que falhou
  aws cloudformation delete-stack --stack-name "$PILHA" && aws cloudformation wait stack-delete-complete --stack-name "$PILHA" || exit 1
fi
montar "Tabela=$tabela" "Jogo=$jogo"
site=$(saida "$PILHA" Site); [[ $site == https://* ]] || sair "A AWS não devolveu o endereço do site."
echo "Pronto."

echo; echo "3 de 4. Montando o jogo, o lançador e o site (5 a 12 minutos)"
fabrica=$(saida "$PILHA" Fabrica)
montando() {   # a montagem em andamento, se houver: o vigia pode ter começado antes, e a fábrica só faz uma por vez
  local i; i=$(aws codebuild list-builds-for-project --project-name "$fabrica" --query 'ids[0]' --output text 2>/dev/null)
  [[ $i == *:* ]] && [ "$(aws codebuild batch-get-builds --ids "$i" --query 'builds[0].buildStatus' --output text)" = IN_PROGRESS ] && echo "$i"
}
b=$(montando) || b=$(aws codebuild start-build --project-name "$fabrica" --query build.id --output text 2>"$T/e") || b=$(montando) || {
  cat "$T/e"; sair "A AWS não deixou a fábrica começar. Se o motivo falar em 'queue' ou 'limit', a sua conta é nova e o CodeBuild ainda está bloqueado: peça o aumento em Service Quotas, CodeBuild, 'Concurrently running builds for Linux/Small'."; }
grupo=$(saida "$PILHA" Registros); visto=0
while :; do
  sleep "${PAUSA:-10}"; s=$(aws codebuild batch-get-builds --ids "$b" --query 'builds[0].buildStatus' --output text)
  aws logs get-log-events --log-group-name "$grupo" --log-stream-name "${b#*:}" --start-from-head --query 'events[].message' --output text 2>/dev/null | tr '\t' '\n' | sed -n 's/^ETAPA /  /p' > "$T/etapas"
  sed -n "$((visto + 1)),\$p" "$T/etapas"; visto=$(wc -l < "$T/etapas")
  [ "$s" = IN_PROGRESS ] || [ -z "$s" ] || break
done
if [ "$s" != SUCCEEDED ]; then
  echo; echo "A montagem falhou ($s). As últimas linhas, que você pode mandar para o Claude:"
  aws logs get-log-events --log-group-name "$grupo" --log-stream-name "${b#*:}" --limit 25 --query 'events[].message' --output text | tr '\t' '\n' | grep -v '^$' | tail -25
  exit 1
fi
etiqueta=$(aws ecr describe-images --repository-name "$(saida "$PILHA" Repositorio)" --query 'sort_by(imageDetails,&imagePushedAt)[-1].imageTags[0]' --output text)
imagem="$(saida "$PILHA" RepositorioUri):$etiqueta"
montar "Tabela=$tabela" "Jogo=$jogo" "Imagem=$imagem"
for i in 1 2 3 4 5 6 7 8; do t=$(curl -s -m 25 -o /dev/null -w '%{http_code}' "$site/baixar"); [ "$t" = 200 ] && break; sleep 4; done
[ "$t" = 200 ] && echo "O site está no ar: $site" || sair "O site foi criado, mas ainda não respondeu (código $t). Rode este comando de novo em 2 minutos."

echo; echo "4 de 4. Asaas"
tem=$(cofre asaas)
echo "A chave nunca vai para o jogo, para o GitHub nem para o Claude. Ela fica no cofre da sua conta da AWS."
echo "Comece pela chave de TESTE (sandbox.asaas.com, menu Integrações). Ela começa com \$aact_hmlg_"
[ -n "$tem" ] && echo "Já existe uma chave guardada. ENTER mantém a atual."
[ -z "$tem" ] && echo "Ainda não tem? Aperte ENTER. O site funciona, mas ninguém compra nem baixa o jogo até você rodar este comando de novo."
while :; do
  read -rsp "Cole a chave de API do Asaas (ela não aparece na tela) e aperte ENTER: " chave; echo
  chave=$(tr -d ' \r\n\t' <<< "$chave"); case "$chave" in
    '') break;;
    '$aact_hmlg_'?????*) break;;
    '$aact_prod_'?????*) read -rp "Esta chave é de VENDA DE VERDADE. Digite VENDER para usar: " r; [ "${r^^}" = VENDER ] && break; echo "Não usei esta chave.";;
    *) echo "Isto não parece uma chave do Asaas. Ela começa com \$aact_hmlg_ ou \$aact_prod_";;
  esac
done
if [[ $chave == '$aact_prod_'* ]]; then
  vend=$(param Vendedor); cont=$(param Contato)
  echo "A lei pede que o site mostre quem vende e um contato. Isto vai ficar PÚBLICO na página."
  while :; do read -rp "Seu nome ou empresa, com CPF ou CNPJ${vend:+ (ENTER mantém: $vend)}: " v; v=${v:-$vend}; [ ${#v} -ge 10 ] && break; done
  while :; do read -rp "E-mail de atendimento${cont:+ (ENTER mantém: $cont)}: " c; c=${c:-$cont}; [[ $c =~ ^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$ ]] && break; done
  montar "Tabela=$tabela" "Jogo=$jogo" "Imagem=$imagem" "Vendedor=$v" "Contato=$c"
fi
[ -n "$(cofre aviso)" ] || od -An -tx1 -N24 /dev/urandom | tr -d ' \n' | guardar aviso || sair "Não consegui guardar a senha dos avisos."
if [ -n "$chave" ]; then guardar asaas <<< "$chave" || sair "Não consegui guardar a chave."; echo "Chave guardada."; fi
unset chave
configurar() {
  python3 -Ic 'import json,sys; json.dump({"tarefa": "configurar", "url": sys.argv[1], "email": sys.argv[2]}, open(sys.argv[3], "w"))' "$site" "$1" "$T/p"
  aws lambda invoke --function-name "$PILHA-pagina" --cli-binary-format raw-in-base64-out --payload "file://$T/p" "$T/r" >/dev/null && loja=$(python3 -Ic 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get("loja", "erro"), d.get("motivo") or d.get("errorMessage") or "", sep="|")' "$T/r") || loja="erro|"
}
configurar ""
if [[ $loja == "sem e-mail"* ]]; then
  while :; do read -rp "E-mail para o Asaas avisar você se a ligação com o site falhar: " m; [[ $m =~ ^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$ ]] && break; done
  configurar "$m"
fi
echo
case "${loja%%|*}" in
  teste) echo "PRONTO. A loja está em MODO DE TESTE: compre no site e use o botão Simular o pagamento. A compra de teste não libera o arquivo do jogo."; echo "Para vender de verdade, rode de novo com a chave \$aact_prod_ do Asaas.";;
  aberta) echo "PRONTO. A loja está ABERTA e vende o jogo de verdade.";;
  "sem chave") echo "PRONTO. O site está no ar, mas a venda e o download ficam fechados até você ter a chave do Asaas.";;
  *) echo "O site está no ar, mas o Asaas não aceitou a ligação: ${loja#*|}"; echo "Confira a chave e rode este comando de novo.";;
esac
echo; echo "Endereço do site (pode divulgar e mandar para o Claude):"; echo "  $site"
