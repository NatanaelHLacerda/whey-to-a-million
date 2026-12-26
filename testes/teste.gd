extends Node
## Testes automáticos das regras do GDD.
## Rodar tudo:     godot --headless --fixed-fps 60 res://testes/teste.tscn
## Rodar um grupo: godot --headless --fixed-fps 60 res://testes/teste.tscn -- economia
## Grupos: economia, manual, linha, terreno, falhas, curvas, skills, quedas, trava, salvamento, reabrir, alimentador, rapida, caminhoes, brechas

var _falhas := 0
var _total := 0
var m: Node3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var grupos := {"economia": _economia, "manual": _ordenha_ate_venda, "linha": _linha_automatica, "terreno": _limites, "falhas": _falhas_e_meta, "curvas": _curvas, "skills": _skills, "quedas": _quedas, "trava": _trava, "salvamento": _salvamento, "reabrir": _reabrir_e_produzir, "alimentador": _alimentador, "rapida": _rapida, "caminhoes": _caminhoes, "brechas": _brechas}
	Salvo.arquivo = "user://teste_%d.save" % OS.get_process_id()      # nunca toca na partida de verdade
	var pedidos := OS.get_cmdline_user_args()
	for g: String in grupos:
		if pedidos.is_empty() or g in pedidos:
			await grupos[g].call()
	if is_instance_valid(m):
		m.free()
	Salvo.apagar()
	print("\n%d de %d verificações passaram" % [_total - _falhas, _total])
	get_tree().quit(1 if _falhas else 0)


func ok(cond: bool, nome: String) -> void:
	_total += 1
	if not cond:
		_falhas += 1
	print(("  ok     " if cond else "  FALHOU ") + nome)


func perto(a: float, b: float, tol: float, nome: String) -> void:
	ok(absf(a - b) <= tol, "%s (esperado %s, veio %s)" % [nome, b, snappedf(a, 0.01)])


func passos(seg: float) -> void:
	for i in roundi(seg * 60.0):
		await get_tree().physics_frame


func novo_mundo() -> void:
	if is_instance_valid(m):
		m.free()
	Salvo.apagar()
	_abrir_jogo()
	m.hud.continuar()
	await passos(0.1)


func _abrir_jogo() -> void:
	m = load("res://principal.tscn").instantiate()
	add_child(m)


## Fecha e abre o jogo. Ele volta em pausa, na tela inicial.
func _reabrir(salvar := true) -> void:
	if salvar:
		m.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	m.free()
	_abrir_jogo()


func _economia() -> void:
	print("Economia")
	Partida.reiniciar()
	perto(Partida.saldo, 7000, 0, "saldo inicial")
	perto(Partida.preco("cercado"), 2300, 0, "primeiro cercado no preço de tabela")
	Partida.comprar("cercado")
	perto(Partida.preco("cercado"), 2415, 0, "segundo cercado custa 5% a mais")
	perto(Partida.preco("gir"), 800, 0, "cada tipo tem seu próprio aumento")
	perto(Partida.preco_metros("esteira", 25), 1000, 0, "20 m grátis, depois $ 200 por metro")
	Partida.saldo = -10
	ok(not Partida.comprar("gir"), "saldo negativo bloqueia compra")
	Partida.vender(20)
	perto(Partida.faturamento, 2600, 0, "20 potes faturam $ 2.600")
	perto(Partida.saldo, -10 + 2600 - 100, 0, "frete de $ 100 sai do saldo, não do faturamento")
	Partida.reiniciar()
	Partida.tempo = 60.0
	perto(Partida.hora(), 7.0, 0.001, "1 minuto real = 1 hora no jogo")
	ok(Dados.dinheiro(-1234567) == "-$ 1.234.567", "formato do dinheiro")
	await get_tree().physics_frame


func _ordenha_ate_venda() -> void:
	print("Começo manual")
	await novo_mundo()
	var v: Vaca = m.vacas[0]
	await passos(3)
	perto(v.leite, 0, 0, "vaca fora do cercado não dá leite")
	var j: Jogador = m.jogador
	j.pegar(v)
	v.global_position = Vector3(0.5, 0.8, 11.5)
	j.largar()
	ok(v.cercado == m.pecas[0], "vaca solta dentro do cercado fica presa")
	await passos(5)
	perto(v.leite, 25, 0.5, "Gir dá 5 L por segundo")
	await passos(8)
	perto(v.leite, 50, 0.01, "vaca guarda até 50 L")
	var antes := Partida.saldo
	var receptor: Peca = m.pecas[1]
	for i in 3:
		await passos(10.1)
		receptor.estoque += v.tirar(50.0)
	perto(antes - Partida.saldo, 6, 0.1, "ração custa $ 2 a cada 50 L, sem salário no balde")
	await passos(14)
	ok(m.produtos.size() == 1, "3 baldes fazem 1 pote")
	if m.produtos.is_empty():
		return
	await _vender_a_mao(m.produtos[0])
	ok(m.caminhao.avulsos == 1, "pote levado à mão entra no caminhão")
	antes = Partida.saldo
	ok(m.caminhao.despachar(), "caminhão despachado antes de encher")
	perto(Partida.saldo - antes, 30, 0.01, "1 pote: $ 130 menos $ 100 de frete")
	await passos(29)
	ok(m.caminhao.fora, "caminhão ainda fora aos 29 s")
	await passos(1.2)
	ok(not m.caminhao.fora, "caminhão volta em 30 s")
	# 20 avulsos enchem a viagem
	for i in 20:
		var p: Produto = m.criar_produto(false, Vector3(-2.0 + (i % 5) * 0.6, 1.6 + (i / 5) * 0.5, -9))
		p.da_mao = true
	await passos(1.5)
	ok(m.caminhao.fora and Partida.potes_vendidos == 21, "sai sozinho com 20 potes avulsos")


func _vender_a_mao(p: Produto) -> void:
	m.jogador.pegar(p)
	p.global_position = Vector3(0, 1.6, -9)
	m.jogador.largar()
	await passos(0.5)


