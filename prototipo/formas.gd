class_name Formas
## As formas simples do protótipo. Só servem para testar o ritmo: o que ficar vai para o Blender depois.

const FERRO := Color("8d9698")
const ESCURO := Color("454b4d")
const TABUA := Color("9a6b3f")
const LEITE := Color("fbf7ea")
const VERMELHO := Color("b4452f")


static func grupo(pai: Node3D, pos := Vector3.ZERO, giro := 0.0) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation_degrees.y = giro
	pai.add_child(n)
	return n


static func parede(pai: Node3D, tam: Vector3, pos: Vector3) -> StaticBody3D:
	var c := StaticBody3D.new()
	c.collision_layer = 1
	Malhas.colisao(c, tam, pos)
	pai.add_child(c)
	return c


## Uma vara entre dois pontos: corda, tubo ou jato de leite.
static func vara(pai: Node3D, a: Vector3, b: Vector3, raio: float, cor: Color) -> MeshInstance3D:
	var m := Malhas.cilindro(pai, raio, 1.0, (a + b) / 2.0, cor)
	var y := (b - a)
	var x := y.normalized().cross(Vector3.FORWARD if absf(y.normalized().z) < 0.9 else Vector3.RIGHT).normalized()
	m.basis = Basis(x, y, x.cross(y).normalized())
	return m


static func corda(pai: Node3D, a: Vector3, b: Vector3, folga: float, cor := Color("d9bd85")) -> void:
	var antes := a
	for i in range(1, 9):
		var t := i / 8.0
		var p := a.lerp(b, t) - Vector3(0, sin(t * PI) * folga, 0)
		p.y = maxf(p.y, 0.04)
		vara(pai, antes, p, 0.022, cor)
		antes = p


## Estaca fincada no chão, com o nó da corda.
static func estaca(pai: Node3D, pos: Vector3) -> void:
	var n := grupo(pai, pos)
	n.rotation_degrees.z = -7
	Malhas.cilindro(n, 0.085, 1.0, Vector3(0, 0.5, 0), TABUA, Vector3.ZERO, 0.1)
	Malhas.cilindro(n, 0.11, 0.05, Vector3(0, 1.0, 0), Color("c79a68"))
	for i in 3:
		Malhas.cilindro(n, 0.115, 0.035, Vector3(0, 0.66 + i * 0.045, 0), Color("d9bd85"))


