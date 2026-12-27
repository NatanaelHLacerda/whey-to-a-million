class_name Dados
## Todos os números do jogo ficam aqui (GDD v0.20).
## Para mudar o balanceamento, altere só este arquivo.

const META := 1_000_000.0
const SALDO_INICIAL := 4000.0    # eram $ 7.000: o posto de coleta, de $ 3.000, já vem montado
const METROS_GRATIS := 20

# Produto e venda
const PRECO_POTE := 130.0
const LITROS_POTE := 150.0
const POTES_CAIXA := 20
const CAIXAS_CAMINHAO := 5
const AVULSOS_CAMINHAO := 20
const FRETE := 100.0
const VOLTA_CAMINHAO := 30.0
const SALARIO_50L := 5.0

# Regras gerais
const AUMENTO := 1.05            # cada unidade custa 5% a mais que a anterior
const UBERE_L := 50.0            # leite que a vaca guarda até o posto tirar
const COCHO_S := 1200.0          # cocho cheio: 20 minutos reais
const ALCANCE_ALIMENTADOR := 5.0
const VACAS_ALIMENTADOR := 6
const LIMITE_SOLTOS := 200       # objetos no chão: acima disto, as embaladoras param
const LIMITE_TOTAL := 400        # chão + esteiras: segurança para o jogo não ficar lento
const SOBRA_S := 10.0            # a sobra que deu a volta numa esteira em círculo segura a fila por este tempo
const FILA_PARADO := 0.3         # m/s: mais devagar que isto na entrada, o pote está esperando
const VAO_POTE := 0.49           # metros entre potes na esteira: dá 120 potes/min a 1 m/s e 240 a 2 m/s
const PILHA := 20
const QUEBRA_A_CADA := 50_000.0

# Jogador
const VELOCIDADE := 5.0
const ALCANCE_MAO := 5.0

# Skills (ficha 01). Um ponto a cada faturamento da lista.
const PONTOS_EM := [5e3, 2e4, 5e4, 1e5, 1.75e5, 2.75e5, 4e5, 5.5e5]
const EQUIPAMENTOS := ["posto", "receptor", "maquina", "embaladora", "encaixotadora"]
const SK_LEITE := 1.2            # Pasto melhor e Rebanho forte, uma sobre a outra
const SK_CAPACIDADE := 1.25      # Máquinas reguladas e Produção máxima, uma sobre a outra
const SK_VACAS := 0.75
const SK_CERCADO := 0.6
const SK_EQUIPAMENTOS := 0.7
const SK_TRANSPORTE := 0.5
const SK_SALARIO := 1.0          # salário por 50 L com a Coleta automática
const SK_LITROS := 120.0         # litros por pote com o Whey concentrado
const SK_TRAVA := 2.0            # Manutenção: aguenta o dobro do tempo

# Falhas ligadas às skills Esteira firme e Manutenção
const QUEDA_A_CADA := 20         # 1 em cada 20 produtos cai ao passar por uma curva
const SALVAR_A_CADA := 10.0        # segundos
const TRAVA_S := 60.0            # fila seguida na entrada até a encaixotadora travar

# Ranking mundial (ficha 05). Vazio = desligado: o jogo não usa a internet e não pergunta nada.
const SERVIDOR := ""
const SINAL_S := 60.0            # um sinal por minuto
const SINAL_DE_NOVO_S := 20.0    # se o anterior não chegou

# Terreno e relógio: 1 minuto real = 1 hora no jogo
const LADO := 100
const HORA_INICIAL := 6.0
const SEGUNDOS_POR_HORA := 60.0

# Escolhas do protótipo: o GDD não define estes valores
const RECEPTOR_L := 600.0        # leite que cabe parado em um receptor
const CONSERTO_S := 3.0          # tempo segurando a chave inglesa

## racao: custo de água + ração a cada 50 L. extra_s: tempo que produz com o cocho vazio.
const RACAS := {
	"gir": {"nome": "Gir Leiteiro", "lps": 5.0, "preco": 800.0, "racao": 2.0, "por_cercado": 1, "extra_s": 0.0, "cor": Color("a65a35"), "mancha": Color("7d3f22"), "nota": "A mais barata"},
	"girolando": {"nome": "Girolando", "lps": 7.5, "preco": 1900.0, "racao": 1.0, "por_cercado": 1, "extra_s": 0.0, "cor": Color("3b2f2a"), "mancha": Color("1f1815"), "nota": "Come metade"},
	"jersey": {"nome": "Jersey", "lps": 10.0, "preco": 4600.0, "racao": 2.0, "por_cercado": 2, "extra_s": 0.0, "cor": Color("c98d55"), "mancha": Color("a56c38"), "nota": "Cabem 2 por plataforma"},
	"pardo": {"nome": "Pardo-Suíço", "lps": 12.5, "preco": 4800.0, "racao": 2.0, "por_cercado": 1, "extra_s": 600.0, "cor": Color("8d7a6b"), "mancha": Color("64554a"), "nota": "10 min com cocho vazio"},
	"holandesa": {"nome": "Holandesa", "lps": 15.0, "preco": 6200.0, "racao": 3.0, "por_cercado": 1, "extra_s": 0.0, "cor": Color("f2f2ee"), "mancha": Color("26262a"), "nota": "A que dá mais leite"},
}

