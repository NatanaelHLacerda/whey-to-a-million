class_name Jogador
extends CharacterBody3D
## Primeira pessoa. Ferramentas: 1 manuseio, 2 chave inglesa, 3 balde.

const SENSIBILIDADE := 0.0022
const LANCAR := 9.0

var mundo: Node3D
var camera := Camera3D.new()
var ferramenta := 1
var balde := 0.0
var alvo: Object = null:          # o objeto pode sumir (vendido, encaixotado) entre um passo e outro
	get:
		return alvo if is_instance_valid(alvo) else null
var segurando: RigidBody3D = null
var distancia := 2.6

# construção
var construindo := ""            # tipo da peça na mão
var movendo: Peca = null         # peça já existente sendo mudada de lugar
var giro := 0
var ultima_compra := ""
var celula := Vector2i.ZERO
var _arrasto = null              # célula onde começou o arrasto da esteira
var _orig := [Vector2i.ZERO, 0]

var _molde := MeshInstance3D.new()
var _seta: MeshInstance3D
var _raio: MeshInstance3D
var _modelos := {}


func _init() -> void:
	collision_layer = 2
	collision_mask = 1 | 16
	var c := CollisionShape3D.new()
	var s := CapsuleShape3D.new()
	s.radius = 0.32
	s.height = 1.75
	c.shape = s
	c.position.y = 0.88
	add_child(c)
	camera.position.y = 1.62
	camera.fov = 75
	camera.far = 2200
	camera.near = 0.06
	add_child(camera)
	_montar_modelos()


func _ready() -> void:
	_molde.mesh = BoxMesh.new()
	_molde.top_level = true
	add_child(_molde)
	var p := PrismMesh.new()
	p.size = Vector3(0.7, 0.9, 0.08)
	_seta = Malhas.por(_molde, p, Vector3.ZERO, Color("ffc46b"), Vector3(-90, 0, 0))
	_molde.visible = false
	var cil := CylinderMesh.new()
	cil.top_radius = 0.018
	cil.bottom_radius = 0.018
	cil.height = 1.0
	_raio = Malhas.por(self, cil, Vector3.ZERO, Color.WHITE)
	_raio.material_override = Malhas.material(Color("7fe0e2"), 2.0, true)
	_raio.top_level = true
	_raio.visible = false
	trocar(1)


func _montar_modelos() -> void:
	for i in [1, 2, 3]:
		var n := Node3D.new()
		n.position = Vector3(0.34, -0.27, -0.62)
		n.scale = Vector3.ONE * 0.62
		camera.add_child(n)
		_modelos[i] = n
	var navy := Color("2a4654")
	Malhas.caixa(_modelos[1], Vector3(0.12, 0.13, 0.42), Vector3.ZERO, navy)
	Malhas.caixa(_modelos[1], Vector3(0.09, 0.2, 0.1), Vector3(0, -0.13, 0.12), navy.darkened(0.3))
	Malhas.caixa(_modelos[1], Vector3(0.125, 0.03, 0.2), Vector3(0, 0.03, 0.05), Color("0b7e86"))
	Malhas.esfera(_modelos[1], 0.055, Vector3(0, 0, -0.24), Color("7fe0e2"))
	Malhas.caixa(_modelos[2], Vector3(0.05, 0.42, 0.03), Vector3(0, 0, 0), Color("b8c4c9"), Vector3(-20, 0, 18))
	for x in [-0.05, 0.05]:
		Malhas.caixa(_modelos[2], Vector3(0.035, 0.12, 0.03), Vector3(x - 0.075, 0.24, -0.08), Color("b8c4c9"), Vector3(-20, 0, 18))
	Malhas.cilindro(_modelos[3], 0.11, 0.26, Vector3(0, -0.03, 0), Color("c3ccd0"), Vector3.ZERO, 0.15)
	Malhas.cilindro(_modelos[3], 0.13, 0.01, Vector3(0, 0.07, 0), Color("ffffff")).name = "Leite"
	for n: Node3D in _modelos.values():
		for m in n.get_children():
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func livre() -> bool:
	return Partida.jogando and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func alcance() -> float:
	return Dados.ALCANCE_MAO


func trocar(n: int) -> void:
	largar()
	cancelar()
	ferramenta = n
	for i: int in _modelos:
		_modelos[i].visible = i == n


# ------------------------------------------------------------------ entrada

