# Servidor da conta

> Desde que a fábrica do Speed run e do Modo livre saiu do jogo, só a conta, a versão e o pedido de apagar os dados são usados. O ranking, as visitas, a voz, o mapa e o registro continuam no ar, com os dados de quem jogou, mas o jogo não os chama mais. O que este texto diz do jogo vale para as versões até a 0.41.0, guardadas na marca `com-fabrica-antiga-0.41.0`.

Um arquivo só, `modelo.yaml`, monta tudo na AWS: o servidor, o banco de dados, o limite de pedidos e o aviso de gasto.

## Pôr na sua conta pelo terminal da AWS (o jeito mais curto)

1. Entre no console da AWS e abra o **CloudShell**, o ícone `>_` na barra de cima. Espere o terminal carregar.
2. Cole este comando e aperte ENTER:

```
curl -fsSLO https://raw.githubusercontent.com/NatanaelHLacerda/whey-to-a-million/main/servidor/criar.sh && bash criar.sh
```

3. Ele mostra a conta e a região (São Paulo), pede um e-mail para o aviso de gasto e só cria depois que você digita **SIM**.
4. No fim aparecem dois endereços: **Servidor**, que o jogo usa, e o da página de **métricas**, que é só seu. Abra o segundo e crie a senha.

O usuário da AWS precisa poder criar pilhas, funções, bancos e permissões (administrador). Para atualizar depois, rode o mesmo comando: os tempos continuam lá.

## Outro jeito: pelo GitHub (uma vez)

Tudo na região **South America (São Paulo)**. Os nomes dos botões podem mudar um pouco.

**1. Permissão para criar o servidor.** Em **IAM** > **Roles** > **Create role**: escolha **AWS service**, em **Use case** escolha **CloudFormation**, **Next**. Marque **AdministratorAccess**, **Next**. Nome: `whey-cria`. **Create role**.

**2. Ligação com o GitHub.** Em **CloudFormation** > **Create stack** > **With new resources** > **Sync from Git** > **Next**, toque em **add a new connection**. Escolha **GitHub**, nome `github`, **Connect to GitHub**, autorize, **Install a new app**, escolha só o repositório `whey-to-a-million`, **Install** e **Connect**.

**3. A pilha.** De volta à página do Sync from Git:

| Campo | O que colocar |
|---|---|
| Stack name | `whey-ranking` |
| Deployment file creation | **I am providing my own file in my repository** |
| Connection | `github` |
| Repository | `whey-to-a-million` |
| Branch | `main` |
| Deployment file path | `aws/whey-ranking.yaml` |
| IAM role | **Create default role**, nome `whey-sync` |
| Template file path, se aparecer | `aws/modelo.yaml` |

**Next**. Em **Permissions**, escolha `whey-cria`. Marque a caixa do IAM, se aparecer. **Next** e **Submit**.

**4. Pull request.** Se a AWS abrir um no repositório, aceite (**Merge pull request**).

**5. Resultado.** Espere **CREATE_COMPLETE** e abra **Outputs**:
- **Servidor:** o endereço que o jogo vai usar. Não é segredo.
- **Metricas:** só seu, porque permite trocar a senha. Abra e crie a senha da página de métricas.

**6. Aviso de gasto.** Em **Billing and Cost Management** > **Budgets** > **Create budget**, use o modelo **Monthly cost budget**, com 5 dólares e o seu e-mail.

**7. Fechar a porta.** Quem publica no repositório pode mudar o servidor e, com a permissão `whey-cria`, o resto da conta. Com o servidor pronto, apague `whey-cria` em **IAM** > **Roles**. O servidor continua funcionando. Para atualizar ou excluir a pilha depois, crie a permissão de novo com o mesmo nome.

Outro jeito, num computador: em **Create stack**, **Upload a template file** e enviar `modelo.yaml`. Com o campo **Email** preenchido, o aviso de gasto é criado junto.

## Visitas

- **Como funciona:** com gente na mesma fazenda, cada jogo manda por onde o jogador andou e recebe o caminho dos outros, uma vez por segundo. Sozinho, uma vez a cada 6 segundos.
- **A produção:** junto da planta vai `vivo`, com o leite, os potes, os caminhões e a hora do dia (`../scripts/vivo.gd`). O jogo manda de 2 em 2 minutos, de 8 em 8 segundos com visita, e ao sair. Com o dono fora, a fazenda não para: a visita recebe a produção com a hora em que ela foi mandada (`v`), e o jogo dela anda a fazenda até agora (`../scripts/ausente.gd`).
- **O tempo:** é um só para todos. A fazenda de cada um segue o relógio também com o jogo fechado: ao abrir, o jogo faz as contas do tempo que passou e manda no sinal quanto da partida foi sem o jogador (`ausente`, somado desde o começo). O servidor não conta esse trecho como jogo sem internet, mas só aceita nele o que a fábrica do último sinal conseguiria fazer. `GET /site` responde `"ausente": true` para o jogo saber que este servidor confere isso; com um servidor de antes da 0.27, a partida que ainda corre no ranking guarda o tempo e só o anda depois.
- **Movimento ao vivo:** `ao_vivo.py` roda em uma máquina pequena do Lightsail, em São Paulo, e repassa por UDP a posição de cada pessoa (30 por segundo) e a fazenda do dono (2 por segundo). Quem decide quem entra continua sendo `funcao.py`: ele entrega uma ficha assinada, que vale 45 segundos, só quando há companhia. Sem ficha, a máquina não repassa nada. Se ela cair, o jogo volta sozinho ao caminho de uma vez por segundo.
  - **Criar, trocar ou desligar:** `ao_vivo.sh`, chamado por `../site/criar.sh`. A máquina custa US$ 5 por mês, mesmo parada, com 500 GB de internet. O programa para de repassar se passar de 15 GB em um dia.
  - **Mudou `ao_vivo.py`?** Rode o `criar.sh` de novo: ele cria outra máquina, troca o endereço e apaga a antiga.
  - **Testes:** `python3 testar_ao_vivo.py`, com `12 600` para a carga de 12 pessoas por 600 segundos..
