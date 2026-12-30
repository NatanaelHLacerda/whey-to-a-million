class_name AoVivo
extends Node
## O movimento ao vivo: 30 vezes por segundo, por uma ligação leve com o repetidor (servidor/ao_vivo.py).
## Só existe quando o servidor entrega uma ficha. Se ela não vier, ou se a ligação cair, vale o caminho de sempre, de Sala.

const POR_SEGUNDO := 30
const VIVA_MS := 1500          # sem resposta por este tempo, a ligação caiu

const PEDACO := 1180           # cabe em uma mensagem só, em qualquer rede
const PEDACOS_MAX := 40
const FAZENDA_MAX := 1 << 20   # bytes, já aberta

signal andou(jogador: String, posicoes: Array)      # [[hora de quem andou, lugar, giro]]
signal fazenda(d: Dictionary)                       # como o dono tem a fazenda agora. Quem recebe confere: veio de outro computador

var _u := PacketPeerUDP.new()
var _onde := ""
var _ficha := PackedByteArray()
var _sessao := PackedByteArray()
var _guardadas: Array[PackedByteArray] = []      # as 3 últimas: se uma mensagem se perde, a seguinte traz a posição dela
var _n := 0
var _manda := 0
var _chama := 0
var _renova := 0
var _ouviu := -10_000
var _nf := 0                   # número da última fazenda mandada
var _vista := -1               # e da última montada
var _juntando := -1
var _pedacos := {}


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## A ficha nova vem a cada conversa com o servidor.
func usar(onde: String, ficha: String) -> void:
	_ficha = ficha.hex_decode()
	if onde == _onde:
		return
	fechar()
	_onde = onde
	if onde != "":
		_u.connect_to_host(IP.resolve_hostname(onde.get_slice(":", 0), IP.TYPE_IPV4) if not onde.get_slice(":", 0).is_valid_ip_address() else onde.get_slice(":", 0), onde.get_slice(":", 1).to_int())


func ligado() -> bool:
	return not _sessao.is_empty() and Time.get_ticks_msec() - _ouviu < VIVA_MS


func fechar() -> void:
	if _sessao:
		_dizer("X", _sessao)
	_u.close()
	_onde = ""
	_sessao = PackedByteArray()
	_guardadas.clear()
	_vista = -1
	_juntando = -1
	_pedacos.clear()


## O dono manda a fazenda inteira, em pedaços. Se um se perde, a próxima, meio segundo depois, conserta.
func mandar_fazenda(d: Dictionary) -> void:
	if not ligado():
		return
	var cru := var_to_bytes(d)
	var b := cru.compress(FileAccess.COMPRESSION_DEFLATE)
	var n := ceili(b.size() / float(PEDACO))
	if n > PEDACOS_MAX:
		return
	_nf = (_nf + 1) % 65536
	for i in n:
		var c := _sessao.duplicate()
		c.resize(12)
		c.encode_u16(8, _nf)
		c.encode_u8(10, i)
		c.encode_u8(11, n)
		c.append_array(b.slice(i * PEDACO, (i + 1) * PEDACO))
		_dizer("F", c)


func _juntar(m: PackedByteArray) -> void:
	var q := m.decode_u16(1)
	var i := m.decode_u8(3)
	var n := m.decode_u8(4)
	if n < 1 or n > PEDACOS_MAX or i >= n:
		return
	if _vista >= 0 and posmod(q - _vista, 65536) > 32768 or q == _vista:      # chegou fora de ordem
		return
	if q != _juntando:
		if _juntando >= 0 and posmod(q - _juntando, 65536) > 32768:
			return
		_juntando = q
		_pedacos.clear()
	_pedacos[i] = m.slice(5)
	if _pedacos.size() < n:
		return
	var b := PackedByteArray()
	for k in n:
		if not _pedacos.has(k):
			return
		b.append_array(_pedacos[k])
	_pedacos.clear()
	_vista = q
	var cru := b.decompress_dynamic(FAZENDA_MAX, FileAccess.COMPRESSION_DEFLATE)
	if cru.size() < 8:
		return
	var d: Variant = bytes_to_var(cru)
	if d is Dictionary:
		fazenda.emit(d)


func passo(t: int, lugar: Vector3, giro: float) -> void:
	if _onde == "":
		return
	_ouvir()
	if t >= _chama:
		_chama = t + 1000
		if not ligado() or t >= _renova:
			_dizer("H", _ficha)
			_renova = t + 20_000
		if _sessao:
			_dizer("K", _sessao)
	if _sessao and t >= _manda:
		_manda = maxi(_manda + 1000 / POR_SEGUNDO, t - 20)
		var b := PackedByteArray()
		b.resize(12)
		b.encode_u32(0, t)
		for i in 3:
			b.encode_s16(4 + i * 2, clampi(roundi(lugar[i] * 100.0), -32768, 32767))
		b.encode_u16(10, roundi(fposmod(giro, TAU) / TAU * 65535.0))
		_guardadas.append(b)
		if _guardadas.size() > 3:
			_guardadas.pop_front()
		_n = (_n + 1) % 65536
		var m := _sessao.duplicate()
		m.resize(10)
		m.encode_u16(8, _n)
		for g in _guardadas:
			m.append_array(g)
		_dizer("P", m)


func _dizer(o_que: String, resto: PackedByteArray) -> void:
	_u.put_packet(o_que.to_ascii_buffer() + resto)


func _ouvir() -> void:
	while _u.get_available_packet_count() > 0:
		var m := _u.get_packet()
		if m.is_empty():
			continue
		match m[0]:
			79:      # O
				if m.size() == 9:
					_sessao = m.slice(1)
					_ouviu = Time.get_ticks_msec()
			75:      # K
				_ouviu = Time.get_ticks_msec()
			70:      # F
				if m.size() > 5:
					_juntar(m)
			80:      # P
				if m.size() < 27 or (m.size() - 15) % 12 != 0:
					continue
				var l := []
				for i in range(15, m.size(), 12):
					l.append([float(m.decode_u32(i)), Vector3(m.decode_s16(i + 4), m.decode_s16(i + 6), m.decode_s16(i + 8)) / 100.0, m.decode_u16(i + 10) / 65535.0 * TAU])
				andou.emit(m.slice(1, 13).hex_encode(), l)
