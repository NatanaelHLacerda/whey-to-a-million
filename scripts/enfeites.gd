class_name Enfeites
## Os prêmios das missões: enfeites fora da cerca, na mesma ordem de Missoes.LISTA. Não mudam a produção.

## Onde fica cada um, e a que distância a câmera para ao mostrar.
const ONDE := [
	[Vector3(15, 0, 53), 13.0], [Vector3(-56, 0, 6), 8.0], [Vector3(56, 0, -17), 17.0], [Vector3(-27, 0, -75), 11.0],
	[Vector3(-56, 0, -20), 11.0], [Vector3(25.5, 0, -76), 14.0], [Vector3(-56.5, 0, 26), 11.0], [Vector3(-29, 0, 58), 18.0],
	[Vector3(15, 0, -74), 12.0], [Vector3(45, 0, -77), 20.0], [Vector3(36, 0, 58), 17.0], [Vector3(57, 0, -63), 17.0],
	[Vector3(2, 0, -71), 11.0], [Vector3(64, 0, 0), 20.0], [Vector3(-4, 34, -120), 46.0], [Vector3(24, 0, 55), 11.0]]
const MADEIRA := Color("8a5f3a")
const PALHA := Color("e3bd55")
const NAVY := Color("142b38")
const BRANCO := Color("f4efe4")
const VERMELHO := Color("b8392b")


static func criar(pai: Node3D, i: int) -> Node3D:
	var n := Node3D.new()
	n.position = ONDE[i][0]
	pai.add_child(n)
	[_flores, _espantalho, _bandeira, _poco, _feno, _horta, _trator, _pomar, _galinheiro, _caixa_dagua, _estufa, _barco, _carroca, _outdoor, _balao, _estatua][i].call(n)
	_juntar(n)
	return n


## Junta as formas de mesma cor em uma malha só: um desenho por cor, para pesar pouco.
static func _juntar(n: Node3D) -> void:
	var por_cor := {}
	for x: MeshInstance3D in n.find_children("*", "MeshInstance3D", false, false):
		if x.mesh is PrimitiveMesh and x.material_override:
			por_cor.get_or_add(x.material_override, []).append(x)
	for mat: Material in por_cor:
		var st := SurfaceTool.new()
		for x: MeshInstance3D in por_cor[mat]:
			st.append_from(x.mesh, 0, x.transform)
			x.free()
		var j := MeshInstance3D.new()
		j.mesh = st.commit()
		j.material_override = mat
		n.add_child(j)


static func _prisma(n: Node3D, tam: Vector3, pos: Vector3, cor: Color, rot := Vector3.ZERO) -> void:
	var p := PrismMesh.new()
	p.size = tam
	Malhas.por(n, p, pos, cor, rot)


static func _roda(n: Node3D, raio: float, larg: float, pos: Vector3, cor := Color("2b2b2e")) -> void:
	Malhas.cilindro(n, raio, larg, pos, cor, Vector3(0, 0, 90))
	Malhas.cilindro(n, raio * 0.45, larg + 0.06, pos, PALHA, Vector3(0, 0, 90))


static func _flores(n: Node3D) -> void:
	var cores := [Color("e5484d"), Color("ffd23f"), Color("f78fb3"), Color("ffffff")]
	for l in [-1.0, 1.0]:
		var x: float = 6.6 * l
		Malhas.caixa(n, Vector3(5.2, 0.45, 1.9), Vector3(x, 0.22, 0), MADEIRA)
		Malhas.caixa(n, Vector3(4.9, 0.1, 1.6), Vector3(x, 0.46, 0), Color("5b3a22"))
		for i in 24:
			var p := Vector3(x - 2.2 + (i % 8) * 0.62, 0.5, -0.5 + (i / 8) * 0.5)
			Malhas.cilindro(n, 0.03, 0.5, p + Vector3(0, 0.2, 0), Color("4c8a3a"))
			Malhas.esfera(n, 0.17, p + Vector3(0, 0.52, 0), cores[(i + i / 8) % 4])


