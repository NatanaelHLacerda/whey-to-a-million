class_name Prototipo
extends Node3D
## Protótipo dos primeiros 15 minutos: balde, venda, carrinho, cozinha e a primeira ordenhadeira.
## Não usa o dinheiro, o ranking nem a partida do jogo de verdade.
## Dentro do jogo, abre pelo menu dos modos (Rede.abrir_prototipo) e volta por sair(). Feito por Pedro, em whey-prototipo-15-minutos.

const VACA := Vector3(3, 0, -16)
const UBERE := VACA + Vector3(0.0, 0.52, 0.42)
const VENDA := Vector3(15.5, 0, -43)
const FOGAO := Vector3(-6.5, 0, -44)
const CASA_PORTA := Vector3(1.5, 0.1, -42)
const ALCANCE := 3.3

const LEITE_L := 1.0          # $ por litro de leite cru
const WHEY := 25.0            # $ por pote
const LITROS_POTE := 10.0
const META_LOJA := 20.0       # $ vendidos para a venda apresentar a loja
const PRESENTE := 10.0
const TROCOU := 0.55          # segundos entre apertadas, alternando os botões
const REPETIU := 1.0          # e repetindo o mesmo botão
const MEXER_S := 10.0         # segundos de colher: panela pequena
const MEXER_GRANDE_S := 12.0
const ANDA := 5.0
const ANDA_CARREGADO := 4.2
const AUTO_LPS := 1.5         # ordenhadeira
const TANQUE_L := 60.0

## Na ordem em que a loja mostra. alvo: o minuto que o desenho pede.
const COMPRAS := [
	{"id": "mao", "nome": "Mão firme", "preco": 15.0, "pede": [], "diz": "Cada apertada tira 1 L, e não meio", "alvo": 2.0},
	{"id": "balde", "nome": "Balde de 10 L", "preco": 15.0, "pede": [], "diz": "Cabe o dobro em cada viagem", "alvo": 2.0},
	{"id": "carrinho", "nome": "Carrinho com latões", "preco": 60.0, "pede": ["balde"], "diz": "Leva 30 L de uma vez", "alvo": 5.0},
	{"id": "banco", "nome": "Banquinho de ordenha", "preco": 50.0, "pede": ["mao"], "diz": "Sentado, cada apertada tira 2 L", "alvo": 6.5},
	{"id": "panela", "nome": "Panela da cozinha", "preco": 150.0, "pede": ["carrinho"], "diz": "Faz whey: 10 L viram um pote de $ 25", "alvo": 9.5},
	{"id": "panelao", "nome": "Panela grande", "preco": 150.0, "pede": ["panela"], "diz": "Faz 3 potes de uma vez", "alvo": 11.75},
	{"id": "ordenhadeira", "nome": "Ordenhadeira", "preco": 350.0, "pede": ["banco", "panelao"], "diz": "A vaca passa a produzir sozinha", "alvo": 15.0}]
const FUTURO := ["Galinheiro", "Tanque de peixes", "Lavoura", "Galpão e extratora", "Primeiro caminhão", "Quadro de vagas", "Refinadora", "Encaixotadora"]
const INGREDIENTES := [
	["ovo", "Ovo", "Vale mais por pote. Bom quando falta caminhão"],
	["milho", "Milho", "Vira produto ou ração para a vaca render mais"],
	["soja", "Soja", "Proteína sem animal. Cadeia mais longa"],
	["amendoim", "Amendoim", "O mais rápido e barato de montar"],
	["peixe", "Peixe", "Um peixe, dois produtos: ômega-3 e colágeno"]]

var dinheiro := 0.0
var vendido := 0.0
var leite := 0.0
var potes := 0
var na_panela := 0.0
var mexido := 0.0
var tanque := 0.0
var tem := {}
var loja_aberta := false      # a venda já apresentou a loja
var tempo := 0.0
var diamantes := 0
var ingrediente := ""
var fim := false
var parado := false           # alguma tela na frente

# para o relatório
var diario: Array[Dictionary] = []
var apertadas := 0
var viagens := 0
var metros := 0.0
var potes_feitos := 0
var renda: Array = []         # [segundo, valor] de cada venda

