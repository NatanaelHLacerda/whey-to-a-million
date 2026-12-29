# Modelos

## Feitos para o jogo: `fazenda/`

Máquinas, caminhão, cercas, casas, prêmios e ferramentas, um `.glb` por item, com a cor nos vértices. Foram gerados por código no Blender, com ajuda de IA.
Carregue sempre por `Fazenda3D`: sem ele, o modelo sai branco. A frente da peça fica em -Z e a entrada, em +Z.
Os níveis 2 a 5 das peças, o tubo, a marca da vaga e o capim da beira ainda não são usados e ficam fora do jogo pronto (`ferramentas/exportar/jogo.cfg`).
Os personagens em `fazenda/personagens` partem do pacote da Kenney abaixo, com as mesmas 32 animações.

## Pacotes gratuitos

Licença de todos: CC0 1.0 (uso comercial livre, crédito opcional). Autores: Quaternius (quaternius.com) e Kenney (kenney.nl).

| Pasta | Pacote | Usado para |
|---|---|---|
| `quaternius/animais` | Farm Animals Pack | vaca animada, recolorida para as 5 raças |
| `quaternius/milho` | Nature Crops Pack (Ultimate Crops), jan/2020 | milharal |
| `quaternius/natureza` | Ultimate Nature Pack, jun/2019 | árvores, ipês, arbustos, capim, flores e pedras |
| `kenney` (só a licença) | Mini Characters 2.0, nov/2026 | base dos 20 personagens dos jogadores, com animações. Os números seguem a ordem do menu e não podem mudar: é o que o servidor guarda |

O pacote do milho não traz arquivo de licença; a licença CC0 está na página do autor.
As cores são trocadas no código, que também junta as partes de cada modelo e cria versões simples para longe (`Malhas.modelo` e `Malhas.vaca`).
