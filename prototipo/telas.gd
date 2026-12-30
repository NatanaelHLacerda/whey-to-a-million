class_name TelasProto
extends CanvasLayer
## As telas do protótipo: placar, dicas, loja, escolha do ingrediente e resultado.

var jogo: Prototipo
var _raiz := Control.new()
var _dinheiro: Label
var _relogio: Label
var _meta: Label
var _meta_barra := ProgressBar.new()
var _carga: Label
var _carga_barra := ProgressBar.new()
var _dica: Label
var _aviso: Label
var _aviso_t := 0.0
var _mira: Label
var _faixa: VBoxContainer
var _faixa_tween: Tween
var _janela: Control
var _qual := ""
var _mexer := ProgressBar.new()


func _ready() -> void:
	_raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	_raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_raiz)
	# canto de cima, à esquerda: dinheiro e a próxima compra
	var c := _cartao(Vector2(20, 18))
	_dinheiro = Estilo.texto(c, "$ 0", 34, Estilo.VERDE, true)
	_meta = Estilo.texto(c, "", 16, Estilo.TINTA)
	_barra(_meta_barra, Estilo.OURO, 230)
	c.add_child(_meta_barra)
	# à direita: o relógio
	var r := _cartao(Vector2.ZERO)
	r.get_parent().set_anchors_preset(Control.PRESET_TOP_RIGHT)
	r.get_parent().grow_horizontal = Control.GROW_DIRECTION_BEGIN
	r.get_parent().offset_right = -20
	r.get_parent().offset_left = -20
	r.get_parent().offset_top = 18
	_relogio = Estilo.texto(r, "00:00", 28, Estilo.TINTA, true)
	# embaixo: a carga
	var b := _cartao(Vector2.ZERO)
	b.get_parent().set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 18)
	b.get_parent().grow_horizontal = Control.GROW_DIRECTION_BOTH
	b.get_parent().grow_vertical = Control.GROW_DIRECTION_BEGIN
	_carga = Estilo.texto(b, "", 18, Estilo.TINTA, true)
	_carga.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_barra(_carga_barra, Color("fffdf2"), 280)
	b.add_child(_carga_barra)
	_mira = Estilo.texto(_raiz, "•", 22, Color.WHITE)
	_centro(_mira, 0)
	_dica = Estilo.etiqueta(_raiz, "", 19, Color(0.16, 0.1, 0.06, 0.86))
	_centro(_dica, 90)
	_barra(_mexer, Estilo.OURO, 260)
	_raiz.add_child(_mexer)
	_centro(_mexer, 142)
	_aviso = Estilo.etiqueta(_raiz, "", 19, Color("8a5a00"))
	_centro(_aviso, -170)
	_aviso.visible = false
	_faixa = VBoxContainer.new()
	_faixa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raiz.add_child(_faixa)
	_centro(_faixa, -245)
	_faixa.visible = false
	if not jogo.robo:
		inicio()


func _cartao(pos: Vector2) -> VBoxContainer:
	var p := PanelContainer.new()
	var s := Estilo.caixa(Estilo.PAPEL, 14, 12, Estilo.MADEIRA, 4)
	p.add_theme_stylebox_override("panel", s)
	p.position = pos
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_raiz.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	p.add_child(v)
	return v


func _barra(b: ProgressBar, cor: Color, larg: float) -> void:
	b.custom_minimum_size = Vector2(larg, 14)
	b.show_percentage = false
	b.max_value = 1.0
	b.step = 0.001
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_theme_stylebox_override("background", Estilo.caixa(Color("5b4632"), 7, 0))
	b.add_theme_stylebox_override("fill", Estilo.caixa(cor, 7, 0))


func _centro(c: Control, y: float) -> void:
	c.set_anchors_preset(Control.PRESET_CENTER)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BOTH
	c.offset_top = y
	c.offset_bottom = y
	c.offset_left = 0
	c.offset_right = 0