var jogador := CharacterBody3D.new()
var camera := Camera3D.new()
var telas: TelasProto
var ceu := Ceu.new()
var alvo := ""                # vaca, venda, fogao ou nada
var robo := false
var _ultimo_botao := -1
var _espera := 0.0
var _mexendo := false
var _vaca: Node3D
var _anima: AnimationPlayer
var _mao: Node3D
var _balde: Node3D
var _balde_chao: Node3D
var _carrinho: Node3D
var _fogao: Node3D
var _panela: Node3D
var _maquina: Node3D
var _jatos: Array[MeshInstance3D] = []
var _jato_t := 0.0
var _aperto := 0.0
var _potes_mao: Array[Node3D] = []
var _potes_balcao: Array[Node3D] = []
var _seta: Node3D
var _balanco := 0.0
var _fardo := 0.0


func _ready() -> void:
	Partida.jogando = false
	Partida.hora_do_teste = _hora()
	add_child(ceu)
	add_child(Paisagem.new())
	var piso := StaticBody3D.new()
	Malhas.colisao(piso, Vector3(400, 2, 400), Vector3(0, -1, 0))
	add_child(piso)
	for g in 4:
		Formas.parede(self, Vector3(104, 44, 2) if g % 2 == 0 else Vector3(2, 44, 104), Vector3(0, 20, -51).rotated(Vector3.UP, g * PI / 2.0))
	_montar_vaca()
	Formas.venda(self, VENDA)
	var vendedor := Boneco.new()
	vendedor.position = VENDA + Vector3(0.3, 0.6, -0.55)
	add_child(vendedor)
	vendedor.cara = 2
	_fogao = Formas.fogao(self, FOGAO)
	_montar_jogador()
	_seta = Formas.grupo(self)
	Malhas.cilindro(_seta, 0.0, 0.5, Vector3.ZERO, Color("ffc93c"), Vector3.ZERO, 0.26).material_override = Malhas.material(Color("ffc93c"), 0.8)
	telas = TelasProto.new()
	telas.jogo = self
	add_child(telas)
	_mostrar_carga()


## O dia passa devagar: o teste termina antes da noite. O relógio do jogo, que é o do servidor, fica como está.
func _hora() -> float:
	return fmod(8.5 + tempo / 60.0 * 0.45, 24.0)


func _exit_tree() -> void:
	Partida.hora_do_teste = -1.0


## Volta para a fazenda.
func sair() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Rede.fechar_prototipo()


func _montar_vaca() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 3
	Malhas.cilindro(self, 4.6, 0.03, VACA + Vector3(0.6, 0.012, 0.4), Color("93a552"))
	for i in 34:
		var a := r.randf() * TAU
		var d := r.randf_range(2.2, 4.8)
		var m := MeshInstance3D.new()
		m.mesh = Malhas.modelo("natureza/" + ["Grass", "Grass_2"][i % 2], {"Green": Color("8a9a48")})
		m.position = VACA + Vector3(0.6 + cos(a) * d, 0, 0.4 + sin(a) * d)
		m.rotation.y = r.randf() * TAU
		m.scale = Vector3.ONE * r.randf_range(0.28, 0.45)
		add_child(m)
	_vaca = Formas.grupo(self, VACA)
	_anima = Malhas.vaca(_vaca, "gir")
	Formas.parede(_vaca, Vector3(0.7, 1.5, 2.0), Vector3(0, 0.75, -0.05))
	var e := VACA + Vector3(1.5, 0, -2.9)
	Formas.estaca(self, e)
	Formas.corda(self, e + Vector3(0.05, 0.72, 0), VACA + Vector3(0.05, 0.98, -0.78), 0.55)
	for i in 2:
		var j := Formas.vara(self, UBERE + Vector3(-0.05 + i * 0.1, 0, 0), UBERE + Vector3(-0.05 + i * 0.1, -0.32, 0), 0.012, Formas.LEITE)
		j.visible = false
		_jatos.append(j)
	_balde_chao = Formas.grupo(self, Vector3(UBERE.x, 0.02, UBERE.z))
	_balde_chao.visible = false


