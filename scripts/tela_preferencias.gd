class_name TelaPreferencias
extends ColorRect
## A imagem e os sons. Valem na hora, e a fazenda já abre com eles.

var ini: Inicio
var _qualidade := OptionButton.new()
var _limite := OptionButton.new()
var _cheia := Button.new()
var _sons := HSlider.new()


func _init(i: Inicio) -> void:
	ini = i


func _ready() -> void:
	color = Inicio.NAVY
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var c := CenterContainer.new()
	add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v: VBoxContainer = Estilo.janela(c, "PREFERÊNCIAS", "ESC", fechar)[0]
	var g := GridContainer.new()
	g.columns = 2
	g.custom_minimum_size.x = 560
	g.add_theme_constant_override("h_separation", 24)
	g.add_theme_constant_override("v_separation", 14)
	v.add_child(g)
	for n: String in Qualidade.NOMES:
		_qualidade.add_item(n)
	for n: int in Qualidade.LIMITES:
		_limite.add_item("Até %d" % n if n else "Sem limite")
	for x: Array in [["Qualidade da imagem", _qualidade], ["Imagens por segundo", _limite], ["Tela", _cheia], ["Sons do jogo", _sons]]:
		var t := Estilo.texto(g, x[0], 18, Estilo.TINTA, true)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		x[1].custom_minimum_size = Vector2(280, 44)
		if x[1] is Button:
			Estilo.botao(x[1], Color("a07a4c"), 16)
		g.add_child(x[1])
	_sons.max_value = 1.0
	_sons.step = 0.05
	_sons.focus_mode = Control.FOCUS_NONE
	_sons.add_theme_stylebox_override("slider", Estilo.caixa(Estilo.BEIRA, 5, 5))
	for e: String in ["grabber_area", "grabber_area_highlight"]:
		_sons.add_theme_stylebox_override(e, Estilo.caixa(Estilo.VERDE, 5, 5))
	Estilo.texto(v, "A qualidade Baixa é a mais leve: serve para computador sem placa de vídeo.", 15, Estilo.TINTA_2, false, true)
	_qualidade.item_selected.connect(func(i: int) -> void:
		Rede.qualidade = i
		Rede.gravar())
	_limite.item_selected.connect(func(i: int) -> void:
		Rede.limite_fps = Qualidade.LIMITES[i]
		Rede.gravar()
		Qualidade.aplicar_tela())
	_cheia.pressed.connect(func() -> void: Qualidade.definir_tela_cheia(not Rede.tela_cheia))
	_sons.value_changed.connect(func(x: float) -> void: Rede.volume_sons = x)
	_sons.drag_ended.connect(func(_m: bool) -> void:
		Rede.gravar()
		Som.tela("comprar"))
	Rede.mudou.connect(pintar)
	visible = false


func abrir() -> void:
	pintar()
	visible = true


func fechar() -> void:
	visible = false


func pintar() -> void:
	_qualidade.select(Rede.qualidade)
	_limite.select(Qualidade.LIMITES.find(Rede.limite_fps))
	_cheia.text = "Sair da tela cheia (F11)" if Rede.tela_cheia else "Tela cheia (F11)"
	_sons.set_value_no_signal(Rede.volume_sons)