func _linha_automatica() -> void:
	print("Linha automática")
	await novo_mundo()
	Partida.saldo = 100000
	m.jogador.pegar(m.vacas[0])
	m.vacas[0].global_position = Vector3(0.5, 0.8, 11.5)
	m.jogador.largar()
	var posto: Peca = m.construir("posto", Vector2i(0, 6), 0)
	ok(posto != null and posto.destinos.size() == 1, "posto encostado no receptor se liga sozinho")
	ok(m.vacas_perto(posto).size() == 1, "posto alcança vaca a até 5 m")
	# troca a Gir por vacas fortes para encher o posto (10 potes/min = 1500 L/min)
	for i in 2:
		var c: Peca = m.colocar("cercado", Vector2i(2 + i * 3, 8), 0)
		m.prender_vaca(m.chegar_vaca("holandesa"), c)
	# esteira da embaladora até a encaixotadora, e dela até o caminhão
	m.retirar(m.pecas[3])
	var emb: Peca = m.colocar("embaladora", Vector2i(2, 1), 1)
	ok(emb.fontes.size() == 1, "embaladora encostada na máquina se liga sozinha")
	var s := emb.saida()
	var cel := Vector2i(floori(s.x), floori(s.z))
	ok(m.construir_reta("esteira", cel, cel + Vector2i(3, 0), 0), "esteira criada arrastando")
	ok(Partida.metros_gratis == 16, "usa os metros grátis primeiro")
	var enc: Peca = m.construir("encaixotadora", Vector2i(cel.x + 4, cel.y - 1), 1)
	ok(enc != null, "encaixotadora construída")
	var antes := Partida.saldo
	await passos(60)
	var saiu := Partida.potes_por_minuto()
	await passos(60)
	perto(Partida.potes_por_minuto(), 10, 1, "1 posto e 1 máquina fazem 10 potes/min")
	ok(antes - Partida.saldo > 100, "posto cobra salário e ração")
	ok(enc.estoque >= 8, "potes chegam pela esteira na encaixotadora (%d)" % int(enc.estoque))
	await passos(45)
	var caixas: Array = m.produtos.filter(func(p: Produto) -> bool: return p.eh_caixa())
	ok(caixas.size() == 1, "20 potes viram 1 caixa")
	ok(m.gargalo() in ["coleta", "máquinas"], "gargalo: " + m.gargalo())
	# caixa pela esteira entra no caminhão; pote pela esteira, não
	for x in 3:
		m.colocar("esteira", Vector2i(-2, -5 - x), 0)
	m.criar_produto(true, Vector3(-1.5, 0.9, -4.5))
	await passos(5)
	ok(m.caminhao.caixas == 1, "caixa entra no caminhão pela esteira")
	m.criar_produto(false, Vector3(-1.5, 0.85, -4.5)).da_mao = true
	await passos(5)
	ok(m.caminhao.avulsos == 0, "esteira de potes não carrega o caminhão")
	for i in 4:
		m.criar_produto(true, Vector3(-3 + i * 1.0, 1.8, -9))
	await passos(1.5)
	ok(m.caminhao.fora, "5 caixas: caminhão sai sozinho")
	# tubo leva leite para longe
	var r2: Peca = m.colocar("receptor", Vector2i(20, 20), 0)
	var m2: Peca = m.colocar("maquina", Vector2i(28, 20), 0)
	ok(m2.fontes.is_empty(), "peças longe não se ligam")
	m.construir_reta("tubo", Vector2i(22, 20), Vector2i(27, 20), 0)
	ok(m2.fontes == ([r2] as Array[Peca]), "tubo liga receptor e máquina")
	saiu += 0


## Caixas e potes não podem cair nas curvas da esteira.
func _curvas() -> void:
	for lado: int in [1, -1]:
		await novo_mundo()
		# reta de 5 m, curva, reta de 5 m, curva, reta de 5 m
		for i in 5:
			m.colocar("esteira", Vector2i(20 + i * lado, 20), 1 if lado > 0 else 3)
		for i in 5:
			m.colocar("esteira", Vector2i(20 + 5 * lado, 20 - i), 0)
		for i in 5:
			m.colocar("esteira", Vector2i(20 + (5 + i) * lado, 15), 1 if lado > 0 else 3)
		var ps: Array = []
		for i in 6:
			var p: Produto = m.criar_produto(i % 2 == 0, Vector3(20.5, 1.0, 20.5))
			p.rotation.y = i * 0.5
			ps.append(p)
			await passos(1.5)
		await passos(1.0)
		var caidos := 0
		var chegaram := 0
		for i in 20 * 60:
			await get_tree().physics_frame
			for p: Produto in ps:
				if p.freeze:
					continue
				var chegou := (p.global_position.x - 20.5) * lado > 8.0
				if chegou or p.global_position.y < 0.7:
					chegaram += int(chegou)
					caidos += int(not chegou)
					p.freeze = true      # recolhe, como faria a máquina no fim da esteira
					p.global_position = Vector3(20, 9, 30 + ps.find(p) * 2)
		ok(chegaram == 6, "6 produtos passam por 2 curvas para %s (%d caíram)" % ["a direita" if lado > 0 else "a esquerda", caidos])


func _limites() -> void:
	print("Terreno")
	await novo_mundo()
	ok(not m.pode_colocar("maquina", Vector2i(49, 0), 0), "não constrói para fora da cerca")
	ok(not m.pode_colocar("maquina", Vector2i(10, -10), 0), "não constrói na rua do caminhão")
	ok(not m.pode_colocar("receptor", Vector2i(0, 2), 0), "não constrói em cima de outra peça")
	var j: Jogador = m.jogador
	for alvo: Vector3 in [Vector3(48, 0.2, 20), Vector3(-48, 0.2, 0), Vector3(15, 0.2, 48), Vector3(48, 3.0, -9)]:
		j.global_position = alvo
		for i in 90:
			j.velocity = Vector3(signf(alvo.x) if absf(alvo.x) > 40 else 0.0, 0, signf(alvo.z) if absf(alvo.z) > 40 else 0.0) * 12.0
			j.move_and_slide()
			await get_tree().physics_frame
		ok(absf(j.global_position.x) < 50.0 and absf(j.global_position.z) < 50.0, "parede segura o jogador em %s" % str(j.global_position.round()))
	var p: Produto = m.criar_produto(false, Vector3(70, 1, 0))
	await passos(0.2)
	ok(p.position.distance_to(m.ENTRADA) < 3.0, "objeto perdido volta para a entrada")
	var maq: Peca = m.pecas[2]
	j.mover_peca(maq)
	ok(m.pecas[2].tipo != "maquina" and m.pecas[2].fontes.is_empty(), "peça na mão para de produzir")
	j.cancelar()
	ok(maq.celula == Vector2i(0, 1) and maq.fontes.size() == 1, "soltar devolve a peça ao lugar")


func _falhas_e_meta() -> void:
	print("Falhas e meta")
	await novo_mundo()
	Partida.vender(385)      # passa de $ 50.000
	var q: Array = m.pecas.filter(func(p: Peca) -> bool: return p.quebrada)
	ok(q.size() == 1, "uma máquina quebra a cada $ 50.000")
	m.jogador.ferramenta = 2
	m.jogador.alvo = q[0]
	for i in 185:
		m.jogador.usar(1.0 / 60.0)
	ok(not q[0].quebrada, "chave inglesa conserta")
	Partida.tempo = 7500.0
	Partida.vender(7400)
	ok(Partida.faturamento >= Dados.META and is_equal_approx(Partida.tempo_final, 7500.0), "cronômetro para em $ 1.000.000")
	ok(get_tree().paused, "tela de vitória aparece")
	get_tree().paused = false


func _aprender(ids: Array) -> void:
	Partida.pontos_ganhos = 99
	for id: String in ids:
		if not Partida.aprender(id):
			ok(false, "aprender " + id)