func _montar_jogador() -> void:
	jogador.collision_layer = 2
	jogador.collision_mask = 1
	var c := CollisionShape3D.new()
	var s := CapsuleShape3D.new()
	s.radius = 0.32
	s.height = 1.75
	c.shape = s
	c.position.y = 0.88
	jogador.add_child(c)
	camera.position.y = 1.62
	camera.fov = 75
	camera.far = 2200
	camera.near = 0.06
	jogador.add_child(camera)
	jogador.position = CASA_PORTA
	jogador.rotation.y = PI
	add_child(jogador)
	camera.make_current()
	_mao = Formas.grupo(camera, Vector3(0.42, -0.62, -0.85))
	_carrinho = Formas.carrinho(jogador)
	_carrinho.position = Vector3(0, 0, -1.65)
	_carrinho.visible = false
	for i in 6:
		var p := Formas.pote(_carrinho, Vector3(-0.26 + 0.26 * (i % 3), 0.46, 0.42 - 0.02 * floorf(i / 3.0)))
		p.scale = Vector3.ONE * 0.75
		p.visible = false
		_potes_mao.append(p)
	for i in 3:
		var p := Formas.pote(_fogao, Vector3(-1.62 + i * 0.17, 0.82, 0.1))
		p.visible = false
		_potes_balcao.append(p)


# ------------------------------------------------------------------ regras

func cabe() -> float:
	return 30.0 if tem.has("carrinho") else 10.0 if tem.has("balde") else 5.0


func por_aperto() -> float:
	return 2.0 if tem.has("banco") else 1.0 if tem.has("mao") else 0.5


func cabe_panela() -> float:
	return 30.0 if tem.has("panelao") else 10.0 if tem.has("panela") else 0.0


func carregado() -> bool:
	return leite > 0.0 or potes > 0


func velocidade() -> float:
	return ANDA_CARREGADO if carregado() else ANDA


## Uma apertada na teta. Alternar os botões do mouse é mais rápido que repetir o mesmo.
func apertar(botao: int) -> bool:
	if alvo != "vaca" or _espera > 0.0 or parado:
		return false
	if tem.has("ordenhadeira"):
		return false
	if leite >= cabe():
		telas.avisar("Está cheio. Leve até a venda" if not tem.has("panela") else "Está cheio. Leve até a cozinha")
		return false
	_espera = TROCOU if botao != _ultimo_botao else REPETIU
	_ultimo_botao = botao
	var l := minf(por_aperto(), cabe() - leite)
	leite += l
	apertadas += 1
	_aperto = 1.0
	_jato_t = 0.22
	_jatos[botao % 2].visible = true
	telas.flutuar("+" + litros(l), UBERE + Vector3(0, 0.75, 0), Color("fffdf2"))
	_mostrar_carga()
	return true


func usar() -> void:
	if parado:
		return
	match alvo:
		"venda": _na_venda()
		"fogao": _no_fogao()
		"vaca": _na_maquina()


func _na_venda() -> void:
	if not carregado():
		if loja_aberta:
			telas.abrir_loja()
		else:
			telas.avisar("Traga leite: a venda paga $ 1 por litro")
		return
	var v := leite * LEITE_L + potes * WHEY
	dinheiro += v
	vendido += v
	viagens += 1
	renda.append([tempo, v])
	telas.flutuar("+" + Dados.dinheiro(v), VENDA + Vector3(0, 1.75, 1.0), Color("ffd84d"), 1.5)
	telas.festa_dinheiro()
	leite = 0.0
	potes = 0
	_mostrar_carga()
	if not loja_aberta and vendido >= META_LOJA:
		loja_aberta = true
		dinheiro += PRESENTE
		anotar("loja", "A venda apresentou a loja")
		telas.apresentar_loja()
	elif loja_aberta and proxima() and dinheiro >= proxima().preco:
		telas.avisar("Já dá para comprar: %s. Aperte E" % proxima().nome)


func _no_fogao() -> void:
	if not tem.has("panela"):
		telas.avisar("Falta uma panela. A venda tem" if loja_aberta else "O fogão está sem panela")
	elif na_panela > 0.0:
		telas.avisar("Segure o botão do mouse para mexer")
	elif leite < LITROS_POTE:
		telas.avisar("Precisa de 10 L de leite para um pote")
	else:
		na_panela = floorf(minf(leite, cabe_panela()) / LITROS_POTE) * LITROS_POTE
		leite -= na_panela
		mexido = 0.0
		_mostrar_carga()


func _na_maquina() -> void:
	if not tem.has("ordenhadeira") or tanque < 1.0:
		return
	var l := minf(floorf(tanque), cabe() - leite)
	tanque -= l
	leite += l
	_mostrar_carga()


