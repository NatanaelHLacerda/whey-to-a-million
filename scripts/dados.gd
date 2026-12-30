class_name Dados
## Todos os números do jogo ficam aqui (GDD v0.22).
## Para mudar o balanceamento, altere só este arquivo.

const META := 1_000_000.0        # a meta do ranking, que é também a da Prata
## Versão em que os preços ou as regras mudaram pela última vez. O ranking e as partidas seguem este número, e não o
## da versão do jogo: assim, uma atualização que só conserta algo não zera a lista nem tira ninguém no meio da corrida.
const REGRAS := "0.15.0"
## Patentes (ficha 06). Tempo de um jogador médio, simulado: Prata 2h35, Ouro 3h35, Diamante 5h27.
const PATENTES := [
	{"nome": "Bronze", "meta": 0.0, "cor": Color("b8743a"), "premio": "Sítio com cerca de arame"},
	{"nome": "Prata", "meta": META, "cor": Color("9fb0bb"), "premio": "Cerca de tábua branca, casa e celeiro reformados"},
	{"nome": "Ouro", "meta": 3_000_000.0, "cor": Color("e8a91c"), "premio": "Casarão, laticínio e cerca de muro"},
	{"nome": "Diamante", "meta": 10_000_000.0, "cor": Color("2fa8d6"), "premio": "Fábrica, casarão com escritório e estrada asfaltada"},
]
const SALDO_INICIAL := 4000.0    # eram $ 7.000: o posto de coleta, de $ 3.000, já vem montado
const METROS_GRATIS := 20

# Produto e venda
const PRECO_POTE := 130.0
const LITROS_POTE := 150.0
const POTES_CAMINHAO := 100      # cheio, ele sai sozinho
const FRETE := 100.0
const VOLTA_CAMINHAO := 30.0
const SALARIO_50L := 5.0         # custo da ordenha; na tela, "Ordenha"

# Regras gerais
const AUMENTO := 1.05            # cada unidade custa 5% a mais que a anterior
const UBERE_L := 50.0            # leite que a vaca guarda até o posto tirar
const COCHO_S := 1200.0          # cocho cheio: 20 minutos reais
const COCHO_AVISO_S := 120.0     # com menos que isto, o jogo avisa
const ALCANCE_ALIMENTADOR := 5.0
const VACAS_ALIMENTADOR := 6
const LIMITE_SOLTOS := 200       # objetos no chão: acima disto, as embaladoras param
const LIMITE_TOTAL := 400        # chão + esteiras: segurança para o jogo não ficar lento
const VAO_POTE := 0.49           # metros entre potes na esteira: dá 120 potes/min a 1 m/s e 240 a 2 m/s
const PILHA := 20
const QUEBRA_A_CADA := 50_000.0  # até a meta. Depois, dobra a cada patente: senão a fábrica grande quebraria sem parar
const REVENDA := 0.5             # do preço da última unidade comprada
const REVENDA_MARTELO := 0.4     # demolir é mais rápido que desmontar, e volta menos: 60% abaixo do preço

# Jogador
const VELOCIDADE := 5.0
const ALCANCE_MAO := 5.0

# Skills (ficha 01). Um ponto a cada faturamento da lista.
const PONTOS_EM := [5e3, 2e4, 5e4, 1e5, 1.75e5, 2.75e5, 4e5, 5.5e5]
const LIGA_MAQUINA := 2          # cada máquina de whey atende até 2 receptores e até 2 embaladoras
const EQUIPAMENTOS := ["posto", "receptor", "maquina", "embaladora"]
const SK_LEITE := 1.2            # Pasto melhor e Rebanho forte, uma sobre a outra
const SK_CAPACIDADE := 1.25      # Máquinas reguladas e Produção máxima, uma sobre a outra
const SK_VACAS := 0.75
const SK_CERCADO := 0.6
const SK_EQUIPAMENTOS := 0.7
const SK_TRANSPORTE := 0.5
const SK_SALARIO := 1.0          # ordenha por 50 L com a Coleta automática
const SK_LITROS := 120.0         # litros por pote com o Whey concentrado
const SK_QUEBRA := 2.0           # Manutenção: uma quebra a cada $ 100 mil, e não a cada $ 50 mil