func _skills() -> void:
	print("Skills")
	await novo_mundo()
	# pontos
	Partida.vender(38)
	ok(Partida.pontos_ganhos == 0, "$ 4.940 ainda não dá ponto")
	Partida.vender(1)
	ok(Partida.pontos_livres() == 1, "$ 5 mil dão o 1º ponto")
	Partida.vender(1)
	ok(Partida.pontos_ganhos == 1, "o mesmo ponto não chega duas vezes")
	var certos := true
	for i in range(1, 8):
		var antes := ceili((Dados.PONTOS_EM[i] - Partida.faturamento) / Dados.PRECO_POTE) - 1
		Partida.vender(antes)
		certos = certos and Partida.pontos_ganhos == i
		Partida.vender(1)
		certos = certos and Partida.pontos_ganhos == i + 1
	ok(certos, "os outros 7 pontos chegam em 20, 50, 100, 175, 275, 400 e 550 mil")
	Partida.vender(3000)
	ok(Partida.pontos_ganhos == 8, "são no máximo 8 pontos")
	# ordem
	ok(not Partida.aprender("negociador"), "não pula a ordem do ramo")
	ok(Partida.aprender("pasto") and Partida.aprender("negociador"), "aprende na ordem")
	ok(not Partida.aprender("pasto"), "não aprende a mesma duas vezes")
	for id: String in ["obra", "rebanho", "reguladas", "lote", "transporte", "maxima"]:
		Partida.aprender(id)
	ok(Partida.skills.size() == 8 and not Partida.aprender("coleta"), "sem ponto livre, não aprende")
	Partida.reiniciar()
	ok(Partida.skills.is_empty() and Partida.pontos_ganhos == 0 and Partida.preco("gir") == 800.0, "nova partida zera tudo")
	await novo_mundo()
	# efeito de cada uma
	_aprender(["pasto"])
	perto(Partida.leite(), 1.2, 0.0001, "Pasto melhor: +20% de leite")
	var v: Vaca = m.vacas[0]
	m.prender_vaca(v, m.pecas[0])
	v.leite = 0.0
	await passos(5)
	perto(v.leite, 30, 0.6, "a Gir passa a dar 6 L por segundo")
	_aprender(["negociador"])
	perto(Partida.preco("holandesa"), 4650, 0, "Bom negociador: Holandesa cai de 6.200 para 4.650")
	Partida.saldo = 1e6
	Partida.comprar("holandesa")
	perto(Partida.preco("holandesa"), 4883, 0, "o aumento de 5% continua valendo")
	_aprender(["obra"])
	perto(Partida.preco("cercado"), 1380, 0, "Obra barata: cercado cai de 2.300 para 1.380")
	_aprender(["rebanho"])
	perto(Partida.leite(), 1.44, 0.0001, "Rebanho forte: mais 20% sobre os 20%")
	_aprender(["reguladas"])
	perto(Partida.ppm("maquina"), 12.5, 0.001, "Máquinas reguladas: máquina vai de 10 para 12,5")
	_aprender(["lote"])
	perto(Partida.preco("maquina"), 4550, 0, "Compra em lote: máquina cai de 6.500 para 4.550")
	perto(Partida.preco("cercado"), 1380, 0, "Compra em lote não muda o cercado")
	_aprender(["transporte"])
	perto(Partida.preco("esteira"), 100, 0, "Transporte barato: esteira cai de 200 para 100")
	_aprender(["maxima"])
	perto(Partida.ppm("embaladora"), 23.4375, 0.001, "Produção máxima: mais 25% sobre os 25%")
	_aprender(["coleta"])
	perto(Partida.salario(), 1, 0, "Coleta automática: salário de $ 1")
	_aprender(["firme", "manutencao"])
	perto(Partida.tempo_trava(), 120, 0, "Manutenção: 2 minutos até travar")
	_aprender(["concentrado"])
	perto(Partida.litros_pote(), 120, 0, "Whey concentrado: 120 L por pote")
	# na fábrica de verdade: 120 L fazem 1 pote
	var antes_de: int = m.produtos.size()
	m.pecas[1].estoque = 120.0
	await passos(25)
	ok(m.produtos.size() == antes_de + 1, "120 L fazem exatamente 1 pote na fábrica")
	ok(Partida.nota("maquina") == "15,6 potes/min", "a loja mostra a capacidade nova: " + Partida.nota("maquina"))
	# tela
	await novo_mundo()
	Partida.pontos_ganhos = 1
	m.hud.abrir_skills(true)
	m.hud._sk_botoes["pasto"][0].pressed.emit()
	ok(not Partida.tem("pasto"), "o primeiro clique só escolhe")
	m.hud._sk_botoes["pasto"][0].pressed.emit()
	ok(Partida.tem("pasto") and m.hud._sk_botoes["negociador"][0].disabled, "o segundo confirma, e sem ponto a próxima fica bloqueada")
	var t := Partida.tempo
	await passos(1)
	ok(Partida.tempo > t + 0.9, "o relógio não para com a tela aberta")


## Esteira em L: produtos passam um a um e saem de cena no fim.
func _passar_na_curva(n: int, caixas := false) -> int:
	var caidos := 0
	for i in n:
		var p: Produto = m.criar_produto(caixas, Vector3(20.5, 0.9, 20.5))
		for k in 8 * 60:
			await get_tree().physics_frame
			if p.global_position.y < 0.5 or p.global_position.z < 16.4:
				break
		caidos += int(p.global_position.y < 0.5)
		m.produtos.erase(p)
		p.free()
	return caidos


func _curva_em_l() -> void:
	await novo_mundo()
	for i in 2:
		m.colocar("esteira", Vector2i(20 + i, 20), 1)
	for i in 5:
		m.colocar("esteira", Vector2i(22, 20 - i), 0)


func _quedas() -> void:
	print("Quedas na curva")
	await _curva_em_l()
	var antes: int = await _passar_na_curva(19)
	ok(antes == 0, "os 19 primeiros passam pela curva")
	ok(await _passar_na_curva(1) == 1, "o 20º cai no chão")
	Partida.curvas = 19
	ok(await _passar_na_curva(1, true) == 1, "caixa também cai")
	Partida.curvas = 0
	ok(await _passar_na_curva(3) == 0, "depois da queda, a conta recomeça")
	# lados ocupados: a vez passa para o próximo, sem produto preso
	m.colocar("receptor", Vector2i(23, 20), 0)
	m.colocar("receptor", Vector2i(21, 21), 0)
	Partida.curvas = 19
	ok(await _passar_na_curva(1) == 1 and Partida.curvas == 0, "sem lado livre, cai do mesmo jeito: pula por cima das peças")
	await _curva_em_l()
	_aprender(["coleta", "firme"])
	Partida.curvas = 19
	ok(await _passar_na_curva(3) == 0, "com a Esteira firme, nada cai")
	# linha reta
	await novo_mundo()
	for i in 6:
		m.colocar("esteira", Vector2i(22, 20 - i), 0)
	Partida.curvas = 19
	var p: Produto = m.criar_produto(false, Vector3(22.5, 0.9, 20.5))
	await passos(4)
	ok(p.global_position.y > 0.65 and Partida.curvas == 19, "linha reta não derruba nada")
	# queda bem na boca da encaixotadora: só o jogador recolhe
	await novo_mundo()
	m.colocar("esteira", Vector2i(22, 20), 3)
	m.colocar("esteira", Vector2i(21, 20), 0)
	var enc: Peca = m.colocar("encaixotadora", Vector2i(20, 17), 0)
	Partida.curvas = 19
	var q: Produto = m.criar_produto(false, Vector3(22.5, 0.85, 20.5))
	await passos(6)
	ok(enc.estoque == 0.0 and is_instance_valid(q) and q.global_position.y < 0.5, "pote caído na boca da máquina fica no chão")
	ok(q.global_position.distance_to(Vector3(21.5, 0.2, 20.5)) < 4.0, "e para perto da esteira (a %.1f m)" % q.global_position.distance_to(Vector3(21.5, 0.2, 20.5)))
	m.jogador.pegar(q)
	await passos(0.1)
	m.jogador.largar()
	q.global_position = Vector3(21.5, 0.85, 20.4)
	q.linear_velocity = Vector3.ZERO
	await passos(2)
	ok(enc.estoque == 1.0, "recolhido e posto na esteira, volta a valer")
	# em fila apertada, a queda também acontece: 60 potes, 3 quedas
	await _curva_em_l()
	var caidos := 0
	for i in 60:
		m.criar_produto(false, Vector3(20.3, 0.85, 20.5))
		await passos(1.0)
		for x: Produto in m.produtos.duplicate():
			if x.global_position.y < 0.5 or x.global_position.z < 16.4:
				caidos += int(x.global_position.y < 0.5 and x.global_position.z > 17.0)
				m.produtos.erase(x)
				x.free()
	await passos(1.0)
	ok(caidos == 2 or caidos == 3, "fila apertada: 1 em cada 20 cai (%d quedas)" % caidos)
	# caixa alinhada batia na quina da esteira seguinte e emperrava
	await _curva_em_l()
	var no_prazo := 0
	for i in 8:
		Partida.curvas = 0
		var c: Produto = m.criar_produto(true, Vector3(20.5, 0.9, 20.38 + i * 0.03))
		await passos(9)
		no_prazo += int(c.global_position.z < 16.6)
		m.produtos.erase(c)
		c.free()
	ok(no_prazo == 8, "caixa alinhada não emperra na curva (%d de 8)" % no_prazo)