func mexer(dt: float) -> void:
	if na_panela <= 0.0:
		return
	mexido += dt / (MEXER_GRANDE_S if tem.has("panelao") else MEXER_S)
	if mexido >= 1.0:
		var n := roundi(na_panela / LITROS_POTE)
		potes += n
		potes_feitos += n
		na_panela = 0.0
		mexido = 0.0
		telas.flutuar("+%d %s" % [n, "pote" if n == 1 else "potes"], FOGAO + Vector3(0, 1.7, 0.6), Color("fffdf2"), 1.4)
		if potes_feitos == n:
			anotar("whey", "Primeiro whey")
			telas.anunciar("PRIMEIRO WHEY!", "10 L de leite valiam $ 10. O pote vale $ 25.")
		_mostrar_carga()


func liberado(c: Dictionary) -> bool:
	return c.pede.all(func(p: String) -> bool: return tem.has(p))


## A primeira que falta, para a tela dizer o que buscar.
func proxima() -> Dictionary:
	for c: Dictionary in COMPRAS:
		if not tem.has(c.id) and liberado(c):
			return c
	return {}


func comprar(id: String) -> bool:
	var c: Dictionary = COMPRAS.filter(func(x: Dictionary) -> bool: return x.id == id)[0]
	if not loja_aberta or tem.has(id) or not liberado(c) or dinheiro < c.preco:
		return false
	dinheiro -= c.preco
	tem[id] = true
	anotar(id, c.nome)
	match id:
		"mao": telas.anunciar("MÃO FIRME", "Agora sai 1 L por apertada")
		"balde": telas.anunciar("BALDE DE 10 L", "O dobro em cada viagem")
		"carrinho": telas.anunciar("CARRINHO", "30 L de uma vez só")
		"banco":
			Formas.banquinho(self, UBERE * Vector3(1, 0, 1) + Vector3(0.85, 0, 0.25))
			telas.anunciar("BANQUINHO", "Sentado, saem 2 L por apertada")
		"panela", "panelao":
			if _panela:
				_panela.queue_free()
			_panela = Formas.panela(_fogao, id == "panelao")
			telas.anunciar("PANELA NOVA" if id == "panela" else "PANELA GRANDE", "Leve o leite até a cozinha, ao lado da casa" if id == "panela" else "3 potes de uma vez")
		"ordenhadeira": _ligar_maquina()
	_mostrar_carga()
	return true


func _ligar_maquina() -> void:
	_maquina = Formas.ordenhadeira(self, VACA + Vector3(1.7, 0, 0.9), UBERE)
	_maquina.scale = Vector3.ONE * 0.01
	create_tween().tween_property(_maquina, "scale", Vector3.ONE, 0.9).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	diamantes = 5
	fim = true
	relatorio()
	telas.final()


func escolher(id: String) -> void:
	ingrediente = id
	diamantes -= 5
	anotar("ingrediente", id)
	relatorio()


func anotar(id: String, nome: String) -> void:
	diario.append({"id": id, "nome": nome, "t": tempo})


# ------------------------------------------------------------------ passo

func _physics_process(dt: float) -> void:
	if not parado:
		if not fim:
			tempo += dt
		_mirar()
		if tem.has("ordenhadeira"):
			tanque = minf(TANQUE_L, tanque + AUTO_LPS * dt)
		_mexendo = alvo == "fogao" and na_panela > 0.0 and _segura()
		if _mexendo:
			mexer(dt)
	_espera = maxf(0.0, _espera - dt)


var quer_andar := Vector2.ZERO      # o robô de teste usa isto no lugar do teclado
var quer_segurar := false


func _segura() -> bool:
	return quer_segurar if robo else Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT))


func _tecla(a: Key, b: Key) -> bool:
	return Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b)


var sensibilidade := 1.0
var _giros := 0
var _vigia_t := 0.0
var _vigia: Array[String] = []


## O mouse chega aqui antes de qualquer tela, para nada na frente segurar o olhar.
func _input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		_giros += 1
		if not parado and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			jogador.rotate_y(-e.relative.x * 0.0022 * sensibilidade)
			camera.rotation.x = clampf(camera.rotation.x - e.relative.y * 0.0022 * sensibilidade, -1.5, 1.5)
	elif e is InputEventMouseButton and e.pressed and not parado and not robo and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED      # o mouse tinha se soltado: um clique prende de novo
		get_viewport().set_input_as_handled()


func _notification(o: int) -> void:
	if o == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and not robo and not parado:
		telas.pausa()


