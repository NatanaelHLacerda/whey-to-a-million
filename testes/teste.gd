extends Node
## Testes automáticos das regras do GDD.
## Rodar tudo:     godot --headless --fixed-fps 60 res://testes/teste.tscn
## Rodar um grupo: godot --headless --fixed-fps 60 res://testes/teste.tscn -- economia
## Grupos: economia, manual, linha, terreno, falhas, curvas

var _falhas := 0
var _total := 0
var m: Node3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var grupos := {"economia": _economia, "manual": _ordenha_ate_venda, "linha": _linha_automatica, "terreno": _limites, "falhas": _falhas_e_meta, "curvas": _curvas}
	var pedidos := OS.get_cmdline_user_args()
	for g: String in grupos:
		if pedidos.is_empty() or g in pedidos:
			await grupos[g].call()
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
	if m:
		m.free()
	m = load("res://principal.tscn").instantiate()
	add_child(m)
	m.hud.continuar()
	await passos(0.1)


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
