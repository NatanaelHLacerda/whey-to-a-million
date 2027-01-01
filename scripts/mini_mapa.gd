class_name MiniMapa
extends Control
## O mini mapa redondo do canto de baixo, à direita. O jogador fica parado no centro, com a seta para cima, e o mapa
## gira em volta dele. O N corre pela borda e mostra o norte: o lado da casa, -Z. Quem usa diz o que aparece.

const RAIO := 92.0
const ALCANCE := 34.0      # metros do centro até a borda
const ESCALA := RAIO / ALCANCE
const MARGEM := 20.0
const BEIRA := RAIO - 25.0      # até onde vão as marcas presas: não encostam no N
const GRAMA := Color("5f7f3a")
const PATIO := Color("7fa653")      # o gramado de dentro da cerca
const TERRA := Color("dcc096")
const MILHO := Color("b9a03c")
const CERCA := Color("f3e6c8")
const PRACA := Color("a9a294")
const TELHADO := Color("9c4a34")
const ESCURO := Color("1d2a30")
const CORES := {"cercado": Color("d9c08a"), "alimentador": Color("b98a4a"), "esteira": Color("4b565c"), "rapida": Color("35596b"),
	"tubo": Color("e8eef0"), "cruzamento": Color("e8eef0"), "vaga": Color("bfa67c")}
const MAQUINA := Color("2f8f94")

var quem: Node3D                       # o centro do mapa
var patente: Callable                  # -> int: qual casa está na cerca
var pecas := func() -> Array: return []       # -> [[Rect2 em metros, Color]]
## -> [{pos: Vector3, icone: String, cor: Color, preso: bool}]. Preso: fora do alcance, fica na borda e diz para que lado ir.
var marcas := func() -> Array: return []
var alvo := func() -> Vector3: return Vector3.ZERO      # o objetivo de agora, em amarelo. Zero: nenhum

var _disco := Control.new()      # recorta tudo no círculo
var _chao := Node2D.new()        # gira sem ser redesenhado
var _cima := Control.new()       # a borda e o jogador: pintados uma vez só
var _anel := Node2D.new()        # o objetivo, que pulsa: o único pintado a cada imagem
var _n := Node2D.new()
var _icones := Node2D.new()
var _feitos := {}                # [icone, cor] -> os desenhos prontos, que só mudam de lugar
var _pincel: CanvasItem          # onde _icone e _letra pintam
var _refaz := 0.0


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2.ONE * RAIO * 2.0
	_disco.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	_disco.draw.connect(func() -> void: _disco.draw_circle(_meio(), RAIO, GRAMA, true, -1.0, true))
	_chao.draw.connect(_pintar_chao)
	_cima.draw.connect(_pintar_cima)
	_anel.draw.connect(_pintar_anel)
	_n.draw.connect(func() -> void:
		_n.draw_circle(Vector2.ZERO, 12.0, ESCURO, true, -1.0, true)
		_pincel = _n
		_letra(Vector2.ZERO, "N", 17, Color.WHITE))
	add_child(_disco)
	_disco.add_child(_chao)
	var borda := Control.new()
	borda.draw.connect(func() -> void:
		borda.draw_arc(_meio(), RAIO, 0, TAU, 72, ESCURO, 7.0, true)
		borda.draw_arc(_meio(), RAIO - 3.5, 0, TAU, 72, Color(1, 1, 1, 0.35), 1.0, true))
	add_child(borda)
	add_child(_icones)
	add_child(_anel)
	add_child(_cima)
	add_child(_n)
	for c: Control in [_disco, borda, _cima]:
		c.mouse_filter = MOUSE_FILTER_IGNORE
		c.set_anchors_preset(PRESET_FULL_RECT)


func _ready() -> void:
	set_anchors_preset(PRESET_BOTTOM_RIGHT)
	offset_left = -MARGEM - RAIO * 2.0
	offset_top = offset_left
	offset_right = -MARGEM
	offset_bottom = -MARGEM


