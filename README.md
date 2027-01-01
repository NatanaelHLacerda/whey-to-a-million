# Whey to a Million

Jogo de fazenda e fábrica em primeira pessoa. Comece com uma vaca, um balde e uma venda ao lado de casa, ordenhando à mão, e chegue à primeira ordenhadeira. No Speed run, monte uma fábrica de whey, da vaca ao caminhão, e fature $ 1.000.000 no menor tempo que puder.

![A fábrica](docs/imagens/fabrica.jpg)

Este texto descreve a versão 0.41.0. O jogo ainda está em desenvolvimento, e tem duas partes:

| Parte | O que é | Onde fica |
|---|---|---|
| **O começo** | Da ordenha à mão até a fábrica que exporta. É onde o jogo abre desde a 0.36.0 | `prototipo/`, explicado em `prototipo/LEIA-ME.md` |
| **A fábrica** | Vacas, máquinas, tubos, esteiras e caminhão, no Speed run e no Modo livre | `scripts/` |

As duas ainda não se ligam: o dinheiro e as compras do começo não passam para a fábrica.

As máquinas, a fazenda e os prêmios são modelos próprios, em `modelos/fazenda`. As vacas e as plantas são modelos gratuitos (CC0) do Quaternius, e os personagens partem dos da Kenney; veja `modelos/LEIA-ME.md`.

## Como abrir o código

O jogo pronto é vendido no site. Isto é para quem programa.

1. Baixe o Godot 4.7.2: [Windows](https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_win64.exe.zip) ou [Mac](https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_macos.universal.zip). É grátis e não precisa instalar: extraia e abra.
2. Neste repositório, clique em **Code → Download ZIP** e extraia a pasta.
3. Abra o Godot, clique em **Importar** e escolha o arquivo `project.godot`.
4. Aperte **F5**.

## Onde o jogo abre

Depois do login, a pessoa cai direto onde parou, sem passar pelo menu:

| Quem entra | Onde cai |
|---|---|
| Jogou o começo por último | No começo, com o progresso salvo |
| Tem uma fazenda que já faturou | Nela; se tem duas, na que jogou por último |
| É novo, ou só tem fazenda com $ 0 | No começo |

O menu fica no Esc: Jogar (o começo), Speed run, visitas, ranking, preferências e conta. O Modo livre só aparece para quem já tem fazenda nele. A regra está em `destino()`, em `scripts/rede.gd`.

## Primeiros passos no começo

1. Ande até a vaca e alterne os botões do mouse: quanto mais rápido, mais leite.
2. Leve o balde cheio até a venda e aperte **E**.
3. Com $ 20 vendidos, a venda abre a loja, com **B**: mão firme, baldes, carrinho, banquinho e panelas.
4. Com a panela, o leite vira whey na cozinha. A caixa, na tecla **3**, leva os potes.
5. Depois da ordenhadeira vêm o galinheiro, a caminhonete, os canos e as esteiras, o milho e as encomendas do contêiner.

| Comando | Função |
|---|---|
| W A S D ou setas, Shift, espaço | Andar, correr e pular |
| 1 a 8 ou a roda | Mão livre, leite, potes, ovos, corda, cano, esteira e martelo. Cada um guarda a sua carga |
| Botões do mouse, alternando | Ordenhar e mexer a panela |
| E | Vender, abrir a loja, pôr leite na panela, pegar os potes e mudar a vaca de lugar com a corda |
| R | Girar a vaca, com ela na corda |
| Esc | Para o jogo, salva e abre a pausa |

## Primeiros passos na fábrica

1. No Speed run, a primeira vaca já está na plataforma de ordenha.
2. O leite vai sozinho pelo tubo até a embaladora. O primeiro pote sai em menos de 1 minuto.
3. Segure o pote com o botão esquerdo e solte sobre o caminhão.
4. Aperte **E** no caminhão para vender.
5. Aperte **B** para abrir a loja e crescer.

| Comando | Função |
|---|---|
| W A S D, espaço | Andar e pular |
| 1, 2 | Pistola de manuseio, martelo de demolição (segure na peça: ela some e voltam 40% do preço) |
| Botão esquerdo | Segurar, usar a ferramenta ou colocar a peça comprada. Para mudar uma peça de lugar: segure, leve e solte. Esteira e tubo: clique onde começa e depois em cada ponto do caminho |
| Botão direito | Lançar o produto, ou cancelar a compra ou a mudança |
| Roda, R | Trocar de ferramenta e, com algo na mão, aproximar ou afastar; girar a peça ou trocar o lado da esquina |
| E | Despachar o caminhão, encher o cocho |
| B, Q | Loja; repetir a última compra. Só a até 5 metros da casa, que fica no meio do lado norte da cerca |
| G | Vender a peça que está mudando de lugar, ou a vaca que está na mão, por metade do preço |
| K | Skills |
| V | Visitar fazendas e escolher quem entra na sua |
| F5 | Ver o seu personagem: de costas, de frente e de volta aos olhos |
| Z, X | Abrir ou não a porta para quem tocou a campainha |
| C | Falas prontas para quem está na mesma fazenda |
| N | Ligar ou desligar o microfone |
| O | Preferências: sons do jogo, voz geral, microfone, volume e quem silenciar |
| Esc | Menu, e salva a partida. Mostra a produção e o gargalo, e sai da conta |

