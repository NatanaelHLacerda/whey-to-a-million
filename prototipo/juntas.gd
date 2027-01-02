class_name Juntas
extends Node3D
## Desenha de uma vez só as partes iguais das máquinas: o corpo, as bocas, as tampas e os volantes.
## Cada parte continua no seu lugar na cena, só que sem desenho próprio: quem a desenha é um MultiMesh com todas as iguais ali perto.
## Quando uma máquina anda, some, ou ganha e perde partes, ela volta na mesma hora ao desenho próprio, e só se junta de novo depois de quieta.

const CASA := 60.0            # metros: só se juntam as da mesma casa. Menor, sobram mais desenhos; maior, some a folga para o que está fora da vista
const QUIETA_S := 1.5
const QUAIS := ["corpo", "volante", "tampa", "letreiro"]
const FORA := ["setas", "mostra"]      # essas partes correm ou mudam de produto

var jogo: Prototipo
var ligado := true
var _de := {}                 # máquina -> {"no": ela, "t": quanto falta para juntar, "postas": [[parte, chave]]}
var _grupos := {}             # chave -> {"n": MultiMeshInstance3D, "partes": [MeshInstance3D]}
var _mudou := {}              # chaves para montar de novo
var _ver_t := 0.0


## Fica dentro da máquina e avisa quando ela anda.
class Vigia extends Node3D:
	var avisa: Callable

	func _init(f: Callable) -> void:
		avisa = f
		set_notify_transform(true)

	func _notification(o_que: int) -> void:
		if o_que == NOTIFICATION_TRANSFORM_CHANGED:
			avisa.call()


func _process(dt: float) -> void:
	_ver_t -= dt
	if _ver_t <= 0.0:
		_ver_t = 0.3
		_conhecer()
	var juntou := 0
	for q: String in _de:
		var f: Dictionary = _de[q]
		if f.t > 0.0:
			f.t -= dt
			if f.t <= 0.0 and ligado:
				if juntou < 6:      # poucas por imagem, para não travar
					_juntar(q)
					juntou += 1
				else:
					f.t = 0.001
	_montar()


## As máquinas novas, e as que trocaram de modelo.
func _conhecer() -> void:
	var pecas: Dictionary = jogo.linhas.pecas
	for q: String in _de.keys():
		if pecas.get(q) != _de[q].no:
			soltar(q)
			_de.erase(q)
	for q: String in pecas:
		if "#" in q and not _de.has(q):
			var n: Node3D = pecas[q]
			_de[q] = {"no": n, "t": QUIETA_S, "postas": []}
			var f := _mexeu.bind(q)
			n.add_child(Vigia.new(f), false, Node.INTERNAL_MODE_BACK)
			n.child_entered_tree.connect(func(_c: Node) -> void: f.call())
			n.tree_exiting.connect(f)


func _mexeu(q: String) -> void:
	soltar(q)


## Esta máquina volta já ao desenho próprio. Ela se junta de novo quando ficar quieta.
func soltar(q: String) -> void:
	var f: Dictionary = _de.get(q, {})
	if f.is_empty():
		return
	f.t = QUIETA_S
	if f.postas.is_empty():
		return
	for x: Array in f.postas:
		_grupos[x[1]].partes.erase(x[0])
		_mudou[x[1]] = true
		if is_instance_valid(x[0]):
			_mostrar(x[0], x[0].is_visible_in_tree())
	f.postas = []
	_montar()      # o aviso de que ela andou chega depois do _process: sem isto, ela apareceria nos dois lugares por uma imagem


func soltar_todas() -> void:
	for q: String in _de:
		soltar(q)


static func _mostrar(m: MeshInstance3D, sim: bool) -> void:
	RenderingServer.instance_set_visible(m.get_instance(), sim)


func _juntar(q: String) -> void:
	var f: Dictionary = _de[q]
	var partes: Array[MeshInstance3D] = []
	var fx: Dictionary = jogo.planta.fichas.get(q, {})
	_partes(f.no, partes, [fx.get("carro"), fx.get("plantas")])      # o caminhão anda, e a lavoura cresce
	for m in partes:
		if not m.has_meta("juntas"):
			m.set_meta("juntas", true)
			m.visibility_changed.connect(_mexeu.bind(q))
			m.tree_exiting.connect(_mexeu.bind(q))
		if not m.is_visible_in_tree():
			continue
		var casa := Vector2i(floori(m.global_position.x / CASA), floori(m.global_position.z / CASA))
		var chave := [m.mesh, m.material_override, m.cast_shadow, m.visibility_range_end, casa]
		if not _grupos.has(chave):
			_grupos[chave] = {"n": null, "partes": []}
		_grupos[chave].partes.append(m)
		_mudou[chave] = true
		f.postas.append([m, chave])


func _partes(n: Node, l: Array[MeshInstance3D], menos: Array) -> void:
	for c in n.get_children():
		if str(c.name) in FORA or c is Galinha or c is Label3D or c in menos:
			continue
		var m := c as MeshInstance3D
		if m and m.mesh and str(m.name) in QUAIS and not m.skin:
			l.append(m)
		_partes(c, l, menos)


## Monta de novo os grupos que mudaram, na mesma imagem em que as partes deles trocaram de dono.
func _montar() -> void:
	for chave: Array in _mudou:
		var g: Dictionary = _grupos[chave]
		var junta: bool = g.partes.size() > 1      # sozinha, ela mesma se desenha
		for m: MeshInstance3D in g.partes:
			_mostrar(m, not junta)
		if not junta:
			if g.n:
				g.n.queue_free()
				g.n.visible = false
				g.n = null
			if g.partes.is_empty():
				_grupos.erase(chave)
			continue
		if not g.n:
			g.n = MultiMeshInstance3D.new()
			g.n.multimesh = MultiMesh.new()
			g.n.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			g.n.multimesh.mesh = chave[0]
			g.n.material_override = chave[1]
			g.n.cast_shadow = chave[2]
			add_child(g.n)
		var mm: MultiMesh = g.n.multimesh
		mm.instance_count = g.partes.size()
		var caixa := AABB()
		for i: int in g.partes.size():
			var t: Transform3D = g.partes[i].global_transform
			mm.set_instance_transform(i, t)
			var c: AABB = t * (chave[0] as Mesh).get_aabb()
			caixa = c if i == 0 else caixa.merge(c)
		g.n.custom_aabb = caixa
		if chave[3] > 0.0:      # a distância vale para o meio do grupo: nenhuma parte pode sumir antes da hora
			g.n.visibility_range_end = chave[3] + caixa.size.length() / 2.0
	_mudou.clear()