## Anota a cada 2 segundos o estado do mouse, para descobrir um travamento que só acontece com quem joga.
func _vigiar(dt: float) -> void:
	_vigia_t += dt
	if robo or _vigia_t < 2.0:
		return
	_vigia_t = 0.0
	_vigia.append("%s foco %s modo %d parado %s giros %d olha %d fps %d em %s" % [relogio(tempo), get_window().has_focus(), Input.mouse_mode, parado, _giros, roundi(rad_to_deg(jogador.rotation.y)), Engine.get_frames_per_second(), jogador.position.snappedf(0.1)])
	_giros = 0
	var f := FileAccess.open("user://mouse.txt", FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_vigia))


func _andar(dt: float) -> void:
	var i := quer_andar
	if not robo and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		i.x = float(_tecla(KEY_D, KEY_RIGHT)) - float(_tecla(KEY_A, KEY_LEFT))
		i.y = float(_tecla(KEY_S, KEY_DOWN)) - float(_tecla(KEY_W, KEY_UP))
	var d := (jogador.global_basis * Vector3(i.x, 0, i.y)).normalized() * velocidade()
	jogador.velocity.x = move_toward(jogador.velocity.x, d.x, 50.0 * dt)
	jogador.velocity.z = move_toward(jogador.velocity.z, d.z, 50.0 * dt)
	jogador.velocity.y = jogador.velocity.y - 18.0 * dt if not jogador.is_on_floor() else 0.0
	if jogador.is_on_floor() and not robo and Input.is_physical_key_pressed(KEY_SPACE) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		jogador.velocity.y = 6.0
	var antes := jogador.position
	jogador.move_and_slide()
	metros += Vector2(jogador.position.x - antes.x, jogador.position.z - antes.z).length()


## O que está perto e na frente do jogador.
func _mirar() -> void:
	alvo = ""
	var melhor := 0.35
	var frente := -camera.global_basis.z
	for o: Array in [["vaca", VACA + Vector3(0, 0.7, 0.2)], ["venda", VENDA + Vector3(0, 1.1, 0.6)], ["fogao", FOGAO + Vector3(-0.3, 0.9, 0)]]:
		var p: Vector3 = o[1]
		var v := p - camera.global_position
		if Vector2(v.x, v.z).length() > (ALCANCE + 1.0 if o[0] == "venda" else ALCANCE):
			continue
		var reto := frente.dot(v.normalized())
		if reto > melhor:
			melhor = reto
			alvo = o[0]


func _process(dt: float) -> void:
	if not parado:
		_andar(dt)      # a cada imagem, e não 60 vezes por segundo: em tela de 120 Hz o passo tremia
	if OS.is_debug_build():      # no jogo pronto, não grava um arquivo a cada 2 segundos
		_vigiar(dt)
	Partida.hora_do_teste = _hora()
	ceu.atualizar(Partida.hora())
	_jato_t -= dt
	if _jato_t <= 0.0:
		for j in _jatos:
			j.visible = false
	_aperto = move_toward(_aperto, 0.0, dt * 4.0)
	_vaca.scale = Vector3(1.0 + _aperto * 0.012, 1.0 - _aperto * 0.02, 1.0)
	# na ordenha o balde vai para o chão, debaixo da vaca
	var ordenhando := alvo == "vaca" and not tem.has("ordenhadeira") and not tem.has("carrinho")
	_balde_chao.visible = alvo == "vaca" and not tem.has("ordenhadeira")
	_mao.visible = not ordenhando and not tem.has("carrinho")
	var andando := Vector2(jogador.velocity.x, jogador.velocity.z).length()
	_balanco += andando * dt * 1.6
	_mao.position.y = -0.62 + sin(_balanco) * 0.018 * minf(andando, 1.0)
	_mao.rotation.z = sin(_balanco * 0.5) * 0.05
	if _carrinho.visible:
		_carrinho.get_node("roda").rotation.x -= andando * dt / 0.23
		_carrinho.position.z = lerpf(_carrinho.position.z, -1.65 if alvo == "" or andando > 1.0 else -0.95, dt * 6.0)
		_carrinho.position.x = lerpf(_carrinho.position.x, 0.0 if alvo == "" or andando > 1.0 else 0.85, dt * 6.0)
	if _panela:
		(_panela.get_node("leite") as Node3D).visible = na_panela > 0.0
		_fogao.get_node("fogo").visible = na_panela > 0.0
		if _mexendo:
			(_panela.get_node("colher") as Node3D).rotation.y += dt * 5.0
	if _maquina:
		_maquina.get_node("roda").rotation.z -= dt * 9.0 * float(tanque < TANQUE_L)
	var ir := destino()
	_seta.visible = ir != Vector3.ZERO and not parado
	_seta.scale = Vector3.ONE * clampf(camera.global_position.distance_to(ir) / 7.0, 1.0, 5.0)
	_seta.position = ir + Vector3(0, sin(Time.get_ticks_msec() * 0.004) * 0.12, 0)