## O que já funciona

### Nas duas partes

- Mini mapa redondo no canto de baixo, à direita: o jogador fica no centro, o mapa gira com ele e o N na borda mostra o norte, que é o lado da casa. O que está longe fica preso na borda, na direção certa. O código é `scripts/mini_mapa.gd`
- A casa por dentro: de frente para a porta, **E** entra e sai. Quarto, sala e cozinha, uma versão por patente, com o nome da fazenda na parede. Fica em `scripts/interior.gd`
- Pracinha no meio da fazenda, que muda com a patente. Não ocupa lugar na grade: o enfeite embaixo de uma peça some até ela sair. Fica em `scripts/praca.gd`, ao lado do centro exato, onde nasce a fábrica do começo
- Céu com nuvens, sol e pôr do sol, pela hora do jogo: todos veem as mesmas nuvens. As luzes e as cores ficam em `scripts/ceu.gd`; as nuvens e o sol, em `prototipo/ceu_melhorado.gd`, igual ao arquivo do repositório do Pedro

### No começo

- Ordenha e panela por ritmo, 7 compras até a ordenhadeira e a escolha do primeiro ingrediente
- Etapa 2: ovos, envasadora, caminhonete, currais, canos e esteiras ligados à mão, lavoura de milho e encomendas com prazo
- Bússola no alto, no lugar do mini mapa. A fábrica do Speed run continua com o mini mapa
- Salvamento automático: a cada 5 segundos, em cada compra, na pausa e ao fechar. Um arquivo por jogador, **só no computador em que ele joga**: ainda não vai para a conta
- O jogo para com a pausa aberta, e a vaca não produz com o jogo fechado
- Não usa a internet: não entra no ranking, nas visitas nem no registro de ações

### Na fábrica

- Ciclo completo: vaca, posto, receptor, máquina, embaladora, esteira e caminhão
- As 5 raças, os preços do GDD e o aumento de 5% por unidade
- Construção livre em grade de 1 m; cada máquina tem 1 ENTRADA e 1 SAÍDA e só opera ligada, encostada ou por tubo; cada máquina de whey atende até 2 receptores e até 2 embaladoras; com a peça Cruzamento, um tubo passa por cima de outro sem misturar; esteiras com física
- Saldo negativo, frete e cocho. As máquinas não quebram. A tela mostra quanto a ordenha e a ração custam por minuto
- Dois modos de jogo, cada um com a sua fazenda, que continua trabalhando enquanto se joga no outro. Modo livre: sem cronômetro e sem fim, com patentes. Speed run: até $ 1 milhão no menor tempo, sem patentes, valendo para o ranking. A corrida acaba na meta, e a fazenda pode ir para o Modo livre. Com um servidor que ainda não conhece os modos, o jogo tem uma fazenda só, como na 0.31
- Cronômetro do Speed run. Ele não para nem com o jogo fechado: vale o relógio do servidor, e é ele que ordena o ranking
- A vaca é comprada junto com a plataforma dela, pela soma dos dois preços
- Terreno de 100 × 100 m cercado, paisagem, dia e noite (1 minuto real = 1 hora)
- Postos ligados às mesmas vacas dividem o leite por igual; aviso de ração acabando
- 16 missões (tecla M), uma por vez. Ensinam o jogo, e cada uma põe um enfeite na fazenda. Não dão dinheiro
- Patentes (tecla P), só no Modo livre: Bronze, Prata com $ 1 milhão, Ouro com $ 3 milhões e Diamante com $ 10 milhões. Cada uma muda a fazenda, e a partida continua
- Loja em cartões, com foto, abas, quanto falta para comprar e os quadrados que cada item ocupa. Só abre a até 5 metros da casa
- Árvore de skills: 8 pontos para 11 skills, com aviso grande a cada ponto; a próxima aparece na tecla K
- 1 em cada 20 potes cai nas curvas, mesmo cercadas de peças
- A esteira que termina na rua, em frente a um caminhão, empilha os potes nele. Com 100, ele sai sozinho; enquanto não volta, os potes esperam na esteira
- 200 objetos no chão, ou 400 potes ao todo, param as embaladoras, com aviso na tela e em GARGALO
- Alimentador (6 vacas), esteira rápida (arraste por cima da normal para trocar) e caminhão extra (vaga encostada na rua)
- Salvamento automático e único: a cada 10 segundos, em compra, skill ou venda, ao abrir o menu e ao fechar
- Uma janela por vez: a segunda não abre a partida enquanto a primeira estiver viva, e nenhuma grava por cima de uma partida mais nova
- O nome fica em dois arquivos no computador, e o código do jogador (Ranking e dados) devolve o nome em outro
- Sem pausa: a fábrica continua com o menu aberto (Esc), nas telas de prêmio e com o jogo minimizado
- Visitas (tecla V): lista das fazendas, com quem está em cada uma. Os jogadores se veem como personagens, ao vivo, e conversam por falas prontas. Toda fazenda de quem tem nome recebe visitas; o dono pode pôr campainha ou senha, de 5 a 20 letras. A visita só anda e olha
- Movimento ao vivo nas visitas, 30 vezes por segundo, por uma máquina própria. Ao lado do nome de cada pessoa aparece o atraso com que ela é vista. Se a máquina cair, o jogo volta a uma vez por segundo
- Sons: cada um sai do lugar da coisa que o faz e some com a distância (vaca 22 m, leite 8 m, esteira 9 m, caminhão 30 m). No máximo 8 sons curtos ao mesmo tempo, uma vaca e uma esteira por vez, e tudo baixa quando alguém fala. Os alcances, volumes e limites ficam na tabela no alto de `scripts/som.gd`; a origem e a licença de cada arquivo, em `sons/ORIGEM.md`
- Voz nas visitas: microfone aberto para quem está a até 10 metros, saindo de onde o personagem está. Na primeira vez o jogo pergunta a idade; menor de idade começa com a voz desligada
- Site que vende o jogo por Pix (R$ 19,90) e dá um cupom, que também pode ser presente. O instalador para Windows e para Ubuntu põe o lançador, que baixa, atualiza e desinstala o jogo. O download pede o cupom, e o jogo pede a conta: veja `site/LEIA-ME.md`
- Atualização obrigatória: quando a versão nova está no ar, o servidor recusa as antigas. O jogo salva, para e pede para atualizar; o botão Atualizar agora baixa a versão nova, troca os arquivos e abre de novo, com ou sem o lançador
- Ranking mundial (TAB), com a planta e as skills de cada um, e métricas de quem aceitar. O servidor fica na AWS
- Registro de ações, só de quem aceita a pergunta do jogo: vai com um número no lugar do nome, aparece em português no painel e some em 90 dias. Desliga na tecla O
- Mapa da fazenda enviado por padrão, sem o nome, para o futuro mentor aprender (ficha 08). Desliga na tecla O

