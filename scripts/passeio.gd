class_name Passeio
extends Camera3D
## Mostra o prêmio de uma patente ou missão: a câmera voa até ele, e a fábrica continua. Qualquer tecla ou clique pula.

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


static func da_patente(pai: Node, n: int) -> Passeio:
	return criar(pai, ROTAS[n], Dados.PATENTES[n].premio)


## Chega ao enfeite pelo lado da fazenda.
static func do_enfeite(pai: Node, i: int) -> Passeio:
	var p: Vector3 = Enfeites.ONDE[i][0]
	var longe: float = Enfeites.ONDE[i][1]
	var lado := -Vector3(p.x, 0, p.z).normalized()
	var olho := p + Vector3(0, longe * 0.16, 0)
	return criar(pai, [p + lado * longe * 1.9 + Vector3(0, longe * 0.6, 0), p + lado * longe + Vector3(0, longe * 0.3, 0), olho], Missoes.LISTA[i].premio)


static func criar(pai: Node, rota: Array, texto: String) -> Passeio:
	var p := Passeio.new()
	p._rota = rota
	p.fov = 62
	p.far = 2200
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	pai.add_child(p)
	var c := CanvasLayer.new()
	p.add_child(c)
	var l := Label.new()
	l.text = texto + "\nQualquer tecla pula"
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
