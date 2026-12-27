# Whey to a Million

Jogo de fábrica em primeira pessoa. Monte uma fábrica de whey, da vaca ao caminhão, e fature $ 1.000.000 no menor tempo.

![Fábrica no protótipo](docs/imagens/fabrica.jpg)

Este é o **protótipo 0.1**: as formas são simples de propósito, para testar se jogar é divertido antes de fazer os modelos finais. As vacas e as plantas são modelos gratuitos (CC0) do Quaternius; veja `modelos/LEIA-ME.md`.

## Como jogar

1. Baixe o Godot 4.7.2: [Windows](https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_win64.exe.zip) ou [Mac](https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_macos.universal.zip). É grátis e não precisa instalar: extraia e abra.
2. Neste repositório, clique em **Code → Download ZIP** e extraia a pasta.
3. Abra o Godot, clique em **Importar** e escolha o arquivo `project.godot`.
4. Aperte **F5**.

## Primeiros passos no jogo

1. Segure a vaca com o botão esquerdo e leve até a plataforma de ordenha.
2. O leite vai sozinho pelo tubo até o posto de coleta. O primeiro pote sai em menos de 1 minuto.
3. Segure o pote com o botão esquerdo e solte sobre o caminhão.
4. Aperte **E** no caminhão para vender.
5. Aperte **B** para abrir a loja e crescer.

| Comando | Função |
|---|---|
| W A S D, espaço | Andar e pular |
| 1, 2 | Manuseio, chave inglesa |
| Botão esquerdo | Segurar, usar a ferramenta ou colocar a peça comprada. Para mudar uma peça de lugar: segure, leve e solte. Esteira e tubo: segure e arraste |
| Botão direito | Lançar o produto, ou cancelar a compra ou a mudança |
| Roda, R | Aproximar ou afastar; girar |
| E | Despachar o caminhão, encher o cocho |
| B, Shift | Loja; repetir a última compra |
| K | Skills |
| Esc | Pausar e salvar |

## O que já funciona

- Ciclo completo: vaca, posto, receptor, máquina, embaladora, encaixotadora e caminhão
- As 5 raças, os preços do GDD e o aumento de 5% por unidade
- Construção livre em grade de 1 m; máquinas só operam com a SAÍDA de uma na ENTRADA da outra, encostadas ou por tubo; esteiras com física
- Saldo negativo, frete, salário, ração, cocho e quebra a cada $ 50.000
- Terreno de 100 × 100 m cercado, paisagem, dia e noite (1 minuto real = 1 hora)
- Cronômetro, meta e tela de vitória
- Árvore de skills: 8 pontos para 12 skills
- 1 em cada 20 produtos cai nas curvas, mesmo cercadas de peças; a encaixotadora trava após 1 minuto de fila
- Uma esteira pode passar na frente de várias encaixotadoras: só o pote parado na entrada conta como fila
- 200 objetos no chão param as embaladoras, com aviso na tela; o que anda nas esteiras não conta
- Alimentador (6 vacas), esteira rápida (arraste por cima da normal para trocar) e caminhão extra (vaga encostada na rua)
- Salvamento automático e único: a cada 10 segundos, em compra, skill ou venda, na pausa e ao fechar
- Ranking mundial (TAB), com a planta e as skills de cada um, e métricas de quem aceitar. Desligado até o servidor entrar no ar

## O que ainda falta

- Níveis 2 e 3 do manuseio
- Troca de raça direto na plataforma
- Peças em alturas diferentes
- Pilha de 20 potes contando como 1 objeto
- Ligar o ranking mundial: falta pôr o servidor na AWS (`servidor/LEIA-ME.md`)
- Treino, sons e modelos finais

## Pastas

| Pasta | Conteúdo |
|---|---|
| `scripts/` | Código do jogo. **Todos os preços e números ficam em `scripts/dados.gd`** |
| `modelos/` | Modelos gratuitos, com autor e licença |
| `testes/` | Testes automáticos das regras |
| `servidor/` | Servidor do ranking e das métricas, e o passo a passo da AWS |
| `aws/` | O que está no ar: a AWS lê esta pasta. Só mude para atualizar o servidor |
| `docs/` | Documento do jogo (GDD v0.20) e inventário visual. Em `fichas/`, o que foi aprovado antes de programar |
| `ferramentas/simulador/` | Simulador de balanceamento, em Python |
| `ferramentas/caca/` | Experimentos da caça às brechas (ficha 04) |

Testes: `GODOT=/caminho/do/godot sh testes/rodar.sh`. O grupo do ranking sobe um servidor local e precisa de Python com `boto3` e `moto` (variável `PYTHON`)

Salvamento: o que cada coisa guarda está nas listas do começo de `scripts/salvo.gd`. Ao publicar uma atualização, mude `config/version` em `project.godot`: é isso que deixa as partidas antigas fora do ranking.

Simulador: `cd ferramentas/simulador && python3 perfis.py 31 precos.json`

O GDD não define cinco números que o protótipo usa: o receptor guarda até 600 L, um conserto leva 3 segundos, 1 em cada 20 produtos cai na curva, a encaixotadora trava após 1 minuto de fila e a fábrica aceita até 400 produtos soltos (chão mais esteiras).

A versão 0.3 mudou o que o GDD v0.20 diz sobre o começo: não há mais balde, o posto de coleta já vem montado e o saldo inicial é $ 4.000 (os $ 7.000 menos os $ 3.000 do posto).