func _process(dt: float) -> void:
	if not is_visible_in_tree() or not is_instance_valid(quem):
		return
	_chao.transform = Transform2D(rumo(), _meio()) * Transform2D(0.0, Vector2.ONE * ESCALA, 0.0, -_no_plano(quem.global_position) * ESCALA)
	_refaz -= dt
	if _refaz <= 0.0:      # a fazenda muda pouco: duas vezes por segundo basta
		_refaz = 0.5
		_chao.queue_redraw()
	_por_icones()
	_n.position = _meio() + norte()
	_anel.visible = alvo.call() != Vector3.ZERO
	if _anel.visible:
		_anel.queue_redraw()


## Quanto o mapa está girado: o que está na frente do jogador fica para cima.
func rumo() -> float:
	return quem.global_rotation.y


## Onde um lugar do mundo cai no mapa, a partir do centro, em pontos da tela.
func no_mapa(p: Vector3) -> Vector2:
	return ((_no_plano(p) - _no_plano(quem.global_position)) * ESCALA).rotated(rumo())


## Onde fica o N, a partir do centro.
func norte() -> Vector2:
	return Vector2.UP.rotated(rumo()) * RAIO


static func _no_plano(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


func _meio() -> Vector2:
	return Vector2.ONE * RAIO


func _pintar_chao() -> void:
	var c := Paisagem.CERCA
	_chao.draw_rect(Rect2(-126, -43, 65, 85), MILHO)
	_chao.draw_rect(Rect2(-c, -c, c * 2.0, c * 2.0), PATIO)
	_chao.draw_rect(Rect2(-4, -11, 236, 4), TERRA)
	var qual: int = patente.call() if patente.is_valid() else 0
	var praca := _no_plano(Praca.CENTRO)
	_chao.draw_circle(praca, Praca.RAIOS[qual], PRACA)
	_chao.draw_arc(praca, Praca.RAIOS[qual], 0, TAU, 32, PRACA.lightened(0.4), 0.5)
	var cantos := PackedVector2Array()      # todas as peças em um desenho só
	var tinta := PackedColorArray()
	var ordem := PackedInt32Array()
	for p: Array in pecas.call():
		var onde: Rect2 = p[0]
		var i := cantos.size()
		cantos.append_array([onde.position, Vector2(onde.end.x, onde.position.y), onde.end, Vector2(onde.position.x, onde.end.y)])
		tinta.append_array([p[1], p[1], p[1], p[1]])
		ordem.append_array([i, i + 1, i + 2, i, i + 2, i + 3])
	if not cantos.is_empty():
		RenderingServer.canvas_item_add_triangle_array(_chao.get_canvas_item(), ordem, cantos, tinta)
	# a cerca, com o vão do portão na estrada
	_chao.draw_polyline(PackedVector2Array([Vector2(c, -14), Vector2(c, -c), Vector2(-c, -c), Vector2(-c, c), Vector2(c, c), Vector2(c, -4)]), CERCA, 0.8)
	var casa := Paisagem.casa_em(qual)
	_chao.draw_rect(casa, TELHADO)
	_chao.draw_line(Vector2(casa.position.x, casa.get_center().y), Vector2(casa.end.x, casa.get_center().y), TELHADO.lightened(0.25), 0.6)


## Cada marca é um desenho pronto, que só muda de lugar.
func _por_icones() -> void:
	var usados := {}
	var z := 0
	for i: Dictionary in [{"pos": Praca.CENTRO, "icone": "praca", "cor": Color("3f8f6a"), "preso": true}] + marcas.call():
		var p := no_mapa(i.pos)
		if p.length() > BEIRA:
			if not i.preso:
				continue
			p = p.limit_length(BEIRA)
		var k := [i.icone, i.cor]
		var prontos: Array = _feitos.get_or_add(k, [])
		var n: int = usados.get(k, 0)
		usados[k] = n + 1
		if n == prontos.size():
			var novo := Node2D.new()
			novo.draw.connect(func() -> void:
				_pincel = novo
				_icone(Vector2.ZERO, k[0], k[1]))
			_icones.add_child(novo)
			prontos.append(novo)
		var d: Node2D = prontos[n]
		d.position = _meio() + p
		d.visible = true
		if d.get_index() != z:      # quem vem depois na lista fica por cima
			_icones.move_child(d, z)
		z += 1
	for k: Array in _feitos:
		for n in range(usados.get(k, 0), _feitos[k].size()):
			_feitos[k][n].visible = false


func _pintar_anel() -> void:
	if not is_instance_valid(quem):
		return
	var pulso := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006)
	_anel.draw_arc(_meio() + no_mapa(alvo.call()).limit_length(BEIRA), 13.0 + pulso * 3.0, 0, TAU, 32, Estilo.OURO, 3.0, true)


