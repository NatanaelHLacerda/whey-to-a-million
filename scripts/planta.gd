class_name Planta
extends Control
## Desenho da fábrica vista de cima, a partir da lista que o ranking guarda: tipo, x, z, giro...

const CORES := {
	"cercado": Color("b98a5a"), "alimentador": Color("9fae4a"), "posto": Color("f2f2ee"), "receptor": Color("8fd0e8"), "maquina": Color("35c4c0"),
	"embaladora": Color("f1dfb4"), "esteira": Color("4d626d"), "rapida": Color("d8743a"), "tubo": Color("4aa3cf"), "cruzamento": Color("2f7fa8"), "vaga": Color("f1c84b"),
}

var _pecas: Array[Dictionary] = []
var _area := Rect2()


func mostrar(lista: Array) -> void:
	_pecas.clear()
	var tipos := Dados.PLANTA
	var area := Rect2()
	for i in range(0, lista.size() - 3, 4):
		var t := int(lista[i])
		if t < 0 or t >= tipos.size() or not Dados.PECAS.has(tipos[t]):
			continue
		var p := {"tipo": tipos[t], "giro": int(lista[i + 3]), "onde": Rect2(Vector2(lista[i + 1], lista[i + 2]), Peca.tamanho(tipos[t], int(lista[i + 3])))}
		area = p.onde if _pecas.is_empty() else area.merge(p.onde)
		_pecas.append(p)
	_pecas.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return not a.tipo in Dados.CANOS and b.tipo in Dados.CANOS)      # o tubo passa por cima
	_area = area.grow(2.0)
	queue_redraw()


## Quantas peças de cada tipo, para a legenda.
func contagem() -> Dictionary:
	var n := {}
	for t: String in Dados.PECAS:
		var q := _pecas.filter(func(p: Dictionary) -> bool: return p.tipo == t).size()
		if q > 0:
			n[t] = q
	return n


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("4f7a3a"))
	if _pecas.is_empty():
		return
	var e := minf(size.x / _area.size.x, size.y / _area.size.y)
	e = minf(e, 28.0)
	var desl := size / 2.0 - _area.get_center() * e
	for i in range(-50, 51, 5):      # quadrado de 5 m
		var a := desl.x + i * e
		var b := desl.y + i * e
		if a > 0 and a < size.x:
			draw_line(Vector2(a, 0), Vector2(a, size.y), Color(1, 1, 1, 0.09))
		if b > 0 and b < size.y:
			draw_line(Vector2(0, b), Vector2(size.x, b), Color(1, 1, 1, 0.09))
	for p in _pecas:
		var r := Rect2(p.onde.position * e + desl, p.onde.size * e)
		var cor: Color = CORES[p.tipo]
		if p.tipo in Dados.CANOS:
			draw_circle(r.get_center(), e * (0.22 if p.tipo == "tubo" else 0.36), cor)
			continue
		draw_rect(r if p.tipo in Dados.ESTEIRAS else r.grow(-minf(1.0, e * 0.06)), cor)
		if p.tipo == "cercado":
			draw_rect(r.grow(-e * 0.3), Color("4f7a3a").lightened(0.12))
		elif e >= 7.0:       # a frente: para onde o produto sai
			var f := Vector2(0, -1).rotated(p.giro * PI / 2.0)
			var l := f.orthogonal()
			var c := r.get_center() + f * (absf(f.dot(r.size)) / 2.0 - e * 0.42)
			var tam := e * 0.22
			draw_colored_polygon(PackedVector2Array([c + f * tam, c - f * tam * 0.6 + l * tam, c - f * tam * 0.6 - l * tam]), Color("ffc46b") if p.tipo in Dados.ESTEIRAS else Color(0.08, 0.17, 0.22, 0.75))