## Encaixotadora com esteira de 6 m. Manda potes no ritmo pedido.
func _alimentar(enc: Peca, por_min: float, seg: float, para := true) -> float:
	var falta := 0.0
	for i in roundi(seg * 60.0):
		falta -= 1.0 / 60.0
		if falta <= 0.0:
			falta += 60.0 / por_min
			if m._livre(Vector3(21.5, 0.85, 29.5), 0.4):
				m.criar_produto(false, Vector3(21.5, 0.85, 29.5))
		for c: Produto in m.produtos.filter(func(x: Produto) -> bool: return x.eh_caixa()):
			m.produtos.erase(c)
			c.free()
		await get_tree().physics_frame
		if para and enc.travada:
			return i / 60.0
	return -1.0


func _com_encaixotadora() -> Peca:
	await novo_mundo()
	var enc: Peca = m.colocar("encaixotadora", Vector2i(20, 20), 0)
	for i in 7:
		m.colocar("esteira", Vector2i(21, 23 + i), 0)
	return enc


func _trava() -> void:
	print("Máquina que trava")
	var enc: Peca = await _com_encaixotadora()
	ok(await _alimentar(enc, 15.0, 150.0) < 0.0, "1 embaladora (15/min) não trava a encaixotadora")
	enc = await _com_encaixotadora()
	var t: float = await _alimentar(enc, 30.0, 150.0)
	ok(t > 60.0 and t < 90.0, "2 embaladoras (30/min) travam depois de 1 minuto de fila (%.0f s)" % t)
	var antes := enc.estoque
	await passos(5)
	ok(enc.estoque == antes and enc.luz == Peca.Luz.PARADA, "travada, ela para e a luz fica vermelha")
	var j: Jogador = m.jogador
	j.ferramenta = 2
	j.alvo = enc
	for i in 200:
		j.usar(1.0 / 60.0)
	ok(enc.travada and enc.presos.size() > 0, "a chave não religa com potes na entrada (%d)" % enc.presos.size())
	for p: Produto in enc.presos.duplicate():
		j.pegar(p)
		p.global_position = Vector3(30, 1, 30)
		await passos(0.1)
		j.largar()
	ok(enc.presos.is_empty(), "retirar os potes libera a chave")
	j.ferramenta = 2
	for i in 185:
		j.alvo = enc
		j.usar(1.0 / 60.0)
	ok(not enc.travada, "a chave religa a máquina")
	await passos(8)
	ok(enc.estoque != antes, "ela volta a trabalhar")
	enc = await _com_encaixotadora()
	_aprender(["coleta", "firme", "manutencao"])
	var t2: float = await _alimentar(enc, 30.0, 200.0)
	perto(t2 - t, 60, 2, "com a Manutenção, aguenta 1 minuto a mais")


# ------------------------------------------------------------------ salvamento

## Diferenças entre duas fotografias da partida, para o teste dizer o que mudou.
func _diferencas(a, b, onde := "") -> Array:
	if a is Dictionary and b is Dictionary:
		var l := []
		for k in a.merged(b):
			l.append_array(_diferencas(a.get(k), b.get(k), "%s.%s" % [onde, k]))
		return l
	if a is Array and b is Array and a.size() == b.size():
		var l := []
		for i in a.size():
			l.append_array(_diferencas(a[i], b[i], "%s[%d]" % [onde, i]))
		return l
	return [] if typeof(a) == typeof(b) and (a.is_equal_approx(b) if a is Vector3 or a is Transform3D else a == b) else ["%s: %s -> %s" % [onde, a, b]]


func _sem_diferencas(antes: Dictionary, nome: String) -> void:
	var l := _diferencas(antes, Salvo.fotografar(m))
	ok(l.is_empty(), nome + ("" if l.is_empty() else " " + str(l.slice(0, 5))))


## Duas linhas até a encaixotadora, com curva, quatro vacas e caminhão no fim.
func _fabrica() -> void:
	await novo_mundo()
	Partida.saldo = 1e6
	m.prender_vaca(m.vacas[0], m.pecas[0])
	m.colocar("posto", Vector2i(0, 6), 0)
	m.colocar("esteira", Vector2i(0, -2), 0)
	m.colocar("encaixotadora", Vector2i(0, -5), 0)
	for z in [-6, -7]:
		m.colocar("esteira", Vector2i(0, z), 0)
	for x in [-4, 2, 5]:
		m.prender_vaca(m.chegar_vaca("holandesa"), m.colocar("cercado", Vector2i(x, 10), 0))


