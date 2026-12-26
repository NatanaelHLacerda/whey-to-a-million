extends "res://testes/teste.gd"
## Experimentos da caça às brechas (ficha 04). Cada um repete um problema dentro do jogo e imprime "RES ...".
## Uso: godot --headless --fixed-fps 60 res://ferramentas/caca/brechas.tscn -- <experimento>
## Experimentos: curva-aberta, curva-protegida, curva-juncao, limite, esteiras, cascata-197, receptores,
## ordenha, quebra, passa-60 (quadros entre potes), monte-240 (quadros entre caixas), preso.
var avisos := []
const DT := 1.0 / 60.0

func _ready():
	Salvo.arquivo = "user://_c%d.save" % OS.get_process_id()
	var q: PackedStringArray = OS.get_cmdline_user_args()[0].split("-")
	Partida.aviso.connect(func(t): avisos.append(t))
	await call("_x_" + q[0], q[1] if q.size() > 1 else "")
	if is_instance_valid(m): m.free()
	Salvo.apagar()
	get_tree().quit()

func _x_curva(caso: String):
	await novo_mundo()
	var entradas := [Vector3(20.5, .83, 20.5)]
	if caso == "juncao":
		for z in range(24, 15, -1): m.colocar("esteira", Vector2i(23, z), 0)
		for i in 3: m.colocar("esteira", Vector2i(20 + i, 20), 1)
		for i in 3: m.colocar("esteira", Vector2i(26 - i, 20), 3)
		entradas.append(Vector3(26.5, .83, 20.5))
	else:
		for i in 3: m.colocar("esteira", Vector2i(20 + i, 20), 1)
		for i in 5: m.colocar("esteira", Vector2i(23, 20 - i), 0)
		if caso == "protegida":
			m.colocar("esteira", Vector2i(24, 20), 3)
			m.colocar("esteira", Vector2i(23, 21), 0)
	var caiu := 0; var chegou := 0; var n := 0
	for i in 60 * 85:
		if i % 45 == 0 and n < 100:
			var a: Vector3 = entradas[n % entradas.size()]
			var cx := n % 4 == 3
			m.criar_produto(cx, a + Vector3(0, 0.04 if cx else 0.0, 0)).linear_velocity = m.chao[Vector2i(floori(a.x), 20)].constant_linear_velocity
			n += 1
		await get_tree().physics_frame
		for p in m.produtos.duplicate():
			var fim: bool = p.global_position.z < 16.4
			if fim or p.global_position.y < .5:
				chegou += int(fim); caiu += int(not fim); m.produtos.erase(p); p.free()
	print("RES curva ", caso, ": de ", n, " produtos, caíram ", caiu, ", chegaram ", chegou, ", parados ", m.produtos.size())

func _caidos(n: int):
	for i in n:
		var p: Produto = m.criar_produto(false, Vector3(30 + (i % 20) * .5, .22, 30 + (i / 20) * .5)); p.caindo = true

func _x_limite(_a):
	await novo_mundo()
	_caidos(200)
	var emb: Peca = m.pecas[3]; emb.estoque = 100
	await passos(20)
	print("RES limite: com 200 potes caídos, a embaladora fez ", m.produtos.size() - 200, " potes em 20 s; luz ", emb.luz, "; avisos na tela: ", avisos)
	var x: Produto = m.produtos[0]; m.produtos.erase(x); x.free()
	await passos(10)
	print("RES limite: recolhendo 1, fez ", m.produtos.size() - 199, " em 10 s")

func _x_cascata(caso: String):
	await novo_mundo()
	var encs := []
	for i in 2:
		var x := 20 + 10 * i
		var e: Peca = m.colocar("embaladora", Vector2i(x, 20), 0); e.estoque = 1e6
		for z in [19, 18, 17, 16, 15]: m.colocar("esteira", Vector2i(x, z), 0)
		encs.append(m.colocar("encaixotadora", Vector2i(x, 12), 0))
	_caidos(int(caso))
	var quando := -1.0
	for i in 60 * 240:
		await get_tree().physics_frame
		if quando < 0 and encs.any(func(e): return e.travada): quando = i / 60.0
	print("RES cascata com ", caso, " potes caídos: 2 linhas de 15 potes/min em encaixotadoras de 20. Travou? ", quando, " s; caixas feitas ", m.produtos.filter(func(p): return p.eh_caixa()).size(), "; estoques ", encs.map(func(e): return e.estoque), "; avisos ", avisos)

