class_name Voz
extends Node
## Microfone aberto nas visitas. A voz só sai deste computador quando alguém está perto e o jogador fala;
## passa pelo servidor, que não a guarda, e ninguém recebe o endereço de internet de ninguém.

const TAXA := 16000            # amostras por segundo
const QUADRO := 320            # 20 ms: de quanto em quanto se decide se há fala
const PACOTE := 3200           # 0,2 s: o que vai em cada mensagem
const FIM := 20                # quadros em silêncio até parar de enviar
const PASSOS := [7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767]
const SALTOS := [-1, -1, -1, -1, 2, 4, 6, 8]

var mundo: Node3D
var na_voz := false            # o servidor já sabe quem eu sou
var falando := false
var nivel := 0.0               # volume do microfone agora, para a barra das preferências
var sem_mic := false
var fonte := Callable()        # os testes põem aqui um som no lugar do microfone
var enviados := 0
var _ws: WebSocketPeer
var _de_novo := 0
var _mic := false
var _tenta_mic := 0
var _n := 0
var _ruido := 0.004
var _altos := 0
var _resta := 0
var _solto := PackedFloat32Array()       # menos de um quadro, à espera do resto
var _antes := PackedFloat32Array()       # os últimos quadros em silêncio: o começo da palavra mora aqui
var _sai := PackedFloat32Array()
var _soma := 0.0
var _somados := 0
var _pos := 0.0


func _init(m: Node3D) -> void:
	mundo = m
	process_mode = Node.PROCESS_MODE_ALWAYS
	if AudioServer.get_bus_index("Voz") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "Voz")


func _exit_tree() -> void:
	_desligar()
	_usar_mic(false)


## Alguém nesta fazenda, a voz ligada nas preferências e um servidor que tem voz.
func ativa() -> bool:
	return Rede.voz and mundo.sala.dentro and not mundo.sala.gente.is_empty() and mundo.sala.endereco_voz != ""


func _process(_dt: float) -> void:
	AudioServer.set_bus_volume_linear(AudioServer.get_bus_index("Voz"), Rede.volume_voz)
	if ativa():
		_ligar()
	elif _ws:
		_desligar()
	# no menu, ou com o jogo atrás de outra janela, o microfone fica fechado
	_usar_mic(not Hud.longe and Rede.voz and Rede.microfone and (na_voz and mundo.hud.presente() or mundo.hud.testando_mic()))
	if _mic:
		_ouvir_mic()


# ------------------------------------------------------------------ ligação

func _ligar() -> void:
	var t := Time.get_ticks_msec()
	if not _ws:
		if t < _de_novo:
			return
		_de_novo = t + 3000
		_ws = WebSocketPeer.new()
		if _ws.connect_to_url(mundo.sala.endereco_voz) != OK:
			_ws = null
		return
	_ws.poll()
	match _ws.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if not na_voz and t >= _de_novo:
				apresentar()
			while _ws.get_available_packet_count() > 0:
				_chegou(_ws.get_packet().get_string_from_utf8())
		WebSocketPeer.STATE_CLOSED:      # a AWS fecha a ligação parada ou com 2 horas: abre outra
			_ws = null
			na_voz = false


func _desligar() -> void:
	if _ws:
		_ws.close()
		_ws.poll()
	_ws = null
	na_voz = false
	_calar()


## Diz ao servidor quem é e quem não quer ouvir. Vale de novo quando a lista muda.
func apresentar() -> void:
	if _ws and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_de_novo = Time.get_ticks_msec() + 2000
		_ws.send_text(JSON.stringify(Rede.assinar({"dono": mundo.sala.dono(), "chave": Rede.chave, "mudos": Rede.mudos.keys()})))


func _chegou(t: String) -> void:
	var d: Variant = JSON.parse_string(t)
	if not d is Dictionary:
		return
	if d.has("voz"):
		na_voz = int(d.voz) == 1
	elif d.has("a") and not Rede.mudos.has(d.j) and mundo.sala.gente.has(d.j):
		(mundo.sala.gente[d.j] as Visitante).boca.receber(int(d.n), decodificar(Marshalls.base64_to_raw(d.a)))


# ------------------------------------------------------------------ microfone

func _usar_mic(quer: bool) -> void:
	if quer == _mic or (quer and Time.get_ticks_msec() < _tenta_mic):
		return
	_calar()
	_ruido = 0.004
	nivel = 0.0
	if fonte.is_valid():
		_mic = quer
		return
	if quer and Rede.aparelho in AudioServer.get_input_device_list():
		AudioServer.input_device = Rede.aparelho
	var e := AudioServer.set_input_device_active(quer)
	sem_mic = quer and e != OK
	_mic = quer and e == OK
	_tenta_mic = Time.get_ticks_msec() + 5000 if sem_mic else 0


func trocar_mic() -> void:
	_usar_mic(false)
	_tenta_mic = 0


func _calar() -> void:
	falando = false
	_resta = 0
	_altos = 0
	_sai.clear()
	_antes.clear()
	_solto.clear()