## Para onde ir agora: a seta amarela só ajuda até a primeira venda e no primeiro whey.
func destino() -> Vector3:
	var na_venda := VENDA + Vector3(0, 4.7, 1.1)
	if vendido < 5.0:
		return na_venda if leite >= cabe() else VACA + Vector3(0, 2.2, 0)
	if tem.has("panela") and potes_feitos == 0 and leite + na_panela >= LITROS_POTE:
		return FOGAO + Vector3(0, 3.4, 0.4)
	return Vector3.ZERO


func _mostrar_carga() -> void:
	var qual := 1.25 if tem.has("balde") else 0.85
	if not _balde or not is_equal_approx(_fardo, qual):
		_fardo = qual
		for pai: Node3D in [_mao, _balde_chao]:
			for f in pai.get_children():
				f.free()
		_balde = Formas.balde(_mao, qual)
		Formas.balde(_balde_chao, qual)
	Formas.encher(_balde, leite / cabe())
	Formas.encher(_balde_chao.get_child(0), leite / cabe() if not tem.has("carrinho") else fmod(leite, 10.0) / 10.0)
	_carrinho.visible = tem.has("carrinho")
	for i in 3:
		(_carrinho.get_node("latao_%d/tampa" % i) as MeshInstance3D).material_override = Malhas.material(Formas.LEITE if leite >= (i + 1) * 10.0 - 0.01 else Formas.ESCURO)
	for i in 6:
		_potes_mao[i].visible = i < potes
		_potes_mao[i].position.y = 0.46 + 0.3 * floorf(i / 3.0)


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_ESCAPE:
			telas.esc()
			return
		if parado or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return
		if e.physical_keycode == KEY_E:
			usar()
		elif e.physical_keycode == KEY_B:
			if alvo == "venda" and loja_aberta:
				telas.abrir_loja()
			else:
				telas.avisar("A loja fica na venda" if loja_aberta else "A venda ainda não abriu a loja para você")
	if parado or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		apertar(e.button_index)


# ------------------------------------------------------------------ contas

static func litros(l: float) -> String:
	return ("%.1f L" % l).replace(".", ",") if l != floorf(l) else "%d L" % int(l)


static func relogio(s: float) -> String:
	return "%02d:%02d" % [int(s) / 60, int(s) % 60]


## Quanto entrou por minuto nos últimos 2 minutos.
func por_minuto() -> float:
	var desde := maxf(0.0, tempo - 120.0)
	var soma := 0.0
	for r: Array in renda:
		if r[0] >= desde:
			soma += r[1]
	return soma / maxf(30.0, tempo - desde) * 60.0


func relatorio() -> String:
	var t := "PROTOTIPO DOS 15 MINUTOS\n%s\n\n" % Time.get_datetime_string_from_system(false, true)
	for d in diario:
		var a: Array = COMPRAS.filter(func(c: Dictionary) -> bool: return c.id == d.id)
		t += "%s  %s%s\n" % [relogio(d.t), d.nome, "   (alvo %s)" % relogio(a[0].alvo * 60.0) if a else ""]
	t += "\nTempo: %s\nVendido: %s\nApertadas: %d\nViagens: %d\nAndou: %d m\nPotes: %d\n" % [relogio(tempo), Dados.dinheiro(vendido), apertadas, viagens, metros, potes_feitos]
	if not robo:
		DirAccess.make_dir_recursive_absolute("user://testes")
		if not has_meta("arquivo"):
			set_meta("arquivo", "user://testes/teste_%s.txt" % Time.get_datetime_string_from_system().replace(":", "-"))
		var f := FileAccess.open(get_meta("arquivo"), FileAccess.WRITE)
		if f:
			f.store_string(t)
	return t