- **Quanto custa:** perto de 1 centavo de dólar por jogador a cada hora com companhia, pelos preços da AWS em São Paulo de dezembro de 2026.
- **Limite:** 40 notícias por segundo, ou seja, umas 40 pessoas em visita ao mesmo tempo. Passando disso, alguns movimentos falham. Para aumentar, mude `POST /sala` em `modelo_base.yaml`.
- **Nome ofensivo:** a página de métricas mostra as fazendas abertas e troca o nome por um neutro.
- **Fazenda sem dono:** quando a conta passa a jogar com outro jogador, a fazenda do de antes fecha. A que ficou aberta assim, ou cuja conta foi apagada, sai da lista sozinha depois de 1 hora parada (`sem_dono`).
- **Jogador sem cadastro:** o jogador que a conta deixou de usar é apagado por inteiro (nome, fazenda, partidas, cópias e ranking) 12 horas depois da troca, quando a conta abre o jogo (`varrer_jogadores`).
- **Partida fantasma:** até a 0.27.1, o jogo mandava um sinal com a fazenda do vizinho ao sair de cada visita. Ao abrir o jogo, o servidor apaga as partidas de um sinal só, sem venda, paradas há mais de 1 hora e que não são a guardada na conta (`varrer_partidas`).
- **O que fica guardado:** a última versão da fazenda de quem abriu, até ele fechar, apagar os dados ou passar 180 dias sem jogar com ela aberta.

## Voz

- **Como funciona:** cada jogo mantém uma ligação aberta com o servidor e, enquanto a pessoa fala, manda 0,2 segundo de som por vez. O servidor entrega só a quem está a até 12 metros (o jogo corta em 10) e não silenciou essa pessoa. Ele não guarda o som, e ninguém recebe o endereço de internet de ninguém.
- **Quanto custa:** perto de 7 centavos de dólar por hora de fala para cada pessoa que ouve, pelos preços da AWS em São Paulo de dezembro de 2026. Em silêncio não custa quase nada.
- **Limite do dia:** `VOZ_POR_DIA` em `funcao.py`, 300 mil mensagens, ou umas 8 horas de fala para um ouvinte. São no máximo uns 55 centavos de dólar por dia. Ao chegar nele, a voz para até as 21 h de Brasília e as visitas continuam.
- **Menores de idade:** a Lei 15.211/2025 (ECA Digital), no artigo 21, pede que a conversa entre jogadores venha limitada por padrão. Por isso o jogo pergunta antes de ligar.

## Mapas para o mentor (ficha 08)

- **Como funciona:** no máximo uma vez por hora, o mapa da fazenda vem para cá, por padrão, com os potes por minuto que o jogo mostra na tela. O servidor conta as peças e calcula o que cada etapa aguenta.
- **Sem nome:** o mapa fica guardado com um número sorteado. Só o registro do próprio jogador sabe qual é o número, para atualizar e apagar.
- **Comparar:** `/parecidas` devolve a fazenda de quem pergunta e até 3 parecidas que rendem mais. Nada no jogo usa isso ainda; é para o rádio.
- **Quantos chegaram:** aparece na página de métricas.
- **Apagar:** some quando o jogador desliga (tecla O), apaga os dados ou passa 180 dias sem enviar.

## Bom saber

- O aviso de gasto olha a conta inteira da AWS, não só o jogo. Ele avisa, mas não desliga nada, e pode levar algumas horas.
- **Site e venda do jogo:** o `site/criar.sh` atualiza este servidor e cria o site. Veja `site/LEIA-ME.md`.
- **Atualizar:** a AWS só olha a pasta `aws/`. Copiar `servidor/modelo.yaml` para `aws/modelo.yaml` no `main` atualiza o servidor. Os tempos continuam lá.
- **Esqueceu a senha:** abra de novo o endereço **Metricas** e crie outra.
- **O endereço Metricas vazou:** rode o `criar.sh` de novo e digite **TROCAR** quando ele perguntar. O antigo para de valer.
- **Apagar tudo:** na pilha, **Excluir** apaga o servidor, mas o banco fica, porque ele guarda também as compras e as contas do site. Para apagar o banco, abra a tabela no DynamoDB, desligue a proteção contra exclusão e exclua: aí não há volta.
- **Ligar no jogo:** o endereço vai em `SERVIDOR`, em `scripts/dados.gd`. Está ligado desde a versão 0.7.1. Vazio, o ranking fica desligado.

## Para quem programa

| Arquivo | O que é |
|---|---|
| `funcao.py` | O servidor |
| `../scripts/voz.gd` | O microfone e a voz no lado do jogo |
| `../scripts/sala.gd` | O lado do jogo nas visitas ao vivo |
| `painel.html` | A página de métricas |
| `modelo_base.yaml` | O que é criado na AWS |
| `montar.py` | Junta os três em `modelo.yaml`. Rode depois de mudar qualquer um |
| `testar.py` | Testes: `pip install "moto>=5" boto3; python3 testar.py` |
| `local.py`, `carga.py` | O servidor neste computador, e 1.200 partidas ao mesmo tempo contra ele |

Os preços e as capacidades do jogo antigo estão em `_custos()`, em `funcao.py`: é o teto que acusa faturamento impossível.