## Balde de lata. O nó "leite" sobe conforme enche.
static func balde(pai: Node3D, esc := 1.0) -> Node3D:
	var n := grupo(pai)
	n.scale = Vector3.ONE * esc
	var lata := Malhas.cilindro(n, 0.13, 0.3, Vector3(0, 0.15, 0), FERRO, Vector3.ZERO, 0.175)
	(lata.mesh as CylinderMesh).cap_top = false
	lata.material_override = Malhas.material(FERRO).duplicate()
	(lata.material_override as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	for y: float in [0.06, 0.24]:
		var aro := Malhas.cilindro(n, 0.134 + y * 0.15, 0.016, Vector3(0, y, 0), ESCURO, Vector3.ZERO, 0.136 + y * 0.15)
		(aro.mesh as CylinderMesh).cap_top = false
		(aro.mesh as CylinderMesh).cap_bottom = false
	var a := TorusMesh.new()
	a.inner_radius = 0.165
	a.outer_radius = 0.182
	Malhas.por(n, a, Vector3(0, 0.31, 0), ESCURO, Vector3(68, 0, 0))
	var l := Malhas.cilindro(n, 0.158, 0.012, Vector3(0, 0.03, 0), LEITE)
	l.name = "leite"
	return n


static func encher(b: Node3D, parte: float) -> void:
	var l: MeshInstance3D = b.get_node("leite")
	l.visible = parte > 0.01
	l.position.y = lerpf(0.03, 0.27, parte)
	l.scale = Vector3(lerpf(0.84, 1.05, parte), 1, lerpf(0.84, 1.05, parte))


## Carrinho de mão com três latões. Os nós latao_0 a latao_2 mudam de tampa quando enchem.
static func carrinho(pai: Node3D) -> Node3D:
	var n := grupo(pai)
	Malhas.caixa(n, Vector3(0.75, 0.06, 1.15), Vector3(0, 0.42, 0), TABUA)
	for x: float in [-0.36, 0.36]:
		Malhas.caixa(n, Vector3(0.04, 0.16, 1.15), Vector3(x, 0.52, 0), Color("7a4b28"))
		vara(n, Vector3(x, 0.46, 0.5), Vector3(x * 0.9, 0.86, 1.15), 0.025, Color("7a4b28"))
		Malhas.caixa(n, Vector3(0.05, 0.42, 0.05), Vector3(x, 0.21, 0.45), ESCURO)
	var roda := grupo(n, Vector3(0, 0.23, -0.62))
	roda.name = "roda"
	Malhas.cilindro(roda, 0.23, 0.08, Vector3.ZERO, ESCURO, Vector3(0, 0, 90))
	Malhas.cilindro(roda, 0.1, 0.1, Vector3.ZERO, FERRO, Vector3(0, 0, 90))
	for i in 3:
		var l := grupo(n, Vector3(0, 0.45, -0.38 + i * 0.37))
		l.name = "latao_%d" % i
		Malhas.cilindro(l, 0.165, 0.4, Vector3(0, 0.2, 0), FERRO)
		Malhas.cilindro(l, 0.165, 0.1, Vector3(0, 0.45, 0), FERRO, Vector3.ZERO, 0.1)
		Malhas.cilindro(l, 0.115, 0.05, Vector3(0, 0.52, 0), ESCURO).name = "tampa"
	return n


static func banquinho(pai: Node3D, pos: Vector3) -> Node3D:
	var n := grupo(pai, pos)
	Malhas.cilindro(n, 0.2, 0.05, Vector3(0, 0.36, 0), TABUA)
	for i in 3:
		var d := Vector3(0.14, 0, 0).rotated(Vector3.UP, i * TAU / 3.0)
		vara(n, d + Vector3(0, 0.35, 0), d * 1.4, 0.022, Color("7a4b28"))
	return n


## Caixote aberto que leva os potes de whey.
static func caixote(pai: Node3D) -> Node3D:
	var n := grupo(pai)
	Malhas.caixa(n, Vector3(0.72, 0.03, 0.5), Vector3(0, 0.02, 0), TABUA)
	for z: float in [-0.25, 0.25]:
		Malhas.caixa(n, Vector3(0.74, 0.15, 0.025), Vector3(0, 0.09, z), Color("b98a55"))
	for x: float in [-0.36, 0.36]:
		Malhas.caixa(n, Vector3(0.025, 0.15, 0.5), Vector3(x, 0.09, 0), Color("b98a55"))
	return n


## Corda enrolada na mão, para levar a vaca.
static func laco(pai: Node3D) -> Node3D:
	var n := grupo(pai)
	for i in 4:
		var t := TorusMesh.new()
		t.inner_radius = 0.115
		t.outer_radius = 0.145
		Malhas.por(n, t, Vector3(i * 0.012, 0, i * 0.022), Color("d9bd85"), Vector3(80, i * 9, 0))
	return n


static func pote(pai: Node3D, pos: Vector3) -> Node3D:
	return Fazenda3D.por(pai, "mao/pote", pos)


## A venda da beira da estrada: balcão, toldo listrado e placa.
static func venda(pai: Node3D, pos: Vector3, giro := 0.0) -> Node3D:
	var n := grupo(pai, pos, giro)
	Malhas.caixa(n, Vector3(5.2, 0.12, 3.4), Vector3(0, 0.03, -0.4), Color("8a5a34"))
	Malhas.caixa(n, Vector3(5.0, 2.7, 0.12), Vector3(0, 1.4, -2.0), Color("c98f58"))
	for x: float in [-2.45, 2.45]:
		Malhas.caixa(n, Vector3(0.12, 2.7, 2.0), Vector3(x, 1.4, -1.0), Color("c98f58"))
		Malhas.caixa(n, Vector3(0.14, 2.5, 0.14), Vector3(x, 1.25, 1.1), Color("6b4a2b"))
	Malhas.caixa(n, Vector3(4.6, 0.95, 0.55), Vector3(0, 0.5, 0.35), TABUA)
	Malhas.caixa(n, Vector3(4.8, 0.09, 0.75), Vector3(0, 1.02, 0.35), Color("6b4a2b"))
	for i in 9:
		Malhas.caixa(n, Vector3(0.6, 0.07, 3.6), Vector3(-2.4 + i * 0.6, 2.86, -0.3), VERMELHO if i % 2 == 0 else Color("f6e9cd"), Vector3(9, 0, 0))
	for y: float in [1.35, 1.95]:
		Malhas.caixa(n, Vector3(4.4, 0.06, 0.4), Vector3(0, y, -1.78), Color("6b4a2b"))
		for i in 7:
			Malhas.cilindro(n, 0.11, 0.26, Vector3(-1.9 + i * 0.63, y + 0.16, -1.78), [Color("d98a3d"), Color("5f8f4a"), Color("c9b458"), VERMELHO][(i + int(y)) % 4])
	Malhas.caixa(n, Vector3(2.5, 0.75, 0.1), Vector3(0, 3.55, 1.15), Color("4a2f1c"))
	for x: float in [-1.0, 1.0]:
		Malhas.caixa(n, Vector3(0.09, 0.9, 0.09), Vector3(x, 3.1, 1.1), Color("6b4a2b"))
	Malhas.texto(n, "VENDA", Vector3(0, 3.55, 1.22), 120, Color("ffe9a8")).shaded = false
	parede(n, Vector3(5.0, 3.0, 2.9), Vector3(0, 1.5, -0.75))
	return n


## O fogão de fora, na varanda da cozinha. A panela aparece quando é comprada.
static func fogao(pai: Node3D, pos: Vector3, giro := 0.0) -> Node3D:
	var n := grupo(pai, pos, giro)
	var tijolo := Color("a85f43")
	Malhas.caixa(n, Vector3(1.7, 0.8, 0.95), Vector3(0, 0.4, 0), tijolo)
	Malhas.caixa(n, Vector3(1.8, 0.08, 1.05), Vector3(0, 0.84, 0), Color("5d6466"))
	Malhas.caixa(n, Vector3(0.6, 0.4, 0.05), Vector3(0, 0.35, 0.48), Color("2b2320"))
	var fogo := Malhas.esfera(n, 0.14, Vector3(0, 0.27, 0.5), Color("ff9a3c"))
	fogo.name = "fogo"
	fogo.material_override = Malhas.material(Color("e8742a"), 0.7)
	fogo.scale = Vector3(1.5, 0.55, 0.4)
	fogo.visible = false
	Malhas.cilindro(n, 0.11, 2.2, Vector3(0.68, 1.9, -0.3), ESCURO)
	for x: float in [-1.5, 1.5]:
		Malhas.caixa(n, Vector3(0.12, 2.6, 0.12), Vector3(x, 1.3, 0.9), Color("6b4a2b"))
		Malhas.caixa(n, Vector3(0.12, 2.6, 0.12), Vector3(x, 1.3, -0.9), Color("6b4a2b"))
	Malhas.caixa(n, Vector3(3.4, 0.09, 2.3), Vector3(0, 2.7, 0), Color("a4573a"), Vector3(7, 0, 0))
	Malhas.caixa(n, Vector3(0.7, 0.8, 0.7), Vector3(-1.45, 0.4, 0), TABUA)
	Malhas.texto(n, "COZINHA", Vector3(0, 2.42, 1.0), 64, Color("4a2f1c"))
	parede(n, Vector3(2.7, 2.0, 1.1), Vector3(-0.45, 1.0, 0))
	return n


static func panela(pai: Node3D, grande: bool) -> Node3D:
	var n := grupo(pai, Vector3(-0.15, 0.88, 0))
	var r := 0.36 if grande else 0.23
	var h := 0.42 if grande else 0.26
	var c := Malhas.cilindro(n, r, h, Vector3(0, h / 2.0, 0), Color("b9c0bf") if grande else ESCURO)
	(c.mesh as CylinderMesh).cap_top = false
	for x: float in [-1.0, 1.0]:
		Malhas.caixa(n, Vector3(0.12, 0.03, 0.12), Vector3(x * (r + 0.05), h * 0.75, 0), Color("2b2320"))
	var l := Malhas.cilindro(n, r * 0.95, 0.012, Vector3(0, h * 0.8, 0), LEITE)
	l.name = "leite"
	l.visible = false
	var colher := grupo(n, Vector3(0, h * 0.8, 0))
	colher.name = "colher"
	vara(colher, Vector3(r * 0.55, -0.1, 0), Vector3(r * 0.8, 0.5, 0), 0.02, TABUA)
	return n


## A primeira ordenhadeira: motor, latão grande e as quatro teteiras.
static func ordenhadeira(pai: Node3D, pos: Vector3, ubere: Vector3) -> Node3D:
	var n := grupo(pai, pos)
	Malhas.caixa(n, Vector3(0.9, 0.08, 0.7), Vector3(0, 0.06, 0), Color("6b4a2b"))
	Malhas.caixa(n, Vector3(0.42, 0.42, 0.5), Vector3(-0.2, 0.31, 0), Color("4f7a46"))
	var roda := grupo(n, Vector3(-0.2, 0.35, 0.3))
	roda.name = "roda"
	Malhas.cilindro(roda, 0.2, 0.06, Vector3.ZERO, ESCURO, Vector3(90, 0, 0))
	for i in 3:
		Malhas.caixa(roda, Vector3(0.05, 0.36, 0.07), Vector3.ZERO, FERRO, Vector3(0, 0, i * 60))
	Malhas.cilindro(n, 0.2, 0.55, Vector3(0.28, 0.37, 0), FERRO)
	Malhas.cilindro(n, 0.2, 0.12, Vector3(0.28, 0.7, 0), FERRO, Vector3.ZERO, 0.11)
	var u := ubere - pos
	corda(n, Vector3(0.28, 0.76, 0), u, 0.12, Color("2f2b28"))
	for i in 4:
		var p := u + Vector3(-0.05 + 0.1 * (i % 2), -0.03, -0.05 + 0.1 * floorf(i / 2.0))
		Malhas.cilindro(n, 0.024, 0.12, p, FERRO)
	return n