# Falha ligada à skill Esteira firme
const QUEDA_A_CADA := 20         # 1 em cada 20 produtos cai ao passar por uma curva
const SALVAR_A_CADA := 10.0        # segundos

# Ranking mundial (ficha 05). Vazio = desligado: o jogo não usa a internet e não pergunta nada.
const SERVIDOR := "https://1uu57oqzr8.execute-api.sa-east-1.amazonaws.com"
const SINAL_S := 60.0            # um sinal por minuto
const SINAL_DE_NOVO_S := 20.0    # se o anterior não chegou
const MAPA_S := 3600.0           # o mapa da fazenda vai no máximo uma vez por hora
const MAPA_PRIMEIRO_S := 180.0   # espera depois de abrir o jogo, com a fábrica já rodando, e antes de tentar de novo

# Visitas: falas prontas, para ninguém poder escrever ofensa. O servidor guarda só o número, então a ordem não muda.
const FALAS := [
	"Oi!",
	"Que fazenda bonita!",
	"Como você montou isto?",
	"Vem ver a minha fazenda!",
	"Olha isto aqui!",
	"Obrigado!",
	"Sim",
	"Não",
	"Tchau!",
]
const PERSONAGENS := 20
const PASSO_S := 0.2              # de quanto em quanto tempo o jogo anota onde o jogador está
const VERSAO_S := 600.0            # pergunta se saiu versão nova
const CAMPAINHA_S := 60.0         # quanto a visita espera o dono atender
const PUBLICAR_S := 120.0         # a fazenda aberta se atualiza para os outros neste ritmo
const PUBLICAR_VISITA_S := 8.0    # e neste, se tem visita

const VOZ_ALCANCE := 10.0          # metros. O servidor entrega até 2 metros a mais, para quem está andando

# Terreno e relógio: 1 minuto real = 1 hora no jogo
const LADO := 100
const SEGUNDOS_POR_HORA := 60.0
const DIA_S := 24.0 * SEGUNDOS_POR_HORA      # o dia da fazenda: 24 minutos de verdade, na mesma hora para todos os jogadores
const EM_DIA_S := 2.0              # a fazenda segue o relógio. Mais atrasada que isto (jogo fechado, visita, computador dormindo), ela é posta em dia
const EM_DIA_CURTO_S := 600.0      # até aqui, de uma vez só. Mais que isto, aos poucos, com um aviso na tela
const EM_DIA_VISITA_S := 3600.0    # na fazenda vizinha, com o dono fora: o que importa é como ela está agora
const EM_DIA_AVISO_S := 45.0       # ausência menor que esta não merece resumo

# Escolhas do protótipo: o GDD não define estes valores
const RECEPTOR_L := 600.0        # leite que cabe parado em um receptor
const CONSERTO_S := 3.0          # tempo segurando a chave inglesa
const DEMOLIR_S := 1.0           # tempo segurando o martelo
const DEMOLIR_METRO_S := 0.3     # em cada metro de esteira ou tubo

## racao: custo de água + ração a cada 50 L. extra_s: tempo que produz com o cocho vazio.
const RACAS := {
	"gir": {"nome": "Gir Leiteiro", "lps": 5.0, "preco": 800.0, "racao": 2.0, "por_cercado": 1, "extra_s": 0.0, "cor": Color("a8583a"), "mancha": Color("e3cfae"), "nota": "A mais barata"},
	"girolando": {"nome": "Girolando", "lps": 7.5, "preco": 1900.0, "racao": 1.0, "por_cercado": 1, "extra_s": 0.0, "cor": Color("40312a"), "mancha": Color("8f6242"), "nota": "Come metade"},
	"jersey": {"nome": "Jersey", "lps": 10.0, "preco": 4600.0, "racao": 2.0, "por_cercado": 2, "extra_s": 0.0, "cor": Color("cf9a5e"), "mancha": Color("7a4a2c"), "nota": "Vêm 2 por plataforma"},
	"pardo": {"nome": "Pardo-Suíço", "lps": 12.5, "preco": 4800.0, "racao": 2.0, "por_cercado": 1, "extra_s": 600.0, "cor": Color("93806e"), "mancha": Color("5c4a3f"), "nota": "10 min com cocho vazio"},
	"holandesa": {"nome": "Holandesa", "lps": 15.0, "preco": 6200.0, "racao": 3.0, "por_cercado": 1, "extra_s": 0.0, "cor": Color("efe6d2"), "mancha": Color("2a1c17"), "nota": "A que dá mais leite"},
}

