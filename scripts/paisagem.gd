class_name Paisagem
extends Node3D
## Tudo que o jogador vê e não alcança: cerca, estrada, casa, celeiro, lago, mata e serra.
## Usa MultiMesh (um desenho repetido) para pesar pouco no computador.

var _r := RandomNumberGenerator.new()
var _pas: Node3D
var _lampadas: MultiMeshInstance3D
var _janelas: Array[MeshInstance3D] = []
var _subindo := false
var _tween: Tween
var _da_cerca: Node3D
var _faixa: MultiMeshInstance3D      # a linha de luz da cerca moderna
var patente := 0
var _casa: Node3D
var _celeiro: Node3D
var _estrada: Node3D
var enfeites: Array[Node3D] = []      # os prêmios das missões, na ordem
var _luz_estrada: MultiMeshInstance3D
var moderna: bool:
	get: return patente >= 1

const OURO := Color("f0b429")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS      # os prêmios sobem com o jogo parado
	_r.seed = 2026
	_chao()
	_cerca()
	_fazenda()
	_plantas()
	_relevo()


func _process(dt: float) -> void:
	if not get_tree().paused or _subindo:
		_pas.rotate_object_local(Vector3(0, 0, 1), dt * 0.7)
	if enfeites.size() > 14:      # o balão sobe e desce devagar
		enfeites[14].position = Enfeites.ONDE[14][0] + Vector3(sin(Partida.tempo * 0.03) * 14.0, sin(Partida.tempo * 0.11) * 2.5, 0)
	var noite := Ceu.escuro(Partida.hora()) > 0.45
	_lampadas.material_override = Malhas.material(Color("ffe08a"), 3.0 if noite else 0.0)
	if _luz_estrada:
		_luz_estrada.material_override = _lampadas.material_override
	if _faixa:
		_faixa.material_override = Malhas.material(Color("35e0d8"), 2.5 if noite else 0.4)
	for j in _janelas:
		j.material_override = Malhas.material(Color("ffd873") if noite else Color("9fc4d3"), 1.8 if noite else 0.0)


func _chao() -> void:
	Malhas.caixa(self, Vector3(3000, 0.1, 3000), Vector3(0, -0.13, 0), Color("86a95c"))
	Malhas.caixa(self, Vector3(100, 0.1, 100), Vector3(0, -0.05, 0), Color("7fae58"))
	# marcas a cada 10 m, para o jogador medir a fábrica no olho
	for i in range(-4, 5):
		Malhas.caixa(self, Vector3(0.06, 0.012, 100), Vector3(i * 10, 0.0, 0), Color("91bd6a"))
		Malhas.caixa(self, Vector3(100, 0.012, 0.06), Vector3(0, 0.0, i * 10), Color("91bd6a"))
	Malhas.caixa(self, Vector3(54, 0.03, 4), Vector3(23, 0.005, -9), Color("a99b84"))
	var terra := Color("c7a877")
	Malhas.caixa(self, Vector3(200, 0.04, 6), Vector3(150, -0.06, -9), terra)
	Malhas.caixa(self, Vector3(6, 0.04, 40), Vector3(15, -0.06, 70), terra)
	Malhas.caixa(self, Vector3(300, 0.04, 6), Vector3(100, -0.055, 92), terra)
	Malhas.caixa(self, Vector3(6, 0.04, 102), Vector3(248, -0.05, 42), terra)


func _multi(malha: Mesh, cor: Color, ts: Array[Transform3D]) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = malha
	mm.instance_count = ts.size()
	for i in ts.size():
		mm.set_instance_transform(i, ts[i])
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = Malhas.material(cor)
	add_child(n)
	return n


## Muitas cópias de um modelo de pacote, em blocos: o bloco fora da tela não é desenhado
## e o bloco distante usa a versão simples. Sombra só onde o jogador vê de perto.
func _copias(caminho: String, ts: Array, cores := {}, sombra := false, bloco := 40.0) -> void:
	var blocos := {}
	for t: Transform3D in ts:
		var k := Vector2i(floori(t.origin.x / bloco), floori(t.origin.z / bloco))
		if not blocos.has(k):
			blocos[k] = [] as Array[Transform3D]
		blocos[k].append(t)
	for k: Vector2i in blocos:
		var n := _multi(Malhas.modelo(caminho, cores), Color.WHITE, blocos[k])
		n.material_override = null
		if not sombra:
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _cilindro(b: float, t: float, h: float, lados := 7) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = b
	c.top_radius = t
	c.height = h
	c.radial_segments = lados
	c.rings = 1
	return c


