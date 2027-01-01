class_name Dados
## Os números e as contas que valem para o jogo todo. Os preços e as regras da fazenda ficam no começo de prototipo/jogo.gd.

# O servidor da conta e da versão. Vazio = desligado: o jogo não usa a internet e não pergunta nada.
const SERVIDOR := "https://1uu57oqzr8.execute-api.sa-east-1.amazonaws.com"
const SINAL_S := 60.0
const SINAL_DE_NOVO_S := 20.0    # se o anterior não chegou
const VERSAO_S := 600.0          # pergunta se saiu versão nova

const PERSONAGENS := 20
const SEGUNDOS_POR_HORA := 60.0  # do relógio do céu: 1 minuto real = 1 hora

## As cores de cada vaca.
const RACAS := {
	"gir": {"nome": "Gir Leiteiro", "cor": Color("a8583a"), "mancha": Color("e3cfae")},
	"girolando": {"nome": "Girolando", "cor": Color("40312a"), "mancha": Color("8f6242")},
	"jersey": {"nome": "Jersey", "cor": Color("cf9a5e"), "mancha": Color("7a4a2c")},
	"pardo": {"nome": "Pardo-Suíço", "cor": Color("93806e"), "mancha": Color("5c4a3f")},
	"holandesa": {"nome": "Holandesa", "cor": Color("efe6d2"), "mancha": Color("2a1c17")},
}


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
