extends Control
## A cara do lançador: a foto da fazenda, as novidades e a faixa de leite com o botão grande. O que cada botão faz está em lancador.gd.
## Sem class_name: um lançador instalado antes abre este por cima do dele e não conhece os nomes novos.

const TAMANHO := Vector2i(1180, 680)
const COURO := Color("2a1c17")
const PASTO := Color("2f7a25")
const BRINCO := Color("ffc93c")
const CINZA := Color("66544c")
const TELHA := Color("b3382c")
const AZUL := Color("2f86c9")
const CLARO := Color("f1ece8")
const MESES := ["janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro"]
const FAIXA := 136.0       # a altura do leite, sem as ondas

var _cartaz: Font = load("res://bowlby-one-latin-400-normal.woff2")
var _texto: Font = load("res://instrument-sans-latin-400-normal.woff2")
var _forte: Font = load("res://instrument-sans-latin-700-normal.woff2")

var _fundo: Control        # tudo que fica atrás das janelas
var _lista: VBoxContainer
var _tudo_no_site: Button
var _luz: Panel            # a bolinha da situação do servidor
var _situacao: Label
var _quem: Button
var _seta: Texture2D
var _engrenagem: Button
var _leite: Control
var _estado: Label
var _detalhe: Label
var _barra: ProgressBar
var _linha_barra: HBoxContainer
var _pausar: Button
var _linha_cupom: HBoxContainer
var _campo: LineEdit
var _usar: Button
var _jogar: Button

var _menu: Control         # o menu da conta
var _minha: Button
var _sair_conta: Button

var _conta: Control        # a janela de entrar
var _c_usuario: LineEdit
var _c_senha: LineEdit
var _c_mostrar: Button
var _c_erro: Label
var _c_ir: Button
var _c_criar: Button
var _c_esqueci: Button
var _c_volta: Button

var _ajustes: Control      # a janela de configurações
var _reparar_b: Button
var _fechar_ao_jogar: CheckBox
var _pasta: Button
var _copiar: Button
var _ajuda: Button
var _atalho: Button
var _linha_atalho: Control
var _linha_sair: Control
var _sair: Button
var _versoes: Label

var _certeza: Control      # a janela de desinstalar
var _tudo: CheckBox
var _sim: Button
var _nao: Button

var _onda := 0.0           # anda só durante o download


func _montar() -> void:
	RenderingServer.set_default_clear_color(Color("7f9bbd"))
	set_anchors_preset(PRESET_FULL_RECT)
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_fundo = Control.new()
	_encher(_fundo)
	add_child(_fundo)
	var foto := TextureRect.new()
	foto.texture = load("res://capa.webp")
	foto.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	foto.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	foto.mouse_filter = MOUSE_FILTER_IGNORE
	_encher(foto)
	_fundo.add_child(foto)
	_montar_nome()
	_montar_noticias()
	_montar_alto()
	_montar_leite()
	_montar_menu()
	_montar_conta()
	_montar_ajustes()
	_montar_certeza()


## Do tamanho certo para a tela: igual em um monitor comum, maior em um de 4K e inteira em um notebook pequeno.
func _arrumar_janela() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var w := get_window()
	w.content_scale_size = TAMANHO
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	w.unresizable = false
	var livre := Vector2(DisplayServer.screen_get_usable_rect(w.current_screen).size)
	var f := clampf(minf(livre.x / 1920.0, livre.y / 1000.0), 1.0, 3.0)
	f = minf(f, minf(livre.x * 0.96 / TAMANHO.x, livre.y * 0.92 / TAMANHO.y))
	if f <= 0.0:
		return
	w.size = Vector2i(Vector2(TAMANHO) * f)
	w.move_to_center()
	await get_tree().process_frame      # antes disso, há sistemas que abrem do tamanho mínimo
	w.min_size = Vector2i(Vector2(TAMANHO) * f * 0.8)


# ------------------------------------------------------------------ a tela principal

func _montar_nome() -> void:
	var t := _rotulo("Whey to a\nMillion", 54, _cartaz, Color.WHITE)
	t.add_theme_constant_override("line_spacing", -24)
	t.add_theme_constant_override("outline_size", 14)
	t.add_theme_color_override("font_outline_color", COURO)
	t.position = Vector2(40, 14)
	_fundo.add_child(t)