func _bola(raio: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = raio
	s.height = raio * 2.0
	s.radial_segments = 8
	s.rings = 5
	return s


func _bloco(t: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = t
	return b


func _em(p: Vector3, esc := 1.0, giro := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, giro).scaled(Vector3.ONE * esc), p)


## Cerca de 1,5 m com dois portões: vacas (sul) e caminhão (leste). Começa de madeira; a moderna é o prêmio do $ 1.000.000.
func _cerca() -> void:
	var antiga := _da_cerca
	_da_cerca = Node3D.new()
	add_child(_da_cerca)
	var postes: Array[Transform3D] = []
	var altos: Array[Transform3D] = []
	var luzes: Array[Transform3D] = []
	var vaos: Array[Transform3D] = []
	for lado in 4:
		var b := Basis(Vector3.UP, lado * PI / 2.0)
		for i in 40:
			var a := -50.0 + i * 2.5
			var meio := b * Vector3(a + 1.25, 0, -50.3)
			var pe := b * Vector3(a, 0, -50.3)
			if moderna and (absf(pe.x - 15.0) < 2.9 and pe.z > 0 or absf(pe.z + 9.0) < 4.1 and pe.x > 0):
				pass      # no portão moderno, só as colunas dele
			else:
				postes.append(Transform3D(b, pe))
			if i % 4 == 0 and not postes.is_empty() and postes[-1].origin.is_equal_approx(pe):
				altos.append(postes[-1])
				luzes.append(_em(b * Vector3(a, 3.0 if moderna else 1.72, -50.3), 1.7 if moderna else 1.0))
			var portao := absf(meio.x - 15.0) < 3.0 and meio.z > 0 or absf(meio.z + 9.0) < 3.6 and meio.x > 0
			if not portao:
				vaos.append(Transform3D(b, meio))
	if moderna:
		_parte(Vector3(0.18, 1.9, 0.18), 0.95, Color("142b38"), postes)
		_parte(Vector3(0.26, 0.1, 0.26), 1.95, OURO, postes)
		_parte(Vector3(0.12, 2.9, 0.12), 1.45, Color("142b38"), altos)
		_parte(Vector3(2.5, 0.4, 0.3), 0.2, Color("e9eef0"), vaos)
		_parte(Vector3(2.32, 1.1, 0.05), 1.0, Color(0.62, 0.86, 0.92, 0.4), vaos)
		_parte(Vector3(2.5, 0.1, 0.14), 1.62, Color("c3ccd0"), vaos)
		_faixa = _parte(Vector3(2.5, 0.06, 0.32), 0.42, Color("35e0d8"), vaos)
	else:
		_parte(Vector3(0.2, 1.6, 0.2), 0.8, Color("8a5f3a"), postes)
		for y in [0.45, 0.9, 1.35]:
			_parte(Vector3(2.5, 0.16, 0.06), y, Color("a87549"), vaos)
	_lampadas = _multi(_bola(0.13), Color("ffe08a"), luzes)
	_lampadas.reparent(_da_cerca)
	_portao(Vector3(15, 0, 50.3), 0.0, 5.0, "VACAS")
	_portao(Vector3(50.3, 0, -9), 90.0, 7.5, "CAMINHÃO")
	if antiga:
		antiga.queue_free()


## A mesma caixa em todos os lugares da lista, na altura y.
func _parte(tam: Vector3, y: float, cor: Color, onde: Array[Transform3D]) -> MultiMeshInstance3D:
	var ts: Array[Transform3D] = []
	for t in onde:
		ts.append(t.translated(Vector3(0, y, 0)))
	var n := _multi(_bloco(tam), cor, ts)
	n.reparent(_da_cerca)
	return n


## Deixa a fazenda com a cara da patente. Cada uma mantém os prêmios das anteriores.
func promover(n: int) -> void:
	var antes := patente
	patente = maxi(patente, n)
	if patente == antes:
		return
	_cerca()             # a placa do portão muda em todas
	if antes < 2 and patente >= 2:
		_sede()
	if antes < 3 and patente >= 3:
		_celeiro_moderno()
		_asfaltar()


## Põe na paisagem os prêmios das n primeiras missões. Com subir, o novo sai do chão.
func enfeitar(n: int, subir_novo := false) -> void:
	while enfeites.size() < n:
		var e := Enfeites.criar(self, enfeites.size())
		enfeites.append(e)
		if subir_novo and enfeites.size() - 1 != 14:
			e.position.y = -8.0
			create_tween().tween_property(e, "position:y", 0.0, 1.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Faz o prêmio da patente sair do chão, para o passeio da câmera.
func subir(n: int) -> void:
	var o: Node3D = [null, _da_cerca, _casa, _celeiro][n]
	if not o:
		return
	if _tween:
		_tween.kill()
	_subindo = true
	o.position.y = -[0.0, 3.5, 14.0, 18.0][n]
	_tween = create_tween()
	var t := _tween
	t.tween_property(o, "position:y", 0.0, 3.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_callback(func() -> void: _subindo = false)


func _portao(pos: Vector3, giro: float, larg: float, nome: String) -> void:
	var n := Node3D.new()
	n.position = pos
	n.rotation_degrees.y = giro
	_da_cerca.add_child(n)
	if moderna:
		for x in [-larg / 2.0 - 0.2, larg / 2.0 + 0.2]:
			Malhas.caixa(n, Vector3(0.8, 5.6, 0.8), Vector3(x, 2.8, 0), Color("e9eef0"))
			for y in [0.25, 5.2]:
				Malhas.caixa(n, Vector3(0.9, 0.2, 0.9), Vector3(x, y, 0), OURO)
			Malhas.esfera(n, 0.42, Vector3(x, 6.0, 0), OURO)
		Malhas.caixa(n, Vector3(larg + 0.2, 1.5, 0.3), Vector3(0, 4.75, 0), OURO)
		Malhas.caixa(n, Vector3(larg, 1.3, 0.36), Vector3(0, 4.75, 0), Color("142b38"))
		for g in [0.0, 180.0]:
			var z := 0.2 if g == 0.0 else -0.2
			Malhas.texto(n, nome, Vector3(0, 5.02, z), 120, Color.WHITE, Vector3(0, g, 0))
			Malhas.texto(n, "FAZENDA DE " + ["", "1 MILHÃO", "3 MILHÕES", "10 MILHÕES"][patente], Vector3(0, 4.42, z), 72, Color("ffd45e"), Vector3(0, g, 0))
		for i in int(larg / 0.5):
			Malhas.caixa(n, Vector3(0.08, 1.7, 0.08), Vector3(-larg / 2.0 + 0.5 + i * (larg - 1.0) / (int(larg / 0.5) - 1), 0.95, 0), Color("142b38"))
		for y in [0.2, 1.7]:
			Malhas.caixa(n, Vector3(larg - 0.6, 0.12, 0.12), Vector3(0, y, 0), OURO)
		return
	for x in [-larg / 2.0, larg / 2.0]:
		Malhas.caixa(n, Vector3(0.35, 4.6, 0.35), Vector3(x, 2.3, 0), Color("0b7e86"))
	Malhas.caixa(n, Vector3(larg + 0.8, 0.8, 0.25), Vector3(0, 4.6, 0), Color("142b38"))
	Malhas.texto(n, nome, Vector3(0, 4.6, -0.14), 110, Color.WHITE, Vector3(0, 180, 0))
	for y in [0.3, 1.5]:
		Malhas.caixa(n, Vector3(larg - 0.4, 0.14, 0.08), Vector3(0, y, 0), Color("f3e3c2"))
	var ang := rad_to_deg(atan2(1.2, larg - 0.4))
	for s in [-1.0, 1.0]:
		Malhas.caixa(n, Vector3(Vector2(1.2, larg - 0.4).length(), 0.12, 0.06), Vector3(0, 0.9, 0), Color("f3e3c2"), Vector3(0, 0, ang * s))


func _grupo(pos: Vector3, giro: float) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation_degrees.y = giro
	add_child(n)
	return n


func _telhado(pai: Node3D, larg: float, alt: float, fundo: float, y: float, cor: Color) -> void:
	var p := PrismMesh.new()
	p.size = Vector3(larg, alt, fundo)
	Malhas.por(pai, p, Vector3(0, y + alt / 2.0, 0), cor)


func _janela(pai: Node3D, tam: Vector3, pos: Vector3) -> void:
	Malhas.caixa(pai, tam + Vector3(0.3, 0.3, -0.04), pos, Color("f3efe6"))
	_janelas.append(Malhas.caixa(pai, tam, pos, Color("9fc4d3")))


func _casa_simples() -> void:
	var casa := _grupo(Vector3(-46, 0, -88), 18)
	_casa = casa
	Malhas.caixa(casa, Vector3(15, 5, 9), Vector3(0, 2.5, 0), Color("f4ecdc"))
	_telhado(casa, 17, 4, 11, 5, Color("b9573a"))
	Malhas.caixa(casa, Vector3(1.4, 4, 1.4), Vector3(4.5, 8, -1), Color("8d4a35"))
	Malhas.caixa(casa, Vector3(1.8, 3.4, 0.2), Vector3(0, 1.7, 4.52), Color("7a4a2e"))
	for x in [-4.8, 4.8]:
		_janela(casa, Vector3(2.2, 1.7, 0.2), Vector3(x, 2.8, 4.52))
	_fumaca(casa, Vector3(4.5, 10.2, -1))


func _celeiro_simples() -> void:
	var cel := _grupo(Vector3(-8, 0, -92), 0)
	_celeiro = cel
	var verm := Color("b23a32")
	Malhas.caixa(cel, Vector3(16, 8, 18), Vector3(0, 4, 0), verm)
	_telhado(cel, 18, 6, 19, 8, Color("7c2a25"))
	Malhas.caixa(cel, Vector3(6, 6, 0.2), Vector3(0, 3, 9.05), Color("8f2b26"))
	for s in [-1.0, 1.0]:
		Malhas.caixa(cel, Vector3(8.4, 0.35, 0.25), Vector3(0, 3, 9.15), Color("f3efe6"), Vector3(0, 0, 45 * s))
		Malhas.caixa(cel, Vector3(0.35, 6, 0.25), Vector3(3 * s, 3, 9.15), Color("f3efe6"))
	_janela(cel, Vector3(2, 1.6, 0.2), Vector3(0, 9.2, 9.45))
	Malhas.cilindro(cel, 3.4, 15, Vector3(18, 7.5, -2), Color("c9d2d6"))
	Malhas.esfera(cel, 3.4, Vector3(18, 15, -2), Color("9fb0b7"))


## Tira a construção antiga. As janelas dela saem da lista das que acendem à noite.
func _demolir(n: Node3D) -> void:
	var ficam: Array[MeshInstance3D] = []
	for j in _janelas:
		if not n.is_ancestor_of(j):
			ficam.append(j)
	_janelas = ficam
	n.free()


## Ouro: a casa simples dá lugar à sede, com dois andares, colunas, varanda e fonte.
func _sede() -> void:
	_demolir(_casa)
	var s := _grupo(Vector3(-46, 0, -88), 18)
	_casa = s
	var branco := Color("f7f3ea")
	var pedra := Color("d9d2c3")
	var telha := Color("33454f")
	Malhas.caixa(s, Vector3(27, 0.5, 15), Vector3(0, 0.25, 0.5), pedra)
	Malhas.caixa(s, Vector3(15, 9, 10), Vector3(0, 5, -0.5), branco)
	for l in [-1.0, 1.0]:
		Malhas.caixa(s, Vector3(6, 5.4, 9), Vector3(9.5 * l, 3.2, -0.5), branco)
		Malhas.caixa(s, Vector3(6.6, 0.35, 9.8), Vector3(9.6 * l, 6.05, -0.5), OURO)
		var asa := PrismMesh.new()
		asa.size = Vector3(9.8, 2.2, 6.8)
		Malhas.por(s, asa, Vector3(9.6 * l, 7.3, -0.5), telha, Vector3(0, 90, 0))
		_janela(s, Vector3(3.6, 2.8, 0.2), Vector3(9.5 * l, 3.0, 4.02))
		for x in [3.2, 6.0]:
			_janela(s, Vector3(1.7, 2.5, 0.2), Vector3(x * l, 2.9, 4.52))
			_janela(s, Vector3(1.7, 2.1, 0.2), Vector3(x * l, 7.2, 4.52))
		for x in [1.9, 4.6]:
			Malhas.cilindro(s, 0.32, 8.4, Vector3(x * l, 4.7, 6.8), Color.WHITE)
			Malhas.caixa(s, Vector3(0.95, 0.35, 0.95), Vector3(x * l, 0.65, 6.8), OURO)
			Malhas.caixa(s, Vector3(0.95, 0.35, 0.95), Vector3(x * l, 8.75, 6.8), OURO)
		Malhas.caixa(s, Vector3(1.3, 4.5, 1.3), Vector3(5.6 * l, 11.4, -2.5), Color("8d4a35"))
		for k in 4:
			Malhas.esfera(s, 0.75, Vector3((4.0 + k * 2.6) * l, 0.6, 9.4), Color("3f7d3e"))
	_telhado(s, 17, 3.4, 11.4, 9.5, telha)
	Malhas.caixa(s, Vector3(11.4, 0.6, 3.4), Vector3(0, 9.2, 6), branco)
	var frontao := PrismMesh.new()
	frontao.size = Vector3(11.6, 2.4, 3.6)
	Malhas.por(s, frontao, Vector3(0, 10.7, 6), OURO)
	Malhas.caixa(s, Vector3(11, 0.3, 2.6), Vector3(0, 5.0, 5.7), pedra)
	for x in range(-5, 6):
		Malhas.caixa(s, Vector3(0.12, 0.9, 0.12), Vector3(x, 5.6, 6.8), branco)
	Malhas.caixa(s, Vector3(10.6, 0.14, 0.2), Vector3(0, 6.05, 6.8), OURO)
	Malhas.caixa(s, Vector3(2.8, 3.8, 0.2), Vector3(0, 2.4, 4.55), Color("5f3a22"))
	Malhas.caixa(s, Vector3(0.1, 3.8, 0.24), Vector3(0, 2.4, 4.56), OURO)
	_janela(s, Vector3(2.4, 2.6, 0.2), Vector3(0, 7.0, 4.52))
	for k in 3:
		Malhas.caixa(s, Vector3(6 + k, 0.17, 0.8), Vector3(0, 0.42 - k * 0.15, 8.2 + k * 0.7), pedra)
	# fonte
	Malhas.cilindro(s, 3.0, 0.7, Vector3(0, 0.35, 15.5), pedra)
	Malhas.cilindro(s, 2.6, 0.1, Vector3(0, 0.7, 15.5), Color("6cc3e0"))
	Malhas.cilindro(s, 0.3, 2.2, Vector3(0, 1.4, 15.5), pedra)
	Malhas.cilindro(s, 0.3, 0.4, Vector3(0, 2.5, 15.5), OURO, Vector3.ZERO, 1.3)
	_fumaca(s, Vector3(5.6, 14, -2.5))


## Diamante: celeiro de aço e vidro, com painéis solares e três silos.
func _celeiro_moderno() -> void:
	_demolir(_celeiro)
	var c := _grupo(Vector3(-8, 0, -92), 0)
	_celeiro = c
	var aco := Color("e6ecef")
	var navy := Color("142b38")
	Malhas.caixa(c, Vector3(22, 0.4, 24), Vector3(0, 0.2, 0), Color("b9c2c6"))
	Malhas.caixa(c, Vector3(19, 8, 20), Vector3(0, 4.4, 0), aco)
	Malhas.caixa(c, Vector3(19.4, 0.9, 20.4), Vector3(0, 0.85, 0), navy)
	for l in [-1.0, 1.0]:      # telhado em duas águas, com painéis solares
		Malhas.caixa(c, Vector3(11.4, 0.4, 21.4), Vector3(5.1 * l, 10.35, 0), navy, Vector3(0, 0, -22 * l))
		for k in 4:
			Malhas.caixa(c, Vector3(8.4, 0.12, 4.2), Vector3(5.2 * l, 10.65, -7.4 + k * 4.9), Color("2a5fa8"), Vector3(0, 0, -22 * l))
		for k in 5:
			_janela(c, Vector3(0.2, 2.2, 2.4), Vector3(9.52 * l, 5.6, -7.6 + k * 3.8))
	var oitao := PrismMesh.new()
	oitao.size = Vector3(19, 3.9, 19.6)
	Malhas.por(c, oitao, Vector3(0, 10.3, 0), aco)
	_janelas.append(Malhas.caixa(c, Vector3(9, 6, 0.2), Vector3(0, 3.8, 10.05), Color("9fc4d3")))
	for x in [-4.5, -1.5, 1.5, 4.5]:
		Malhas.caixa(c, Vector3(0.22, 6.2, 0.3), Vector3(x, 3.8, 10.1), navy)
	for y in [0.8, 3.8, 6.9]:
		Malhas.caixa(c, Vector3(9.2, 0.22, 0.3), Vector3(0, y, 10.1), navy)
	Malhas.caixa(c, Vector3(12, 1.7, 0.3), Vector3(0, 8.4, 10.15), navy)
	Malhas.texto(c, "WHEY TO A MILLION", Vector3(0, 8.4, 10.33), 230, Color("ffd45e"))
	for k in 3:
		var x := 15.5 + k * 6.2
		Malhas.cilindro(c, 2.7, 13.0 + k * 1.5, Vector3(x, 6.5 + k * 0.75, -2), aco)
		Malhas.esfera(c, 2.7, Vector3(x, 13.0 + k * 1.5, -2), Color("9fb0b7"))
		for y in [3.0, 7.0, 11.0]:
			Malhas.cilindro(c, 2.76, 0.3, Vector3(x, y, -2), Color("2fa8d6"))


## Diamante: asfalto, faixa amarela e postes de luz no caminho do caminhão.
func _asfaltar() -> void:
	_estrada = _grupo(Vector3.ZERO, 0)
	var asfalto := Color("3f474c")
	Malhas.caixa(_estrada, Vector3(54, 0.034, 4), Vector3(23, 0.006, -9), asfalto)
	Malhas.caixa(_estrada, Vector3(200, 0.06, 7), Vector3(150, -0.05, -9), asfalto)
	Malhas.caixa(_estrada, Vector3(7, 0.06, 109), Vector3(248, -0.04, 42), asfalto)
	Malhas.caixa(_estrada, Vector3(306, 0.06, 7), Vector3(98, -0.045, 92), asfalto)
	Malhas.caixa(_estrada, Vector3(7, 0.06, 38), Vector3(15, -0.05, 70), asfalto)
	var faixas: Array[Transform3D] = []
	for i in 56:
		faixas.append(_em(Vector3(-2.0 + i * 4.4, 0.028 if i < 12 else -0.01, -9)))
	var postes: Array[Transform3D] = []
	var bracos: Array[Transform3D] = []
	var luzes: Array[Transform3D] = []
	for i in 12:
		var l := 1.0 if i % 2 == 0 else -1.0
		var p := Vector3(58 + i * 14, 0, -9 + 4.6 * l)
		postes.append(_em(p + Vector3(0, 3.4, 0)))
		bracos.append(_em(p + Vector3(0, 6.7, -0.9 * l)))
		luzes.append(_em(p + Vector3(0, 6.5, -1.8 * l), 2.2))
	for x: Array in [[Vector3(1.8, 0.012, 0.16), Color("f1c84b"), faixas], [Vector3(0.18, 6.8, 0.18), Color("142b38"), postes], [Vector3(0.14, 0.14, 2.0), Color("142b38"), bracos]]:
		var ts: Array[Transform3D] = []
		ts.assign(x[2])
		_multi(_bloco(x[0]), x[1], ts).reparent(_estrada)
	_luz_estrada = _multi(_bola(0.13), Color("ffe08a"), luzes)
	_luz_estrada.reparent(_estrada)


func _fazenda() -> void:
	_casa_simples()
	_celeiro_simples()
	# cata-vento
	var cv := _grupo(Vector3(32, 0, -84), 0)
	for x in [-1.3, 1.3]:
		for z in [-1.3, 1.3]:
			Malhas.cilindro(cv, 0.12, 14.2, Vector3(x * 0.55, 7, z * 0.55), Color("6f7f86"), Vector3(-5.0 * signf(z), 0, 5.0 * signf(x)))
	_pas = Node3D.new()
	_pas.position = Vector3(0, 14.2, 1)
	cv.add_child(_pas)
	for i in 8:
		var pa := Node3D.new()
		pa.rotation.z = i * PI / 4.0
		_pas.add_child(pa)
		Malhas.caixa(pa, Vector3(0.8, 3, 0.08), Vector3(0, 2, 0), Color("eef3f4"), Vector3(0, 18, 0))
	# lago e riacho
	var lago := Malhas.cilindro(self, 26, 0.06, Vector3(88, -0.04, -72), Color("5fa9c6"))
	(lago.mesh as CylinderMesh).radial_segments = 40
	lago.scale = Vector3(1.4, 1, 0.8)
	Malhas.caixa(self, Vector3(3.5, 0.05, 150), Vector3(112, -0.05, -160), Color("5fa9c6"), Vector3(0, -14, 0))
	# vacas soltas no pasto, só de enfeite
	var racas := ["gir", "holandesa", "pardo", "jersey"]
	for i in 14:
		var v := _grupo(Vector3(_r.randf_range(62, 130), -0.05, _r.randf_range(14, 80)), _r.randf_range(0, 360))
		Malhas.vaca(v, racas[i % 4])
	for x in range(-40, 50, 22):   # postes de luz
		var p := _grupo(Vector3(x, 0, 62), 0)
		Malhas.cilindro(p, 0.14, 8, Vector3(0, 4, 0), Color("6b5a48"))
		Malhas.caixa(p, Vector3(2, 0.14, 0.14), Vector3(0, 7.4, 0), Color("6b5a48"))


func _fumaca(pai: Node3D, pos: Vector3) -> void:
	var f := CPUParticles3D.new()
	f.position = pos
	f.amount = 14
	f.lifetime = 6.0
	f.direction = Vector3(0.3, 1, 0)
	f.spread = 8.0
	f.gravity = Vector3(0.15, 0.1, 0)
	f.initial_velocity_min = 0.8
	f.initial_velocity_max = 1.2
	f.scale_amount_min = 0.6
	f.scale_amount_max = 1.4
	f.mesh = _bola(0.5)
	f.material_override = Malhas.material(Color(1, 1, 1, 0.35), 0.0, true)
	pai.add_child(f)


## Sorteia um ponto em um anel, fora da cerca, da estrada, das construções e do lago.
func _ponto(rmin: float, rmax: float) -> Vector3:
	for _i in 60:
		var a := _r.randf_range(0, TAU)
		var d := _r.randf_range(rmin, rmax)
		var p := Vector3(cos(a) * d, 0, sin(a) * d)
		if absf(p.x) < 56 and absf(p.z) < 56:
			continue
		if p.x > 40 and absf(p.z + 9) < 9 or absf(p.x - 15) < 8 and p.z > 0 and p.z < 100 or absf(p.z - 92) < 8 and p.x > -55:
			continue
		if Rect2(-66, -112, 110, 40).has_point(Vector2(p.x, p.z)) or Rect2(44, -100, 90, 56).has_point(Vector2(p.x, p.z)) or Rect2(-130, -46, 74, 92).has_point(Vector2(p.x, p.z)):
			continue
		return p
	return Vector3(0, -50, 0)


func _plantas() -> void:
	# milho a oeste: pés detalhados na frente, simples atrás, onde uma fileira esconde a outra
	var fileiras := {"Corn_4": [], "Corn_3": [], "Corn_2": [], "Corn_1": []}
	for i in 26:
		for j in 44:
			var p := Vector3(-62.0 - i * 2.4, 0, -42.0 + j * 1.9) + Vector3(_r.randf_range(-0.2, 0.2), 0, _r.randf_range(-0.2, 0.2))
			var nome := "Corn_4" if i < 1 else ("Corn_3" if i < 4 else ("Corn_2" if i < 9 else "Corn_1"))
			fileiras[nome].append(_em(p, _r.randf_range(1.2, 1.5) * {"Corn_4": 1.0, "Corn_3": 1.55, "Corn_2": 3.0, "Corn_1": 4.9}[nome], _r.randf() * TAU))
	var verde := {"Green": Color("7fa83c"), "DarkGreen2": Color("5d8a30"), "Yellow": Color("e9c94f")}
	for nome: String in fileiras:
		_copias("milho/" + nome, fileiras[nome], verde)
	# ipês-amarelos perto da cerca; árvores comuns no meio
	var ipe := {"Orange": Color("f2c230"), "LightOrange": Color("ffd84f")}
	var folha := {"Green": Color("5c9a4d"), "DarkGreen": Color("3f7d3e")}
	var grupos := {"CommonTree_Autumn_2": [], "CommonTree_Autumn_5": [], "CommonTree_2": [], "CommonTree_4": [], "CommonTree_5": [], "Willow_2": []}
	for i in 90:
		var p := _ponto(60, 100) if i < 22 else _ponto(95, 250)
		var nome: String = ["CommonTree_Autumn_2", "CommonTree_Autumn_5"][i % 2] if i < 22 else ["CommonTree_2", "CommonTree_4", "CommonTree_5", "Willow_2"][i % 4]
		grupos[nome].append(_em(p, _r.randf_range(2.2, 3.2), _r.randf() * TAU))
	for nome: String in grupos:
		_copias("natureza/" + nome, grupos[nome], ipe if "Autumn" in nome else folha, "Autumn" in nome)
	# mata e araucárias ao longe
	var mata: Array[Transform3D] = []
	for i in 420:
		mata.append(_em(_ponto(270, 420) + Vector3(0, 3, 0), _r.randf_range(2.0, 3.6)))
	_multi(_bola(2.6), Color("3b6d48"), mata)
	var ta: Array[Transform3D] = []
	var ca: Array[Transform3D] = []
	for i in 46:
		var p := _ponto(200, 330)
		var e := _r.randf_range(1.0, 1.6)
		ta.append(_em(p + Vector3(0, 9 * e, 0), e))
		for k in 3:
			ca.append(_em(p + Vector3(0, (14.0 + k * 2.4) * e, 0), e * (1.0 - k * 0.22)))
	_multi(_cilindro(0.55, 0.3, 18), Color("5b4632"), ta)
	_multi(_cilindro(1.0, 6.2, 1.8, 9), Color("2f6146"), ca)
	# capim, flores, arbustos e pedras logo depois da cerca
	var beira := {"Grass": [], "Grass_2": [], "Flowers": [], "Bush_2": [], "BushBerries_1": [], "Rock_2": [], "Rock_Moss_4": []}
	for i in 900:
		var l := _r.randi_range(0, 3)
		var p := Vector3(_r.randf_range(-62, 62), 0, -_r.randf_range(51.2, 62)).rotated(Vector3.UP, l * PI / 2.0)
		if p.x > 0 and absf(p.z + 9) < 5 or p.z > 0 and absf(p.x - 15) < 5:
			continue
		var nome: String = "Flowers" if i % 7 == 0 else ("Bush_2" if i % 23 == 0 else ("BushBerries_1" if i % 41 == 0 else ("Rock_2" if i % 31 == 0 else ("Rock_Moss_4" if i % 53 == 0 else ["Grass", "Grass_2"][i % 2]))))
		beira[nome].append(_em(p, _r.randf_range(0.8, 1.3), _r.randf() * TAU))
	var mato := {"Green": Color("8fb552"), "Cyan": Color("f4f0ff"), "Yellow": Color("ffd84f"), "Berry": Color("c8463c")}
	for nome: String in beira:
		_copias("natureza/" + nome, beira[nome], mato, "Bush" in nome)


## Colinas verdes e serra azulada, como anéis em volta da fazenda.
func _relevo() -> void:
	_anel(480, 44, 18, Color("5f915c"), 11, 1.2)
	_anel(760, 105, 42, Color("4f8290"), 5, 1.6)
	_anel(1150, 205, 85, Color("6b8fb3"), 9, 2.2)


func _anel(raio: float, alt: float, varia: float, cor: Color, semente: int, freq: float) -> void:
	var ru := FastNoiseLite.new()
	ru.seed = semente
	ru.frequency = 0.012 * freq
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 160
	var topo := []
	for i in n + 1:
		var a := float(i % n) / n * TAU
		var d := Vector3(cos(a), 0, sin(a))
		var h := alt * 0.6 + ru.get_noise_2d(d.x * 100.0, d.z * 100.0) * varia * 1.6 + ru.get_noise_2d(d.x * 420.0, d.z * 420.0) * varia * 0.25
		topo.append([d * raio * 0.72 + Vector3(0, -4, 0), d * raio + Vector3(0, maxf(h, 6.0), 0)])
	for i in n:
		var a: Vector3 = topo[i][0]
		var b: Vector3 = topo[i][1]
		var c: Vector3 = topo[i + 1][1]
		var e: Vector3 = topo[i + 1][0]
		for v: Vector3 in [a, c, b, a, e, c]:
			st.set_smooth_group(-1)
			st.add_vertex(v)
	st.generate_normals()
	var m := Malhas.por(self, st.commit(), Vector3.ZERO, cor)
	var mat: StandardMaterial3D = Malhas.material(cor).duplicate()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