func _salvamento() -> void:
	print("Salvamento")
	await novo_mundo()
	var grupos := {"partida": [Partida, Salvo.PARTIDA], "peca": [m.pecas[0], Salvo.PECA], "vaca": [m.vacas[0], Salvo.VACA], "produto": [m.criar_produto(false, Vector3(20, 1, 20)), Salvo.PRODUTO], "caminhao": [m.caminhao, Salvo.CAMINHAO], "jogador": [m.jogador, Salvo.JOGADOR]}
	var esquecidas := []
	for g: String in grupos:
		for p: Dictionary in grupos[g][0].get_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not p.name in grupos[g][1] and not p.name in Salvo.FORA[g]:
				esquecidas.append(g + "." + p.name)
	ok(esquecidas.is_empty(), "nenhuma variável do jogo ficou fora do salvamento " + str(esquecidas))

	# um pouco de tudo: máquina quebrada, encaixotadora travada, pote caído, skills, ração no meio
	await _fabrica()
	_aprender(["pasto", "coleta"])
	m.construir("cercado", Vector2i(20, 30), 1)
	m.construir_reta("tubo", Vector2i(30, 30), Vector2i(34, 30), 0)
	await passos(100)
	var enc: Peca = m.pecas.filter(func(p: Peca) -> bool: return p.tipo == "encaixotadora")[0]
	for i in 3:
		m.criar_produto(false, Vector3(0.4 + i * 0.4, 0.85, -1.6))
	enc.ciclo = 9.0
	await passos(0.1)
	enc.fila = 59.9
	await passos(0.5)
	enc.ciclo = 9.0
	m._quebrar(1)
	Partida.curvas = 13
	m.criar_produto(true, Vector3(25, 0.3, 25)).caindo = true
	m.criar_produto(true, Vector3(1.0, 1.5, -9))
	m.vacas[1].sem_racao = 12.5
	m.jogador.trocar(3)
	m.jogador.balde = 17.0
	m.jogador.position = Vector3(7, 0.1, -20)
	m.jogador.rotation.y = 2.0
	m.jogador.camera.rotation.x = -0.4
	await passos(1)
	ok(enc.travada and enc.presos.size() > 0 and m.caminhao.caixas == 1 and m.produtos.size() > 3, "preparo: travada, quebrada e carga no caminhão")
	m.hud.pausar()
	var foto := Salvo.fotografar(m)
	_reabrir()
	_sem_diferencas(foto, "fechar e abrir: partida, fábrica e fazenda voltam iguais")
	ok(m.hud._tela.visible and get_tree().paused and "Partida salva" in m.hud._t_texto.text, "abre em pausa, com o terreno escondido")
	var t := Partida.tempo
	await passos(2)
	ok(Partida.tempo == t, "o cronômetro espera o clique")
	enc = m.pecas.filter(func(p: Peca) -> bool: return p.tipo == "encaixotadora")[0]
	m.hud.continuar()
	await passos(2)
	ok(enc.travada and enc.presos.size() > 0, "a encaixotadora continua travada")
	perto(Partida.tempo - t, 2, 0.05, "depois do clique o cronômetro anda")

	# caminhão na estrada, e venda salva no mesmo instante
	Salvo.apagar()
	m.jogador.alvo = m.caminhao
	m.caminhao.despachar()
	await passos(0.1)
	var fat := Partida.faturamento
	_reabrir(false)
	ok(fat > 0 and Partida.faturamento == fat and m.caminhao.fora and m.caminhao.caixas == 0, "venda salva na hora, sem vender duas vezes")
	m.hud.continuar()
	await passos(32)
	ok(not m.caminhao.fora and m.caminhao.collision_layer == 1 and m.caminhao.position == Caminhao.VAGA, "o caminhão termina a viagem")

	# compra e skill salvas na hora; o resto a cada 10 s
	for caso in ["compra", "skill", "10 segundos"]:
		await novo_mundo()
		Partida.pontos_ganhos = 1
		match caso:
			"compra": m.construir("cercado", Vector2i(20, 20), 0)
			"skill": Partida.aprender("pasto")
			_: await passos(10.1)
		await passos(0.1)
		var pecas: int = m.pecas.size()
		var skills := Partida.skills.duplicate()
		_reabrir(false)
		ok(Partida.tempo > 0.0 and m.pecas.size() == pecas and Partida.skills == skills, "salva sozinho: " + caso)

	# coisas na mão
	await novo_mundo()
	m.jogador.pegar(m.vacas[0])
	m.vacas[0].global_position = Vector3(0.5, 0.8, 11.5)
	m.salvar()
	_reabrir(false)
	ok(m.vacas[0].cercado == m.pecas[0], "vaca na mão, em cima do cercado: entra nele")
	await novo_mundo()
	var pote: Produto = m.criar_produto(false, Vector3(20, 1.5, 20))
	m.jogador.pegar(pote)
	m.jogador.mover_peca(m.pecas[2])
	m.salvar()
	_reabrir(false)
	ok(m.produtos.size() == 1 and not m.produtos[0].segurado and m.produtos[0].position.distance_to(Vector3(20, 1.5, 20)) < 0.01, "pote na mão fica solto no mesmo lugar")
	ok(m.pecas.size() == 4 and m.chao.has(Vector2i(0, 1)) and m.chao[Vector2i(0, 1)].tipo == "maquina", "peça na mão volta para onde estava")
	ok(m.pecas.filter(func(p: Peca) -> bool: return p.tipo == "embaladora")[0].fontes.size() == 1, "as ligações são refeitas")

	# abrir e fechar sem jogar não estraga nada
	foto = Salvo.fotografar(m)
	_reabrir()
	_reabrir()
	_sem_diferencas(foto, "abrir e fechar sem jogar não muda nada")

	# arquivo estragado
	m.hud.continuar()
	await passos(1)
	m.salvar()
	var certo := Partida.tempo
	await passos(1)
	m.salvar()
	var f := FileAccess.open(Salvo.arquivo, FileAccess.READ_WRITE)
	f.seek(200)
	f.store_32(12345)
	f.close()
	_reabrir(false)
	ok(Partida.tempo == certo, "arquivo estragado: usa a cópia anterior")
	for fim in ["", ".copia"]:
		FileAccess.open(Salvo.arquivo + fim, FileAccess.WRITE).store_string("lixo")
	_reabrir(false)
	ok(Partida.tempo == 0.0 and m.pecas.size() == 4 and "defeito" in m.hud._t_texto.text, "os dois estragados: avisa e abre uma partida nova")
	ok(FileAccess.file_exists(Salvo.arquivo + ".defeito") and not Salvo.existe(), "o arquivo com defeito é guardado à parte")
	DirAccess.remove_absolute(Salvo.arquivo + ".defeito")

	# atualização do jogo no meio da partida
	await novo_mundo()
	m.salvar()
	_reabrir(false)
	ok(not Partida.mudou_versao, "mesma versão: vale para o ranking")
	var v: String = ProjectSettings.get_setting("application/config/version")
	ProjectSettings.set_setting("application/config/version", "9.9.9")
	_reabrir()
	ok(Partida.mudou_versao and Partida.versao == v and "atualizado" in m.hud._t_texto.text, "versão nova: abre, mas fica marcada fora do ranking")
	ProjectSettings.set_setting("application/config/version", v)
	_reabrir()
	ok(Partida.mudou_versao, "a marca não sai mais")

	# nova partida, pelos botões
	m.free()
	Salvo.apagar()
	m = load("res://principal.tscn").instantiate()
	get_tree().root.add_child(m)
	get_tree().current_scene = m
	ok(not m.hud._t_nova.visible and m.hud._t_botao.text == "Começar", "sem partida salva, só aparece Começar")
	m.hud._t_botao.pressed.emit()
	m.colocar("cercado", Vector2i(20, 20), 0)
	await passos(1)
	m.hud.pausar()
	m.hud._t_nova.pressed.emit()
	ok(Salvo.existe() and "NOVA" in m.hud._t_titulo.text, "Nova partida pede confirmação antes de apagar")
	m.hud._t_botao.pressed.emit()
	ok(m.hud._t_titulo.text == "PAUSA" and Salvo.existe(), "Voltar cancela e nada é apagado")
	m.hud._t_nova.pressed.emit()
	m.hud._t_nova.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	m = get_tree().current_scene
	ok(not Salvo.existe() and Partida.tempo == 0.0 and m.pecas.size() == 4 and m.hud._tela.visible, "confirmar apaga e volta ao começo")


## A mesma fábrica, com e sem fechar o jogo no meio, tem que produzir o mesmo.
func _reabrir_e_produzir() -> void:
	print("Reabrir e produzir")
	var saldos := []
	var potes := []
	for fecha in [false, true]:
		await _fabrica()
		m.caminhao.recarregar(3, 0)      # para haver uma venda no meio
		for i in 8:
			await passos(45.3)
			if fecha:
				_reabrir()
				m.hud.continuar()
		potes.append(Partida.potes_vendidos + m.produtos.reduce(func(n: int, p: Produto) -> int: return n + p.potes, 0) + m.caminhao.potes() + m.pecas.reduce(func(n: float, p: Peca) -> float: return n + (p.estoque if p.tipo == "encaixotadora" else 0.0), 0.0))
		saldos.append(Partida.saldo)
	ok(Partida.potes_vendidos == 100, "a fábrica produziu e vendeu (%d potes)" % potes[0])
	perto(potes[1], potes[0], 1, "fechar e abrir 8 vezes não muda a produção")
	perto(saldos[1], saldos[0], 10, "nem o dinheiro")


