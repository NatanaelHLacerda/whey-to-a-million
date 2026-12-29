class_name Fazenda3D
## Os modelos novos, feitos no Blender. Um .glb por item em res://modelos/fazenda, com a cor nos vértices.
## O que o jogo mexe é um nó à parte: lampada, roda, nivel_1 a nivel_4, racao, cano, janelas, luz, letreiro e pas.

const PASTA := "res://modelos/fazenda/%s.glb"

static var _cenas := {}
static var _mat := {}


## O modelo pronto, ainda sem lugar na cena. Carregue sempre por aqui: sem isto a cor dos vértices não aparece.
static func novo(nome: String, sombra := true) -> Node3D:
	if not _cenas.has(nome):
		_cenas[nome] = load(PASTA % nome)
	var n: Node3D = _cenas[nome].instantiate()
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		_preparar(m.mesh)
		if not sombra:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n


## Põe o modelo dentro de pai. Exemplo: Fazenda3D.por(self, "pecas/maquina_1")
static func por(pai: Node3D, nome: String, pos := Vector3.ZERO, sombra := true) -> Node3D:
	var n := novo(nome, sombra)
	n.position = pos
	pai.add_child(n)
	return n


## Só a malha de uma parte, para usar em MultiMesh. Exemplo: Fazenda3D.malha("lugar/cerca_1")
static func malha(nome: String, parte := "corpo") -> Mesh:
	var n: Node = (load(PASTA % nome) as PackedScene).instantiate()
	var m: Mesh = (n.get_node(parte) as MeshInstance3D).mesh
	n.free()
	_preparar(m)
	return m


## Todos os modelos dividem os mesmos materiais.
static func _preparar(m: Mesh) -> void:
	for i in m.get_surface_count():
		var de := m.surface_get_material(i) as StandardMaterial3D
		if not _mat.has(de.resource_name):
			var luz := de.resource_name.begins_with("faz_luz")
			de.vertex_color_use_as_albedo = not luz
			de.vertex_color_is_srgb = true      # a cor foi gravada como cor de tela, igual ao Malhas._pintado()
			_mat[de.resource_name] = de
		m.surface_set_material(i, _mat[de.resource_name])
