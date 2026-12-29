class_name Barra
extends VBoxContainer
## A barra de ferramentas, no meio de baixo da tela: 9 lugares, e o escolhido com a moldura clara.
## Ferramenta nova: o nome dela aqui, a foto em imagens/mao e o modelo em Jogador._montar_modelos().

const FERRAMENTAS := ["Pistola de manuseio", "Chave de reparo", "Martelo de demolição"]
const LUGARES := 9
const LADO := 60.0
const NOME_S := 2.0          # quanto tempo o nome fica depois da troca

var lugares: Array[PanelContainer] = []
var nome: Label
var _agora := 0
var _nome_t := 0.0
var _vazio := _moldura(Color("8b8b8b", 0.75), 3)
var _escolhido := _moldura(Color.WHITE, 5)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_END
	add_theme_constant_override("separation", 8)
	nome = Estilo.texto(self, "", 19, Color.WHITE, true)
	nome.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nome.add_theme_constant_override("outline_size", 8)
	nome.add_theme_color_override("font_outline_color", Color("142b38"))
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 0)
	add_child(h)
	for i in LUGARES:
		var p := PanelContainer.new()
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.custom_minimum_size = Vector2(LADO, LADO)
		p.add_theme_stylebox_override("panel", _vazio)
		h.add_child(p)
		lugares.append(p)
		if i >= FERRAMENTAS.size():
			continue
		var foto := TextureRect.new()
		foto.texture = load("res://imagens/mao/%d.png" % (i + 1))
		foto.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		foto.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		foto.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(foto)
		var n := Estilo.texto(p, str(i + 1), 13, Color.WHITE, true)
		n.add_theme_constant_override("outline_size", 5)
		n.add_theme_color_override("font_outline_color", Color("142b38"))
		n.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		n.size_flags_vertical = Control.SIZE_SHRINK_BEGIN


static func _moldura(cor: Color, grossa: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.05, 0.08, 0.1, 0.55)
	s.set_border_width_all(grossa)
	s.border_color = cor
	s.set_corner_radius_all(3)
	s.set_content_margin_all(5)
	return s


func pintar(ferramenta: int, dt: float) -> void:
	_nome_t -= dt
	if ferramenta != _agora:
		if _agora > 0:
			lugares[_agora - 1].add_theme_stylebox_override("panel", _vazio)
		lugares[ferramenta - 1].add_theme_stylebox_override("panel", _escolhido)
		_agora = ferramenta
		nome.text = FERRAMENTAS[ferramenta - 1]
		_nome_t = NOME_S
	nome.modulate.a = clampf(_nome_t * 2.0, 0.0, 1.0)
