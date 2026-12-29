# Site do jogo

Mostra o jogo, vende por Pix, pelo Asaas, e entrega o instalador a quem pagou ou tem um cupom. Roda num contêiner Docker na sua conta da AWS, em São Paulo.

## Pôr no ar

No console da AWS, abra o **CloudShell**, cole e aperte ENTER:

```
curl -fsSLO https://raw.githubusercontent.com/NatanaelHLacerda/whey-to-a-million/main/site/criar.sh && bash criar.sh
```

Ele pergunta antes de começar, atualiza o servidor do jogo, monta tudo e mostra o endereço do site. Leva uns 15 minutos. Pode rodar de novo quando quiser: nada é apagado.

## O Asaas

1. **Teste.** Crie uma conta em sandbox.asaas.com, gere a chave de API e cole no `criar.sh` quando ele pedir. A chave não aparece na tela. No modo de teste, o site mostra um aviso e um botão para simular o pagamento. A compra de teste gera cupom, mas não libera o arquivo do jogo: senão qualquer um baixaria sem pagar.
2. **Venda de verdade.** Com a conta do Asaas aprovada, cadastre uma **chave Pix** nela. Rode o `criar.sh` de novo e cole a chave de API que começa com `$aact_prod_`. Ele pede o seu nome com CPF ou CNPJ e um e-mail de atendimento, que ficam públicos no site: é o Decreto 7.962/2013.

A chave fica no cofre da AWS (Parameter Store). Nunca a coloque no GitHub, no jogo ou numa conversa.

- **Preço:** `PrecoJogo`, em `modelo.yaml` (R$ 19,90, uma vez só). Quem confere o valor é o site, na resposta do Asaas.
- **Devolução:** o comprador desiste sozinho em até 7 dias, na página Baixar, e o cupom deixa de valer. O dinheiro sai do seu saldo no Asaas, e a taxa do Pix não volta para você.
- **O site não guarda** nome, CPF nem dado de pagamento.

## Cupons

Para o jogador existe um código só, o cupom. Ele serve no site, no lançador e no jogo.

- **Sem a loja aberta ninguém compra nem baixa.** O download só existe para quem tem um cupom de graça ou um cujo pedido está pago no Asaas naquele momento.
- **Compra:** vira um cupom de 16 letras. Ele abre o download em qualquer navegador e no lançador, e baixa até 30 arquivos grandes por mês.
- **Presente:** vira um cupom para mandar a outra pessoa. Depois de usado, o mesmo código continua valendo para ela instalar de novo.
- **Alguém perdeu o cupom:** procure a cobrança no Asaas pelo nome ou CPF. O código está na descrição.
- **Cupom de graça (testadores):** no CloudShell, `curl -fsSLO https://raw.githubusercontent.com/NatanaelHLacerda/whey-to-a-million/main/site/cupom.sh && bash cupom.sh`. Ele pergunta quantas pessoas podem usar e mostra o código. Para cancelar um, apague o item `VALE#<código>` na tabela do DynamoDB; quem já usou continua com a chave.
- **O código do jogo está público no GitHub.** Quem sabe usar o Godot consegue montar o jogo por lá sem pagar.

## Contas

A conta (ficha 09, `conta.py`) guarda as compras, os cupons, o jogador e a partida em um nome de usuário com senha. Nenhum e-mail é pedido nem enviado.

- **Para desligar:** `LIGADA = False` no começo de `conta.py`. O site e o lançador deixam de mostrar a conta, e o cupom continua valendo. É o que se faz quando o jogo for para a Steam, que já tem o login dela.
- **Com ela ligada**, só se compra dentro da conta. E só joga quem entrou: o lançador (versão 4) e o jogo (0.24) param na tela de entrar. O cupom é pedido só se a conta ainda não tem o jogo. Para o jogo da Steam, `exige_conta = false` em `scripts/rede.gd`.
- **Quem esquece a senha** usa o código de recuperação, mostrado uma vez no cadastro. Sem ele não há volta, nem para você: o banco só guarda a senha e o código embaralhados.
- **Limites:** por hora, 20 tentativas de entrar por conta, 30 por lugar e 10 cadastros por lugar; 1.000 cadastros por dia no site inteiro.
- **No lançador:** ele entra por `/api/entrar` e recebe um acesso só daquele computador, que vale 90 dias sem uso. São até 10 por conta, e cada um se desconecta em Minha conta. O lançador de antes da versão 3 não mostra a conta: é preciso instalar o novo.
- **No jogo:** o acesso vai no lugar da chave. Quem liga a conta ao jogador é o servidor do jogo, em `/conta`; o site não lê dados dos jogadores.
- **Várias contas no mesmo computador:** cada uma tem a sua pasta, em `contas/`, com o jogador, as preferências e a partida. O que já estava no computador antes das contas só muda de dono quando a pessoa responde que é dela.
- **A partida:** o jogo manda uma cópia a cada 2 minutos e ao fechar, para `/nuvem`. Ficam as 3 últimas, e a que perdeu o lugar para outra partida. Só some quando a conta é apagada.