# ------------------------------------------------------------------ alimentador, esteira rápida e caminhão extra

func _alimentador() -> void:
	print("Alimentador")
	await novo_mundo()
	Partida.saldo = 1e6
	perto(Partida.preco("alimentador"), 2000, 0, "custa $ 2.000")
	# 7 cercados em fila: o alimentador fica na ponta, e o sétimo é o mais longe
	var cs: Array[Peca] = []
	for i in 7:
		var c: Peca = m.colocar("cercado", Vector2i(20 + (i % 4) * 3, 20 if i < 4 else 25), 0)
		m.prender_vaca(m.chegar_vaca("gir"), c)
		cs.append(c)
	var a: Peca = m.construir("alimentador", Vector2i(22, 23), 0)
	ok(a != null and a.n_vacas() == 6, "cuida de 6 vacas e não mais (%d)" % a.n_vacas())
	perto(Partida.preco("alimentador"), 2100, 0, "o segundo custa 5% a mais")
	var fora: Array = cs.filter(func(c: Peca) -> bool: return not m.tem_alimentador(c))
	ok(fora.size() == 1 and fora[0] == cs[3], "quem fica de fora é a mais distante")
	for c in cs:
		c.racao = 5.0
	await passos(6)
	ok(cs.all(func(c: Peca) -> bool: return c == cs[3] or c.racao > Dados.COCHO_S - 1.0), "os 6 cochos ficam cheios sozinhos")
	ok(cs[3].racao == 0.0 and not cs[3].vacas[0].produzindo() and cs[0].vacas[0].produzindo(), "a sétima fica sem ração e para de dar leite")
	# 25 minutos sem encher cocho nenhum
	for i in 1500:
		cs[0].passo(1.0)
		a.passo(1.0)
	ok(cs[0].vacas[0].produzindo(), "25 minutos depois, as 6 ainda dão leite")
	var b: Peca = m.colocar("alimentador", Vector2i(27, 23), 0)
	ok(m.tem_alimentador(cs[3]) and a.n_vacas() + b.n_vacas() == 7, "um segundo alimentador pega a que sobrou, sem repetir")
	m.jogador.pegar(cs[0].vacas[0])
	ok(a.n_vacas() + b.n_vacas() == 6, "vaca retirada deixa de contar")
	m.jogador.segurando.global_position = Vector3(-20, 1, 30)
	m.jogador.largar()
	m.retirar(b)
	m.retirar(a)
	ok(not m.tem_alimentador(cs[1]), "alimentador retirado deixa de abastecer")
	m.fixar(a, Vector2i(-30, 30), 0)
	ok(a.n_vacas() == 0, "longe das vacas, não abastece ninguém")
	# Jersey: 2 por cercado, então são 3 cercados
	await novo_mundo()
	for i in 4:
		var c: Peca = m.colocar("cercado", Vector2i(20 + i * 3, 20), 0)
		for j in 2:
			m.prender_vaca(m.chegar_vaca("jersey"), c)
	a = m.colocar("alimentador", Vector2i(25, 23), 0)
	ok(a.n_vacas() == 6 and a.destinos.size() == 3, "com Jersey, 6 vacas são 3 cercados")
	_reabrir()
	ok(m.pecas[-1].n_vacas() == 6, "volta ligado depois de fechar e abrir")


func _rapida() -> void:
	print("Esteira rápida")
	await novo_mundo()
	Partida.saldo = 1e6
	perto(Partida.preco_metros("rapida", 10), 3000, 0, "custa $ 300 por metro, sem usar os metros grátis")
	m.construir_reta("esteira", Vector2i(20, 20), Vector2i(29, 20), 0)
	var antes := Partida.saldo
	var n: int = m.pecas.size()
	ok(m.construir_reta("rapida", Vector2i(22, 20), Vector2i(26, 20), 0), "arrastar por cima troca a esteira normal")
	perto(antes - Partida.saldo, 1500, 0, "a troca custa o preço cheio")
	ok(m.pecas.size() == n and m.chao[Vector2i(22, 20)].tipo == "rapida" and m.chao[Vector2i(21, 20)].tipo == "esteira" and Partida.metros_gratis == 10, "a antiga sai, sem devolução")
	m.construir_reta("rapida", Vector2i(28, 20), Vector2i(28, 20), 0)
	ok(m.chao[Vector2i(28, 20)].giro == 1, "trocar 1 metro só mantém o sentido")
	ok(not m.construir_reta("esteira", Vector2i(22, 20), Vector2i(23, 20), 0) and not m.construir_reta("rapida", Vector2i(0, 1), Vector2i(1, 1), 0), "não ocupa o lugar de outra peça")
	m.jogador.mover_peca(m.chao[Vector2i(28, 20)])
	ok(not m.pode_colocar("rapida", Vector2i(20, 20), 0), "mover uma rápida para cima de outra esteira não apaga nada")
	m.jogador.cancelar()
	_aprender(["reguladas", "lote", "transporte"])
	perto(Partida.preco("rapida"), 150, 0, "Transporte barato: metade do preço")
	# vazão, com curva: 4 bocas soltando sempre que cabe
	for tipo: String in ["esteira", "rapida"]:
		await novo_mundo()
		_aprender(["coleta", "firme"])
		for i in 5:
			m.colocar(tipo, Vector2i(20 + i, 20), 1)
		for i in 6:
			m.colocar(tipo, Vector2i(25, 20 - i), 0)
		var chegaram := 0
		var fora := 0
		for i in 1800:
			for b in 4:
				if m._livre(Vector3(20.5 + b, 0.83, 20.5), Dados.VAO_POTE):
					m.criar_produto(false, Vector3(20.5 + b, 0.83, 20.5)).linear_velocity = m.chao[Vector2i(20, 20)].constant_linear_velocity
			await get_tree().physics_frame
			for p: Produto in m.produtos.duplicate():
				var fim := p.global_position.z < 15.3
				if fim or p.global_position.y < 0.5:
					fora += int(not fim)
					chegaram += int(fim and i >= 600)
					m.produtos.erase(p)
					p.free()
		var cabe: float = Dados.PECAS[tipo].ppm
		ok(absf(chegaram * 3 - cabe) <= cabe * 0.05 and fora == 0, "%s leva %d potes/min (%d medidos)" % [Dados.PECAS[tipo].nome, cabe, chegaram * 3])
	# caixas e potes nas curvas, e a queda de 1 em 20
	for modo: Array in [["rapida", "rapida"], ["esteira", "rapida"], ["rapida", "esteira"]]:
		await novo_mundo()
		for i in 3:
			m.colocar(modo[0], Vector2i(20 + i, 20), 1)
		for i in 5:
			m.colocar(modo[1], Vector2i(23, 20 - i), 0)
		var passou := 0
		for i in 10:
			Partida.curvas = 0
			var p: Produto = m.criar_produto(i % 2 == 0, Vector3(20.5, 0.87, 20.38 + i * 0.03))
			for t in 8 * 60:
				await get_tree().physics_frame
				if p.global_position.z < 16.6:
					break
			passou += int(p.global_position.z < 16.6 and p.global_basis.y.y > 0.8)
			m.produtos.erase(p)
			p.free()
		ok(passou == 10, "%s → %s: nada emperra nem tomba na curva (%d de 10)" % [modo[0], modo[1], passou])
		Partida.curvas = 19
		var q: Produto = m.criar_produto(false, Vector3(20.5, 0.85, 20.5))
		await passos(7)
		ok(q.global_position.y < 0.5, "%s → %s: o 20º cai" % modo)