func _montar_noticias() -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _caixa(Color.WHITE, 16, 0, 24))
	p.anchor_bottom = 1.0
	p.offset_left = 40
	p.offset_right = 490
	p.offset_top = 176
	p.offset_bottom = -FAIXA - 38
	_fundo.add_child(p)
	var v := _pilha(12)
	p.add_child(v)
	var rolo := ScrollContainer.new()
	rolo.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rolo.size_flags_vertical = SIZE_EXPAND_FILL
	var barra := rolo.get_v_scroll_bar()
	barra.add_theme_stylebox_override("scroll", _caixa(CLARO, 4, 0, 4))
	for e: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
		barra.add_theme_stylebox_override(e, _caixa(Color("b9aca4") if e == "grabber" else CINZA, 4, 0, 4))
	v.add_child(rolo)
	_lista = _pilha(8)
	_lista.size_flags_horizontal = SIZE_EXPAND_FILL
	var folga := MarginContainer.new()
	folga.add_theme_constant_override("margin_right", 14)
	folga.size_flags_horizontal = SIZE_EXPAND_FILL
	folga.add_child(_lista)
	rolo.add_child(folga)
	_lista.add_child(_rotulo("Novidades", 21, _cartaz, COURO))
	_lista.add_child(_rotulo("Elas aparecem aqui quando o site responder.", 16, _texto, CINZA, true))
	_tudo_no_site = _novo_link("Ver todas as novidades no site")
	v.add_child(_tudo_no_site)


func _montar_alto() -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.anchor_left = 1.0
	h.anchor_right = 1.0
	h.offset_right = -40
	h.offset_top = 26
	h.grow_horizontal = GROW_DIRECTION_BEGIN
	_fundo.add_child(h)
	var s := PanelContainer.new()
	s.add_theme_stylebox_override("panel", _caixa(Color.WHITE, 10, 0, 14))
	s.custom_minimum_size.y = 44
	h.add_child(s)
	var hs := HBoxContainer.new()
	hs.add_theme_constant_override("separation", 9)
	s.add_child(hs)
	_luz = Panel.new()
	_luz.custom_minimum_size = Vector2(12, 12)
	_luz.size_flags_vertical = SIZE_SHRINK_CENTER
	hs.add_child(_luz)
	_situacao = _rotulo("", 16, _texto, COURO)
	_situacao.size_flags_vertical = SIZE_SHRINK_CENTER
	hs.add_child(_situacao)
	_mostrar_situacao("Procurando o servidor", Color("b9aca4"))
	_quem = _novo_botao("", 16, Color.WHITE, COURO, 0)
	_quem.custom_minimum_size.y = 44
	_seta = _desenho('<path d="M5 9l7 7 7-7" fill="none" stroke="#2a1c17" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/>')
	_quem.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(_quem)
	_engrenagem = _novo_botao("", 16, Color.WHITE, COURO, 0)
	_engrenagem.custom_minimum_size = Vector2(48, 44)
	_engrenagem.tooltip_text = "Configurações"
	_engrenagem.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var dentes := ""
	for i in 8:
		dentes += '<rect x="10" y="1" width="4" height="6" rx="1" transform="rotate(%d 12 12)"/>' % (i * 45)
	_engrenagem.icon = _desenho('<g fill="#2a1c17">%s</g><circle cx="12" cy="12" r="5.6" fill="none" stroke="#2a1c17" stroke-width="4"/>' % dentes)
	h.add_child(_engrenagem)


