extends Node
## Tira fotos das cenas do protótipo, para conferir o visual. Uso: fotos.tscn -- pasta=C:/onde

var j: Prototipo
var pasta := "user://"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("pasta="):
			pasta = a.trim_prefix("pasta=") + "/"
	j = Prototipo.new()
	j.set_meta("arquivo", "user://foto.txt")
	add_child(j)
	await _foto("1_inicio")
	await _clicar(Vector2(640, 528))
	print("COMECAR ", not j.parado, " mouse preso ", Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	var z := j.jogador.position.z
	_tecla(KEY_W, true)
	await get_tree().create_timer(0.5).timeout
	_tecla(KEY_W, false)
	print("ANDAR ", snappedf(j.jogador.position.z - z, 0.1), " m")
	await _em(Vector3(1.5, 0.1, -42), Prototipo.VACA + Vector3(0, 1, 0), "2_porta")
	await _em(Prototipo.VACA + Vector3(3.2, 0, 3.4), Prototipo.VACA + Vector3(-0.6, 0.7, -0.4), "3_vaca_estaca")
	j.jogador.position = Prototipo.VACA + Vector3(1.5, 0.1, 0.7)
	_olhar(Prototipo.UBERE)
	for i in 12:
		await get_tree().physics_frame
	for i in 6:
		_mouse(1 + i % 2)
		await get_tree().create_timer(0.6).timeout
	print("ORDENHA ", j.apertadas, " apertadas, ", j.leite, " L")
	j.apertar(1)
	await get_tree().create_timer(0.08).timeout
	await _foto("4_ordenha", 0)
	await _em(Prototipo.VENDA + Vector3(-0.8, 0.1, 5.4), Prototipo.VENDA + Vector3(0, 1.7, 0), "5_venda")
	j.jogador.position = Prototipo.VENDA + Vector3(0, 0.1, 2.6)
	_olhar(Prototipo.VENDA + Vector3(0, 1.1, 0.6))
	for i in 12:
		await get_tree().physics_frame
	j.vendido = 18.0
	_tecla(KEY_E, true)
	await get_tree().process_frame
	await get_tree().process_frame
	print("VENDA ", j.dinheiro, " loja ", j.loja_aberta)
	await _foto("6_presente")
	j.dinheiro = 90.0
	j.comprar("mao")
	j.comprar("balde")
	j.telas.abrir_loja()
	await _foto("7_loja")
	j.telas.fechar()
	j.dinheiro = 5000.0
	for c in ["carrinho", "banco", "panela", "panelao"]:
		j.comprar(c)
	j.leite = 30.0
	j._mostrar_carga()
	await get_tree().create_timer(3.2).timeout
	await _em(Vector3(-3, 0.1, -30), Prototipo.FOGAO, "8_carrinho")
	j.jogador.position = Prototipo.FOGAO + Vector3(-0.3, 0.1, 1.9)
	_olhar(Prototipo.FOGAO + Vector3(-0.2, 1.0, 0))
	for i in 12:
		await get_tree().physics_frame
	j.usar()
	j.mexido = 0.45
	await _foto("9_cozinha")
	j.mexer(20.0)
	await _foto("10_whey", 12)
	await _em(Prototipo.VACA + Vector3(3.6, 0.1, 4.0), Prototipo.VACA + Vector3(0.6, 0.6, 0.3), "")
	j.comprar("ordenhadeira")
	await get_tree().create_timer(1.6).timeout
	await _foto("11_ordenhadeira")
	await get_tree().create_timer(2.4).timeout
	await _foto("12_ingrediente")
	j.escolher("peixe")
	j.telas.resultado("Peixe")
	await _foto("13_resultado")
	get_tree().quit()


func _tecla(k: Key, ap: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = ap
	Input.parse_input_event(e)


func _mouse(b: int, onde := Vector2(640, 360)) -> void:
	for ap: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = b as MouseButton
		e.pressed = ap
		e.position = onde
		e.global_position = onde
		Input.parse_input_event(e)


func _clicar(onde: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = onde
	m.global_position = onde
	Input.parse_input_event(m)
	await get_tree().process_frame
	_mouse(1, onde)
	for i in 3:
		await get_tree().process_frame


func _olhar(p: Vector3) -> void:
	var v := p - (j.jogador.position + Vector3(0, 1.62, 0))
	j.jogador.rotation.y = atan2(-v.x, -v.z)
	j.camera.rotation.x = atan2(v.y, Vector2(v.x, v.z).length())


func _em(p: Vector3, olha: Vector3, nome: String) -> void:
	j.jogador.position = p
	_olhar(olha)
	if nome:
		await _foto(nome)


func _foto(nome: String, espera := 25) -> void:
	for i in espera:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(pasta + nome + ".jpg", 0.85)