static func _espantalho(n: Node3D) -> void:
	Malhas.cilindro(n, 0.08, 2.4, Vector3(0, 1.2, 0), MADEIRA)
	Malhas.caixa(n, Vector3(0.1, 0.1, 2.3), Vector3(0, 1.75, 0), MADEIRA)
	Malhas.caixa(n, Vector3(0.36, 0.95, 0.75), Vector3(0, 1.5, 0), VERMELHO)
	for l in [-1.0, 1.0]:
		Malhas.caixa(n, Vector3(0.3, 0.3, 0.6), Vector3(0, 1.76, 0.62 * l), VERMELHO)
		Malhas.caixa(n, Vector3(0.2, 0.22, 0.25), Vector3(0, 1.74, 1.04 * l), PALHA)
		Malhas.caixa(n, Vector3(0.28, 0.75, 0.3), Vector3(0, 0.72, 0.2 * l), Color("3f5f9a"))
		Malhas.esfera(n, 0.045, Vector3(0.27, 2.36, 0.1 * l), NAVY)
	Malhas.esfera(n, 0.3, Vector3(0, 2.28, 0), Color("ecd9a4"))
	Malhas.cilindro(n, 0.55, 0.06, Vector3(0, 2.48, 0), PALHA)
	Malhas.cilindro(n, 0.32, 0.45, Vector3(0, 2.7, 0), PALHA, Vector3.ZERO, 0.14)


static func _bandeira(n: Node3D) -> void:
	Malhas.cilindro(n, 1.1, 0.4, Vector3(0, 0.2, 0), Color("c9c3b4"))
	Malhas.cilindro(n, 0.09, 10, Vector3(0, 5.2, 0), BRANCO)
	Malhas.esfera(n, 0.2, Vector3(0, 10.3, 0), Paisagem.OURO)
	for i in 3:
		Malhas.caixa(n, Vector3(0.06, 0.75, 3.6), Vector3(0, 9.65 - i * 0.75, 1.85), [Color("3b7d2b"), BRANCO, Color("0b7e86")][i])
	Malhas.texto(n, "WHEY", Vector3(-0.05, 8.9, 1.85), 150, NAVY, Vector3(0, -90, 0))


static func _poco(n: Node3D) -> void:
	Malhas.cilindro(n, 1.3, 1.1, Vector3(0, 0.55, 0), Color("a9a498"))
	Malhas.cilindro(n, 1.42, 0.2, Vector3(0, 1.15, 0), Color("8d887d"))
	Malhas.cilindro(n, 1.0, 0.04, Vector3(0, 1.26, 0), Color("3f8fb0"))
	for l in [-1.0, 1.0]:
		Malhas.caixa(n, Vector3(0.18, 2.6, 0.18), Vector3(1.2 * l, 2.3, 0), MADEIRA)
	Malhas.cilindro(n, 0.11, 2.5, Vector3(0, 2.7, 0), Color("6d4a2c"), Vector3(0, 0, 90))
	Malhas.cilindro(n, 0.03, 0.8, Vector3(0, 2.3, 0), PALHA)
	Malhas.cilindro(n, 0.2, 0.4, Vector3(0, 1.8, 0), Color("6d4a2c"), Vector3.ZERO, 0.26)
	_prisma(n, Vector3(2.6, 1.2, 3.4), Vector3(0, 4.1, 0), Color("b9573a"), Vector3(0, 90, 0))


static func _feno(n: Node3D) -> void:
	for p: Vector3 in [Vector3(0, 0.75, -1.9), Vector3(0, 0.75, 0), Vector3(0, 0.75, 1.9), Vector3(0, 2.05, -0.95), Vector3(0, 2.05, 0.95), Vector3(0, 3.35, 0)]:
		Malhas.cilindro(n, 0.75, 1.7, p, PALHA, Vector3(0, 0, 90))
		for x in [-0.45, 0.45]:
			Malhas.cilindro(n, 0.77, 0.08, p + Vector3(x, 0, 0), Color("a8792c"), Vector3(0, 0, 90))


static func _horta(n: Node3D) -> void:
	for i in 4:
		var x := -4.5 + i * 3.0
		Malhas.caixa(n, Vector3(1.8, 0.35, 5), Vector3(x, 0.17, 0), Color("6b4526"))
		for k in 6:
			var p := Vector3(x, 0.5, -2.0 + k * 0.8)
			match i:
				0: Malhas.esfera(n, 0.36, p, Color("6fae3f"))                      # alface
				1: Malhas.esfera(n, 0.38, p, Color("ef8327"))                      # abóbora
				2:                                                                  # tomate
					Malhas.cilindro(n, 0.3, 1.2, p + Vector3(0, 0.4, 0), Color("3f7d3e"), Vector3.ZERO, 0.12)
					for a in 3:
						Malhas.esfera(n, 0.12, p + Vector3(cos(a * 2.1) * 0.27, 0.25 + a * 0.25, sin(a * 2.1) * 0.27), VERMELHO)
				3: Malhas.cilindro(n, 0.05, 0.6, p + Vector3(0, 0.1, 0), Color("8cc152"), Vector3.ZERO, 0.34)
	for x in [-6.4, 6.4]:
		Malhas.caixa(n, Vector3(0.12, 0.9, 6), Vector3(x, 0.45, 0), BRANCO)
	Malhas.caixa(n, Vector3(12.9, 0.12, 0.12), Vector3(0, 0.75, -3), BRANCO)


