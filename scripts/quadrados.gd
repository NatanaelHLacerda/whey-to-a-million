class_name Quadrados
extends Control
## O desenho do espaço que um item ocupa no terreno: um quadradinho para cada metro.

const LADO := 8.0

var tam := Vector2i.ONE


static func criar(pai: Node, t: Vector2i) -> Quadrados:
	var q := Quadrados.new()
	q.tam = Vector2i(maxi(t.x, t.y), mini(t.x, t.y)) if t.y > 4 else t      # o comprido vai deitado, para caber no cartão
	q.custom_minimum_size = Vector2(q.tam) * LADO
	q.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	q.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pai.add_child(q)
	return q


func _draw() -> void:
	for x in tam.x:
		for y in tam.y:
			draw_rect(Rect2(Vector2(x, y) * LADO + Vector2(0.5, 0.5), Vector2.ONE * (LADO - 1.5)), Estilo.VERDE)
