class_name Passeio
extends Camera3D
## Mostra o prêmio da patente nova: a câmera voa até ele com o jogo parado. Qualquer tecla ou clique pula.

signal acabou

const DURA := 7.0
## De onde a câmera sai, onde ela chega e para onde olha.
const ROTAS := [
	[],
	[Vector3(24, 9, 6), Vector3(39, 3.4, -4), Vector3(50, 2.2, -9)],
	[Vector3(-8, 14, -34), Vector3(-34, 6.5, -58), Vector3(-46, 5, -88)],
	[Vector3(60, 24, -30), Vector3(17, 9, -52), Vector3(-6, 5.5, -92)],
]

var _t := 0.0
var _rota: Array


static func criar(pai: Node, n: int) -> Passeio:
	var p := Passeio.new()
	p._rota = ROTAS[n]
	p.fov = 62
	p.far = 2200
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	pai.add_child(p)
	var c := CanvasLayer.new()
	p.add_child(c)
	var l := Label.new()
	l.text = "%s\nQualquer tecla pula" % Dados.PATENTES[n].premio
	l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_top = -110
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 24)
	l.add_theme_constant_override("outline_size", 10)
	l.add_theme_color_override("font_outline_color", Color("142b38"))
	c.add_child(l)
	p.look_at_from_position(p._rota[0], p._rota[2])
	p.make_current()
	return p


func _process(dt: float) -> void:
	_t += dt
	var k := smoothstep(0.0, 1.0, minf(1.0, _t / (DURA - 1.5)))
	look_at_from_position((_rota[0] as Vector3).lerp(_rota[1], k), _rota[2])
	if _t >= DURA:
		set_process(false)
		acabou.emit()