## tam: largura x profundidade em metros. ppm: potes por minuto.
const PECAS := {
	"cercado": {"nome": "Plataforma de ordenha", "tam": Vector2i(3, 3), "preco": 2300.0, "ppm": 0.0, "nota": "1 vaca"},
	"alimentador": {"nome": "Alimentador", "tam": Vector2i(1, 2), "preco": 2000.0, "ppm": 0.0, "nota": "6 vacas, alcance 5 m"},
	"posto": {"nome": "Posto de coleta", "tam": Vector2i(1, 2), "preco": 3000.0, "ppm": 10.0, "nota": "10 potes/min"},
	"receptor": {"nome": "Receptor", "tam": Vector2i(2, 2), "preco": 3000.0, "ppm": 80.0, "nota": "80 potes/min, até 8 máquinas"},
	"maquina": {"nome": "Máquina de whey", "tam": Vector2i(2, 3), "preco": 6500.0, "ppm": 10.0, "nota": "10 potes/min"},
	"embaladora": {"nome": "Embaladora", "tam": Vector2i(2, 2), "preco": 4500.0, "ppm": 15.0, "nota": "15 potes/min"},
	"esteira": {"nome": "Esteira", "tam": Vector2i(1, 1), "preco": 200.0, "ppm": 120.0, "nota": "por metro, 1 m/s"},
	"rapida": {"nome": "Esteira rápida", "tam": Vector2i(1, 1), "preco": 300.0, "ppm": 240.0, "nota": "por metro, 2 m/s"},
	"tubo": {"nome": "Tubo", "tam": Vector2i(1, 1), "preco": 200.0, "ppm": 120.0, "nota": "por metro, leva leite e whey"},
	"cruzamento": {"nome": "Cruzamento", "tam": Vector2i(1, 1), "preco": 400.0, "ppm": 0.0, "nota": "dois canos, sem misturar"},
	"vaga": {"nome": "Caminhão extra", "tam": Vector2i(3, 8), "preco": 15000.0, "ppm": 0.0, "nota": "100 potes por viagem"},
}

## Em cada ramo, a ordem é de cima para baixo.
const SKILLS := {
	"FAZENDA": [
		{"id": "pasto", "nome": "Pasto melhor", "nota": "+20% de leite"},
		{"id": "negociador", "nome": "Bom negociador", "nota": "Vacas 25% mais baratas"},
		{"id": "obra", "nome": "Obra barata", "nota": "Plataformas 40% mais baratas"},
		{"id": "rebanho", "nome": "Rebanho forte", "nota": "Mais 20% de leite"},
	],
	"FÁBRICA": [
		{"id": "reguladas", "nome": "Máquinas reguladas", "nota": "+25% de capacidade"},
		{"id": "lote", "nome": "Compra em lote", "nota": "Equipamentos 30% mais baratos"},
		{"id": "transporte", "nome": "Transporte barato", "nota": "Esteira, tubo e caminhão −50%"},
		{"id": "maxima", "nome": "Produção máxima", "nota": "Mais 25% de capacidade"},
	],
	"OPERAÇÃO": [
		{"id": "coleta", "nome": "Coleta automática", "nota": "Ordenha: de $ 5 para $ 1 a cada 50 L"},
		{"id": "firme", "nome": "Esteira firme", "nota": "Nada cai nas curvas"},
		{"id": "manutencao", "nome": "Manutenção", "nota": "Quebras pela metade"},
		{"id": "concentrado", "nome": "Whey concentrado", "nota": "Pote usa 120 L, e não 150 L"},
	],
}

