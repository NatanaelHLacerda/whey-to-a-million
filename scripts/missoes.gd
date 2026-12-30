class_name Missoes
## Uma missão por vez (ficha 06). Ensina o jogo e dá um enfeite para a fazenda: nunca dinheiro, para não facilitar.
## A ordem segue a simulação (ferramentas/simulador/missoes.py): nenhuma pede uma compra antes da hora dela.

const LISTA := [
	{"nome": "Primeiro pote", "como": "A vaca já dá leite. Siga o tubo até a embaladora e segure um pote com o botão esquerdo.", "premio": "Canteiros de flores"},
	{"nome": "Primeira venda", "como": "Leve potes até o caminhão e aperte E nele. O frete é de $ 100 por viagem: junte vários.", "premio": "Espantalho"},
	{"nome": "Esteira até o caminhão", "como": "Leve uma esteira da saída da embaladora até o caminhão. Os primeiros metros são grátis: na loja, aba Transporte.", "premio": "Bandeira da fazenda"},
	{"nome": "Primeira skill", "como": "Fature $ 5.000, aperte K e escolha uma skill.", "premio": "Poço de pedra"},
	{"nome": "Segunda vaca", "como": "Compre outra vaca: chegue perto da casa e aperte B, aba Vacas. Ela já vem na plataforma. Ligue a SAÍDA a um posto.", "premio": "Fardos de feno"},
	{"nome": "Raça nova", "como": "Ponha para ordenhar uma vaca de outra raça. Compare o leite de cada uma na loja.", "premio": "Horta"},
	{"nome": "Caminhão cheio", "como": "Venda 100 potes ao todo. Com 100 potes na carga, o caminhão sai sozinho.", "premio": "Trator"},
	{"nome": "Sem gargalo", "como": "Produza 10 potes por minuto. O GARGALO, no alto da tela, diz o que está segurando a fábrica.", "premio": "Pomar"},
	{"nome": "Cocho sempre cheio", "como": "Ponha um alimentador a até 5 metros das plataformas com vaca.", "premio": "Galinheiro"},
	{"nome": "Máquina em dobro", "como": "Tenha 2 máquinas de whey ligadas. Cada uma faz só 10 potes por minuto.", "premio": "Caixa-d'água"},
	{"nome": "Rebanho de 10", "como": "Tenha 10 vacas em plataformas de ordenha.", "premio": "Estufa de mudas"},
	{"nome": "Linha forte", "como": "Produza 30 potes por minuto.", "premio": "Barco no lago"},
	{"nome": "Especialista", "como": "Escolha 4 skills.", "premio": "Carroça de leite"},
	{"nome": "Fábrica grande", "como": "Produza 60 potes por minuto.", "premio": "Outdoor na estrada"},
	{"nome": "Frota", "como": "Tenha 2 caminhões. Vale a pena quando o GARGALO for caminhões.", "premio": "Balão no céu"},
	{"nome": "Rebanho de 50", "como": "Tenha 50 vacas em plataformas de ordenha.", "premio": "Vaca de ouro"},
]


## Quanto já foi feito e quanto falta fazer da missão i.
static func progresso(m: Node3D, i: int) -> Array:
	match i:
		0: return [int(m.jogador.segurando is Produto or Partida.potes_vendidos > 0), 1]
		1: return [Partida.potes_vendidos, 1]
		2: return [int(_linha_ate_caminhao(m)), 1]
		3: return [Partida.skills.size(), 1]
		4: return [_ordenhando(m), 2]
		5: return [m.vacas.filter(func(v: Vaca) -> bool: return v.cercado != null and v.raca != "gir").size(), 1]
		6: return [Partida.potes_vendidos, 100]
		7: return [Partida.potes_por_minuto(), 10]
		8: return [m.pecas.filter(func(p: Peca) -> bool: return p.tipo == "alimentador" and not p.destinos.is_empty()).size(), 1]
		9: return [m.quantas("maquina"), 2]
		10: return [_ordenhando(m), 10]
		11: return [Partida.potes_por_minuto(), 30]
		12: return [Partida.skills.size(), 4]
		13: return [Partida.potes_por_minuto(), 60]
		14: return [m.caminhoes.size(), 2]
		15: return [_ordenhando(m), 50]
	return [0, 1]


static func cumprida(m: Node3D, i: int) -> bool:
	var p := progresso(m, i)
	return p[0] >= p[1]


static func _ordenhando(m: Node3D) -> int:
	return m.vacas.reduce(func(n: int, v: Vaca) -> int: return n + int(v.cercado != null), 0)


## Segue a esteira da boca de cada embaladora até a ponta. Vale se ela entrega em um caminhão.
static func _linha_ate_caminhao(m: Node3D) -> bool:
	for p: Peca in m.pecas:
		if p.tipo != "embaladora":
			continue
		var s := p.saida()
		var c := Vector2i(floori(s.x), floori(s.z))
		var passou := {}
		while not passou.has(c) and m.chao.has(c) and m.chao[c].tipo in Dados.ESTEIRAS:
			passou[c] = true
			var e: Peca = m.chao[c]
			if m.docas.has(e):
				return true
			var f := e.frente()
			c += Vector2i(roundi(f.x), roundi(f.z))
	return false
