class_name Boca
extends AudioStreamPlayer3D
## A voz de outro jogador, saindo de onde o personagem dele está. Some aos 10 metros.

const FOLGA_S := 0.15          # silêncio antes da primeira palavra: cobre as mensagens que atrasam
const FILA_MAX_S := 0.9

var recebidos := 0
var _guarda := {}              # número -> som que chegou antes da vez
var _vez := -1
var _espera := 0
var _ate := 0
var _cabe := 0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var g := AudioStreamGenerator.new()
	g.mix_rate = Voz.TAXA
	g.buffer_length = 2.0
	stream = g
	bus = "Voz"
	unit_size = 4.0
	max_distance = Dados.VOZ_ALCANCE
	attenuation_filter_cutoff_hz = 20500.0


func falando() -> bool:
	return Time.get_ticks_msec() < _ate


func calar() -> void:
	stop()
	_guarda.clear()
	_ate = 0


func receber(n: int, som: PackedFloat32Array) -> void:
	if som.is_empty() or (n < _vez and _vez - n < 50):
		return
	if _guarda.is_empty():
		_espera = Time.get_ticks_msec() + 120
	if not falando():      # começo de fala: não há o que esperar
		_vez = n
	_guarda[n] = som
	_andar()


func _process(_dt: float) -> void:
	if _guarda:
		_andar()


func _andar() -> void:
	if not _guarda.has(_vez) and Time.get_ticks_msec() >= _espera:
		_vez = _guarda.keys().min()      # a que falta se perdeu
	while _guarda.has(_vez):
		_tocar(_guarda[_vez])
		_guarda.erase(_vez)
		_vez += 1


func _tocar(som: PackedFloat32Array) -> void:
	recebidos += 1
	if not playing:
		play()
		_cabe = 0
	var saida := get_stream_playback() as AudioStreamGeneratorPlayback
	if not saida:
		return
	_cabe = maxi(_cabe, saida.get_frames_available())
	var fila := (_cabe - saida.get_frames_available()) / float(Voz.TAXA)
	if fila > FILA_MAX_S:      # atrasou demais: melhor perder um pedaço que conversar com atraso
		return
	var q := PackedVector2Array()
	if fila < 0.01:
		q.resize(int(FOLGA_S * Voz.TAXA))
	for s in som:
		q.append(Vector2(s, s))
	saida.push_buffer(q)
	_ate = Time.get_ticks_msec() + int((fila + q.size() / float(Voz.TAXA)) * 1000.0)