func _unhandled_input(e: InputEvent) -> void:
	if not livre():
		return
	if e is InputEventMouseMotion:
		rotate_y(-e.relative.x * SENSIBILIDADE)
		camera.rotation.x = clampf(camera.rotation.x - e.relative.y * SENSIBILIDADE, -1.5, 1.5)
	elif e is InputEventMouseButton:
		match e.button_index:
			MOUSE_BUTTON_LEFT: _botao_esquerdo(e.pressed)
			MOUSE_BUTTON_RIGHT: _botao_direito(e.pressed)
			MOUSE_BUTTON_WHEEL_UP: distancia = minf(alcance(), distancia + 0.3)
			MOUSE_BUTTON_WHEEL_DOWN: distancia = maxf(1.4, distancia - 0.3)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_1: trocar(1)
			KEY_2: trocar(2)
			KEY_3: trocar(3)
			KEY_R: giro = (giro + 1) % 4
			KEY_E: interagir()
			KEY_SHIFT: repetir_compra()


func _botao_esquerdo(apertou: bool) -> void:
	if not apertou:
		largar()
		if movendo:
			cancelar()
		return
	if construindo != "" and not movendo:
		cancelar()
		return
	if ferramenta != 1:
		return
	if alvo is Vaca or alvo is Produto:
		pegar(alvo)
	elif alvo is Peca:
		mover_peca(alvo)
	elif alvo is Caminhao and alvo.vaga:
		mover_peca(alvo.vaga)


func _botao_direito(apertou: bool) -> void:
	if segurando:
		if apertou and segurando is Produto:
			lancar()
		return
	if construindo == "":
		return
	if construindo in Dados.POR_METRO and not movendo:
		if apertou:
			_arrasto = celula
		elif _arrasto != null:
			if mundo.construir_reta(construindo, _arrasto, celula, giro):
				construindo = ""
			_arrasto = null
	elif apertou:
		fixar()


func interagir() -> void:
	if alvo is Caminhao:
		if not alvo.despachar():
			Partida.aviso.emit("O caminhão está vazio")
		return
	var c: Peca = null
	if alvo is Vaca:
		c = alvo.cercado
	elif alvo is Peca and alvo.tipo == "cercado":
		c = alvo
	if c:
		c.racao = Dados.COCHO_S
		Partida.aviso.emit("Cocho cheio por 20 minutos")


# ------------------------------------------------------------------ segurar

func pegar(o: RigidBody3D) -> void:
	if o is Vaca:
		mundo.soltar_vaca(o)
		o.collision_mask = 16      # na mão, passa por cima das peças
	segurando = o
	o.segurado = true
	o.freeze = false
	o.gravity_scale = 0.0
	o.sleeping = false
	if o is Produto:
		o.da_mao = true
	distancia = clampf(camera.global_position.distance_to(o.global_position), 1.8 if o is Produto else 2.8, alcance())


func largar() -> void:
	if not segurando:
		return
	var o := segurando
	segurando = null
	if not is_instance_valid(o):
		return
	o.segurado = false
	o.gravity_scale = 1.0
	o.linear_velocity = o.linear_velocity.limit_length(3.0)
	if o is Vaca:
		o.collision_mask = 1 | 4 | 16
		var c: Peca = mundo.cercado_em(o.global_position, o.raca)
		if c and not mundo.prender_vaca(o, c):
			Partida.aviso.emit("Este cercado está cheio")


func lancar() -> void:
	var o := segurando
	largar()
	o.linear_velocity = -camera.global_basis.z * LANCAR


# ------------------------------------------------------------------ construir

## A peça comprada já aparece na mão; o dinheiro sai quando ela é fixada.
func por_na_mao(tipo: String) -> void:
	trocar(1)
	if tipo in Dados.RACAS:
		mundo.comprar_vaca(tipo)
	else:
		construindo = tipo
	ultima_compra = tipo


func repetir_compra() -> void:
	if ultima_compra != "" and construindo == "":
		por_na_mao(ultima_compra)


func mover_peca(p: Peca) -> void:
	if p.tipo == "cercado" and not p.vacas.is_empty():
		Partida.aviso.emit("Tire a vaca antes de mover o cercado")
		return
	if p.caminhao and (p.caminhao.fora or p.caminhao.potes() > 0):
		Partida.aviso.emit("Só dá para mover o caminhão parado e vazio")
		return
	_orig = [p.celula, p.giro]
	movendo = p
	construindo = p.tipo
	giro = p.giro
	mundo.retirar(p)


func fixar() -> void:
	if movendo:
		if mundo.pode_colocar(construindo, celula, giro):
			var p := movendo
			movendo = null
			construindo = ""
			mundo.fixar(p, celula, giro)
		else:
			Partida.aviso.emit("Não cabe aqui")
	elif mundo.construir(construindo, celula, giro):
		construindo = ""