static func _trator(n: Node3D) -> void:
	Malhas.caixa(n, Vector3(1.0, 0.95, 2.3), Vector3(0, 1.35, 1.1), VERMELHO)
	Malhas.caixa(n, Vector3(1.5, 0.5, 1.7), Vector3(0, 1.1, -0.9), VERMELHO)
	Malhas.caixa(n, Vector3(0.8, 0.7, 0.08), Vector3(0, 1.4, 2.28), NAVY)
	Malhas.cilindro(n, 0.07, 1.1, Vector3(0.3, 2.3, 1.5), NAVY)
	for l in [-1.0, 1.0]:
		_roda(n, 1.0, 0.5, Vector3(1.0 * l, 1.0, -0.9))
		_roda(n, 0.55, 0.36, Vector3(0.8 * l, 0.55, 1.6))
		for z in [-1.6, 0.0]:
			Malhas.caixa(n, Vector3(0.09, 1.8, 0.09), Vector3(0.65 * l, 2.2, z), NAVY)
	Malhas.caixa(n, Vector3(1.7, 0.14, 2.0), Vector3(0, 3.15, -0.8), VERMELHO)
	Malhas.caixa(n, Vector3(0.7, 0.15, 0.6), Vector3(0, 1.5, -1.1), NAVY)
	Malhas.caixa(n, Vector3(0.7, 0.7, 0.12), Vector3(0, 1.85, -1.4), NAVY)
	Malhas.cilindro(n, 0.26, 0.06, Vector3(0, 1.95, -0.2), NAVY, Vector3(60, 0, 0))


static func _pomar(n: Node3D) -> void:
	for i in 8:
		var p := Vector3(-6.0 + (i % 4) * 4.0, 0, -2.2 + (i / 4) * 4.6)
		Malhas.cilindro(n, 0.2, 1.6, p + Vector3(0, 0.8, 0), MADEIRA)
		Malhas.esfera(n, 1.45, p + Vector3(0, 2.6, 0), Color("4c8f3c"))
		for k in 9:
			var a := k * 2.4
			var y := -0.7 + k * 0.17
			Malhas.esfera(n, 0.17, p + Vector3(cos(a) * sqrt(2.1 - y * y), 2.6 + y, sin(a) * sqrt(2.1 - y * y)), Color("ff8c1a"))


static func _galinheiro(n: Node3D) -> void:
	Malhas.caixa(n, Vector3(3.4, 2.0, 2.4), Vector3(0, 1.6, -1.6), VERMELHO)
	_prisma(n, Vector3(3.0, 1.2, 4.0), Vector3(0, 3.2, -1.6), BRANCO, Vector3(0, 90, 0))
	Malhas.caixa(n, Vector3(0.9, 1.1, 0.1), Vector3(0, 1.35, -0.38), NAVY)
	Malhas.caixa(n, Vector3(0.8, 0.08, 1.7), Vector3(0, 0.4, 0.35), MADEIRA, Vector3(28, 0, 0))
	for x in [-1.5, 1.5]:
		for z in [-2.6, -0.6]:
			Malhas.caixa(n, Vector3(0.16, 0.7, 0.16), Vector3(x, 0.35, z), MADEIRA)
	for p: Array in [[-3.2, 1.4, 40], [-1.7, 2.6, 160], [1.6, 1.9, 250], [3.0, 0.6, 20], [2.8, 3.0, 110]]:
		var b := Basis(Vector3.UP, deg_to_rad(p[2]))
		var o := Vector3(p[0], 0, p[1])
		Malhas.esfera(n, 0.34, o + Vector3(0, 0.5, 0), BRANCO)
		Malhas.esfera(n, 0.19, o + b * Vector3(0, 0.88, 0.27), BRANCO)
		Malhas.esfera(n, 0.08, o + b * Vector3(0, 1.08, 0.27), VERMELHO)
		Malhas.esfera(n, 0.07, o + b * Vector3(0, 0.86, 0.47), Color("ff9d2e"))
		Malhas.esfera(n, 0.18, o + b * Vector3(0, 0.66, -0.32), BRANCO)
		for l in [-0.12, 0.12]:
			Malhas.cilindro(n, 0.03, 0.25, o + b * Vector3(l, 0.12, 0), Color("ff9d2e"))