func _caminhoes() -> void:
	print("Caminhão extra")
	await novo_mundo()
	Partida.saldo = 1e6
	perto(Partida.preco("vaga"), 15000, 0, "custa $ 15.000")
	ok(not m.pode_colocar("vaga", Vector2i(20, 5), 0) and not m.pode_colocar("vaga", Vector2i(20, -7), 2) and not m.pode_colocar("vaga", Vector2i(20, -6), 0), "só cabe encostado na rua e de frente para ela")
	var cabem := 0
	for x in range(-50, 50):
		cabem += int(m.pode_colocar("vaga", Vector2i(x, -19), 2))
	ok(cabem == 52, "vale qualquer ponto da rua (%d posições de um lado)" % cabem)
	var a: Peca = m.construir("vaga", Vector2i(20, -7), 0)
	var b: Peca = m.construir("vaga", Vector2i(26, -19), 2)
	ok(a and b and m.caminhoes.size() == 3, "dois extras, um de cada lado")
	perto(1e6 - Partida.saldo, 15000 + 15750, 0, "o segundo custa 5% a mais")
	# caixa pela esteira, pela traseira
	for z in [4, 3, 2, 1]:
		m.colocar("esteira", Vector2i(21, z), 0)
	m.criar_produto(true, Vector3(21.5, 0.9, 3.5))
	m.criar_produto(false, Vector3(21.5, 0.85, 4.5))
	await passos(7)
	ok(a.caminhao.caixas == 1 and a.caminhao.avulsos == 0, "caixa entra pela esteira; pote, não")
	# um cheio e outro despachado à mão: saem juntos, cada venda conta uma vez
	a.caminhao.recarregar(3, 0)
	m.criar_produto(true, Vector3(21.5, 1.6, -2))
	b.caminhao.recarregar(2, 0)
	var antes := Partida.saldo
	m.jogador.alvo = b.caminhao
	m.jogador.interagir()
	await passos(1.5)
	ok(a.caminhao.fora and b.caminhao.fora and not m.caminhao.fora, "os dois extras saem, o primeiro fica")
	ok(Partida.potes_vendidos == 140, "cada venda conta uma única vez (%d potes)" % Partida.potes_vendidos)
	perto(Partida.saldo - antes, 140 * 130 - 200, 0, "cada um paga seu frete de $ 100")
	await passos(1)
	ok(a.caminhao.position.z < -7.0 and b.caminhao.position.z > -13.0, "saem pela rua")
	m.jogador.mover_peca(a)
	ok(m.jogador.movendo == null, "não dá para mover com o caminhão na estrada")
	# salva no meio da viagem
	var foto := Salvo.fotografar(m)
	_reabrir()
	_sem_diferencas(foto, "fechar e abrir com os caminhões na estrada")
	m.hud.continuar()
	a = m.chao[Vector2i(20, -7)]
	b = m.chao[Vector2i(26, -19)]
	await passos(30)
	ok(not a.caminhao.fora and not b.caminhao.fora and a.caminhao.position == a.position and a.caminhao.collision_layer == 1, "voltam para a própria vaga em 30 s")
	# mudar de lugar
	m.jogador.mover_peca(a)
	ok(m.jogador.movendo == a and m.caminhoes.size() == 2 and not a.caminhao.visible, "vazio e parado, dá para mover")
	m.jogador.celula = Vector2i(30, -7)
	m.jogador.fixar()
	ok(a.celula == Vector2i(30, -7) and a.caminhao.position == a.position and m.caminhoes.size() == 3, "o caminhão vai junto com a vaga")
	_aprender(["reguladas", "lote", "transporte"])
	perto(Partida.preco("vaga"), roundf(15000 * 0.5 * 1.05 * 1.05), 0, "Transporte barato: metade do preço")


# ------------------------------------------------------------------ brechas fechadas (ficha 04)