func cancelar() -> void:
	if movendo:
		mundo.fixar(movendo, _orig[0], _orig[1])
		movendo = null
	construindo = ""
	_arrasto = null


func _mirar_celula() -> void:
	var o := camera.global_position
	var d := -camera.global_basis.z
	var plano := Vector3(d.x, 0, d.z).normalized()
	var t: Vector2i = Peca.tamanho(construindo, giro)
	var maximo := alcance() + maxi(t.x, t.y) / 2.0
	var dist := maximo
	if d.y < -0.05:
		dist = clampf(Vector2(d.x, d.z).length() / -d.y * o.y, 1.0, maximo)
	var p := global_position + plano * dist
	if construindo == "vaga":      # gruda na rua, do lado para onde o jogador olha
		var rua: Rect2i = mundo.VIA
		var perto := p.z > rua.get_center().y
		giro = 0 if perto else 2
		var z := rua.end.y if perto else rua.position.y - 8
		celula = Vector2i(roundi(p.x - 1.5), z if absf(p.z - z - 4.0) < 8.0 else roundi(p.z - 4.0))
		return
	celula = Vector2i(roundi(p.x - t.x / 2.0), roundi(p.z - t.y / 2.0))


func _mostrar_molde() -> void:
	_molde.visible = construindo != ""
	if construindo == "":
		return
	_mirar_celula()
	var cels: Array[Vector2i] = [celula]
	var g := giro
	if _arrasto != null:
		cels = mundo.reta(_arrasto, celula)
	if construindo in Dados.POR_METRO and not movendo:
		g = mundo.giro_da_esteira(construindo, cels[0], celula, giro)
	var ok := cels.all(func(c: Vector2i) -> bool: return mundo.pode_colocar(construindo, c, g, not movendo))
	if not movendo:
		var valor := Partida.preco_metros(construindo, cels.size()) if construindo in Dados.POR_METRO else Partida.preco(construindo)
		ok = ok and Partida.pode_pagar(valor)
	var t: Vector2i = Dados.PECAS[construindo].tam
	var fundo := t.y * cels.size()
	var alt: float = Peca.ALTURA[construindo]
	(_molde.mesh as BoxMesh).size = Vector3(t.x, alt, fundo)
	var a := Vector2(cels[0]) + Vector2(Peca.tamanho(construindo, g)) / 2.0
	var b := Vector2(cels[-1]) + Vector2(Peca.tamanho(construindo, g)) / 2.0
	var m := (a + b) / 2.0
	_molde.global_position = Vector3(m.x, Peca.ALTURA_TUBO if construindo == "tubo" else alt / 2.0, m.y)
	_molde.rotation = Vector3(0, -g * PI / 2.0, 0)
	_molde.material_override = Malhas.material(Color(0.2, 0.8, 0.5, 0.45) if ok else Color(0.9, 0.25, 0.2, 0.45), 0.0, true)
	_seta.position = Vector3(0, alt / 2.0 + 0.1, -fundo / 2.0 + 0.2)


# ------------------------------------------------------------------ a cada passo

func _physics_process(dt: float) -> void:
	if not Partida.jogando:
		return
	var i := Vector2.ZERO
	if livre():
		i.x = float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
		i.y = float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	var d := (global_basis * Vector3(i.x, 0, i.y)).normalized() * Dados.VELOCIDADE
	velocity.x = move_toward(velocity.x, d.x, 50.0 * dt)
	velocity.z = move_toward(velocity.z, d.z, 50.0 * dt)
	velocity.y = velocity.y - 18.0 * dt if not is_on_floor() else 0.0
	if is_on_floor() and livre() and Input.is_physical_key_pressed(KEY_SPACE):
		velocity.y = 6.0
	move_and_slide()
	if segurando:
		if is_instance_valid(segurando):
			var p := camera.global_position - camera.global_basis.z * distancia
			if segurando is Vaca:
				p.y -= 0.8
			p.y = maxf(p.y, 0.25)
			segurando.linear_velocity = ((p - segurando.global_position) * 12.0).limit_length(14.0)
			segurando.angular_velocity = segurando.angular_velocity * 0.8
			if segurando is Vaca:
				segurando.rotation = Vector3(0, rotation.y + PI / 2.0, 0)
		else:
			segurando = null
	alvo = segurando if segurando else mirar()
	if livre() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		usar(dt)


