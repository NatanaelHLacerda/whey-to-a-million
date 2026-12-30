extends Node
## Mede quanto o outro jogador aparece atrasado na tela. Um jogo faz o papel de dona e anda em círculo; o outro visita e compara.
## O lugar dela em cada instante sai só do relógio do computador, que é o mesmo para os dois jogos. Veja medir.py.

const RAIO := 10.0
const VOLTA_S := TAU * RAIO / 5.0      # a 5 m/s, a velocidade do jogador

var m: Node
var de_novo := false
var arg := {}
var medidas: Array[float] = []
var medidor: Array[int] = []      # o que o jogo mostraria na tela, para comparar com o atraso de verdade
var antes := Vector3.ZERO
var paradas := 0
var pulos := 0
var quadros := 0
var medindo := false


func onde(t: float) -> Vector3:
	var a := fposmod(t, VOLTA_S) / VOLTA_S * TAU
	return Vector3(cos(a) * RAIO, 0.1, 25.0 + sin(a) * RAIO)


func abre() -> void:
	if m:
		m.free()
	m = load("res://principal.tscn").instantiate()
	add_child(m)


func espera(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100
	Engine.max_fps = 60
	for a in OS.get_cmdline_user_args():
		arg[a.get_slice("=", 0).trim_prefix("--")] = a.get_slice("=", 1)
	var eu := "user://medir_%s_%d" % [arg.papel, OS.get_process_id()]
	Salvo.arquivo = eu + ".save"
	Rede.arquivo = eu + ".cfg"
	Rede.pasta = eu + "_enviar"
	Rede.conta_em = eu + "_conta.json"
	Rede.exige_conta = false
	Rede.servidor = arg.servidor
	Rede.recarregar = func() -> void: de_novo = true
	Rede.carregar()
	Rede.soube_passos = true      # sem a pergunta do registro no caminho
	if arg.papel == "dona":
		Rede.chave = arg.chave
	abre()
	print("nome: ", await Rede.escolher(arg.nome, false))
	m.hud._jogador.fechar()
	m.hud.continuar()
	if arg.papel == "dona":
		m.jogador.set_physics_process(false)
		medindo = true
		if arg.get("o_que") == "fazenda":
			await _mexer(float(arg.dura))
		else:
			await espera(float(arg.dura))
	else:
		await espera(4.0)
		var e := ""
		for i in 8:
			e = await Rede.visitar(arg.chave.sha256_text().left(24))
			if e == "":
				break
			await espera(1.5)
		if e != "":
			print("RES erro ", e)
			get_tree().quit(1)
			return
		while not de_novo:
			await get_tree().process_frame
		abre()
		m.hud.continuar()
		await espera(8.0)      # até a espera se ajustar à rede
		print("MEDINDO")
		medindo = true
		if arg.get("o_que") == "fazenda":
			await _reparar(float(arg.dura))
			get_tree().quit()
			return
		await espera(float(arg.dura))
		var fim: Array = medidas.slice(-300)
		fim.sort()
		medidas.sort()
		var q := func(p: float) -> float: return medidas[int((medidas.size() - 1) * p)] if medidas else -1.0
		medidor.sort()
		print("RES ", JSON.stringify({"medidor": medidor[medidor.size() >> 1] if medidor else -1, "mediana": roundi(q.call(0.5)), "p95": roundi(q.call(0.95)), "maior": roundi(q.call(1.0)), "no_fim": roundi(fim[150]) if fim.size() > 299 else -1, "paradas": snappedf(100.0 * paradas / maxi(1, quadros), 0.1), "pulos": pulos, "quadros": quadros}))
	for f in [Salvo.arquivo, Rede.arquivo, Rede.arquivo + ".copia"]:
		DirAccess.remove_absolute(f)
	get_tree().quit()


## A dona põe uma peça, tira a anterior, solta um pote e fatura. As horas são do mesmo relógio para os dois.
func _mexer(dura: float) -> void:
	var fim := Time.get_ticks_msec() + dura * 1000.0
	Partida.saldo = 1e7
	var i := 0
	var velha: Peca
	while Time.get_ticks_msec() < fim:
		var c := Vector2i(-30 + i % 60, 38)
		var p: Peca = m.colocar("esteira", c, 0)
		if velha:
			m.retirar(velha)
			velha.queue_free()
		velha = p
		for o: Produto in m.produtos.filter(func(o: Produto) -> bool: return o.position.z > 41.0):
			m.produtos.erase(o)
			o.queue_free()
		m.criar_produto(Vector3(c.x + 0.5, 0.3, 44.5))
		Partida.faturamento += 1000.0
		print("FEZ ", i, " ", Time.get_unix_time_from_system())
		i += 1
		await espera(2.7)


func _reparar(dura: float) -> void:
	var fim := Time.get_ticks_msec() + dura * 1000.0
	var viu := {"peca": 999, "pote": 999, "fat": -1.0}
	while Time.get_ticks_msec() < fim:
		await get_tree().process_frame
		var agora := Time.get_unix_time_from_system()
		for x in range(-30, 30):
			if x != viu.peca and m.chao.has(Vector2i(x, 38)) and not m.chao.has(Vector2i(viu.peca, 38)):
				viu.peca = x
				print("VIU peca ", x + 30, " ", agora)
				break
		var o: Array = m.produtos.filter(func(p: Produto) -> bool: return p.position.z > 41.0)
		if o.size() == 1 and floori(o[0].position.x) != viu.pote:
			viu.pote = floori(o[0].position.x)
			print("VIU pote ", viu.pote + 30, " ", agora)
		if Partida.faturamento != viu.fat:
			viu.fat = Partida.faturamento
			print("VIU fat ", roundi(viu.fat / 1000.0) - 1, " ", agora)


func _process(dt: float) -> void:
	if not medindo or not is_instance_valid(m):
		return
	var agora := Time.get_unix_time_from_system()
	if arg.papel == "dona":
		m.jogador.global_position = onde(agora)
		return
	for v: Visitante in m.sala.gente.values():
		var d := v.global_position - Vector3(0, 0.1, 25)
		var a := fposmod(atan2(d.z, d.x), TAU)
		medidas.append(fposmod(fposmod(agora, VOLTA_S) - a / TAU * VOLTA_S, VOLTA_S) * 1000.0)
		var na_tela := v.atraso_ms(Time.get_ticks_msec(), m.sala._ao_vivo.ping())
		if na_tela >= 0:
			medidor.append(na_tela)
		if antes != Vector3.ZERO:
			var andou := v.global_position.distance_to(antes)
			quadros += 1
			paradas += int(andou < 5.0 * dt * 0.2)      # a dona nunca para: quadro parado é travada
			pulos += int(andou > 5.0 * dt * 3.0 + 0.1)
		antes = v.global_position
