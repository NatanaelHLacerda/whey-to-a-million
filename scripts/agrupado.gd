class_name Agrupado
extends Node3D
## Desenha de uma vez as partes paradas das peças iguais que estão perto umas das outras, em vez de uma por uma.
## A peça avisa quando entra, sai, muda de lugar ou é realçada. Só o setor dela é refeito, antes de a imagem sair.
## As partes que se mexem (luz, volante, leite e ração) continuam na peça.

const LADO := 12.0      # metros do setor. Maior, junta mais peças; menor, deixa de fora mais do que está atrás da câmera

var _mudou := {}        # as peças que avisaram
var _setor_de := {}     # peça -> setor
var _setores := {}      # setor -> {peça: true}
var _sujos := {}
var _nos := {}          # setor -> {[malha, material, sombra]: MultiMeshInstance3D}


func _ready() -> void:
	process_priority = 1000      # depois de todos, para a imagem sair com o que eles mudaram
	process_mode = Node.PROCESS_MODE_ALWAYS


func mexeu(p: Peca) -> void:
	_mudou[p] = true


func saiu(p: Peca) -> void:
	_mudou.erase(p)
	_tirar(p)


func _tirar(p: Peca) -> void:
	if _setor_de.has(p):
		var s: Vector2i = _setor_de[p]
		_setores[s].erase(p)
		_setor_de.erase(p)
		_sujos[s] = true


func _process(_dt: float) -> void:
	if _mudou:
		for p: Peca in _mudou:
			_tirar(p)
			var junta := p.is_visible_in_tree() and not p.realcada
			for m in p.fixas:
				m.visible = not junta
			if junta:
				var s := Vector2i(floori(p.position.x / LADO), floori(p.position.z / LADO))
				_setores.get_or_add(s, {})[p] = true
				_setor_de[p] = s
				_sujos[s] = true
		_mudou.clear()
	if _sujos:
		for s: Vector2i in _sujos:
			_refazer(s)
		_sujos.clear()


func _refazer(s: Vector2i) -> void:
	var grupos := {}
	for p: Peca in _setores[s]:
		for m in p.fixas:
			grupos.get_or_add([m.mesh, m.material_override, m.cast_shadow], []).append(m.global_transform)
	var nos: Dictionary = _nos.get_or_add(s, {})
	for k: Array in nos.keys():
		if not grupos.has(k):
			nos[k].queue_free()
			nos.erase(k)
	for k: Array in grupos:
		if not nos.has(k):
			var novo := MultiMeshInstance3D.new()
			novo.multimesh = MultiMesh.new()
			novo.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			novo.multimesh.mesh = k[0]
			novo.material_override = k[1]
			novo.cast_shadow = k[2]
			add_child(novo)
			nos[k] = novo
		var ts: Array = grupos[k]
		var lugar := PackedFloat32Array()
		lugar.resize(ts.size() * 12)
		var caixa: AABB = k[0].get_aabb()
		var toda: AABB = ts[0] * caixa
		var i := 0
		for t: Transform3D in ts:
			toda = toda.merge(t * caixa)
			var b := t.basis
			lugar[i] = b.x.x
			lugar[i + 1] = b.y.x
			lugar[i + 2] = b.z.x
			lugar[i + 3] = t.origin.x
			lugar[i + 4] = b.x.y
			lugar[i + 5] = b.y.y
			lugar[i + 6] = b.z.y
			lugar[i + 7] = t.origin.y
			lugar[i + 8] = b.x.z
			lugar[i + 9] = b.y.z
			lugar[i + 10] = b.z.z
			lugar[i + 11] = t.origin.z
			i += 12
		var n: MultiMeshInstance3D = nos[k]
		if n.multimesh.instance_count != ts.size():
			n.multimesh.instance_count = ts.size()
		n.multimesh.buffer = lugar
		n.custom_aabb = toda
