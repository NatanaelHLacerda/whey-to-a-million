# Servidor do ranking e das visitas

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
- **Quanto custa:** perto de 1 centavo de dólar por jogador a cada hora com companhia, pelos preços da AWS em São Paulo de dezembro de 2026.
- **Limite:** 40 notícias por segundo, ou seja, umas 40 pessoas em visita ao mesmo tempo. Passando disso, alguns movimentos falham. Para aumentar, mude `POST /sala` em `modelo_base.yaml`.
- **Nome ofensivo:** a página de métricas mostra as fazendas abertas e troca o nome por um neutro.
- **O que fica guardado:** a última versão da fazenda de quem abriu, até ele fechar, apagar os dados ou passar 180 dias sem jogar com ela aberta.

## Bom saber

- O aviso de gasto olha a conta inteira da AWS, não só o jogo. Ele avisa, mas não desliga nada, e pode levar algumas horas.
- **Atualizar:** a AWS só olha a pasta `aws/`. Copiar `servidor/modelo.yaml` para `aws/modelo.yaml` no `main` atualiza o servidor. Os tempos continuam lá.
- **Esqueceu a senha:** abra de novo o endereço **Metricas** e crie outra.
- **O endereço Metricas vazou:** rode o `criar.sh` de novo e digite **TROCAR** quando ele perguntar. O antigo para de valer.
- **Apagar tudo:** na pilha, **Excluir**. Some o servidor, o ranking e as métricas, sem volta.
- **Ligar no jogo:** o endereço vai em `SERVIDOR`, em `scripts/dados.gd`. Está ligado desde a versão 0.7.1. Vazio, o ranking fica desligado.

## Para quem programa

| Arquivo | O que é |
|---|---|
| `funcao.py` | O servidor |
| `../scripts/sala.gd` | O lado do jogo nas visitas ao vivo |
| `painel.html` | A página de métricas |
| `modelo_base.yaml` | O que é criado na AWS |
| `montar.py` | Junta os três em `modelo.yaml`. Rode depois de mudar qualquer um |
| `testar.py` | Testes: `pip install "moto>=5" boto3; python3 testar.py` |
| `local.py`, `carga.py` | O servidor neste computador, e 1.200 partidas ao mesmo tempo contra ele |

Se um preço, skill ou capacidade mudar em `scripts/dados.gd`, confira `_custos()` em `funcao.py`: é o teto que acusa faturamento impossível.
