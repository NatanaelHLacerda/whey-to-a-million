class_name Visitante
extends Boneco
## Outro jogador na mesma fazenda. Repete, com cerca de 2 segundos de atraso, o caminho que ele fez.

const GESTO := {1: "interact-right", 2: "emote-yes", 4: "interact-right", 5: "interact-right", 6: "emote-yes", 7: "emote-yes", 8: "emote-no", 9: "interact-right"}

var nome: String
var boca := Boca.new()         # a voz dele
var vez := 0                   # número da última fala, para não repetir a mesma
var _trilha: Array = []        # [hora do servidor em ms, lugar, giro]
var _atraso := 1500.0
var _esperas: Array[float] = []      # quanto as últimas notícias demoraram
var _antes := 0.0
var _placa: Label3D
var _balao: Label3D
var _fala_ate := 0

# ao vivo: as horas são as do computador de quem anda, e só a diferença entre elas importa
const CAIU_MS := 700.0         # sem posição nova por este tempo, volta ao caminho de sempre
const ADIVINHA_MS := 120.0     # faltou uma posição: segue em frente só até aqui
var _viva: Array = []
var _base := INF               # a viagem mais rápida vista: chegada menos partida
var _folgas: Array[float] = []      # quanto cada posição nova demorou além disso
var _folga := 60.0
var _ouvida := -INF
var _estava := false
var _resto := Vector3.ZERO     # ao trocar de caminho, a diferença some aos poucos
var ping := -1                 # a ida e a volta dele até o repetidor, contada por ele. -1: ainda não contou


static func criar(pai: Node, quem: String, aparencia: int, dono: bool) -> Visitante:
	var v := Visitante.new()
	v.nome = quem
	v.cara = aparencia
	v._placa = Malhas.texto(v, quem, Vector3(0, ALTURA + 0.46, 0), 44, Color("9be7ff") if dono else Color.WHITE)
	v._balao = Malhas.texto(v, "", Vector3(0, ALTURA + 0.9, 0), 56, Estilo.TINTA)
	v._balao.outline_modulate = Color("fffaf0")
	v._balao.outline_size = 34
	v._placa.outline_modulate = Color("142b38")
	v._placa.outline_size = 14
	for l in [v._placa, v._balao]:
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.pixel_size = 0.005
	v.boca.position.y = ALTURA - 0.2
	v.add_child(v.boca)
	pai.add_child(v)
	return v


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


func ao_vivo(l: Array, agora: float) -> void:
	for p: Array in l:
		if _viva and p[0] <= _viva[-1][0]:
			continue
		var levou: float = agora - p[0]
		if absf(levou - _base) > 3000.0:      # primeira vez, ou o outro abriu o jogo de novo
			_base = levou
			_viva.clear()
			_folgas.clear()
		_base = minf(_base + 0.02, levou)      # sobe devagar, para acompanhar uma rede que ficou mais lenta
		_folgas.append(levou - _base)
		if _folgas.size() > 60:
			_folgas.pop_front()
		_viva.append(p)
		_ouvida = agora
	if _viva.size() > 40:
		_viva = _viva.slice(-40)


func vivo(agora: float) -> bool:
	return _viva.size() > 1 and agora - _ouvida < CAIU_MS


## Há quantos ms ele estava onde aparece agora nesta tela. -1: ainda não dá para saber.
## Ao vivo: a viagem (metade da ida e volta de cada um até o repetidor) mais a espera que alisa o movimento.
## Os relógios dos dois computadores não são iguais, e por isso a conta não usa a hora de quem andou.
func atraso_ms(aqui: float, meu_ping: int) -> int:
	if vivo(aqui):
		return roundi((ping + meu_ping) / 2.0 + _folga) if ping >= 0 and meu_ping >= 0 else -1
	return roundi(_atraso) if _trilha else -1


static func texto_atraso(ms: int, ao: bool) -> String:
	if ms < 0:
		return ""
	return "%d ms" % ms if ao else ("%.1f s (sem o ao vivo)" % (ms / 1000.0)).replace(".", ",")


func falar(n: int) -> void:
	if n < 1 or n > Dados.FALAS.size():
		return
	_balao.text = Dados.FALAS[n - 1]
	_fala_ate = Time.get_ticks_msec() + 5000
	if GESTO.has(n):
		_anima.play(GESTO[n], 0.1)
		_gesto_ate = Time.get_ticks_msec() + 1400


func andar(agora: float, aqui := 0.0) -> void:
	_balao.visible = Time.get_ticks_msec() < _fala_ate
	var ao := vivo(aqui)
	if _trilha.is_empty() and not ao:
		return
	var estava_em := position
	if ao:
		_andar_vivo(aqui)
	else:
		_andar_antigo(agora)
	if ao != _estava:
		_estava = ao
		_resto = estava_em - position if estava_em != Vector3.ZERO and estava_em.distance_to(position) < 12.0 else Vector3.ZERO
	if _resto != Vector3.ZERO:
		_resto = _resto * exp(-get_process_delta_time() / 0.15) if _resto.length() > 0.01 else Vector3.ZERO
		position += _resto


func _andar_vivo(aqui: float) -> void:
	var o := _folgas.duplicate()
	o.sort()
	# uma posição a cada 33 ms, mais o que a rede costuma atrasar
	var quer: float = 1000.0 / AoVivo.POR_SEGUNDO + o[int((o.size() - 1) * 0.9)]
	_folga = move_toward(_folga, quer, 0.25 * get_process_delta_time() * 1000.0)
	var h := aqui - _base - _folga
	while _viva.size() > 2 and _viva[1][0] <= h:
		_viva.pop_front()
	var a: Array = _viva[0]
	var b: Array = _viva[1]
	var k := clampf((h - a[0]) / maxf(1.0, b[0] - a[0]), 0.0, 1.0 + ADIVINHA_MS / maxf(1.0, b[0] - a[0]))
	var longe := (a[1] as Vector3).distance_to(b[1]) >= 6.0
	position = b[1] if longe else (a[1] as Vector3).lerp(b[1], k)
	_corpo.rotation.y = lerp_angle(a[2], b[2], k) + PI
	var v := Vector3.ZERO if longe else (b[1] - a[1] as Vector3) / maxf(0.02, (b[0] - a[0]) / 1000.0)
	_mexer(Vector2(v.x, v.z).length(), absf(v.y))


func _andar_antigo(agora: float) -> void:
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