## tam: largura x profundidade em metros. ppm: potes por minuto.
const PECAS := {
	"cercado": {"nome": "Plataforma de ordenha", "tam": Vector2i(3, 3), "preco": 2300.0, "ppm": 0.0, "nota": "1 vaca"},
	"alimentador": {"nome": "Alimentador", "tam": Vector2i(1, 2), "preco": 2000.0, "ppm": 0.0, "nota": "6 vacas, alcance 5 m"},
	"posto": {"nome": "Posto de coleta", "tam": Vector2i(1, 2), "preco": 3000.0, "ppm": 10.0, "nota": "10 potes/min, alcance 5 m"},
	"receptor": {"nome": "Receptor", "tam": Vector2i(2, 2), "preco": 3000.0, "ppm": 80.0, "nota": "80 potes/min, até 8 máquinas"},
	"maquina": {"nome": "Máquina de whey", "tam": Vector2i(2, 3), "preco": 6500.0, "ppm": 10.0, "nota": "10 potes/min"},
	"embaladora": {"nome": "Embaladora", "tam": Vector2i(2, 2), "preco": 4500.0, "ppm": 15.0, "nota": "15 potes/min"},
	"encaixotadora": {"nome": "Encaixotadora", "tam": Vector2i(2, 3), "preco": 3000.0, "ppm": 20.0, "nota": "20 potes/min"},
	"esteira": {"nome": "Esteira", "tam": Vector2i(1, 1), "preco": 200.0, "ppm": 120.0, "nota": "por metro, 1 m/s"},
	"rapida": {"nome": "Esteira rápida", "tam": Vector2i(1, 1), "preco": 300.0, "ppm": 240.0, "nota": "por metro, 2 m/s"},
	"tubo": {"nome": "Tubo", "tam": Vector2i(1, 1), "preco": 200.0, "ppm": 120.0, "nota": "por metro, leva leite e whey"},
	"vaga": {"nome": "Caminhão extra", "tam": Vector2i(3, 8), "preco": 15000.0, "ppm": 0.0, "nota": "5 caixas por viagem"},
}

## Em cada ramo, a ordem é de cima para baixo.
const SKILLS := {
	"FAZENDA": [
		{"id": "pasto", "nome": "Pasto melhor", "nota": "+20% de leite"},
		{"id": "negociador", "nome": "Bom negociador", "nota": "Vacas 25% mais baratas"},
		{"id": "obra", "nome": "Obra barata", "nota": "Plataformas de ordenha 40% mais baratas"},
		{"id": "rebanho", "nome": "Rebanho forte", "nota": "Mais 20% de leite"},
	],
	"FÁBRICA": [
		{"id": "reguladas", "nome": "Máquinas reguladas", "nota": "+25% de capacidade"},
		{"id": "lote", "nome": "Compra em lote", "nota": "Equipamentos 30% mais baratos"},
		{"id": "transporte", "nome": "Transporte barato", "nota": "Esteira, tubo e caminhão −50%"},
		{"id": "maxima", "nome": "Produção máxima", "nota": "Mais 25% de capacidade"},
	],
	"OPERAÇÃO": [
		{"id": "coleta", "nome": "Coleta automática", "nota": "Salário cai de $ 5 para $ 1"},
		{"id": "firme", "nome": "Esteira firme", "nota": "Nada cai nas curvas"},
		{"id": "manutencao", "nome": "Manutenção", "nota": "Aguenta o dobro sem travar"},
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
const POR_METRO := ["esteira", "rapida", "tubo"]
const ESTEIRAS := {"esteira": 1.0, "rapida": 2.0}      # metros por segundo
const COM_METROS_GRATIS := ["esteira", "tubo"]
const QUEBRAM := ["posto", "maquina", "embaladora", "encaixotadora"]


static func dinheiro(v: float) -> String:
	return ("-" if roundi(v) < 0 else "") + "$ " + milhar(v)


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
