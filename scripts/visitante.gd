class_name Visitante
extends Node3D
## Outro jogador na mesma fazenda. Repete, com cerca de 2 segundos de atraso, o caminho que ele fez.

const ALTURA := 1.75
const GESTO := {1: "interact-right", 2: "emote-yes", 4: "interact-right", 5: "interact-right", 6: "emote-yes", 7: "emote-yes", 8: "emote-no", 9: "interact-right"}

var nome: String
var cara := -1: set = _vestir
var boca := Boca.new()         # a voz dele
var vez := 0                   # número da última fala, para não repetir a mesma
var _trilha: Array = []        # [hora do servidor em ms, lugar, giro]
var _atraso := 1500.0
var _esperas: Array[float] = []      # quanto as últimas notícias demoraram
var _antes := 0.0
var _anima: AnimationPlayer
var _corpo: Node3D
var _placa: Label3D
var _balao: Label3D
var _fala_ate := 0
var _gesto_ate := 0


static func criar(pai: Node, quem: String, aparencia: int, dono: bool, vip := false) -> Visitante:
	var v := Visitante.new()
	v.nome = quem
	v.cara = aparencia
	v._placa = Malhas.texto(v, quem, Vector3(0, ALTURA + 0.46, 0), 44, Estilo.OURO if vip else Color("9be7ff") if dono else Color.WHITE)
	v._balao = Malhas.texto(v, "", Vector3(0, ALTURA + 0.9, 0), 56, Estilo.TINTA)
	v._balao.outline_modulate = Color("fffaf0")
	v._balao.outline_size = 34
	v._placa.outline_modulate = Color("142b38")
	v._placa.outline_size = 14
	for l in [v._placa, v._balao]:
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.pixel_size = 0.005
	if vip:
		var c := Sprite3D.new()
		c.texture = load("res://imagens/coroa.svg")
		c.pixel_size = 0.0026
		c.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		c.position.y = ALTURA + 0.7
		v._balao.position.y += 0.22
		v.add_child(c)
	v.boca.position.y = ALTURA - 0.2
	v.add_child(v.boca)
	pai.add_child(v)
	return v


static func modelo(aparencia: int) -> Node3D:
	var c: Node3D = load("res://modelos/kenney/personagens/%d.glb" % clampi(aparencia, 0, Dados.PERSONAGENS - 1)).instantiate()
	c.scale = Vector3.ONE * 2.5
	return c


func _vestir(n: int) -> void:
	if n == cara:
		return
	cara = n
	if _corpo:
		_corpo.queue_free()
	_corpo = modelo(n)
	add_child(_corpo)
	_anima = _corpo.find_children("*", "AnimationPlayer", true, false)[0]
	for a in ["idle", "walk", "sprint"]:
		_anima.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	_anima.play("idle")


## passos: há quantos ms, x, y, z em centímetros e giro em graus, do mais antigo para o mais novo.
func chegar(t: float, passos: Array, agora: float) -> void:
	var ultimo: float = _trilha[-1][0] if _trilha else -INF
	if _trilha:
		_esperas.append(clampf(agora - ultimo + 100.0, 600.0, 2600.0))
		if _esperas.size() > 6:
			_esperas.pop_front()
	for i in range(0, passos.size() - 4, 5):
		var h: float = t - passos[i]
		if h > ultimo + 90.0:
			_trilha.append([h, Vector3(passos[i + 1], passos[i + 2], passos[i + 3]) / 100.0, deg_to_rad(passos[i + 4])])
			ultimo = h
	if position == Vector3.ZERO and _trilha:
		position = _trilha[-1][1]


func falar(n: int) -> void:
	if n < 1 or n > Dados.FALAS.size():
		return
	_balao.text = Dados.FALAS[n - 1]
	_fala_ate = Time.get_ticks_msec() + 5000
	if GESTO.has(n):
		_anima.play(GESTO[n], 0.1)
		_gesto_ate = Time.get_ticks_msec() + 1400


func andar(agora: float) -> void:
	_balao.visible = Time.get_ticks_msec() < _fala_ate
	if _trilha.is_empty():
		return
	# o atraso é o menor que não deixa o boneco sem caminho entre uma notícia e outra; muda devagar, sem pulo
	if _esperas:
		_atraso = move_toward(_atraso, _esperas.max(), clampf(agora - _antes, 0.0, 100.0) * 0.25)
	_antes = agora
	var h := agora - _atraso
	while _trilha.size() > 2 and _trilha[1][0] <= h:
		_trilha.pop_front()
	var a: Array = _trilha[0]
	var b: Array = _trilha[mini(1, _trilha.size() - 1)]
	var k := clampf((h - a[0]) / maxf(1.0, b[0] - a[0]), 0.0, 1.0)
	position = (a[1] as Vector3).lerp(b[1], k) if (a[1] as Vector3).distance_to(b[1]) < 6.0 else b[1]
	_corpo.rotation.y = lerp_angle(a[2], b[2], k) + PI       # o modelo olha para trás
	var v := (b[1] - a[1] as Vector3) / maxf(0.05, (b[0] - a[0]) / 1000.0) if k > 0.0 and k < 1.0 else Vector3.ZERO
	_mexer(Vector2(v.x, v.z).length(), absf(v.y))


func _mexer(chao: float, subida: float) -> void:
	if chao < 0.3 and subida < 0.8 and Time.get_ticks_msec() < _gesto_ate:
		return
	var n := "jump" if subida > 1.2 else "sprint" if chao > 3.0 else "walk" if chao > 0.3 else "idle"
	if _anima.current_animation != n and not (n == "jump" and _anima.assigned_animation == "jump"):
		_anima.play(n, 0.15)
