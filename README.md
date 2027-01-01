# Whey to a Million

Jogo de fazenda e fábrica em primeira pessoa. Comece com uma vaca, um balde e uma venda ao lado de casa, ordenhando à mão, e cresça até uma fábrica que trabalha sozinha e exporta.

![A fazenda](docs/imagens/fabrica.jpg)

Este texto descreve a versão 0.41.0. O jogo ainda está em desenvolvimento.

A fazenda fica em `prototipo/`, explicada em `prototipo/LEIA-ME.md`. O que ela usa, como o céu, a paisagem, os sons, a conta e a atualização, fica em `scripts/`. A fábrica antiga, com o Speed run, o Modo livre, o ranking e as visitas, saiu do jogo; o código dela está na marca `com-fabrica-antiga-0.41.0`.

As máquinas, a fazenda e os prêmios são modelos próprios, em `modelos/fazenda`. As vacas e as plantas são modelos gratuitos (CC0) do Quaternius, e os personagens partem dos da Kenney; veja `modelos/LEIA-ME.md`.

## Como abrir o código

O jogo pronto é vendido no site. Isto é para quem programa.

1. Baixe o Godot 4.7.2: [Windows](https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_win64.exe.zip) ou [Mac](https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_macos.universal.zip). É grátis e não precisa instalar: extraia e abra.
2. Neste repositório, clique em **Code → Download ZIP** e extraia a pasta.
3. Abra o Godot, clique em **Importar** e escolha o arquivo `project.godot`.
4. Aperte **F5**.

## Onde o jogo abre

Depois do login, a pessoa cai direto na fazenda, com o progresso salvo. O menu fica em Esc, **Menu, preferências e conta**: jogar, preferências, apagar os dados, sair da conta e fechar o jogo. O código é `scripts/inicio.gd`.

## Primeiros passos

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

## O que já funciona

- Ordenha e panela por ritmo, 7 compras até a ordenhadeira e a escolha do primeiro ingrediente
- Etapa 2: ovos, envasadora, caminhonete, currais, canos e esteiras ligados à mão, lavoura de milho e encomendas com prazo
- Bússola no alto, com o lugar da venda, da vaca e da próxima tarefa
- A casa por dentro: de frente para a porta, **E** entra e sai. Quarto, sala e cozinha, com o nome da fazenda na parede. Fica em `scripts/interior.gd`
- Pracinha no meio da fazenda. O enfeite embaixo de uma peça some até ela sair. Fica em `scripts/praca.gd`
- Céu com nuvens, sol e pôr do sol, pela hora do jogo. As luzes e as cores ficam em `scripts/ceu.gd`; as nuvens e o sol, em `prototipo/ceu_melhorado.gd`, igual ao arquivo do repositório do Pedro
- Salvamento automático: a cada 5 segundos, em cada compra, na pausa e ao fechar. Um arquivo por jogador, **só no computador em que ele joga**: ainda não vai para a conta
- O jogo para com a pausa aberta, e a vaca não produz com o jogo fechado
- Preferências: qualidade da imagem, limite de imagens por segundo, tela cheia e sons
- Sons: cada um sai do lugar da coisa que o faz e some com a distância. Os alcances, volumes e limites ficam na tabela no alto de `scripts/som.gd`; a origem e a licença de cada arquivo, em `sons/ORIGEM.md`
- Uma janela por vez: a segunda não abre a fazenda enquanto a primeira estiver viva
- Várias contas no mesmo computador: cada uma tem a sua fazenda e não vê a das outras. Os arquivos das fazendas antigas ficam guardados, sem mudar
- Site que vende o jogo por Pix (R$ 19,90) e dá um cupom, que também pode ser presente. O instalador para Windows e para Ubuntu põe o lançador, que baixa, atualiza e desinstala o jogo. O download pede o cupom, e o jogo pede a conta: veja `site/LEIA-ME.md`
- Atualização obrigatória: quando a versão nova está no ar, o servidor recusa as antigas. O jogo salva, para e pede para atualizar; o botão Atualizar agora baixa a versão nova, troca os arquivos e abre de novo, com ou sem o lançador

## O que ainda falta

- Refazer a dinâmica da fábrica antiga com a fábrica nova
- Guardar o progresso na conta, para continuar em outro computador. Pede mudança no servidor
- Acertar os preços do começo: a panela pequena rende menos que vender leite cru

## Pastas

| Pasta | Conteúdo |
|---|---|
| `prototipo/` | A fazenda: regras, preços e telas. Vem do repositório do Pedro. Veja `prototipo/LEIA-ME.md` antes de mexer |
| `scripts/` | O que a fazenda usa: céu, paisagem, sons, menu, conta e atualização |
| `modelos/` | Modelos 3D, com autor e licença |
| `testes/` | Testes automáticos |
| `servidor/` | Servidor da conta e das versões antigas, e o passo a passo da AWS |
| `aws/` | O que está no ar: a AWS lê esta pasta. Só mude para atualizar o servidor |
| `site/` | Site, venda do jogo e o comando que põe tudo na AWS |
| `lancador/` | O lançador, um projeto Godot à parte |
| `ferramentas/instalador/` | Os instaladores do lançador: Windows (.exe) e Ubuntu (.deb) |
| `docs/` | Documento do jogo (GDD v0.22), fichas e imagens de versões antigas |

Testes: `GODOT=/caminho/do/godot sh testes/rodar.sh`. Os grupos da atualização e da conta sobem um servidor local e precisam de Python com `boto3`, `moto` e `websockets` (variável `PYTHON`)

Salvamento: o que a fazenda guarda está em `CAMPOS`, de `prototipo/guardado.gd`. Os testes acusam uma variável esquecida. Ao publicar uma atualização, mude `config/version` em `project.godot`: é isso que avisa o site que há versão nova.
