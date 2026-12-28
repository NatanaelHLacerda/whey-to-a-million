#!/bin/bash
# Gera um cupom de graça para baixar o jogo sem pagar. Feito para o CloudShell, o terminal do console da AWS:
#   curl -fsSLO https://raw.githubusercontent.com/NatanaelHLacerda/whey-to-a-million/main/site/cupom.sh && bash cupom.sh
# Para uma pessoa, o código continua valendo depois do uso: ela instala de novo quando quiser. Para várias, cada computador conta um uso.
set -u
JOGO=whey-ranking
export AWS_DEFAULT_REGION=sa-east-1 AWS_PAGER=""
sair() { echo; echo "$*"; exit 1; }
tabela=$(aws cloudformation describe-stack-resource --stack-name "$JOGO" --logical-resource-id Tabela --query StackResourceDetail.PhysicalResourceId --output text) && [ -n "$tabela" ] || sair "Não achei o banco do jogo. Abra o CloudShell com a sua conta e tente de novo."
while :; do
  read -rp "Quantas pessoas podem usar este cupom? (ENTER = 1) " n || sair "Cancelado."
  n=${n:-1}; [[ $n =~ ^[1-9][0-9]{0,2}$ ]] && break; echo "Digite um número de 1 a 999."
done
c=$(python3 -Ic 'import secrets; print("".join(secrets.choice("23456789ABCDEFGHJKMNPQRSTVWXYZ") for _ in range(16)))') && [ ${#c} = 16 ] || sair "Não consegui sortear o código."
aws dynamodb put-item --table-name "$tabela" --condition-expression "attribute_not_exists(pk)" \
  --item "{\"pk\":{\"S\":\"VALE#$c\"},\"sk\":{\"S\":\"A\"},\"usos\":{\"N\":\"0\"},\"limite\":{\"N\":\"$n\"},\"criado\":{\"N\":\"$(date +%s)\"}}" || sair "A AWS não guardou o cupom. Nada foi criado."
echo; echo "CUPOM:  ${c:0:4}-${c:4:4}-${c:8:4}-${c:12:4}"
[ "$n" = 1 ] && echo "Serve para 1 pessoa." || echo "Serve para $n pessoas."
echo "Quem já tem o jogo cola o cupom direto nele. Quem não tem digita no site, na página Baixar, e depois no lançador."
echo "Não publique o cupom: quem tiver o código consegue usar."