func _brechas() -> void:
	print("Brechas fechadas")
	# 1. uma esteira passa na frente de 4 encaixotadoras e alimenta todas
	await novo_mundo()
	for x in range(10, 31):
		m.por_peca("esteira", Vector2i(x, 19), 1)
	var encs: Array[Peca] = []
	for k in 4:
		encs.append(m.por_peca("encaixotadora", Vector2i(14 + 4 * k, 16), 0))
	m.recalcular()
	var postos := 0
	var perdidos := 0
	for i in 60 * 150:
		if i % 60 == 0:
			m.criar_produto(false, Vector3(10.5, 0.83, 19.5)).linear_velocity = Vector3(1, 0, 0)
			postos += 1
		await get_tree().physics_frame
		for p: Produto in m.produtos.duplicate():
			if not p.eh_caixa() and p.global_position.x > 30.8:
				perdidos += 1
				m.produtos.erase(p)
				p.free()
	var usados: float = encs.reduce(func(n: float, e: Peca) -> float: return n + e.estoque, 0.0) + 20.0 * m.produtos.filter(func(p: Produto) -> bool: return p.eh_caixa()).size()
	ok(not encs.any(func(e: Peca) -> bool: return e.travada), "60 potes/min passando na frente de 4 encaixotadoras: nenhuma trava")
	ok(perdidos == 0 and usados >= postos - 12, "e todos os potes entram em alguma delas (%d de %d)" % [usados, postos])
	# a esteira que termina na entrada de uma encaixotadora continua travando essa, e a sobra vai para o chão
	for p: Produto in m.produtos.duplicate():
		m.produtos.erase(p)
		p.free()
	m.retirar(encs[3])
	var fim: Peca = m.colocar("encaixotadora", Vector2i(31, 18), 1)
	var no_fim := -1.0
	for i in 60 * 150:
		if i % 30 == 0 and m._livre(Vector3(10.5, 0.83, 19.5), 0.49):
			m.criar_produto(false, Vector3(10.5, 0.83, 19.5)).linear_velocity = Vector3(1, 0, 0)
		await get_tree().physics_frame
		if no_fim < 0.0 and fim.travada:
			no_fim = i / 60.0
		if no_fim > 0.0 and i / 60.0 > no_fim + 20.0:
			break
	ok(no_fim > 60.0, "120 potes/min para 4 encaixotadoras (80): a do fim da esteira trava (%.0f s)" % no_fim)
	ok(m.no_chao > 10 and not encs.slice(0, 3).any(func(e: Peca) -> bool: return e.travada), "a sobra transborda para o chão (%d potes) e as outras seguem" % m.no_chao)
	# esteira em círculo: a sobra que dá voltas conta como fila
	await novo_mundo()
	_aprender(["coleta", "firme"])
	for x in range(10, 16):
		m.por_peca("esteira", Vector2i(x, 30), 1)
	for z in range(30, 34):
		m.por_peca("esteira", Vector2i(16, z), 2)
	for x in range(16, 10, -1):
		m.por_peca("esteira", Vector2i(x, 34), 3)
	for z in range(34, 30, -1):
		m.por_peca("esteira", Vector2i(10, z), 0)
	var enc: Peca = m.por_peca("encaixotadora", Vector2i(12, 27), 0)
	m.recalcular()
	var quando := -1.0
	for i in 60 * 240:
		if i % 120 == 0 and m._livre(Vector3(10.5, 0.83, 33.5), 0.49):
			m.criar_produto(false, Vector3(10.5, 0.83, 33.5)).linear_velocity = Vector3(0, 0, -1)
		await get_tree().physics_frame
		if enc.travada:
			quando = i / 60.0
			break
	ok(quando > 60.0, "esteira em círculo com 30 potes/min para 20: trava (%.0f s)" % quando)
	var preso: Produto = enc.presos[0] if not enc.presos.is_empty() else null
	if preso:
		m.jogador.pegar(preso)
		await passos(0.1)
		ok(preso.passou.is_empty(), "pote recolhido pelo jogador volta a contar como novo")
		m.jogador.largar()

	# 2. curva cercada de peças: o produto cai do mesmo jeito, no chão livre mais próximo
	for cercas: Array in [[["esteira", Vector2i(23, 20), 3], ["esteira", Vector2i(22, 21), 0]], [["maquina", Vector2i(23, 18), 0], ["receptor", Vector2i(21, 21), 0]]]:
		for cx: bool in [false, true]:
			await _curva_em_l()
			for c: Array in cercas:
				m.colocar(c[0], c[1], c[2])
			Partida.curvas = 19
			var p: Produto = m.criar_produto(cx, Vector3(20.5, 0.9, 20.5))
			await passos(7)
			var cel := Vector2i(floori(p.global_position.x), floori(p.global_position.z))
			ok(p.caindo and p.global_position.y < 0.5 and not m.chao.has(cel) and p.collision_mask == Produto.BATE and Partida.curvas == 0, "curva cercada por %s: %s cai no chão livre, a %.1f m" % [cercas[0][0], "a caixa" if cx else "o pote", p.global_position.distance_to(Vector3(22.5, 0.2, 20.5))])
	# junção de duas esteiras de frente uma para a outra
	await novo_mundo()
	for z in range(24, 15, -1):
		m.colocar("esteira", Vector2i(23, z), 0)
	for i in 3:
		m.colocar("esteira", Vector2i(20 + i, 20), 1)
		m.colocar("esteira", Vector2i(26 - i, 20), 3)
	Partida.curvas = 19
	var pj: Produto = m.criar_produto(false, Vector3(20.5, 0.85, 20.5))
	await passos(7)
	ok(pj.caindo and pj.global_position.y < 0.5, "junção dupla também derruba o 20º")
	Partida.curvas = 19
	_aprender(["coleta", "firme"])
	pj = m.criar_produto(false, Vector3(20.5, 0.85, 20.5))
	await passos(7)
	ok(not pj.caindo and pj.global_position.z < 17.0, "com a Esteira firme, continua sem cair")

	# 3. limite: 200 no chão param as embaladoras, com aviso; o que anda na esteira não conta
	await novo_mundo()
	var avisos: Array[String] = []
	Partida.aviso.connect(func(t: String) -> void: avisos.append(t))
	m.prender_vaca(m.vacas[0], m.pecas[0])
	for x in range(-50, 50):
		m.por_peca("esteira", Vector2i(x, 40), 1)
	for i in 150:
		m.criar_produto(false, Vector3(-49.7 + i * 0.46, 0.83, 40.5)).freeze = true
	var emb: Peca = m.pecas[3]
	emb.estoque = 100
	await passos(9)
	ok(m.no_chao == 2 and m.produtos.size() == 152, "150 potes nas esteiras não contam como chão, e a embaladora trabalha (%d no chão)" % m.no_chao)
	for i in 198:
		m.criar_produto(false, Vector3(30 + (i % 20) * 0.5, 0.22, 20 + (i / 20) * 0.5)).caindo = true
	await passos(15)
	ok(m.no_chao == 200 and m.produtos.size() == 350, "com 200 no chão, a embaladora para")
	ok(avisos.any(func(t: String) -> bool: return t.begins_with("200 objetos no chão")) and m.gargalo() == "chão cheio", "e o jogador é avisado")
	var caixa: Peca = m.colocar("encaixotadora", Vector2i(20, 0), 0)
	caixa.estoque = 20
	await passos(0.5)
	ok(m.produtos.any(func(p: Produto) -> bool: return p.eh_caixa()), "a caixa pronta sai mesmo assim, e a encaixotadora não entope")
	for i in 2:
		var um: Produto = m.produtos[160]
		m.produtos.erase(um)
		um.free()
	await passos(6)
	ok(m.no_chao == 200 and m.produtos.size() == 350, "recolhendo objetos do chão, a embaladora volta até o limite de novo")
	avisos.clear()
	for i in 10:
		var um: Produto = m.produtos[160]
		m.produtos.erase(um)
		um.free()
	for i in 60:
		m.criar_produto(false, Vector3(20.0 + i * 0.46, 0.83, 40.5)).freeze = true
	await passos(30)
	ok(m.no_chao == 190 and m.produtos.size() == 400 and avisos.any(func(t: String) -> bool: return t.begins_with("400 produtos soltos")), "400 produtos soltos no total também param as embaladoras (%d no chão, %d ao todo)" % [m.no_chao, m.produtos.size()])

	# 4. dois receptores no mesmo tubo: 8 máquinas em cada um
	await novo_mundo()
	var r1: Peca = m.por_peca("receptor", Vector2i(20, 20), 0)
	var r2: Peca = m.por_peca("receptor", Vector2i(22, 20), 0)
	for x in range(20, 58):
		m.por_peca("tubo", Vector2i(x, 22), 0)
	var ms: Array[Peca] = []
	for i in 17:
		ms.append(m.por_peca("maquina", Vector2i(24 + 2 * i, 23), 0))
	m.recalcular()
	var em1: int = ms.filter(func(q: Peca) -> bool: return q.fontes == ([r1] as Array[Peca])).size()
	var em2: int = ms.filter(func(q: Peca) -> bool: return q.fontes == ([r2] as Array[Peca])).size()
	ok(em1 == 8 and em2 == 8, "2 receptores no mesmo tubo ligam 16 máquinas, 8 em cada (%d e %d)" % [em1, em2])
	ok(ms[16].fontes.is_empty(), "a 17ª fica sem receptor: o limite de 8 por receptor continua")

	# 5. ordenha à mão: 2 segundos por balde
	await novo_mundo()
	var v: Vaca = m.vacas[0]
	m.prender_vaca(v, m.pecas[0])
	v.leite = 50.0
	var j: Jogador = m.jogador
	j.ferramenta = 3
	j.alvo = v
	j.usar(1.0 / 60.0)
	perto(j.balde, 25.0 / 60.0, 0.001, "1 clique rápido tira menos de meio litro")
	var antes := Partida.saldo
	for i in 119:
		j.alvo = v
		j.usar(1.0 / 60.0)
	perto(j.balde, 50.0, 0.01, "segurando 2 segundos, o balde enche")
	perto(antes - Partida.saldo, 2.0 * 49.58 / 50.0, 0.01, "a ração continua cobrada por litro")
