#!/bin/bash
# Cria ou atualiza o servidor do ranking na sua conta da AWS. Feito para o CloudShell, o terminal do console:
#   curl -fsSLO https://raw.githubusercontent.com/NatanaelHLacerda/whey-to-a-million/main/servidor/criar.sh && bash criar.sh
# Com SO_ATUALIZAR=1 (usado pelo site/criar.sh) ele atualiza o servidor que já existe sem perguntar nada.
set -u
SO_ATUALIZAR="${SO_ATUALIZAR:-}"
REGIAO=sa-east-1 PILHA=whey-ranking
MODELO="${MODELO:-https://raw.githubusercontent.com/NatanaelHLacerda/whey-to-a-million/main/aws/modelo.yaml}"
cfn() { aws cloudformation "$@" --region "$REGIAO"; }
estado() { cfn describe-stacks --stack-name "$PILHA" --query 'Stacks[0].StackStatus' --output text 2>/dev/null; }
saida() { cfn describe-stacks --stack-name "$PILHA" --query "Stacks[0].Outputs[?OutputKey=='$1'].OutputValue" --output text; }

conta=$(aws sts get-caller-identity --region "$REGIAO" --query Account --output text) || { echo "Não consegui entrar na AWS. Abra o CloudShell pelo console, já com a sua conta."; exit 1; }
arq=$(mktemp) && curl -fsSL "$MODELO" -o "$arq" || { echo "Não consegui baixar o servidor do GitHub."; exit 1; }
cfn validate-template --template-body "file://$arq" >/dev/null || { echo "O arquivo do servidor não passou na conferência da AWS. Nada foi criado."; exit 1; }

e=$(estado)
trocar=
codigo=$(od -An -tx1 -N16 /dev/urandom | tr -d " \n")
echo
echo "Conta: $conta    Região: São Paulo ($REGIAO)"
if [ -n "$SO_ATUALIZAR" ]; then
  [ -n "$e" ] && [ "$e" != ROLLBACK_COMPLETE ] || { echo "O servidor do jogo ainda não existe nesta conta."; exit 1; }
  mudar=()
elif [ -z "$e" ] || [ "$e" = ROLLBACK_COMPLETE ]; then
  echo "Vou CRIAR o servidor do ranking: 1 banco de dados, 1 função e 1 endereço na internet."
  read -rp "E-mail para o aviso de gasto acima de 5 dólares (ENTER para não criar): " email
  mudar=(--parameter-overrides "Codigo=$codigo" "Email=$email")
else
  echo "O servidor já existe ($e). Vou ATUALIZAR. Os tempos do ranking continuam lá."
  read -rp "Trocar também o endereço secreto das métricas? Digite TROCAR, ou só ENTER para deixar como está: " trocar
  mudar=(); [ "${trocar^^}" = TROCAR ] && mudar=(--parameter-overrides "Codigo=$codigo")
fi
r=SIM; [ -n "$SO_ATUALIZAR" ] || read -rp "Digite SIM para continuar: " r
[ "${r^^}" = SIM ] || { echo "Cancelado. Nada mudou."; exit 0; }

if [ "$e" = ROLLBACK_COMPLETE ]; then      # sobra de uma criação que falhou: está vazia
  cfn delete-stack --stack-name "$PILHA" && cfn wait stack-delete-complete --stack-name "$PILHA" || exit 1
fi
echo "Aguarde. Leva de 2 a 4 minutos."
if ! dito=$(cfn deploy --stack-name "$PILHA" --template-file "$arq" --capabilities CAPABILITY_IAM --no-fail-on-empty-changeset "${mudar[@]}" 2>&1) && [[ $dito != *"No updates"* ]]; then
  echo; echo "Não deu certo. O motivo:"; echo "$dito" | tail -3
  cfn describe-stack-events --stack-name "$PILHA" --query "StackEvents[?contains(ResourceStatus,'FAILED')].[LogicalResourceId,ResourceStatusReason]" --output text | head -5
  exit 1
fi

servidor=$(saida Servidor)
[[ $servidor == http* ]] || { echo "A AWS não devolveu o endereço do servidor. Situação: $(estado)"; exit 1; }
for i in 1 2 3 4 5 6; do
  # /site responde a qualquer um. As outras páginas recusam (426) quem não diz uma versão nova do jogo
  t=$(curl -s -o /dev/null -w '%{http_code}' "$servidor/site"); [ "$t" = 200 ] && break; sleep 5
done
echo
[ "$t" = 200 ] && echo "PRONTO. O servidor está no ar e respondeu." || echo "O servidor foi criado, mas ainda não respondeu (código $t). Rode este comando de novo em 1 minuto."
[ -n "$SO_ATUALIZAR" ] && exit 0
echo
echo "Endereço do servidor (pode mandar para o Claude):"
echo "  $servidor"
echo
[ -n "$e" ] && [ "$e" != ROLLBACK_COMPLETE ] && [ "${trocar^^}" != TROCAR ] && { echo "O endereço das métricas e a sua senha continuam os mesmos."; exit 0; }
read -rp "Aperte ENTER para ver o endereço da página de métricas. É SEGREDO: não mande para ninguém, nem para o Claude, e não fotografe. "
echo "  $(saida Metricas)"
echo "Abra agora e crie a sua senha."