func _montar_leite() -> void:
	_leite = Control.new()
	_leite.anchor_top = 1.0
	_leite.anchor_right = 1.0
	_leite.anchor_bottom = 1.0
	_leite.offset_top = -FAIXA
	_leite.draw.connect(_pintar_leite)
	_fundo.add_child(_leite)
	var m := MarginContainer.new()
	_encher(m)
	for l: Array in [["left", 40], ["right", 40], ["top", 18], ["bottom", 24]]:
		m.add_theme_constant_override("margin_" + l[0], l[1])
	_leite.add_child(m)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 40)
	m.add_child(h)
	var v := _pilha(6)
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	_estado = _rotulo("", 18, _forte, COURO, true)
	v.add_child(_estado)
	_detalhe = _rotulo("", 16, _texto, CINZA, true)
	v.add_child(_detalhe)
	_linha_barra = HBoxContainer.new()
	_linha_barra.add_theme_constant_override("separation", 16)
	v.add_child(_linha_barra)
	_barra = ProgressBar.new()
	_barra.show_percentage = false
	_barra.custom_minimum_size.y = 14
	_barra.size_flags_horizontal = SIZE_EXPAND_FILL
	_barra.size_flags_vertical = SIZE_SHRINK_CENTER
	_barra.add_theme_stylebox_override("background", _caixa(Color("e3dcd6"), 7))
	_barra.add_theme_stylebox_override("fill", _caixa(PASTO, 7))
	_linha_barra.add_child(_barra)
	_pausar = _novo_botao("Pausar", 16, CLARO, COURO, 0)
	_pausar.custom_minimum_size = Vector2(104, 36)
	_linha_barra.add_child(_pausar)
	_linha_barra.visible = false
	_linha_cupom = HBoxContainer.new()
	_linha_cupom.add_theme_constant_override("separation", 10)
	v.add_child(_linha_cupom)
	_campo = _novo_campo("ABCD-2345-EFGH-6789", 40)
	_campo.custom_minimum_size = Vector2(320, 44)
	_linha_cupom.add_child(_campo)
	_usar = _novo_botao("Usar cupom", 17, BRINCO, COURO, 0)
	_usar.custom_minimum_size.y = 44
	_linha_cupom.add_child(_usar)
	_linha_cupom.visible = false
	_jogar = _novo_botao("Jogar", 27, PASTO, Color.WHITE, 6, _cartaz)
	_jogar.custom_minimum_size = Vector2(290, 74)
	_jogar.size_flags_vertical = SIZE_SHRINK_CENTER
	h.add_child(_jogar)


## A faixa branca é leite: a borda de cima ondula e só se mexe enquanto o jogo baixa.
func _pintar_leite() -> void:
	var l := _leite.size.x
	var p := PackedVector2Array([Vector2(l, FAIXA + 2), Vector2(0, FAIXA + 2)])
	var x := 0.0
	while x < l + 10.0:
		p.append(Vector2(minf(x, l), -8.0 + 9.0 * sin(x / 148.0 + 0.9 + _onda) + 4.0 * sin(x / 57.0 - _onda * 1.7)))
		x += 10.0
	_leite.draw_colored_polygon(p, Color.WHITE)
	_leite.draw_polyline(p.slice(2), Color.WHITE, 2.0, true)      # a borda lisa


# ------------------------------------------------------------------ as janelas por cima

func _montar_menu() -> void:
	_menu = Control.new()
	_encher(_menu)
	_menu.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			_mostrar(_menu, false))
	_menu.visible = false
	add_child(_menu)
	var p := PanelContainer.new()
	var c := _caixa(Color.WHITE, 12, 0, 10)
	c.set_border_width_all(2)
	c.border_color = Color("d8cec7")
	p.add_theme_stylebox_override("panel", c)
	p.anchor_left = 1.0
	p.anchor_right = 1.0
	p.offset_right = -40
	p.offset_top = 78
	p.grow_horizontal = GROW_DIRECTION_BEGIN
	_menu.add_child(p)
	var v := _pilha(4)
	p.add_child(v)
	_minha = _novo_botao("Minha conta no site", 16, Color.WHITE, COURO, 0)
	_sair_conta = _novo_botao("Sair da conta", 16, Color.WHITE, COURO, 0)
	for b: Button in [_minha, _sair_conta]:
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(230, 42)
		v.add_child(b)