func _ouvir_mic() -> void:
	if fonte.is_valid():
		_solto.append_array(fonte.call())
	else:
		var quantos := AudioServer.get_input_frames_available()
		if quantos > 0:
			_reduzir(AudioServer.get_input_frames(quantos), AudioServer.get_input_mix_rate())
	while _solto.size() >= QUADRO:
		_quadro(_solto.slice(0, QUADRO))
		_solto = _solto.slice(QUADRO)


## Do ritmo do aparelho (44 ou 48 mil por segundo) para 16 mil, pela média.
func _reduzir(som: PackedVector2Array, taxa: float) -> void:
	var passo := taxa / TAXA
	for s in som:
		_soma += s.x + s.y
		_somados += 1
		_pos += 1.0
		if _pos >= passo:
			_pos -= passo
			_solto.append(_soma / (_somados * 2.0))
			_soma = 0.0
			_somados = 0


func _quadro(q: PackedFloat32Array) -> void:
	var e := 0.0
	for s in q:
		e += s * s
	e = sqrt(e / QUADRO)
	nivel = maxf(e, nivel * 0.9)
	_ruido = lerpf(_ruido, e, 0.2) if e < _ruido else minf(_ruido * 1.002 + 0.000002, 0.02)
	# com alguém falando na caixa de som, só passa o que for bem mais alto: evita eco
	var limiar := maxf(0.01, _ruido * 3.0) * (3.0 if _ouvindo() else 1.0)
	_altos = _altos + 1 if e > limiar else 0
	if not mundo.sala.dentro or not na_voz or not _alguem_perto():
		_calar_fala()
		return
	if _altos >= 2 or (falando and _altos > 0):      # um estalo só não abre
		if not falando:
			falando = true
			_sai = _antes.duplicate()
		_resta = FIM
	if not falando:
		_antes.append_array(q)
		if _antes.size() > QUADRO * 4:
			_antes = _antes.slice(QUADRO)
		return
	_sai.append_array(q)
	_resta -= 1
	if _sai.size() >= PACOTE or _resta <= 0:
		_enviar(_sai)
		_sai = PackedFloat32Array()
	if _resta <= 0:
		_calar_fala()


func _calar_fala() -> void:
	falando = false
	_sai = PackedFloat32Array()
	_antes = PackedFloat32Array()


func _enviar(som: PackedFloat32Array) -> void:
	_n += 1
	enviados += 1
	_ws.send_text(JSON.stringify({"dono": mundo.sala.dono(), "n": _n, "a": Marshalls.raw_to_base64(codificar(som))}))


func _ouvindo() -> bool:
	return mundo.sala.gente.values().any(func(v: Visitante) -> bool: return v.boca.falando())


## A folga de 2 metros é para quem está andando; quem ouve corta certo nos 10.
func _alguem_perto() -> bool:
	return mundo.sala.gente.values().any(func(v: Visitante) -> bool: return v.position.distance_to(mundo.jogador.position) <= Dados.VOZ_ALCANCE + 2.0)


# ------------------------------------------------------------------ som em 4 bits (IMA ADPCM)

static func codificar(som: PackedFloat32Array) -> PackedByteArray:
	var r := PackedByteArray()
	r.resize(3 + (som.size() + 1) / 2)
	var valor := clampi(int(som[0] * 32767.0), -32768, 32767) if som else 0
	var k := 0
	if som.size() > 1:      # começa já no tamanho de salto certo
		k = clampi(PASSOS.bsearch(int(absf(som[1] - som[0]) * 32767.0)), 0, 88)
	r.encode_s16(0, valor)
	r[2] = k
	for i in som.size():
		var passo: int = PASSOS[k]
		var d := clampi(int(som[i] * 32767.0), -32768, 32767) - valor
		var c := 0
		if d < 0:
			c = 8
			d = -d
		var soma := passo >> 3
		if d >= passo:
			c |= 4
			d -= passo
			soma += passo
		if d >= passo >> 1:
			c |= 2
			d -= passo >> 1
			soma += passo >> 1
		if d >= passo >> 2:
			c |= 1
			soma += passo >> 2
		valor = clampi(valor - soma if c & 8 else valor + soma, -32768, 32767)
		k = clampi(k + SALTOS[c & 7], 0, 88)
		r[3 + (i >> 1)] |= c << (4 * (i & 1))
	return r


static func decodificar(b: PackedByteArray) -> PackedFloat32Array:
	var r := PackedFloat32Array()
	if b.size() < 4 or b.size() > PACOTE:
		return r
	r.resize((b.size() - 3) * 2)
	var valor := b.decode_s16(0)
	var k := mini(b[2], 88)
	for i in r.size():
		var c := b[3 + (i >> 1)] >> (4 * (i & 1)) & 15
		var passo: int = PASSOS[k]
		var soma := passo >> 3
		if c & 4:
			soma += passo
		if c & 2:
			soma += passo >> 1
		if c & 1:
			soma += passo >> 2
		valor = clampi(valor - soma if c & 8 else valor + soma, -32768, 32767)
		k = clampi(k + SALTOS[c & 7], 0, 88)
		r[i] = valor / 32768.0
	return r