func _x_esteiras(_a):
	await novo_mundo()
	for i in 16:
		var x := -46 + 2 * i
		var e: Peca = m.por_peca("embaladora", Vector2i(x, 39), 0); e.estoque = 1e6
		for z in range(38, -22, -1): m.por_peca("esteira", Vector2i(x, z), 0)
	m.recalcular()
	for i in 60 * 200:
		await get_tree().physics_frame
		for p in m.produtos.duplicate():
			if p.global_position.z < -20.7 or p.global_position.y < .5:
				m.produtos.erase(p); p.free()
		if i % 1200 == 1199:
			print("RES esteiras aos ", (i + 1) / 60, " s: ", Partida.potes_por_minuto(), " potes/min (16 embaladoras = 240); soltos ", m.produtos.size())

func _x_ordenha(_a):
	await novo_mundo()
	var j: Jogador = m.jogador
	for c in [Vector2i(-4, 6), Vector2i(-4, 2), Vector2i(3, 6), Vector2i(3, 2)]:
		m.prender_vaca(m.chegar_vaca("holandesa"), m.colocar("cercado", c, 0))
	var rec: Peca = m.pecas[1]
	m.retirar(m.pecas[2])
	j.global_position = Vector3(1, 0.1, 5)
	j.ferramenta = 3
	await passos(5)
	var v: Vaca = m.vacas[1]
	j.alvo = v; j.usar(DT)
	print("RES ordenha: 1 quadro (1/60 s) com o balde tirou ", j.balde, " L de uma vaca a ", snappedf(j.camera.global_position.distance_to(v.global_position), 0.1), " m")
	for atraso: float in [0.3, 0.5, 0.8]:
		j.balde = 0.0; rec.estoque = 0.0
		var total := 0.0; var espera := 0; var saldo := Partida.saldo; var despeja := false; var alvo_v: Object = null
		for i in 3600:
			j.alvo = alvo_v
			if espera > 0:
				espera -= 1
			elif not despeja:
				var v2: Vaca = m.vacas.slice(1).reduce(func(a, b): return b if b.leite > a.leite else a)
				if j.alvo != v2 and (j.alvo == rec or j.alvo == null or j.alvo.leite < 0.5):
					espera = roundi(atraso * 60)      # troca de alvo
					j.alvo = v2
				elif j.alvo is Vaca:
					pass
				else:
					j.alvo = v2
				alvo_v = j.alvo
				j.usar(DT)
				if j.balde >= 49.9:
					despeja = true
					espera = roundi(atraso * 60)
			else:
				j.alvo = rec
				j.usar(DT)
				if j.balde <= 0.01:
					despeja = false
					alvo_v = null
			total += rec.estoque; rec.estoque = 0.0
			await get_tree().physics_frame
		print("RES ordenha: mirando em %.1f s, as mãos levam %d L/min = %.1f potes/min (posto: 10), ração $ %d/min; o posto pagaria mais $ %d/min de salário" % [atraso, total, total / 150.0, saldo - Partida.saldo, total / 50.0 * 5.0])