## O que entra por trás e o que sai pela frente de cada máquina. Só liga quando uma SAÍDA encontra a ENTRADA certa.
const ENCAIXES := {
	"cercado": {"sai": "ordenha"},      # a plataforma de ordenha
	"posto": {"entra": "ordenha", "sai": "leite cru"},
	"receptor": {"entra": "leite cru", "sai": "leite"},
	"maquina": {"entra": "leite", "sai": "whey"},
	"embaladora": {"entra": "whey"},
}
## Loja: as abas e para que serve cada item.
const ABAS := {
	"VACAS": ["gir", "girolando", "jersey", "pardo", "holandesa"],
	"ORDENHA": ["cercado", "posto", "alimentador"],
	"FÁBRICA": ["receptor", "maquina", "embaladora"],
	"TRANSPORTE": ["esteira", "rapida", "tubo", "cruzamento", "vaga"],
}
const PARA_QUE := {
	"cercado": "Para uma vaca que ficou sem lugar",
	"posto": "Tira o leite das vacas sozinho",
	"alimentador": "Enche os cochos em volta sozinho",
	"receptor": "Guarda o leite e manda para as máquinas",
	"maquina": "Transforma leite em whey",
	"embaladora": "Põe o whey no pote",
	"esteira": "Leva os potes até o caminhão",
	"rapida": "Leva o dobro de potes",
	"tubo": "Liga uma SAÍDA a uma ENTRADA",
	"cruzamento": "Um cano passa por cima do outro",
	"vaga": "Mais um caminhão levando potes",
}
## Largura e fundo do item no terreno. A vaca ocupa a plataforma dela.
static func tamanho(id: String) -> Vector2i:
	return PECAS["cercado" if RACAS.has(id) else id].tam


## "2 × 3 quadrados". Cada quadrado do terreno tem 1 metro.
static func quadrados(id: String) -> String:
	var t := tamanho(id)
	if t == Vector2i.ONE:
		return "1 quadrado por metro" if id in POR_METRO else "1 quadrado"
	return "%d × %d quadrados" % [t.x, t.y]


static func ocupa(id: String) -> String:
	return ("" if id in POR_METRO else "Ocupa ") + quadrados(id)


const POR_METRO := ["esteira", "rapida", "tubo"]
const CANOS := ["tubo", "cruzamento"]      # ficam no mapa dos canos, e não no do chão
const PRECO_FIXO := ["esteira", "rapida", "tubo", "cruzamento"]      # os outros encarecem 5% a cada compra
const ESTEIRAS := {"esteira": 1.0, "rapida": 2.0}      # metros por segundo
const COM_METROS_GRATIS := ["esteira", "tubo"]
const QUEBRAM := ["posto", "maquina", "embaladora"]
## A ordem que o ranking usa para guardar as plantas. Não mude: a encaixotadora saiu do jogo, mas o lugar dela fica.
const PLANTA := ["cercado", "alimentador", "posto", "receptor", "maquina", "embaladora", "encaixotadora", "esteira", "rapida", "tubo", "vaga", "cruzamento"]


## O espaço depois do $ é dos que não quebram a linha.
static func dinheiro(v: float) -> String:
	return ("-" if roundi(v) < 0 else "") + "$\u00a0" + milhar(v)


## 1234567 vira 1.234.567
static func milhar(v: float) -> String:
	var n := str(absi(roundi(v)))
	var s := ""
	while n.length() > 3:
		s = "." + n.right(3) + s
		n = n.left(-3)
	return n + s


static func relogio(seg: float) -> String:
	var t := int(seg)
	return "%d:%02d:%02d" % [t / 3600, t / 60 % 60, t % 60]
