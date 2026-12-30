#!/bin/bash
# Cria ou atualiza o servidor do movimento ao vivo: uma máquina pequena no Lightsail, em São Paulo, de até US$ 5 por mês.
# O site/criar.sh chama este arquivo. Sozinho, no CloudShell:
#   curl -fsSLO https://raw.githubusercontent.com/NatanaelHLacerda/whey-to-a-million/main/servidor/ao_vivo.sh && bash ao_vivo.sh
# Para desligar e parar de pagar: bash ao_vivo.sh desligar
set -u
REGIAO=sa-east-1 PILHA=whey-ranking PORTA=7777 NOME=whey-ao-vivo TETO=5
CODIGO="${CODIGO:-https://raw.githubusercontent.com/NatanaelHLacerda/whey-to-a-million/main}"
export AWS_DEFAULT_REGION=$REGIAO AWS_PAGER=""
umask 077; T=$(mktemp -d); nova= velhas=
fim() {
  if [ -n "$nova" ]; then
    echo "Apagando a máquina que não ficou pronta, para você não pagar por ela."
    aws lightsail delete-instance --instance-name "$nova" >/dev/null || echo "Não consegui apagar $nova. Apague no console da AWS, em Lightsail."
    # o endereço fixo é cobrado quando fica solto: volta para a máquina antiga, ou é devolvido
    if [ -n "$velhas" ]; then aws lightsail attach-static-ip --static-ip-name "$NOME" --instance-name "${velhas%%$'\n'*}" >/dev/null 2>&1
    else sleep "${PAUSA:-5}"; aws lightsail release-static-ip --static-ip-name "$NOME" >/dev/null 2>&1; fi
  fi
  rm -rf "$T"
}
trap fim EXIT
sair() { echo; echo "$*"; exit 1; }
ls_() { aws lightsail "$@"; }
param() { aws cloudformation describe-stacks --stack-name "$PILHA" --query "Stacks[0].Parameters[?ParameterKey=='$1'].ParameterValue" --output text 2>/dev/null; }
maquinas() { ls_ get-instances --query "instances[?starts_with(name,'$NOME-')].name" --output text | tr '\t' '\n' | grep .; }
# os valores vão por um arquivo que só você lê, e que some no fim
mudar_pilha() {
  python3 -Ic 'import json,sys; json.dump(sys.argv[2:], open(sys.argv[1], "w"))' "$T/p" "$@"
  local d; d=$(aws cloudformation deploy --stack-name "$PILHA" --template-file "$T/modelo.yaml" --capabilities CAPABILITY_IAM --no-fail-on-empty-changeset --parameter-overrides "file://$T/p" 2>&1) || [[ $d == *"No updates"* ]] || { echo "$d" | tail -3; return 1; }
}
# pergunta à máquina se ela está no ar, e com qual versão do programa
perguntar() { python3 -Ic 'import os,socket,sys
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.settimeout(2); s.connect((sys.argv[1], int(sys.argv[2])))
for _ in range(2):
    try:
        s.send(b"V" + os.urandom(16)); r = s.recv(64); print(r[1:].hex()); break
    except OSError:
        pass' "$1" "$PORTA"; }

curl -fsSL "$CODIGO/servidor/ao_vivo.py" -o "$T/ao_vivo.py" && curl -fsSL "$CODIGO/aws/modelo.yaml" -o "$T/modelo.yaml" || sair "Não consegui baixar os arquivos do GitHub."
aws cloudformation describe-stacks --stack-name "$PILHA" >/dev/null 2>&1 || sair "Não achei o servidor do jogo nesta conta."
resumo=$(sha256sum "$T/ao_vivo.py" | cut -c1-16)

if [ "${1:-}" = desligar ]; then
  read -rp "Isto apaga a máquina do movimento ao vivo. O jogo volta ao caminho de antes. Digite DESLIGAR: " r; [ "${r^^}" = DESLIGAR ] || { echo "Cancelado. Nada mudou."; exit 0; }
  mudar_pilha AoVivo= SegredoAoVivo= || sair "Não consegui avisar o servidor do jogo. Nada foi apagado."
  for m in $(maquinas); do ls_ delete-instance --instance-name "$m" >/dev/null && echo "Apagada: $m"; done
  ls_ release-static-ip --static-ip-name "$NOME" >/dev/null 2>&1
  echo "PRONTO. Você não paga mais por ela."; exit 0
fi

onde=$(param AoVivo); onde=${onde%:*}; [ "$onde" = None ] && onde=
if [ -n "$onde" ] && [ "$(perguntar "$onde")" = "$resumo" ]; then echo "O servidor do movimento já está no ar e em dia."; exit 0; fi

read -r pacote preco trafego <<< "$(ls_ get-bundles --query "sort_by(bundles[?isActive && contains(supportedPlatforms,'LINUX_UNIX') && publicIpv4AddressCount==\`1\`],&price)[0].[bundleId,price,transferPerMonthInGb]" --output text)"
sistema=$(ls_ get-blueprints --query "blueprints[?isActive && type=='os' && starts_with(blueprintId,'ubuntu_')].blueprintId" --output text | tr '\t' '\n' | sort | tail -1)
zona=$(ls_ get-regions --include-availability-zones --query "regions[?name=='$REGIAO'].availabilityZones[0].zoneName" --output text)
[ -n "$pacote" ] && [ "$pacote" != None ] && [ -n "$sistema" ] && [ -n "$zona" ] || sair "A AWS não mostrou as máquinas do Lightsail em São Paulo. Nada foi criado."
python3 -Ic 'import sys; sys.exit(float(sys.argv[1]) > float(sys.argv[2]))' "$preco" "$TETO" || sair "A máquina mais barata custa US\$ $preco por mês, acima dos US\$ $TETO combinados. Nada foi criado."

if [ -z "$(maquinas)" ]; then
  echo "Vou criar a máquina do movimento ao vivo: US\$ $preco por mês, mais impostos, cobrada mesmo sem ninguém jogando."
  read -rp "Digite CRIAR para continuar, ou só ENTER para deixar para depois: " r; [ "${r^^}" = CRIAR ] || { echo "Nada foi criado. O jogo continua no caminho de antes."; exit 0; }
else
  echo "Vou trocar a máquina do movimento por uma com o programa novo. A antiga sai no fim."
fi

segredo=$(od -An -tx1 -N32 /dev/urandom | tr -d ' \n')
cat > "$T/inicio.sh" <<FIM
#!/bin/sh
mkdir -p /opt/whey
echo '$(gzip -9nc "$T/ao_vivo.py" | base64 -w0)' | base64 -d | gunzip > /opt/whey/ao_vivo.py
chmod 755 /opt/whey; chmod 644 /opt/whey/ao_vivo.py
(umask 077; echo 'AOVIVO_SEGREDO=$segredo' > /etc/whey.env)
cat > /etc/systemd/system/whey.service <<'UNIDADE'
[Unit]
Description=Whey to a Million: movimento ao vivo
After=network-online.target
Wants=network-online.target
[Service]
ExecStart=/usr/bin/python3 -I -u /opt/whey/ao_vivo.py $PORTA
EnvironmentFile=/etc/whey.env
Restart=always
RestartSec=2
DynamicUser=yes
MemoryMax=250M
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateDevices=yes
CapabilityBoundingSet=
RestrictAddressFamilies=AF_INET AF_UNIX
[Install]
WantedBy=multi-user.target
UNIDADE
# correções de segurança sozinhas; se pedirem para reiniciar, às 4 h da manhã de Brasília
printf 'Unattended-Upgrade::Automatic-Reboot "true";\nUnattended-Upgrade::Automatic-Reboot-Time "07:00";\n' > /etc/apt/apt.conf.d/51whey
systemctl daemon-reload
systemctl enable --now whey
FIM
velhas=$(maquinas)
m="$NOME-$(date +%s)"
ls_ create-instances --instance-names "$m" --availability-zone "$zona" --blueprint-id "$sistema" --bundle-id "$pacote" --ip-address-type ipv4 --user-data "file://$T/inicio.sh" --tags key=jogo,value=whey >/dev/null || sair "A AWS não deixou criar a máquina. Nada está sendo cobrado."
nova=$m
echo "Máquina pedida. Leva uns 3 minutos."
estado=; for i in $(seq 40); do estado=$(ls_ get-instance --instance-name "$m" --query instance.state.name --output text 2>/dev/null); [ "$estado" = running ] && break; sleep "${PAUSA:-5}"; done
[ "$estado" = running ] || sair "A máquina não ligou."
# só a porta do jogo fica aberta: nem você nem ninguém entra na máquina pela internet
feito=; for i in 1 2 3 4 5 6; do ls_ put-instance-public-ports --instance-name "$m" --port-infos "fromPort=$PORTA,toPort=$PORTA,protocol=udp,cidrs=0.0.0.0/0" >/dev/null && feito=1 && break; sleep "${PAUSA:-5}"; done
[ -n "$feito" ] || sair "Não consegui fechar as outras portas da máquina."
ls_ get-static-ip --static-ip-name "$NOME" >/dev/null 2>&1 || ls_ allocate-static-ip --static-ip-name "$NOME" >/dev/null || sair "Não consegui reservar o endereço fixo."
presa=$(ls_ get-static-ip --static-ip-name "$NOME" --query staticIp.attachedTo --output text)
[ -z "$presa" ] || [ "$presa" = None ] || ls_ detach-static-ip --static-ip-name "$NOME" >/dev/null
feito=; for i in 1 2 3 4 5 6; do ls_ attach-static-ip --static-ip-name "$NOME" --instance-name "$m" >/dev/null && feito=1 && break; sleep "${PAUSA:-5}"; done
[ -n "$feito" ] || sair "Não consegui prender o endereço fixo na máquina."
ip=$(ls_ get-static-ip --static-ip-name "$NOME" --query staticIp.ipAddress --output text)
[[ $ip =~ ^[0-9]+(\.[0-9]+){3}$ ]] || sair "A AWS não devolveu o endereço da máquina."
r=; for i in $(seq 40); do r=$(perguntar "$ip"); [ "$r" = "$resumo" ] && break; sleep "${PAUSA:-3}"; done

mudar=("AoVivo=$ip:$PORTA" "SegredoAoVivo=$segredo")
email=$(param Email); aviso=$(param AvisoDeGasto)
if [ -n "$email" ] && [ "$email" != None ] && [[ $aviso =~ ^[0-9]+$ ]] && [ "$aviso" -le "$TETO" ]; then
  echo "O seu aviso de gasto está em US\$ $aviso por mês. Com esta máquina, ele dispararia todo mês."
  read -rp "Digite 10 para mudar para US\$ 10, ou só ENTER para deixar como está: " r2; [ "$r2" = 10 ] && mudar+=("AvisoDeGasto=10")
fi
echo "Avisando o servidor do jogo."
mudar_pilha "${mudar[@]}" || sair "Não consegui avisar o servidor do jogo."
nova=
for v in $velhas; do ls_ delete-instance --instance-name "$v" >/dev/null && echo "Máquina antiga apagada."; done
echo
if [ "$r" = "$resumo" ]; then echo "PRONTO. O movimento ao vivo está no ar em $ip"
else echo "ATENÇÃO: a máquina foi criada em $ip, mas não respondeu daqui. O jogo continua no caminho de antes. Mande esta mensagem para o Claude."; fi
