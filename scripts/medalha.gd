class_name Medalha
extends Control
## Escudo da patente: a cor diz qual é, e as estrelas, quantas metas já foram batidas.

var n := 0: set = _trocar
var apagada := false: set = _apagar


static func criar(pai: Node, tam: float, patente := 0) -> Medalha:
	var m := Medalha.new()
	m.custom_minimum_size = Vector2(tam, tam * 1.12)
	m.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	m.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.n = patente
	pai.add_child(m)
	return m


func _trocar(v: int) -> void:
	if n != v:
		n = v
		queue_redraw()


func _apagar(v: bool) -> void:
	if apagada != v:
		apagada = v
		queue_redraw()


func _draw() -> void:
	var cor: Color = Color("a39a8c") if apagada else Dados.PATENTES[n].cor
	_escudo(1.0, cor.darkened(0.45))
	_escudo(0.88, cor.lightened(0.35))
	_escudo(0.76, cor)
	var t := size.x
	var r := t * (0.2 if n == 0 else 0.13)
	for i in n + 1:
		var linha := i / 2 if n > 1 else 0
		var na_linha := mini(2, n + 1 - linha * 2) if n > 1 else n + 1
		var x := t * 0.5 + (i % 2 - (na_linha - 1) / 2.0) * t * 0.29
		_estrela(Vector2(x, t * (0.5 if n < 2 else 0.38 + linha * 0.29)), r, cor.darkened(0.6) if apagada else Color.WHITE, cor.darkened(0.45))


func _escudo(e: float, cor: Color) -> void:
	var p := PackedVector2Array()
	for q: Vector2 in [Vector2(-0.46, -0.44), Vector2(0, -0.54), Vector2(0.46, -0.44), Vector2(0.46, 0.1), Vector2(0.3, 0.36), Vector2(0, 0.56), Vector2(-0.3, 0.36), Vector2(-0.46, 0.1)]:
		p.append(Vector2(size.x * 0.5, size.x * 0.56) + q * size.x * e)
	draw_colored_polygon(p, cor)
	draw_polyline(p + PackedVector2Array([p[0]]), cor, 1.0, true)


func _estrela(c: Vector2, r: float, cor: Color, borda: Color) -> void:
	for passo: Array in [[r * 1.22, borda], [r, cor]]:
		var p := PackedVector2Array()
		for i in 10:
			p.append(c + Vector2.UP.rotated(i * PI / 5.0) * passo[0] * (1.0 if i % 2 == 0 else 0.45))
		draw_colored_polygon(p, passo[1])
