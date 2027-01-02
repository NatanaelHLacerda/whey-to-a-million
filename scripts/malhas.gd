class_name Malhas
## Atalhos para montar formas simples. Serão trocadas por modelos do Blender depois.

static var _mat := {}
static var _modelos := {}


static func material(cor: Color, brilho := 0.0, sem_sombra := false) -> StandardMaterial3D:
	var k := [cor, brilho, sem_sombra]
	if not _mat.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_color = cor
		m.roughness = 0.85
		if cor.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if brilho > 0.0:
			m.emission_enabled = true
			m.emission = cor
			m.emission_energy_multiplier = brilho
		if sem_sombra:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat[k] = m
	return _mat[k]


static func por(pai: Node3D, malha: Mesh, pos: Vector3, cor: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = malha
	m.material_override = material(cor)
	m.position = pos
	m.rotation_degrees = rot
	pai.add_child(m)
	return m


static func caixa(pai: Node3D, tam: Vector3, pos: Vector3, cor: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = tam
	return por(pai, b, pos, cor, rot)


static func cilindro(pai: Node3D, raio: float, alt: float, pos: Vector3, cor: Color, rot := Vector3.ZERO, topo := -1.0) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.bottom_radius = raio
	c.top_radius = raio if topo < 0.0 else topo
	c.height = alt
	c.radial_segments = 16
	c.rings = 1
	return por(pai, c, pos, cor, rot)


static func esfera(pai: Node3D, raio: float, pos: Vector3, cor: Color) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = raio
	s.height = raio * 2.0
	s.radial_segments = 16
	s.rings = 8
	return por(pai, s, pos, cor)


static func texto(pai: Node3D, t: String, pos: Vector3, tam := 48, cor := Color.WHITE, rot := Vector3.ZERO) -> Label3D:
	var l := Label3D.new()
	l.text = t
	l.font_size = tam
	l.pixel_size = 0.005
	l.modulate = cor
	l.outline_size = 0
	l.position = pos
	l.rotation_degrees = rot
	pai.add_child(l)
	return l


static func colisao(corpo: CollisionObject3D, tam: Vector3, pos: Vector3) -> void:
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = tam
	c.shape = b
	c.position = pos
	corpo.add_child(c)


## Material que lê a cor guardada em cada vértice do modelo.
static func _pintado() -> StandardMaterial3D:
	if not _mat.has("pintado"):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = 0.85
		_mat["pintado"] = m
	return _mat["pintado"]


## Junta as partes de um modelo em uma só, com a cor nos vértices: um desenho em vez de vários.
## Também cria as versões simples que o Godot usa de longe.
static func _unir(origem: Mesh, cores: Array[Color]) -> ArrayMesh:
	var junto := []
	junto.resize(Mesh.ARRAY_MAX)
	var pontos := PackedVector3Array()
	var normais := PackedVector3Array()
	var tinta := PackedColorArray()
	var ossos := PackedInt32Array()
	var pesos := PackedFloat32Array()
	var ordem := PackedInt32Array()
	for s in origem.get_surface_count():
		var a := origem.surface_get_arrays(s)
		var base := pontos.size()
		var n: int = a[Mesh.ARRAY_VERTEX].size()
		pontos.append_array(a[Mesh.ARRAY_VERTEX])
		normais.append_array(a[Mesh.ARRAY_NORMAL])
		var t := PackedColorArray()
		t.resize(n)
		t.fill(cores[s])
		tinta.append_array(t)
		if a[Mesh.ARRAY_BONES] != null:
			ossos.append_array(a[Mesh.ARRAY_BONES])
			pesos.append_array(a[Mesh.ARRAY_WEIGHTS])
		for i: int in a[Mesh.ARRAY_INDEX]:
			ordem.append(base + i)
	junto[Mesh.ARRAY_VERTEX] = pontos
	junto[Mesh.ARRAY_NORMAL] = normais
	junto[Mesh.ARRAY_COLOR] = tinta
	junto[Mesh.ARRAY_INDEX] = ordem
	if ossos.size() > 0:
		junto[Mesh.ARRAY_BONES] = ossos
		junto[Mesh.ARRAY_WEIGHTS] = pesos
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, junto, [], {}, _pintado())
	im.generate_lods(60.0, 60.0, [])
	return im.get_mesh()


## Modelo de um pacote (OBJ), com cores trocadas pelo nome do material, se for preciso.
static func modelo(caminho: String, cores := {}) -> Mesh:
	var k := [caminho, cores]
	if not _modelos.has(k):
		var o: ArrayMesh = load("res://modelos/quaternius/%s.obj" % caminho)
		var lista: Array[Color] = []
		for i in o.get_surface_count():
			lista.append(cores.get(o.surface_get_name(i), (o.surface_get_material(i) as StandardMaterial3D).albedo_color.linear_to_srgb()))
		_modelos[k] = _unir(o, lista)
	return _modelos[k]


## Move o bicho com menos passos por segundo quando ele está longe: parado no pasto, a diferença não se vê.
class Ritmo extends Node:
	var junto := randf() * 0.06      # cada um começa num ponto, para não cair tudo na mesma imagem

	func _process(dt: float) -> void:
		junto += dt
		var bicho: AnimationPlayer = get_parent()
		var c := get_viewport().get_camera_3d()
		var d: float = c.global_position.distance_to((bicho.get_parent() as Node3D).global_position) if c else 0.0
		if junto >= (0.0 if d < 12.0 else 0.03 if d < 25.0 else 0.06):
			bicho.advance(junto)
			junto = 0.0


## Vaca animada, usada no jogo e no pasto. Devolve o tocador de animações.
static func vaca(pai: Node3D, raca: String) -> AnimationPlayer:
	var c: Node3D = preload("res://modelos/quaternius/animais/Cow.fbx").instantiate()
	c.scale = Vector3.ONE * 0.27
	c.rotation_degrees.y = 180
	pai.add_child(c)
	var r: Dictionary = Dados.RACAS[raca]
	var corpo: MeshInstance3D = c.find_children("*", "MeshInstance3D", true, false)[0]
	if not _modelos.has(raca):
		_modelos[raca] = _unir(corpo.mesh, [r.cor, r.mancha, Color("cf9583")] as Array[Color])
	corpo.mesh = _modelos[raca]
	var a: AnimationPlayer = c.find_children("*", "AnimationPlayer", true, false)[0]
	for n in ["Idle", "Walk"]:
		a.get_animation("Armature|" + n).loop_mode = Animation.LOOP_LINEAR
	a.play("Armature|Idle")
	a.seek(randf() * 6.0)
	a.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	a.add_child(Ritmo.new())
	# vaca fora da tela não gasta animação
	var olho := VisibleOnScreenEnabler3D.new()
	olho.aabb = AABB(Vector3(-1, 0, -1.6), Vector3(2, 2, 3.2))
	olho.enable_node_path = NodePath("../" + str(pai.get_path_to(a)))
	pai.add_child(olho)
	return a
