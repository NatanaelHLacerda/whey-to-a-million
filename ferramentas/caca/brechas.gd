extends "res://testes/teste.gd"
## Experimentos da caça às brechas (ficha 04). Cada um repete um problema dentro do jogo e imprime "RES ...".
## Uso: godot --headless --fixed-fps 60 res://ferramentas/caca/brechas.tscn -- <experimento>
## Experimentos: curva-aberta, curva-protegida, curva-juncao, limite, esteiras, receptores,
## quebra, preso. Os da encaixotadora (cascata, passa, monte, circulo) saíram com ela na versão 0.6.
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
			m.criar_produto(a).linear_velocity = m.chao[Vector2i(floori(a.x), 20)].constant_linear_velocity
			n += 1
		await get_tree().physics_frame
		for p in m.produtos.duplicate():
			var fim: bool = p.global_position.z < 16.4
			if fim or p.global_position.y < .5:
				chegou += int(fim); caiu += int(not fim); m.produtos.erase(p); p.free()
	print("RES curva ", caso, ": de ", n, " produtos, caíram ", caiu, ", chegaram ", chegou, ", parados ", m.produtos.size())

func _caidos(n: int):
	for i in n:
		var p: Produto = m.criar_produto(Vector3(30 + (i % 20) * .5, .22, 30 + (i / 20) * .5)); p.caindo = true

func _x_limite(_a):
	await novo_mundo()
	_caidos(200)
	var emb: Peca = m.pecas[3]; emb.estoque = 100
	await passos(20)
	print("RES limite: com 200 potes caídos, a embaladora fez ", m.produtos.size() - 200, " potes em 20 s; luz ", emb.luz, "; avisos na tela: ", avisos)
	var x: Produto = m.produtos[0]; m.produtos.erase(x); x.free()
	await passos(10)
	print("RES limite: recolhendo 1, fez ", m.produtos.size() - 199, " em 10 s")

func _x_esteiras(_a):
	await novo_mundo()
	for i in 16:
		var x := -46 + 2 * i
		m.por_peca("maquina", Vector2i(x, 41), 0); var e: Peca = m.por_peca("embaladora", Vector2i(x, 39), 0); e.estoque = 1e6
		for z in range(38, -22, -1): m.por_peca("esteira", Vector2i(x, z), 0)
	m.recalcular()
	for i in 60 * 200:
		await get_tree().physics_frame
		for p in m.produtos.duplicate():
			if p.global_position.z < -20.7 or p.global_position.y < .5:
				m.produtos.erase(p); p.free()
		if i % 1200 == 1199:
			print("RES esteiras aos ", (i + 1) / 60, " s: ", Partida.potes_por_minuto(), " potes/min (16 embaladoras = 240); soltos ", m.produtos.size())

func _x_receptores(_a):
	for caso in ["mesma rede", "redes separadas", "encostadas"]:
		await novo_mundo()
		var rs := []; var ms := []
		if caso == "encostadas":      # 2 receptores lado a lado, máquinas encostadas nos dois
			rs = [m.por_peca("receptor", Vector2i(20, 20), 0), m.por_peca("receptor", Vector2i(22, 20), 0)]
			for i in 2: m.por_peca("posto", Vector2i(20 + 2 * i, 22), 0)
			for i in 3:      # a do meio encaixa nos dois receptores
				ms.append(m.por_peca("maquina", Vector2i(19 + 2 * i, 17), 0)); m.por_peca("embaladora", Vector2i(19 + 2 * i, 15), 0).quebrada = true
			for k in 13: ms.append(m.por_peca("maquina", Vector2i(30 + 3 * k, 40), 0))
		else:
			rs = [m.por_peca("receptor", Vector2i(20, 20), 0), m.por_peca("receptor", Vector2i(40 if caso == "redes separadas" else 22, 20), 0)]
			for x in range(20, 56): if caso == "mesma rede" or x != 39: m.por_peca("tubo", Vector2i(x, 19), 0)
			for i in 16:
				ms.append(m.por_peca("maquina", Vector2i(24 + 2 * i, 16), 0))
				m.por_peca("embaladora", Vector2i(24 + 2 * i, 14), 0).quebrada = true
			for q in rs: m.por_peca("posto", q.celula + Vector2i(0, 2), 0)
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
		m.colocar("embaladora", Vector2i(20 + 3 * i, 28), 0)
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
