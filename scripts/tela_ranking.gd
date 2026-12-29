class_name TelaRanking
extends ColorRect
## Tecla TAB: os 100 melhores do mundo, com a planta e as skills de cada um. Não para o relógio.

var hud: Hud
var _estado: Label
var _lista: VBoxContainer
var _titulo: Label
var _planta: Planta
var _legenda: HFlowContainer
var _skills: Label
var _meu: Label
var _escolhido := ""
var _dados := {}
var _guardados := {}       # registros já abertos
var _pedido := 0


func _init(h: Hud) -> void:
	hud = h


func _ready() -> void:
	color = Color(0.05, 0.08, 0.1, 0.45)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var c := CenterContainer.new()
	add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v: VBoxContainer = Estilo.janela(c, "RANKING MUNDIAL", "TAB", func() -> void: hud.abrir_ranking(false))[0]
	v.add_theme_constant_override("separation", 8)
	_meu = hud._rotulo(v, "", 16, Color("8a4b10"))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	v.add_child(h)
	var esq := VBoxContainer.new()
	h.add_child(esq)
	_estado = hud._rotulo(esq, "", 16, Estilo.TINTA_2)
	_estado.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_estado.custom_minimum_size.x = 390
	var s := ScrollContainer.new()
	s.custom_minimum_size = Vector2(400, 460)
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	esq.add_child(s)
	_lista = VBoxContainer.new()
	_lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lista.add_theme_constant_override("separation", 4)
	s.add_child(_lista)
	var dir := VBoxContainer.new()
	dir.custom_minimum_size.x = 700
	dir.add_theme_constant_override("separation", 8)
	h.add_child(dir)
	_titulo = hud._rotulo(dir, "", 18, Estilo.TINTA)
	_planta = Planta.new()
	_planta.custom_minimum_size = Vector2(700, 400)
	_planta.clip_contents = true
	dir.add_child(_planta)
	_legenda = HFlowContainer.new()
	_legenda.add_theme_constant_override("h_separation", 14)
	dir.add_child(_legenda)
	_skills = hud._rotulo(dir, "", 14, Estilo.TINTA_2)
	_skills.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_skills.custom_minimum_size = Vector2(700, 42)
	hud._rotulo(v, "O relógio da partida continua andando.", 13, Estilo.TINTA_2)
	visible = false


func abrir() -> void:
	_pedido += 1
	var este := _pedido
	if not Rede.ligada():
		_pintar({}, "O ranking mundial ainda não está ligado nesta versão do jogo.")
		return
	if _dados.is_empty():
		_pintar({}, "Abrindo...")
	var d := await Rede.ranking()
	if este != _pedido:
		return
	if d.is_empty():
		_pintar(_dados, "Sem internet: não consegui abrir o ranking.")
	else:
		_dados = d
		_pintar(d, "" if not d.lista.is_empty() else "Ninguém bateu a meta nesta versão ainda. O 1º lugar está livre.")


func _pintar(d: Dictionary, estado: String) -> void:
	_estado.text = estado
	_estado.visible = estado != ""
	for c in _lista.get_children():
		c.queue_free()
	var lista: Array = d.get("lista", [])
	var meu: Dictionary = d.get("meu", {})
	_meu.text = "Seu melhor tempo: " + Dados.relogio(meu.tempo / 1000.0) if not meu.is_empty() else ("" if not Rede.ligada() else "Você ainda não tem um tempo no ranking" if Rede.nome != "" else "Para entrar no ranking, escolha um nome: [ESC] e depois Ranking e dados")
	_meu.visible = _meu.text != ""
	for i in lista.size():
		var r: Dictionary = lista[i]
		var b := Button.new()
		b.custom_minimum_size.y = 36
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 16)
		b.text = "%dº   %s" % [i + 1, r.nome]
		b.set_meta("reg", r.reg)
		b.set_meta("meu", r.reg == meu.get("reg", ""))
		var t: Label = hud._rotulo(b, Dados.relogio(r.tempo / 1000.0), 16, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
		t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
		t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b.pressed.connect(func() -> void: escolher(r, i + 1))
		_lista.add_child(b)
	if lista.is_empty():
		_escolhido = ""
		_titulo.text = ""
		_skills.text = ""
		_mostrar_planta([])
	elif not lista.any(func(r: Dictionary) -> bool: return r.reg == _escolhido):
		escolher(lista[0], 1)
	_cores()


func _cores() -> void:
	for b in _lista.get_children():
		if b is Button and b.has_meta("reg"):
			var cor: Color = Estilo.VERDE if b.get_meta("reg") == _escolhido else Color("9a5b12") if b.get_meta("meu") else Color("a07a4c")
			for e: String in ["normal", "hover", "pressed"]:
				b.add_theme_stylebox_override(e, hud._fundo(cor if e == "normal" else cor.lightened(0.12), 7, 8))


func escolher(r: Dictionary, lugar: int) -> void:
	_escolhido = r.reg
	_cores()
	_titulo.text = "%dº   %s   •   %s" % [lugar, r.nome, Dados.relogio(r.tempo / 1000.0)]
	_skills.text = "Abrindo a planta..."
	_mostrar_planta([])
	if not _guardados.has(r.reg):
		var d := await Rede.registro(r.reg)
		if not d.is_empty():
			_guardados[r.reg] = d
	if _escolhido != r.reg:
		return
	if not _guardados.has(r.reg):
		_skills.text = "Não consegui abrir a planta deste tempo."
		return
	var nomes := {}
	for ramo: Array in Dados.SKILLS.values():
		for s: Dictionary in ramo:
			nomes[s.id] = s.nome
	var ordem: Array = _guardados[r.reg].skills.map(func(s: String) -> String: return nomes.get(s, s))
	_skills.text = "Skills, na ordem:  " + ("nenhuma" if ordem.is_empty() else "  >  ".join(ordem))
	_mostrar_planta(_guardados[r.reg].planta)


func _mostrar_planta(lista: Array) -> void:
	_planta.visible = not lista.is_empty()      # vazio, o quadro verde só confundia
	_planta.mostrar(lista)
	for c in _legenda.get_children():
		c.queue_free()
	var n := _planta.contagem()
	for t: String in n:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 5)
		_legenda.add_child(h)
		var q := ColorRect.new()
		q.color = Planta.CORES[t]
		q.custom_minimum_size = Vector2(12, 12)
		q.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(q)
		hud._rotulo(h, "%s %d%s" % [Dados.PECAS[t].nome, n[t], " m" if t in Dados.POR_METRO else ""], 13, Estilo.TINTA)