func _x_receptores(_a):
	for caso in ["mesma rede", "redes separadas", "encostadas"]:
		await novo_mundo()
		var rs := []; var ms := []
		if caso == "encostadas":      # 2 receptores lado a lado, máquinas encostadas nos dois
			rs = [m.por_peca("receptor", Vector2i(20, 20), 0), m.por_peca("receptor", Vector2i(20, 22), 0)]
			for i in 2:      # máquina 2x3 deitada (giro 1 = 3x2) encostada nos dois receptores
				ms.append(m.por_peca("maquina", Vector2i(22 if i == 0 else 18, 20), 0))
			for k in 14: ms.append(m.por_peca("maquina", Vector2i(30 + 3 * k, 40), 0))
		else:
			rs = [m.por_peca("receptor", Vector2i(20, 20), 0), m.por_peca("receptor", Vector2i(40 if caso == "redes separadas" else 22, 20), 0)]
			for x in range(20, 56): if caso == "mesma rede" or x != 39: m.por_peca("tubo", Vector2i(x, 22), 0)
			for i in 16: ms.append(m.por_peca("maquina", Vector2i(24 + 2 * i, 23), 0))
		m.recalcular()
		var total := 0.0
		for i in 1800:
			for r in rs: r.estoque = 600.0
			await get_tree().physics_frame
			for q in ms: total += q.estoque; q.estoque = 0.0
		print("RES receptores, ", caso, ": ", ms.filter(func(q): return not q.fontes.is_empty()).size(), " de ", ms.size(), " máquinas ligadas; ", roundi(total * 2), " potes/min")

func _x_quebra(_a):
	await novo_mundo()
	var j: Jogador = m.jogador
	for i in 3:
		m.colocar("posto", Vector2i(20 + 2 * i, 20), 0); m.colocar("maquina", Vector2i(20 + 3 * i, 24), 0)
		m.colocar("embaladora", Vector2i(20 + 3 * i, 28), 0); m.colocar("encaixotadora", Vector2i(20 + 3 * i, 32), 0)
	var d: Peca = m.colocar("posto", Vector2i(40, 40), 0)      # chamariz: posto solto, sem uso
	var acertos := 0; var mudancas := 0
	for n in range(1, 11):
		while true:
			var l: Array = m.pecas.filter(func(p): return p.tipo in Dados.QUEBRAM and not p.quebrada)
			var quero := (n * 7) % l.size()
			var i := l.find(d)
			if i == quero: break
			var x: Peca = d if i < quero else (l[0] if l[0] != d else l[1])
			j.mover_peca(x); j.cancelar(); mudancas += 1
		Partida.vender(385)
		var q: Array = m.pecas.filter(func(p): return p.quebrada)
		acertos += int(q.size() == 1 and q[0] == d)
		for p in q: p.quebrada = false
	print("RES quebra: em 10 quebras seguidas, ", acertos, " caíram no posto chamariz; pegar-e-soltar necessários: ", mudancas)
	# arquivo salvo alterado por fora
	Partida.tempo = 100.0
	m.salvar()
	var tudo := FileAccess.get_file_as_bytes(Salvo.arquivo)
	var dados: Dictionary = bytes_to_var(tudo.slice(32))
	dados.partida.saldo = 900000.0; dados.partida.faturamento = 999000.0; dados.partida.tempo = 60.0
	var novo := var_to_bytes(dados)
	var h := HashingContext.new(); h.start(HashingContext.HASH_SHA256); h.update(novo)
	var f := FileAccess.open(Salvo.arquivo, FileAccess.WRITE); f.store_buffer(h.finish()); f.store_buffer(novo); f.close()
	m.free(); _abrir_jogo()
	print("RES arquivo alterado por fora abriu com saldo ", Partida.saldo, ", faturamento ", Partida.faturamento, ", tempo ", Partida.tempo)

func _x_monte(caso: String):
	await novo_mundo()
	for z in [-3, -4, -5, -6, -7]: m.colocar("esteira", Vector2i(-2, z), 0)
	var cada := int(caso)      # quadros entre caixas
	var feitas := 0; var longe := 0; var max_soltas := 0; var voltaram := 0
	for i in 60 * 240:
		if i % cada == 0 and m._livre(Vector3(-1.5, .9, -2.5), .75):
			m.criar_produto(true, Vector3(-1.5, .9, -2.5)).linear_velocity = Vector3(0, 0, -1)
			feitas += 1
		await get_tree().physics_frame
		max_soltas = maxi(max_soltas, m.produtos.size())
	for p in m.produtos:
		longe += int(p.global_position.distance_to(Vector3(-1.5, 0, -8)) > 8.0)
		voltaram += int(p.global_position.distance_to(m.ENTRADA) < 4.0)
	print("RES monte: 1 caixa a cada %.1f s (%d potes/min) por 4 min: feitas %d, vendidas %d, soltas no fim %d (máximo %d), a mais de 8 m do caminhão %d, devolvidas à entrada %d, na esteira parada %d" % [cada / 60.0, 1200 * 60 / cada, feitas, Partida.potes_vendidos / 20, m.produtos.size(), max_soltas, longe, voltaram, m.produtos.filter(func(p): return p.global_position.y > .7 and p.global_position.z > -7.0).size()])

