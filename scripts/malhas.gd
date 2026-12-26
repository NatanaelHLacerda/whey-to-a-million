class_name Malhas
## Atalhos para montar formas simples. Serão trocadas por modelos do Blender depois.

static var _mat := {}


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


## Um corpo de vaca simples, usado pelas vacas do jogo e pelas da paisagem.
static func vaca(pai: Node3D, cor: Color) -> void:
	var escura := cor.darkened(0.35)
	caixa(pai, Vector3(0.62, 0.62, 1.35), Vector3(0, 0.95, 0.1), cor)
	caixa(pai, Vector3(0.36, 0.38, 0.5), Vector3(0, 1.28, -0.8), cor)
	caixa(pai, Vector3(0.28, 0.2, 0.16), Vector3(0, 1.18, -1.08), Color("d8a48f"))
	for x in [-0.22, 0.22]:
		for z in [-0.42, 0.62]:
			caixa(pai, Vector3(0.15, 0.66, 0.15), Vector3(x, 0.33, z), escura)
		caixa(pai, Vector3(0.18, 0.08, 0.1), Vector3(x * 1.2, 1.4, -0.7), escura)
		cilindro(pai, 0.035, 0.22, Vector3(x * 0.7, 1.55, -0.75), Color("efe6d2"), Vector3(0, 0, -20.0 * signf(x)))
	esfera(pai, 0.2, Vector3(0, 0.62, 0.45), Color("e7b7a4"))
	caixa(pai, Vector3(0.05, 0.6, 0.05), Vector3(0, 0.9, 0.82), escura, Vector3(-12, 0, 0))
	if cor.get_luminance() > 0.8:
		caixa(pai, Vector3(0.64, 0.4, 0.4), Vector3(0, 1.06, -0.15), Color("26262a"))
		caixa(pai, Vector3(0.64, 0.3, 0.3), Vector3(0, 0.95, 0.5), Color("26262a"))