func _process(dt: float) -> void:
	_dinheiro.text = Dados.dinheiro(floorf(jogo.dinheiro))
	_relogio.text = Prototipo.relogio(jogo.tempo)
	if jogo.fim:
		_meta.text = "A vaca produz sozinha: %s no latão" % Prototipo.litros(floorf(jogo.tanque))
		_meta_barra.value = jogo.tanque / Prototipo.TANQUE_L
	elif not jogo.loja_aberta:
		_meta.text = "Venda 20 L de leite: %d de 20" % int(jogo.vendido)
		_meta_barra.value = jogo.vendido / Prototipo.META_LOJA
	else:
		var p := jogo.proxima()
		_meta.text = "Próxima: %s, %s" % [p.nome, Dados.dinheiro(p.preco)]
		_meta_barra.value = jogo.dinheiro / p.preco
	_carga.text = "%s de %s" % [Prototipo.litros(jogo.leite), Prototipo.litros(jogo.cabe())] + ("   +   %d %s de whey" % [jogo.potes, "pote" if jogo.potes == 1 else "potes"] if jogo.potes else "")
	_carga_barra.value = jogo.leite / jogo.cabe()
	var d := _texto_dica()
	_dica.text = d
	_dica.visible = d != "" and not jogo.parado
	_mira.visible = not jogo.parado
	_mexer.visible = jogo.alvo == "fogao" and jogo.na_panela > 0.0 and not jogo.parado
	_mexer.value = jogo.mexido
	_aviso_t -= dt
	_aviso.visible = _aviso_t > 0.0 and not jogo.parado


func _texto_dica() -> String:
	match jogo.alvo:
		"vaca":
			if jogo.tem.has("ordenhadeira"):
				return "[E] Pegar o leite do latão"
			if jogo.leite >= jogo.cabe():
				return "Cheio! Leve até a %s" % ("cozinha" if jogo.tem.has("panela") else "venda")
			return "Aperte os botões do mouse, um de cada vez: esquerdo, direito, esquerdo..." if jogo.apertadas < 14 else "Ordenhar: botões do mouse, alternando"
		"venda":
			if jogo.carregado():
				return "[E] Vender por %s" % Dados.dinheiro(jogo.leite * Prototipo.LEITE_L + jogo.potes * Prototipo.WHEY) + ("     [B] Loja" if jogo.loja_aberta else "")
			return "[E] Abrir a loja" if jogo.loja_aberta else "Traga leite para vender"
		"fogao":
			if not jogo.tem.has("panela"):
				return "O fogão está sem panela"
			if jogo.na_panela > 0.0:
				return "Segure o botão do mouse para mexer"
			if jogo.leite >= Prototipo.LITROS_POTE:
				return "[E] Pôr o leite na panela"
			return "Leve os potes para a venda" if jogo.potes else "Precisa de 10 L de leite"
	return ""


func avisar(t: String) -> void:
	_aviso.text = t
	_aviso_t = 2.6


