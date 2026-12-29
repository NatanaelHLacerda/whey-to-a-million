class_name Linha
extends Node
## Uma ligação que fica aberta com o servidor, para as visitas ao vivo.
## Abrir outra a cada segundo, como Rede._pedir faz, atrasaria a conversa e pesaria no computador.

var limite := 8.0
var _c := HTTPClient.new()


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Código 0 = não chegou ao servidor.
func pedir(rota: String, corpo: Dictionary) -> Dictionary:
	if Rede.velha() or Rede.parada():
		return _nada()
	var ja_aberta := _c.get_status() == HTTPClient.STATUS_CONNECTED
	corpo = Rede.assinar(corpo)
	var r := await _tentar(rota, corpo)
	if r.codigo == 0 and ja_aberta:      # o servidor fecha a ligação parada: abre outra
		r = await _tentar(rota, corpo)
	Rede.conferir(r, rota)
	return r


func _tentar(rota: String, corpo: Dictionary) -> Dictionary:
	var ate := Time.get_ticks_msec() + limite * 1000.0
	if _c.get_status() != HTTPClient.STATUS_CONNECTED:
		_c.close()
		var p := Rede.servidor.trim_suffix("/").split("://")
		var dono := p[-1].split(":")
		if _c.connect_to_host(dono[0], int(dono[1]) if dono.size() > 1 else -1, TLSOptions.client() if p[0] == "https" else null) != OK:
			return _nada()
	if not await _enquanto([HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING], ate) or _c.get_status() != HTTPClient.STATUS_CONNECTED:
		return _nada()
	if _c.request(HTTPClient.METHOD_POST, rota, Rede.cabecalhos(), JSON.stringify(corpo)) != OK:
		return _nada()
	if not await _enquanto([HTTPClient.STATUS_REQUESTING], ate) or not _c.has_response():
		return _nada()
	var codigo := _c.get_response_code()
	var bytes := PackedByteArray()
	while _c.get_status() == HTTPClient.STATUS_BODY and Time.get_ticks_msec() < ate:
		_c.poll()
		var b := _c.read_response_body_chunk()
		if b.is_empty():
			await get_tree().process_frame
		else:
			bytes.append_array(b)
	var j := JSON.new()
	if j.parse(bytes.get_string_from_utf8()) != OK or not j.data is Dictionary:
		return _nada()
	return {"codigo": codigo, "dados": j.data}


func _enquanto(estados: Array, ate: float) -> bool:
	_c.poll()
	while _c.get_status() in estados:
		if Time.get_ticks_msec() > ate:
			return false
		await get_tree().process_frame
		_c.poll()
	return true


func _nada() -> Dictionary:
	_c.close()
	return {"codigo": 0, "dados": {}}