func _montar_conta() -> void:
	var v := _nova_janela(470)
	_conta = v.get_meta("janela")
	v.add_child(_rotulo("Entrar na sua conta", 27, _cartaz, COURO))
	v.add_child(_rotulo("Use o usuário e a senha que você criou no site.", 16, _texto, CINZA, true))
	v.add_child(_rotulo("Nome de usuário", 16, _forte, COURO))
	_c_usuario = _novo_campo("", 20)
	v.add_child(_c_usuario)
	v.add_child(_rotulo("Senha", 16, _forte, COURO))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	_c_senha = _novo_campo("", 100)
	_c_senha.secret = true
	_c_senha.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(_c_senha)
	_c_mostrar = _novo_botao("Mostrar", 16, CLARO, COURO, 0)
	_c_mostrar.custom_minimum_size.x = 104
	_c_mostrar.pressed.connect(func() -> void: _esconder_senha(not _c_senha.secret))
	h.add_child(_c_mostrar)
	_c_erro = _rotulo("", 16, _forte, TELHA, true)
	_c_erro.custom_minimum_size.y = 22
	v.add_child(_c_erro)
	_c_ir = _novo_botao("Entrar", 20, PASTO, Color.WHITE, 5)
	_c_ir.custom_minimum_size.y = 56
	v.add_child(_c_ir)
	var links := HBoxContainer.new()
	v.add_child(links)
	_c_criar = _novo_link("Criar conta")
	_c_esqueci = _novo_link("Esqueci a senha")
	_c_volta = _novo_link("Fechar")
	links.add_child(_c_criar)
	links.add_child(_vao())
	links.add_child(_c_esqueci)
	links.add_child(_vao())
	links.add_child(_c_volta)


func _esconder_senha(sim: bool) -> void:
	_c_senha.secret = sim
	_c_mostrar.text = "Mostrar" if sim else "Esconder"


func _montar_ajustes() -> void:
	var v := _nova_janela(620)
	_ajustes = v.get_meta("janela")
	v.add_child(_rotulo("Configurações", 27, _cartaz, COURO))
	_reparar_b = _novo_botao("Reparar", 16, BRINCO, COURO, 0)
	_linha(v, "Reparar o jogo", "Confere os arquivos e baixa de novo só o que estiver estragado. A sua fazenda não muda.", _reparar_b)
	_fechar_ao_jogar = _nova_caixinha("Fechar o lançador quando o jogo abrir")
	v.add_child(_fechar_ao_jogar)
	_pasta = _novo_botao("Abrir pasta", 16, CLARO, COURO, 0)
	_linha(v, "Arquivos do jogo", "Mostra a pasta em que o jogo está instalado.", _pasta)
	_copiar = _novo_botao("Copiar resumo", 16, CLARO, COURO, 0)
	_linha(v, "Algo deu errado?", "Copia as versões e os últimos avisos, para você mandar no pedido de ajuda. A senha não vai junto.", _copiar)
	_atalho = _novo_botao("Criar atalho", 16, CLARO, COURO, 0)
	_linha_atalho = _linha(v, "Atalho", "Põe o jogo no menu do sistema.", _atalho)
	_sair = _novo_botao("Desinstalar", 16, Color("f8e4e1"), TELHA, 0)
	_linha_sair = _linha(v, "Desinstalar", "Tira o jogo deste computador.", _sair)
	var pe := HBoxContainer.new()
	pe.add_theme_constant_override("separation", 14)
	v.add_child(pe)
	_versoes = _rotulo("", 15, _texto, CINZA)
	_versoes.size_flags_horizontal = SIZE_EXPAND_FILL
	pe.add_child(_versoes)
	_ajuda = _novo_link("Ajuda no site")
	pe.add_child(_ajuda)
	var fechar := _novo_botao("Fechar", 17, PASTO, Color.WHITE, 0)
	fechar.custom_minimum_size = Vector2(110, 44)
	fechar.pressed.connect(func() -> void: _mostrar(_ajustes, false))
	pe.add_child(fechar)


func _montar_certeza() -> void:
	var v := _nova_janela(560)
	_certeza = v.get_meta("janela")
	v.add_child(_rotulo("Desinstalar o jogo?", 27, _cartaz, COURO))
	v.add_child(_rotulo("O jogo sai deste computador. A compra continua sua: com a mesma conta, você instala de novo quando quiser.", 17, _texto, COURO, true))
	_tudo = _nova_caixinha("Apagar também as partidas e a conta deste computador")
	v.add_child(_tudo)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(h)
	_nao = _novo_botao("Voltar", 18, CLARO, COURO, 0)
	_sim = _novo_botao("Desinstalar", 18, TELHA, Color.WHITE, 0)
	for b: Button in [_nao, _sim]:
		b.custom_minimum_size = Vector2(150, 50)
		h.add_child(b)
	_nao.pressed.connect(func() -> void: _mostrar(_certeza, false))