func _x_preso(_a):
	await novo_mundo()
	var j: Jogador = m.jogador
	j.global_position = Vector3(31.0, 0.1, 30.5)
	await passos(0.5)
	var maq: Peca = m.colocar("maquina", Vector2i(30, 29), 0)
	await passos(1)
	var saiu := false
	for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		for i in 90:
			j.velocity = d * 5.0
			j.move_and_slide()
			await get_tree().physics_frame
		saiu = saiu or not Rect2(maq.area()).has_point(Vector2(j.global_position.x, j.global_position.z))
	j.rotation.y = 0; j.camera.rotation.x = 0
	var ve = j.mirar()
	j.camera.rotation.x = -1.2
	var ve2 = j.mirar()
	print("RES preso: máquina construída em cima do jogador. Saiu andando? ", saiu, "; posição ", j.global_position.snappedf(0.1), "; mira de dentro: ", ve, " / ", ve2)

func _x_passa(caso: String):
	await novo_mundo()
	var cada := int(caso)
	for x in range(10, 41): m.por_peca("esteira", Vector2i(x, 19), 1)
	var encs := []
	for k in 4: encs.append(m.por_peca("encaixotadora", Vector2i(14 + 4 * k, 16), 0))
	m.recalcular()
	var travou := [-1, -1, -1, -1]; var sobrou := 0; var postos := 0
	for i in 60 * 300:
		if i % cada == 0:
			m.criar_produto(false, Vector3(10.5, .83, 19.5)).linear_velocity = Vector3(1, 0, 0); postos += 1
		await get_tree().physics_frame
		for k in 4:
			if travou[k] < 0 and encs[k].travada: travou[k] = i / 60
		for p in m.produtos.duplicate():
			if not p.eh_caixa() and p.global_position.x > 40.6:
				sobrou += 1; m.produtos.erase(p); p.free()
	print("RES passa: ", 3600 / cada, " potes/min passando na frente de 4 encaixotadoras por 5 min. Travaram aos (s): ", travou, "; potes recebidos por cada uma: ", encs.map(func(e): return int(e.estoque) + 20 * 0), "; caixas ", m.produtos.filter(func(p): return p.eh_caixa()).size(), "; passaram direto ", sobrou, " de ", postos)

func _x_circulo(caso: String):
	await novo_mundo()
	_aprender(["coleta", "firme"])
	for x in range(10, 16): m.por_peca("esteira", Vector2i(x, 30), 1)
	for z in range(30, 34): m.por_peca("esteira", Vector2i(16, z), 2)
	for x in range(16, 10, -1): m.por_peca("esteira", Vector2i(x, 34), 3)
	for z in range(34, 30, -1): m.por_peca("esteira", Vector2i(10, z), 0)
	var enc: Peca = m.por_peca("encaixotadora", Vector2i(12, 27), 0)
	m.recalcular()
	var cada := int(caso); var quando := -1; var postos := 0
	for i in 60 * 300:
		if i % cada == 0 and m._livre(Vector3(10.5, .83, 33.5), .49):
			m.criar_produto(false, Vector3(10.5, .83, 33.5)).linear_velocity = Vector3(0, 0, -1); postos += 1
		await get_tree().physics_frame
		if quando < 0 and enc.travada: quando = i / 60
	print("RES circulo: ", 3600 / cada, " potes/min numa esteira em círculo com 1 encaixotadora (20/min). Travou aos ", quando, " s; postos ", postos, "; dando voltas no fim ", m.produtos.filter(func(p): return not p.eh_caixa()).size())