static func _caixa_dagua(n: Node3D) -> void:
	for x in [-1.9, 1.9]:
		for z in [-1.9, 1.9]:
			Malhas.cilindro(n, 0.16, 8, Vector3(x, 4, z), NAVY)
	for y in [2.6, 5.4]:
		for l in [-1.9, 1.9]:
			Malhas.caixa(n, Vector3(3.8, 0.14, 0.14), Vector3(0, y, l), NAVY)
			Malhas.caixa(n, Vector3(0.14, 0.14, 3.8), Vector3(l, y, 0), NAVY)
	Malhas.cilindro(n, 3.0, 0.2, Vector3(0, 8, 0), NAVY)
	Malhas.cilindro(n, 2.6, 3.8, Vector3(0, 10, 0), Color("6fb7cf"))
	Malhas.cilindro(n, 2.65, 0.3, Vector3(0, 9, 0), BRANCO)
	Malhas.cilindro(n, 2.65, 0.3, Vector3(0, 11, 0), BRANCO)
	Malhas.cilindro(n, 2.9, 1.3, Vector3(0, 12.5, 0), Color("b9573a"), Vector3.ZERO, 0.1)
	Malhas.cilindro(n, 0.14, 8, Vector3(0, 4, 0), Color("6fb7cf"))


static func _estufa(n: Node3D) -> void:
	var vidro := Color(0.72, 0.92, 0.95, 0.38)
	Malhas.caixa(n, Vector3(12, 0.5, 6), Vector3(0, 0.25, 0), Color("c9c3b4"))
	Malhas.caixa(n, Vector3(11.8, 2.6, 5.8), Vector3(0, 1.8, 0), vidro)
	_prisma(n, Vector3(5.9, 1.7, 11.8), Vector3(0, 3.95, 0), vidro, Vector3(0, 90, 0))
	for i in 5:
		var x := -5.9 + i * 2.95
		for z in [-2.9, 2.9]:
			Malhas.caixa(n, Vector3(0.12, 2.6, 0.12), Vector3(x, 1.8, z), BRANCO)
			Malhas.caixa(n, Vector3(0.12, 0.12, 3.4), Vector3(x, 3.95, z / 2.0), BRANCO, Vector3(30 * signf(z), 0, 0))
	Malhas.caixa(n, Vector3(12, 0.14, 0.14), Vector3(0, 4.8, 0), BRANCO)
	for z in [-2.9, 2.9]:
		Malhas.caixa(n, Vector3(12, 0.14, 0.14), Vector3(0, 3.1, z), BRANCO)
	for i in 14:
		var p := Vector3(-5.0 + (i % 7) * 1.65, 0.5, -1.3 + (i / 7) * 2.6)
		Malhas.cilindro(n, 0.22, 0.4, p + Vector3(0, 0.2, 0), Color("b9573a"), Vector3.ZERO, 0.3)
		Malhas.esfera(n, 0.5, p + Vector3(0, 0.8, 0), Color("4c8f3c"))


static func _barco(n: Node3D) -> void:
	for i in 9:
		Malhas.caixa(n, Vector3(0.9, 0.12, 2.0), Vector3(-5.0 + i, 0.5, 0), MADEIRA)
	for i in 3:
		for z in [-0.95, 0.95]:
			Malhas.cilindro(n, 0.12, 1.4, Vector3(-4.6 + i * 3.7, 0.4, z), Color("5b3a22"))
	Malhas.caixa(n, Vector3(3.6, 0.45, 1.3), Vector3(2.4, 0.2, 2.4), Color("0b7e86"))
	_prisma(n, Vector3(1.3, 1.1, 0.45), Vector3(4.75, 0.2, 2.4), Color("0b7e86"), Vector3(-90, -90, 0))
	Malhas.caixa(n, Vector3(3.3, 0.06, 1.0), Vector3(2.4, 0.44, 2.4), PALHA)
	Malhas.cilindro(n, 0.07, 4.2, Vector3(2.8, 2.4, 2.4), MADEIRA)
	_prisma(n, Vector3(2.4, 3.2, 0.06), Vector3(1.75, 2.7, 2.4), BRANCO)