## Uma janela branca no meio, com o fundo escurecido. Devolve a pilha onde entram as coisas.
func _nova_janela(largura: float) -> VBoxContainer:
	var f := ColorRect.new()
	f.color = Color(COURO, 0.62)
	_encher(f)
	f.visible = false
	add_child(f)
	var c := CenterContainer.new()
	_encher(c)
	f.add_child(c)
	var p := PanelContainer.new()
	p.custom_minimum_size.x = largura
	p.add_theme_stylebox_override("panel", _caixa(Color.WHITE, 18, 0, 32))
	c.add_child(p)
	var v := _pilha(12)
	v.set_meta("janela", f)
	p.add_child(v)
	return v


## Com uma janela aberta, o teclado não passeia pelo que está atrás dela.
func _mostrar(janela: Control, sim: bool) -> void:
	janela.visible = sim
	var aberta := _aberta()
	_fundo.focus_behavior_recursive = FOCUS_BEHAVIOR_DISABLED if aberta else FOCUS_BEHAVIOR_ENABLED
	if not aberta and not _jogar.disabled:
		_jogar.grab_focus()


func _aberta() -> Control:
	for j: Control in [_certeza, _ajustes, _conta, _menu]:
		if j.visible:
			return j
	return null


func _input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel") and _aberta():
		_mostrar(_aberta(), false)
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ mostrar

func _diz(t: String, mais := "") -> void:
	_estado.text = t
	_detalhe.text = mais
	_detalhe.visible = mais != ""


func _botao(t: String, pode := true) -> void:
	_jogar.text = t
	_jogar.disabled = not pode
	if not pode:
		_jogar.release_focus()
	elif not _aberta():
		_jogar.grab_focus()


func _mostrar_situacao(t: String, cor: Color) -> void:
	_situacao.text = t
	_luz.add_theme_stylebox_override("panel", _caixa(cor, 6))


## Cada versão com a data e tudo o que mudou, da mais nova para a mais velha.
func _mostrar_noticias(n: Array) -> void:
	for c in _lista.get_children():
		c.queue_free()
	for v: Variant in n:
		if not v is Dictionary:
			continue
		if v != n[0]:
			var vao := Control.new()
			vao.custom_minimum_size.y = 10
			_lista.add_child(vao)
		_lista.add_child(_rotulo("O que mudou na " + str(v.get("versao", "")), 21 if v == n[0] else 17, _cartaz, COURO))
		var data := _por_extenso(str(v.get("data", "")))
		if data != "":
			_lista.add_child(_rotulo(data, 15, _texto, CINZA))
		for i: Variant in v.get("itens", []):
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 8)
			var ponto := _rotulo("•", 16, _forte, PASTO)
			ponto.size_flags_vertical = SIZE_SHRINK_BEGIN
			h.add_child(ponto)
			var r := _rotulo(str(i), 16, _texto, COURO, true)
			r.size_flags_horizontal = SIZE_EXPAND_FILL
			h.add_child(r)
			_lista.add_child(h)


func _por_extenso(data: String) -> String:
	var p := data.split("-")
	return "%d de %s de %s" % [int(p[2]), MESES[int(p[1]) - 1], p[0]] if p.size() == 3 and int(p[1]) in range(1, 13) else ""


# ------------------------------------------------------------------ peças

func _encher(c: Control) -> void:
	c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)


func _pilha(vao: int) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", vao)
	return v


func _vao() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = SIZE_EXPAND_FILL
	return c


func _linha(v: Control, titulo: String, texto: String, b: Button) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	v.add_child(h)
	var t := _pilha(0)
	t.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(t)
	t.add_child(_rotulo(titulo, 17, _forte, COURO))
	t.add_child(_rotulo(texto, 15, _texto, CINZA, true))
	b.custom_minimum_size = Vector2(146, 44)
	b.size_flags_vertical = SIZE_SHRINK_CENTER
	h.add_child(b)
	return h