## Número que sobe e some, no lugar onde aconteceu.
func flutuar(t: String, pos: Vector3, cor: Color, esc := 1.0) -> void:
	if jogo.robo:
		return
	var l := Malhas.texto(jogo, t, pos + Vector3(randf_range(-0.12, 0.12), 0, 0), int(64 * esc), cor)
	l.scale = Vector3.ONE * clampf(jogo.camera.global_position.distance_to(pos) / 6.0, 0.25, 1.2)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.shaded = false
	l.outline_size = 16
	l.outline_modulate = Color("3b2413")
	var w := create_tween().set_parallel()
	w.tween_property(l, "position:y", pos.y + 0.75 * esc, 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	w.tween_property(l, "modulate:a", 0.0, 0.35).set_delay(0.6)
	w.tween_property(l, "outline_modulate:a", 0.0, 0.35).set_delay(0.6)
	w.chain().tween_callback(l.queue_free)


func festa_dinheiro() -> void:
	_dinheiro.pivot_offset = _dinheiro.size / 2.0
	_dinheiro.scale = Vector2.ONE * 1.3
	create_tween().tween_property(_dinheiro, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func anunciar(titulo: String, linha: String) -> void:
	for f in _faixa.get_children():
		f.queue_free()
	Estilo.etiqueta(_faixa, titulo, 34, Estilo.VERDE)
	Estilo.etiqueta(_faixa, linha, 19, Color(0.16, 0.1, 0.06, 0.86))
	_faixa.visible = true
	_faixa.modulate.a = 1.0
	if _faixa_tween:
		_faixa_tween.kill()
	_faixa_tween = create_tween()
	_faixa_tween.tween_interval(2.6)
	_faixa_tween.tween_property(_faixa, "modulate:a", 0.0, 0.5)
	_faixa_tween.tween_callback(_faixa.hide)


# ------------------------------------------------------------------ janelas

func _abrir(qual: String, titulo: String, larg: float, pode_fechar := true) -> VBoxContainer:
	_tirar()
	_qual = qual
	jogo.parado = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_janela = Control.new()
	_janela.set_anchors_preset(Control.PRESET_FULL_RECT)
	_raiz.add_child(_janela)
	var fundo := ColorRect.new()
	fundo.color = Color(0.1, 0.06, 0.03, 0.45)
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_janela.add_child(fundo)
	var meio := CenterContainer.new()
	meio.set_anchors_preset(Control.PRESET_FULL_RECT)
	_janela.add_child(meio)
	var v: VBoxContainer = Estilo.janela(meio, titulo, "Esc", fechar)[0]
	v.custom_minimum_size.x = larg
	if not pode_fechar:
		v.get_child(0).get_child(2).visible = false
	return v


func _tirar() -> void:
	if _janela:
		_janela.queue_free()
		_janela = null
	_qual = ""


func fechar() -> void:
	_tirar()
	jogo.parado = false
	if not jogo.robo:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func esc() -> void:
	if _qual in ["loja", "pausa"]:
		fechar()
	elif _qual == "":
		pausa()


func _botao(pai: Node, t: String, cor: Color, faz: Callable, tam := 20) -> Button:
	var b := Button.new()
	b.text = t
	Estilo.botao(b, cor, tam)
	b.pressed.connect(faz)
	pai.add_child(b)
	return b


func inicio() -> void:
	var v := _abrir("inicio", "Os primeiros 15 minutos", 640, false)
	Estilo.texto(v, "Você tem uma vaca, um balde e uma venda ao lado de casa. Chegue até a primeira ordenhadeira.", 19, Estilo.TINTA, false, true)
	for l: String in ["W A S D ou setas andam, o mouse olha", "Na vaca: botões do mouse, alternando esquerdo e direito", "E vende, abre a loja e usa a cozinha", "Esc para o jogo, o relógio, e ajusta a velocidade do mouse"]:
		Estilo.texto(v, "•  " + l, 18, Estilo.TINTA_2)
	Estilo.texto(v, "As formas são simples de propósito: aqui o que se testa é o ritmo. Ainda não tem som.", 16, Estilo.CINZA, false, true)
	_botao(v, "Começar", Estilo.VERDE, fechar, 24)


func pausa() -> void:
	var v := _abrir("pausa", "Parado", 380)
	_botao(v, "Continuar", Estilo.VERDE, fechar)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	var t := Estilo.texto(h, "Mouse: %d%%" % roundi(jogo.sensibilidade * 100.0), 20, Estilo.TINTA, true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for m: Array in [["  -  ", -0.25], ["  +  ", 0.25]]:
		_botao(h, m[0], Estilo.AZUL, func() -> void:
			jogo.sensibilidade = clampf(jogo.sensibilidade + m[1], 0.25, 4.0)
			t.text = "Mouse: %d%%" % roundi(jogo.sensibilidade * 100.0))
	_botao(v, "Recomeçar do zero", Color("8a5a00"), func() -> void: get_tree().reload_current_scene())
	_botao(v, "Voltar para a fazenda", Color("b4452f"), jogo.sair)


func apresentar_loja() -> void:
	if jogo.robo:
		return
	var v := _abrir("presente", "A venda gostou do seu leite", 560, false)
	Estilo.texto(v, "Você vendeu 20 L. Tome $ 10 de presente: dá para comprar as duas primeiras melhorias agora mesmo.", 19, Estilo.TINTA, false, true)
	_botao(v, "Ver a loja", Estilo.VERDE, abrir_loja, 22)


func abrir_loja() -> void:
	if jogo.robo:
		return
	var v := _abrir("loja", "Venda", 860)
	v.add_theme_constant_override("separation", 9)
	Estilo.texto(v, "Você tem %s" % Dados.dinheiro(floorf(jogo.dinheiro)), 22, Estilo.VERDE, true)
	for c: Dictionary in Prototipo.COMPRAS:
		var tem: bool = jogo.tem.has(c.id)
		var livre := jogo.liberado(c)
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", Estilo.caixa(Estilo.CARTAO, 10, 8, Estilo.BEIRA, 2))
		p.modulate.a = 1.0 if livre and not tem else 0.55
		v.add_child(p)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		p.add_child(h)
		var n := Estilo.texto(h, c.nome, 19, Estilo.TINTA, true)
		n.custom_minimum_size.x = 230
		var diz: String = c.diz
		if not livre:
			diz = "Antes: " + ", ".join(Prototipo.COMPRAS.filter(func(x: Dictionary) -> bool: return x.id in c.pede and not jogo.tem.has(x.id)).map(func(x: Dictionary) -> String: return x.nome))
		var d := Estilo.texto(h, diz, 17, Estilo.TINTA_2)
		d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if tem:
			Estilo.texto(h, "Comprado", 18, Estilo.VERDE, true)
		else:
			var b := _botao(h, Dados.dinheiro(c.preco), Estilo.VERDE, func() -> void:
				if jogo.comprar(c.id) and _qual == "loja":
					abrir_loja(), 18)
			b.custom_minimum_size.x = 110
			b.disabled = not livre or jogo.dinheiro < c.preco
			b.add_theme_stylebox_override("disabled", Estilo.caixa(Color("c9bda6"), 10, 10))
			b.add_theme_color_override("font_disabled_color", Color("7a6e5c"))
	Estilo.texto(v, "Mais para a frente", 18, Estilo.TINTA_2, true)
	var g := HFlowContainer.new()
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	v.add_child(g)
	for f: String in Prototipo.FUTURO:
		Estilo.etiqueta(g, f, 16, Color("cfc3ab"), Color("6f6350"))


func final() -> void:
	if jogo.robo:
		return
	_tirar()
	jogo.parado = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	anunciar("A VACA PRODUZ SOZINHA!", "Você ganhou 5 diamantes")
	await get_tree().create_timer(3.2).timeout
	var v := _abrir("ingrediente", "5 diamantes: escolha o primeiro ingrediente", 760, false)
	for i: Array in Prototipo.INGREDIENTES:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		v.add_child(h)
		_botao(h, i[1], Estilo.AZUL, func() -> void:
			jogo.escolher(i[0])
			resultado(i[1]), 20).custom_minimum_size.x = 170
		Estilo.texto(h, i[2], 18, Estilo.TINTA_2)


func resultado(nome: String) -> void:
	var v := _abrir("resultado", "Fim do teste", 700, false)
	Estilo.texto(v, "Você chegou em %s. O alvo do desenho é 15:00." % Prototipo.relogio(jogo.tempo), 22, Estilo.VERDE, true)
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 34)
	v.add_child(g)
	for t: String in ["Compra", "Você", "Alvo"]:
		Estilo.texto(g, t, 16, Estilo.CINZA, true)
	for c: Dictionary in Prototipo.COMPRAS:
		var d: Array = jogo.diario.filter(func(x: Dictionary) -> bool: return x.id == c.id)
		Estilo.texto(g, c.nome, 18, Estilo.TINTA)
		Estilo.texto(g, Prototipo.relogio(d[0].t), 18, Estilo.TINTA, true)
		Estilo.texto(g, Prototipo.relogio(c.alvo * 60.0), 18, Estilo.TINTA_2)
	Estilo.texto(v, "Apertadas: %d. Viagens: %d. Andou %d m. Potes: %d. Ingrediente: %s." % [jogo.apertadas, jogo.viagens, jogo.metros, jogo.potes_feitos, nome], 17, Estilo.TINTA_2, false, true)
	Estilo.texto(v, "O resultado ficou guardado em arquivo.", 15, Estilo.CINZA)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	_botao(h, "Continuar olhando", Estilo.VERDE, fechar)
	_botao(h, "Jogar de novo", Color("8a5a00"), func() -> void: get_tree().reload_current_scene())
	_botao(h, "Voltar para a fazenda", Color("b4452f"), jogo.sair)