static func _carroca(n: Node3D) -> void:
	Malhas.caixa(n, Vector3(1.9, 0.16, 3.4), Vector3(0, 1.0, 0), MADEIRA)
	for l in [-1.0, 1.0]:
		Malhas.caixa(n, Vector3(0.1, 0.5, 3.4), Vector3(0.95 * l, 1.3, 0), MADEIRA)
		Malhas.caixa(n, Vector3(0.1, 0.1, 2.4), Vector3(0.5 * l, 0.75, 2.7), MADEIRA, Vector3(12, 0, 0))
		for z in [-1.0, 1.0]:
			_roda(n, 0.7, 0.14, Vector3(1.12 * l, 0.7, z), Color("5b3a22"))
	for i in 6:      # latões de leite
		var p := Vector3(-0.45 + (i % 2) * 0.9, 1.08, -1.1 + (i / 2) * 1.1)
		Malhas.cilindro(n, 0.34, 0.8, p + Vector3(0, 0.4, 0), Color("cfd8dc"))
		Malhas.cilindro(n, 0.34, 0.25, p + Vector3(0, 0.92, 0), Color("cfd8dc"), Vector3.ZERO, 0.2)
		Malhas.cilindro(n, 0.25, 0.14, p + Vector3(0, 1.1, 0), Color("0b7e86"))


static func _outdoor(n: Node3D) -> void:
	n.rotation_degrees.y = -62      # virado para a fazenda
	for x in [-3.6, 3.6]:
		Malhas.caixa(n, Vector3(0.35, 5, 0.35), Vector3(x, 2.5, -0.3), NAVY)
	Malhas.caixa(n, Vector3(11, 5, 0.3), Vector3(0, 6.4, 0), Paisagem.OURO)
	Malhas.caixa(n, Vector3(10.5, 4.5, 0.1), Vector3(0, 6.4, 0.16), Color("0b5f66"))
	Malhas.texto(n, "WHEY TO A MILLION", Vector3(-1.1, 7.3, 0.25), 150, Color("ffd45e"))
	Malhas.texto(n, "Direto da fazenda", Vector3(-1.1, 5.7, 0.25), 125)
	Malhas.cilindro(n, 0.85, 2.0, Vector3(4.0, 6.1, 0.3), BRANCO)
	Malhas.cilindro(n, 0.87, 1.0, Vector3(4.0, 6.0, 0.3), VERMELHO)
	Malhas.cilindro(n, 0.9, 0.45, Vector3(4.0, 7.3, 0.3), NAVY)


static func _balao(n: Node3D) -> void:
	for i in 12:      # gomos coloridos
		var g := SphereMesh.new()
		g.radius = 7.0
		g.height = 15.0
		g.radial_segments = 24
		var a := i * TAU / 12.0
		var x := Malhas.por(n, g, Vector3(cos(a) * 1.6, 8, sin(a) * 1.6), [VERMELHO, Color("ffd23f"), Color("0b7e86")][i % 3])
		x.scale = Vector3.ONE * 0.85
	Malhas.cilindro(n, 1.3, 4.0, Vector3(0, 1.0, 0), VERMELHO, Vector3.ZERO, 4.6)
	for x in [-0.9, 0.9]:
		for z in [-0.9, 0.9]:
			Malhas.cilindro(n, 0.06, 3.0, Vector3(x, -2.2, z), NAVY)
	Malhas.caixa(n, Vector3(2.4, 1.7, 2.4), Vector3(0, -4.3, 0), MADEIRA)
	Malhas.caixa(n, Vector3(2.6, 0.25, 2.6), Vector3(0, -3.5, 0), PALHA)


static func _estatua(n: Node3D) -> void:
	Malhas.caixa(n, Vector3(4.4, 0.4, 5.6), Vector3(0, 0.2, 0), Color("c9c3b4"))
	Malhas.caixa(n, Vector3(3.2, 1.6, 4.4), Vector3(0, 1.2, 0), BRANCO)
	Malhas.caixa(n, Vector3(3.4, 0.18, 4.6), Vector3(0, 2.0, 0), Paisagem.OURO)
	Malhas.texto(n, "REBANHO DE 50", Vector3(-1.62, 1.2, 0), 78, NAVY, Vector3(0, -90, 0))
	Malhas.texto(n, "REBANHO DE 50", Vector3(0, 1.2, -2.22), 56, NAVY, Vector3(0, 180, 0))
	var v := Node3D.new()
	v.position.y = 2.05
	v.scale = Vector3.ONE * 1.7
	n.add_child(v)
	Malhas.vaca(v, "gir").pause()
	for x: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
		x.material_override = Malhas.material(Paisagem.OURO, 0.18)
