# O começo do jogo

A ordenha à mão, da primeira vaca até a primeira ordenhadeira. Nasceu como o protótipo dos 15 minutos, do Pedro, e desde a versão 0.36.0 é onde o jogo abre. A pasta manteve o nome.

## Os arquivos

| Arquivo | O que é |
|---|---|
| `jogo.gd`, `jogo.tscn` | As regras e a cena. Preços e números ficam no começo do arquivo |
| `telas.gd` | O rodapé, a loja, a pausa e os avisos |
| `guardado.gd` | O salvamento. Só existe aqui, e não no repositório do Pedro |
| `formas.gd` | As formas simples: balde, carrinho, fogão, ordenhadeira |
| `robo.gd`, `robo.tscn` | Joga sozinho, para medir o tempo |
| `fotos.gd`, `olhar.gd` | Ferramentas do Pedro para fotografar e olhar a cena |
| `ceu_melhorado.gd`, `ceu_melhorado.gdshader` | As nuvens e o pôr do sol. A fábrica usa os mesmos arquivos |
| `../scripts/som.gd`, `../sons/` | Os sons, com o alcance de cada um. O volume fica na pausa. Do nosso lado: o protótipo do Pedro ainda não tem som |
| `ORIGEM.txt` | O commit do Pedro que está aqui. O script dele lê e atualiza |

## Trazer uma versão nova do Pedro

O original fica em https://github.com/pedromberg-crypto/whey-prototipo-15-minutos. **Não copie a pasta por cima:** isso apaga o que foi feito aqui. Com os dois repositórios baixados e em dia, na pasta do protótipo:

```
python producao/levar_para_o_jogo.py ../whey-to-a-million
python producao/levar_para_o_jogo.py ../whey-to-a-million --aplicar --godot CAMINHO_DO_GODOT
```

O primeiro só mostra o que mudaria. O segundo cria um ramo, junta os dois lados e testa. Ele não faz commit nem publica.

O script confere só parte do que é nosso. Depois de juntar, veja se continuam:

| O que | Por quê |
|---|---|
| `get_tree().paused = false` e `disable_3d = false`, em `_ready()` | O menu do jogo para tudo e desliga a imagem. Sem isto, a primeira tela trava ou fica sem o cenário |
| `Partida.hora_do_teste`, e nunca `Rede.relogio =` | O relógio do jogo é o do servidor |
| `sair()` com `Rede.fechar_prototipo()` | Abre o menu, em vez de fechar o jogo |
| `guardar()`, `recomecar()` e `_por_compra()` | Salvar, recomeçar e pôr as compras de volta no lugar |
| `continuar()`, em `telas.gd` | Quem volta cai direto no jogo |
| `_montar_mapa()`, em `telas.gd` | O mini mapa, com a vaca, a venda e a cozinha |
| `paisagem`, `collision_mask` do jogador e o alvo `porta` | A casa por dentro e a pracinha. A parede do norte é da paisagem, e não de `_ready()` |
| `Paisagem.fora_da_casa()`, em `guardado.gd` | Quem salva dentro de casa volta na frente da porta |
| `_vigiar()` só em versão de desenvolvimento | Não grava um arquivo a cada 2 segundos |

Variável nova que faz parte do progresso entra em `CAMPOS`, de `guardado.gd`. O teste acusa a que ficar de fora.

## Testar

```
GODOT --headless --fixed-fps 60 --quit-after 80000 res://testes/teste.tscn -- prototipo
GODOT --headless --fixed-fps 60 res://prototipo/robo.tscn -- ritmo=0.25
```

O segundo mede o tempo até a ordenhadeira. `ritmo` são os segundos entre cliques, `pensa` os de cada parada e `loja` os de cada compra. Na 0.35.0, com os preços de hoje:

| Robô | Tempo |
|---|---|
| 2,5 cliques por segundo | 16:09 |
| 4 cliques por segundo | 11:35 |
| 8 cliques por segundo, com paradas curtas | 6:30 |

O alvo de cada compra está em `COMPRAS`; o da ordenhadeira é 15:00.

## O que falta

- A continuação depois da ordenhadeira. O dinheiro e as compras não passam para a fábrica.
- O progresso na conta. Hoje ele fica só no computador em que a pessoa joga.
- Preços. O Pedro mediu que a panela pequena rende menos que vender leite cru, e que a grande só empata. Os números novos ainda não foram aprovados.
- Som e modelos finais.