func _process(_dt: float) -> void:
	_mostrar_molde()
	_raio.visible = segurando != null and is_instance_valid(segurando)
	if _raio.visible:
		var a: Vector3 = _modelos[1].to_global(Vector3(0, 0, -0.26))
		var b := segurando.global_position + (Vector3(0, 0.8, 0) if segurando is Vaca else Vector3.ZERO)
		_raio.global_position = (a + b) / 2.0
		var eixo := (b - a).normalized()
		_raio.global_basis = Basis(Quaternion(Vector3.UP, eixo)).scaled_local(Vector3(1, a.distance_to(b), 1))
	var l := _modelos[3].get_node("Leite") as Node3D
	l.visible = balde > 0.5
	l.position.y = -0.14 + 0.22 * balde / Dados.BALDE_L


## Botão esquerdo segurado com a chave ou o balde.
func usar(dt: float) -> void:
	if ferramenta == 2 and alvo is Peca and alvo.parada():
		alvo.usar_chave(dt)
	elif ferramenta == 3:
		var v: Vaca = alvo if alvo is Vaca else null
		if alvo is Peca and alvo.tipo == "cercado" and not alvo.vacas.is_empty():
			v = alvo.vacas.reduce(func(a: Vaca, b: Vaca) -> Vaca: return b if b.leite > a.leite else a)
		if v:
			balde += v.tirar(minf(Dados.BALDE_L - balde, Dados.ORDENHA_L_S * dt))
		elif alvo is Peca and alvo.tipo == "receptor":
			var l := minf(minf(balde, 100.0 * dt), Dados.RECEPTOR_L - alvo.estoque)
			balde -= l
			alvo.estoque += l


func mirar() -> Object:
	var o := camera.global_position
	var d := -camera.global_basis.z
	var q := PhysicsRayQueryParameters3D.create(o, o + d * alcance(), 1 | 4 | 8, [get_rid()])
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	var ate: float = o.distance_to(r.position) if r else alcance()
	var c: Object = r.collider if r else null
	if c is Vaca or c is Produto or ferramenta != 1:
		return c if c is Vaca or c is Produto or c is Peca or c is Caminhao else null
	# potes são pequenos: aceita mirar quase em cima
	var melhor := 0.3
	for p: Produto in mundo.produtos:
		var v := p.global_position - o
		var t := v.dot(d)
		if t > 0.3 and t < ate + 0.35:
			var lado := (v - d * t).length()
			if lado < melhor:
				melhor = lado
				c = p
	return c if c is Produto or c is Peca or c is Caminhao else null


func dica() -> String:
	if construindo != "":
		var n := 1
		if _arrasto != null:
			n = mundo.reta(_arrasto, celula).size()
		if movendo:
			return "Botão direito fixa aqui   •   [R] gira   •   solte para cancelar"
		if construindo in Dados.POR_METRO:
			return "%s: %d m por %s   •   arraste com o botão direito   •   esquerdo cancela" % [Dados.PECAS[construindo].nome, n, Dados.dinheiro(Partida.preco_metros(construindo, n))]
		if construindo == "vaga":
			return "Caminhão extra por %s   •   encoste na rua   •   botão direito fixa   •   esquerdo cancela" % Dados.dinheiro(Partida.preco(construindo))
		return "%s por %s   •   botão direito fixa   •   [R] gira   •   esquerdo cancela" % [Dados.PECAS[construindo].nome, Dados.dinheiro(Partida.preco(construindo))]
	if segurando:
		if segurando is Vaca:
			var c: Peca = mundo.cercado_em(segurando.global_position, segurando.raca)
			return "Leve a vaca até um cercado vazio" if not c else ("Solte agora: ela entra no cercado" if c.vagas_para(segurando.raca) > 0 else "Este cercado está cheio")
		return "Solte sobre o caminhão para vender   •   botão direito lança"
	if ferramenta == 3 and balde >= Dados.BALDE_L - 0.5 and not (alvo is Peca and alvo.tipo == "receptor"):
		return "Balde cheio: despeje no receptor"
	if alvo is Vaca:
		if ferramenta == 3:
			return "%s: %d L. Segure o botão esquerdo para ordenhar" % [alvo.nome(), int(alvo.leite)]
		return "%s: %d L%s" % [alvo.nome(), int(alvo.leite), "" if alvo.cercado else ". Leve para um cercado"]
	if alvo is Produto:
		return alvo.nome()
	if alvo is Caminhao:
		return alvo.descricao()
	if alvo is Peca:
		if ferramenta == 3 and alvo.tipo == "receptor" and balde > 0.0:
			return "Segure o botão esquerdo para despejar o leite"
		if ferramenta == 2 and alvo.parada() and alvo.conserto > 0.0:
			return "Consertando: %d%%" % int(alvo.conserto / Dados.CONSERTO_S * 100.0)
		return alvo.descricao() + ("   •   [E] encher o cocho" if alvo.tipo == "cercado" else "")
	return ""