## O jogador.
func _pintar_cima() -> void:
	var m := _meio()
	var seta := PackedVector2Array([m + Vector2(0, -11), m + Vector2(8, 9), m + Vector2(0, 4), m + Vector2(-8, 9)])
	_cima.draw_colored_polygon(seta, Color.WHITE)
	seta.append(seta[0])
	_cima.draw_polyline(seta, ESCURO, 2.0, true)


func _letra(p: Vector2, t: String, tam: int, cor: Color) -> void:
	var f := Estilo.forte()
	var l := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	_pincel.draw_string(f, p + Vector2(-l / 2.0, (f.get_ascent(tam) - f.get_descent(tam)) / 2.0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, cor)


## Um desenho dentro de um disco. Quem é gente é só um ponto, com a cor de quem é.
func _icone(p: Vector2, qual: String, cor: Color) -> void:
	if qual == "gente":
		_pincel.draw_circle(p, 6.0, ESCURO, true, -1.0, true)
		_pincel.draw_circle(p, 4.5, cor, true, -1.0, true)
		return
	_pincel.draw_circle(p, 11.0, ESCURO, true, -1.0, true)
	_pincel.draw_circle(p, 9.5, cor, true, -1.0, true)
	var b := Color.WHITE
	match qual:
		"loja":
			_pincel.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -7), p + Vector2(7, -1), p + Vector2(-7, -1)]), b)
			_pincel.draw_rect(Rect2(p + Vector2(-5, -1), Vector2(10, 6)), b)
			_pincel.draw_rect(Rect2(p + Vector2(-1.5, 1), Vector2(3, 4)), cor)
		"praca":      # uma fonte
			_pincel.draw_line(p + Vector2(0, 4), p + Vector2(0, -5), b, 2.0)
			_pincel.draw_arc(p + Vector2(-3, -2), 3.0, PI, TAU, 8, b, 1.6, true)
			_pincel.draw_arc(p + Vector2(3, -2), 3.0, PI, TAU, 8, b, 1.6, true)
			_pincel.draw_rect(Rect2(p + Vector2(-6, 3), Vector2(12, 3)), b)
		"venda":
			_letra(p, "$", 15, b)
		"vaca":
			_pincel.draw_line(p + Vector2(-7, -3), p + Vector2(7, -3), b, 3.0, true)      # orelhas
			_pincel.draw_circle(p + Vector2(0, -1), 4.5, b, true, -1.0, true)
			_pincel.draw_circle(p + Vector2(0, 3), 3.5, Color("f0a8a0"), true, -1.0, true)
		"panela":
			_pincel.draw_line(p + Vector2(-7, -1), p + Vector2(7, -1), b, 2.0)      # alças
			_pincel.draw_rect(Rect2(p + Vector2(-5, -2), Vector2(10, 7)), b)
			_pincel.draw_line(p + Vector2(-4, -5), p + Vector2(4, -5), b, 2.0)
		"ovo":
			_pincel.draw_circle(p + Vector2(0, 1.5), 5.0, b, true, -1.0, true)
			_pincel.draw_circle(p + Vector2(0, -2), 3.6, b, true, -1.0, true)
		"caminhao":
			_pincel.draw_rect(Rect2(p + Vector2(-7, -5), Vector2(8, 8)), b)
			_pincel.draw_rect(Rect2(p + Vector2(2, -2), Vector2(5, 5)), b)
			for x: float in [-4.0, 4.0]:
				_pincel.draw_circle(p + Vector2(x, 4), 2.0, ESCURO, true, -1.0, true)
