# Site do jogo

Mostra o jogo, entrega o lançador e vende o VIP por Pix, pelo Asaas. Roda num contêiner Docker na sua conta da AWS, em São Paulo.

## Pôr no ar

No console da AWS, abra o **CloudShell**, cole e aperte ENTER:

```
curl -fsSLO https://raw.githubusercontent.com/NatanaelHLacerda/whey-to-a-million/main/site/criar.sh && bash criar.sh
```

Ele pergunta antes de começar, atualiza o servidor do jogo, monta tudo e mostra o endereço do site. Leva uns 15 minutos. Pode rodar de novo quando quiser: nada é apagado.

## O Asaas

1. **Teste.** Crie uma conta em sandbox.asaas.com, gere a chave de API e cole no `criar.sh` quando ele pedir. A chave não aparece na tela. No modo de teste, o site mostra um aviso e um botão para simular o pagamento, e o VIP dura 1 dia.
2. **Venda de verdade.** Com a conta do Asaas aprovada, cadastre uma **chave Pix** nela. Rode o `criar.sh` de novo e cole a chave de API que começa com `$aact_prod_`. Ele pede o seu nome com CPF ou CNPJ e um e-mail de atendimento, que ficam públicos no site: é o Decreto 7.962/2013.

A chave fica no cofre da AWS (Parameter Store). Nunca a coloque no GitHub, no jogo ou numa conversa.

- **Preço:** `Preco`, em `modelo.yaml` (R$ 29,90 por 30 dias). Quem confere o valor é o site, na resposta do Asaas.
- **Devolução:** o comprador desiste sozinho em até 7 dias, na página do VIP. O dinheiro sai do seu saldo no Asaas, e a taxa do Pix não volta para você.
- **O site não guarda** nome, CPF nem dado de pagamento.

## Versões novas

Uma vez por dia, às 6h de Brasília, a AWS compara o GitHub com o site. Se `config/version` (em `project.godot`) ou `site/versao.txt` mudou, ela monta o jogo e o lançador, confere e publica. Se o site novo não responder certo, o anterior volta sozinho. Para publicar na hora, rode o `criar.sh`.

Ao lançar uma versão:

1. Mude `config/version` em `project.godot`.
2. Escreva o que mudou no começo de `novidades.json`.
3. Se só o site mudou, some 1 em `versao.txt`.

## Custo

O site parado custa centavos por mês. O que pode pesar é o download: um jogador novo baixa uns 80 MB, e a AWS dá 100 GB por mês de graça na conta inteira, uns 1.200 jogadores novos. Depois, São Paulo cobra cerca de US$ 0,15 por GB, pouco mais de 1 centavo de dólar por jogador. O limite `BaixarPorDia` (1.000 arquivos grandes por dia) segura a conta. Atualizar o jogo baixa só 3,5 MB. Confira os preços em aws.amazon.com/s3/pricing.

## Para quem programa

| Arquivo | O que é |
|---|---|
| `app.py` | As rotas, os downloads e a ligação com a AWS |
| `paginas.py`, `estatico/` | O que aparece na tela |
| `loja.py` | Contas, pedidos, Pix, avisos e devolução |
| `modelo.yaml` | O que é criado na AWS: arquivos (S3), imagens (ECR), fábrica (CodeBuild), vigia de 24 horas e site (Lambda) |
| `publicar.sh` | O que a fábrica faz a cada versão |
| `testar.py`, `asaas_falso.py` | Testes, com um Asaas de mentira |
| `local.py` | O site e o jogo neste computador |
| `../lancador/` | O lançador, em Godot |
| `../ferramentas/lancar.sh` | Monta o jogo e o lançador para Windows e Linux |

`docker build -t whey-site site && docker run -p 8080:8080 -e TABELA=x -e AWS_REGION=sa-east-1 whey-site` abre o site sem a loja.

Fontes: Bowlby One e Instrument Sans, licença SIL OFL 1.1 (em `estatico/fontes/`).