## Versões novas

A cada minuto, a AWS compara o GitHub com o site. Se `config/version` (em `project.godot`) ou `site/versao.txt` mudou, ela monta o jogo e o lançador, confere e publica: leva de 5 a 12 minutos depois do push. Se o site novo não responder certo, o anterior volta sozinho, e o mesmo commit só é tentado de novo em 6 horas. Um commit que não muda nenhum dos dois não publica nada.

**Atualização obrigatória:** depois de publicar, o site diz ao servidor qual versão está nele. Daí em diante o servidor recusa as mais velhas, e o jogo salva, para e pede para atualizar, em até 1 minuto para quem tem nome e em até 10 para os outros. Toda mudança de `config/version` obriga todo mundo; por isso, só publique o que já foi testado.

Ao lançar uma versão:

1. Mude `config/version` em `project.godot`.
2. Escreva o que mudou no começo de `novidades.json`.
3. Se só o site mudou, some 1 em `versao.txt`.

## Os instaladores

`ferramentas/lancar.sh` monta três arquivos, e a página Baixar entrega cada um a quem tem um cupom:

- **Windows:** `WheyToAMillion-Instalador.exe`, feito com o NSIS. Instala só para o usuário, sem senha, e aparece em Configurações > Aplicativos.
- **Ubuntu, Debian e Mint:** `WheyToAMillion-Instalador.deb`.
- **Outro Linux:** o lançador solto, em um zip.

Os três instalam o lançador. Ele pede a conta e, se ela ainda não tem o jogo, o cupom; baixa o jogo, atualiza e desinstala. Ninguém precisa voltar ao site para atualizar.

Desde a versão 5, o lançador também se atualiza: ao mudar algo em `lancador/`, some 1 à versão em `lancador/project.godot` e suba a versão do jogo, que é o que faz a fábrica montar tudo. Se o lançador novo não abrir duas vezes, volta o que veio no instalador. Só `lancador/inicio.gd`, o ícone do programa e o próprio Godot continuam dependendo do instalador.

O instalador do Windows ainda não tem assinatura digital, por isso o Windows mostra um aviso na primeira vez. A assinatura é um certificado pago, em nome de uma pessoa ou empresa.

## Custo

O site parado custa centavos por mês. O que pode pesar é o download: um jogador novo baixa uns 80 MB, e a AWS dá 100 GB por mês de graça na conta inteira, uns 1.200 jogadores novos. Depois, São Paulo cobra cerca de US$ 0,15 por GB, pouco mais de 1 centavo de dólar por jogador. O limite `BaixarPorDia` (1.000 arquivos grandes por dia) segura a conta. Atualizar o jogo baixa só 3,5 MB. Confira os preços em aws.amazon.com/s3/pricing.

## Para quem programa

| Arquivo | O que é |
|---|---|
| `app.py` | As rotas, os downloads e a ligação com a AWS |
| `paginas.py`, `estatico/` | O que aparece na tela |
| `loja.py` | Pedidos, Pix, cupons, avisos e devolução |
| `modelo.yaml` | O que é criado na AWS: arquivos (S3), imagens (ECR), fábrica (CodeBuild), vigia de cada minuto e site (Lambda) |
| `publicar.sh` | O que a fábrica faz a cada versão |
| `testar.py`, `asaas_falso.py` | Testes, com um Asaas de mentira |
| `local.py` | O site e o jogo neste computador |
| `../lancador/` | O lançador, em Godot |
| `../ferramentas/lancar.sh` | Monta o jogo e o lançador para Windows e Linux |

`docker build -t whey-site site && docker run -p 8080:8080 -e TABELA=x -e AWS_REGION=sa-east-1 whey-site` abre o site sem a loja.

Fontes: Bowlby One e Instrument Sans, licença SIL OFL 1.1 (em `estatico/fontes/`).