## O que ainda falta

- Guardar o progresso do começo na conta, para continuar em outro computador. Pede mudança no servidor
- Acertar os preços do começo: a panela pequena rende menos que vender leite cru
- Testar o movimento ao vivo com duas pessoas em casas diferentes
- Rádio do Hermes, etapas 2 e 3 da ficha 08, já aprovada, com uma sessão por partida: `docs/fichas/08_radio_do_hermes.html`
- Reputação no Modo livre, etapa 2 da ficha 10, já aprovada: `docs/fichas/10_dois_modos.html`
- As etapas 2 a 5 da ficha 06, já aprovada: `docs/fichas/06_fazenda_que_cresce.html`
- Níveis 2 e 3 do manuseio
- Troca de raça direto na plataforma
- Peças em alturas diferentes
- Pilha de 20 potes contando como 1 objeto
- Treino e modelos finais

## Pastas

| Pasta | Conteúdo |
|---|---|
| `scripts/` | Código do jogo. **Todos os preços e números ficam em `scripts/dados.gd`** |
| `prototipo/` | O começo do jogo, que vem do repositório do Pedro. Veja `prototipo/LEIA-ME.md` antes de mexer |
| `modelos/` | Modelos gratuitos, com autor e licença |
| `testes/` | Testes automáticos das regras |
| `servidor/` | Servidor do ranking, das visitas e das métricas, e o passo a passo da AWS |
| `aws/` | O que está no ar: a AWS lê esta pasta. Só mude para atualizar o servidor |
| `site/` | Site, venda do jogo e o comando que põe tudo na AWS |
| `lancador/` | O lançador, um projeto Godot à parte |
| `ferramentas/instalador/` | Os instaladores do lançador: Windows (.exe) e Ubuntu (.deb) |
| `docs/` | Documento do jogo (GDD v0.22) e inventário visual. Em `fichas/`, o que foi aprovado antes de programar; o fim de cada uma diz o que mudou depois. Em `imagens/`, a foto deste texto e registros de versões antigas |
| `ferramentas/simulador/` | Simulador de balanceamento, em Python, com as regras da versão 0.7 |
| `ferramentas/sincronia/` | Mede o atraso das visitas com dois jogos neste computador |
| `ferramentas/caca/` | Experimentos da caça às brechas (ficha 04) |

Testes: `GODOT=/caminho/do/godot sh testes/rodar.sh`. Os grupos do ranking, dos modos na conta, das visitas, da porta, do código e da voz sobem um servidor local e precisam de Python com `boto3`, `moto` e `websockets` (variável `PYTHON`)

Salvamento: o que cada coisa da fábrica guarda está nas listas do começo de `scripts/salvo.gd`, e o do começo do jogo, em `CAMPOS`, de `prototipo/guardado.gd`. Os testes acusam uma variável esquecida. Ao publicar uma atualização, mude `config/version` em `project.godot`: é isso que avisa o site que há versão nova. Se a mudança mexe no tempo até a meta (preços, produção), mude também `REGRAS` em `scripts/dados.gd`: começa um ranking novo, e as partidas antigas ficam fora dele.

Simulador: `cd ferramentas/simulador && python3 perfis.py 31 precos.json`