func _rotulo(t: String, tam: int, fonte: Font, cor: Color, quebra := false) -> Label:
	var r := Label.new()
	r.text = t
	r.add_theme_font_override("font", fonte)
	r.add_theme_font_size_override("font_size", tam)
	r.add_theme_color_override("font_color", cor)
	if quebra:
		r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return r


func _caixa(cor: Color, raio: int, pe := 0, margem := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = cor
	s.set_corner_radius_all(raio)
	s.border_color = cor.darkened(0.3)
	s.border_width_bottom = pe
	if margem:
		s.set_content_margin_all(margem)
	return s


func _novo_botao(t: String, tam: int, cor: Color, letra: Color, pe: int, fonte: Font = null) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_override("font", fonte if fonte else _forte)
	b.add_theme_font_size_override("font_size", tam)
	b.add_theme_constant_override("h_separation", 8)
	for e: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(e, letra)
	b.add_theme_color_override("font_disabled_color", Color(letra, 0.8))
	var passar := cor.lightened(0.1) if cor.get_luminance() < 0.5 else cor.darkened(0.07)
	for e: Array in [["normal", cor], ["hover", passar], ["pressed", cor.darkened(0.13)], ["disabled", cor.lerp(Color.GRAY, 0.35)]]:
		var c := _caixa(e[1], 10, mini(pe, 1) if e[0] == "pressed" else pe)
		c.content_margin_left = 16
		c.content_margin_right = 16
		b.add_theme_stylebox_override(e[0], c)
	b.add_theme_stylebox_override("focus", _foco())
	return b


func _novo_link(t: String) -> Button:
	var b := _novo_botao(t, 16, Color.WHITE, PASTO, 0)
	for e: String in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(e, _caixa(CLARO if e in ["hover", "pressed"] else Color(1, 1, 1, 0), 8))
		b.get_theme_stylebox(e).set_expand_margin_all(6)
		b.get_theme_stylebox(e).content_margin_bottom = 4
		b.get_theme_stylebox(e).content_margin_top = 4
	b.size_flags_horizontal = SIZE_SHRINK_BEGIN
	return b


func _foco() -> StyleBoxFlat:
	var f := _caixa(Color(1, 1, 1, 0), 13)
	f.set_border_width_all(3)
	f.border_color = AZUL
	f.set_expand_margin_all(4)
	return f


func _novo_campo(exemplo: String, letras: int) -> LineEdit:
	var l := LineEdit.new()
	l.placeholder_text = exemplo
	l.max_length = letras
	l.custom_minimum_size.y = 50
	l.add_theme_font_override("font", _forte)
	l.add_theme_font_size_override("font_size", 18)
	for e: String in ["font_color", "caret_color"]:
		l.add_theme_color_override(e, COURO)
	l.add_theme_color_override("font_placeholder_color", Color(CINZA, 0.7))
	for e: String in ["normal", "focus"]:
		var c := _caixa(Color.WHITE, 10)
		c.set_border_width_all(3 if e == "focus" else 2)
		c.border_color = AZUL if e == "focus" else CINZA
		c.content_margin_left = 14
		c.content_margin_right = 14
		l.add_theme_stylebox_override(e, c)
	return l


func _nova_caixinha(t: String) -> CheckBox:
	var b := CheckBox.new()
	b.text = t
	b.add_theme_font_override("font", _forte)
	b.add_theme_font_size_override("font_size", 17)
	for e: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(e, COURO)
	b.add_theme_constant_override("h_separation", 12)
	b.add_theme_stylebox_override("focus", _foco())
	for e: String in ["unchecked", "checked"]:
		b.add_theme_icon_override(e, _desenho('<rect x="2" y="2" width="20" height="20" rx="5" fill="%s" stroke="%s" stroke-width="2.4"/>%s' % (["#2f7a25", "#2f7a25", '<path d="M7 12l4 4 7-8" fill="none" stroke="#fff" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/>'] if e == "checked" else ["#fff", "#66544c", ""])))
	return b


## Um desenho de 24 por 24, com o dobro dos pontos para telas grandes.
func _desenho(miolo: String) -> Texture2D:
	var i := Image.new()
	i.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">%s</svg>' % miolo, 3.0)
	i.generate_mipmaps()
	var t := ImageTexture.create_from_image(i)
	t.set_size_override(Vector2i(24, 24))
	return t
