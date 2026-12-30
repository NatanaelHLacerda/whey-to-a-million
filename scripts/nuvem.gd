class_name Nuvem
extends Node
## A partida guardada na conta (ficha 09). O que manda é sempre o arquivo do computador: daqui sai uma cópia dele, e outra só toma
## o lugar dele se ele não andou desde a última vez, ou se a pessoa escolher. Sem conta ou sem internet, o jogo segue igual.

const ENVIAR_S := 120.0
const DE_NOVO_S := 20.0
const FECHAR_S := 4.0          # espera a cópia sair, ao fechar o jogo
const ATRASO_S := 180.0        # o jogo fechou sem mandar os últimos minutos: ainda é a cópia que a conta conhecia
const MAIOR := 250_000         # o servidor não aceita mais que isto
const ABERTA := 50_000_000     # limite ao descomprimir

var da_conta := {}             # a partida da conta que espera a escolha da pessoa
var trouxe := false            # a partida que acaba de abrir veio da conta
var _viu := false              # já perguntou ao servidor o que há na conta
var _sem := false              # o servidor ainda não guarda partidas
var _espera := 0.0
var _ocupada := false
var _em := 0.0                 # quando saiu a última cópia
var _falhou := ""
var _fechando := false
var _quem := ""
var na_conta := {}             # modo -> o resumo da fazenda que está na conta


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func vale() -> bool:
	return Rede.ligada() and Rede.na_conta() and not Rede.parada() and not Rede.velha() and Rede.outro == "" and Rede.achada.is_empty() and not _sem and (Rede.com_modos or Rede._viu_site)


## De quem é a partida que esta parte cuida agora, e de que modo. Se mudou enquanto a resposta vinha, a resposta já não serve.
func de_agora() -> String:
	return Rede.jogador() + ("/" + Rede.modo if Rede.com_modos else "")


## O que vai em todo pedido: sem os modos, o servidor antigo guarda a partida única.
func _pedido(mais := {}, m := Rede.modo) -> Dictionary:
	var c := {"chave": Rede.chave}
	if Rede.com_modos:
		c.modo = m if m != "" else "corrida"
	return c.merged(mais)


func _process(dt: float) -> void:
	get_tree().auto_accept_quit = not vale()      # com conta, fechar espera a cópia sair
	if not vale():
		return
	if _quem != de_agora():
		if _quem.get_slice("/", 0) != Rede.jogador():
			na_conta = {}
		_quem = de_agora()
		_viu = false
		_espera = 0.0
		_em = 0.0
		da_conta = {}
	_espera -= dt
	if _espera > 0.0 or _ocupada or _fechando or not da_conta.is_empty():
		return
	_espera = DE_NOVO_S
	if not _do_dono():
		return
	if not _viu:
		await _ver()
	elif Rede.com_modos and Rede.modo == "":      # ainda não escolheu o modo: não há fazenda para mandar
		pass
	elif not await _esvaziar():
		await enviar()


# ------------------------------------------------------------------ o que há neste computador

func _anota() -> String:
	return Salvo.arquivo + ".nuvem"


func anota(m: String) -> String:
	return Salvo.caminho(m) + ".nuvem"


## A última cópia que este computador mandou ou trouxe: jogador, vez, partida e tempo.
func _conhecida() -> Dictionary:
	var c := _ler_anota()
	return c if c.get("jogador", "") == Rede.jogador() else {"vez": 0, "partida": "", "tempo": -1.0}


func _ler_anota() -> Dictionary:
	return ler_anota(_anota())


static func ler_anota(caminho: String) -> Dictionary:
	var j := JSON.new()
	if FileAccess.file_exists(caminho) and j.parse(FileAccess.get_file_as_string(caminho)) == OK and j.data is Dictionary:
		return j.data
	return {}


## vazia: a pessoa apagou esta fazenda ou a levou para o outro modo, e a conta ainda não sabe.
func _anotar(vez: int, partida: String, tempo: float, outra := false, onde := _anota(), vazia := false) -> void:
	var f := FileAccess.open(onde + ".novo", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"jogador": Rede.jogador(), "vez": vez, "partida": partida, "tempo": tempo, "outra": outra, "vazia": vazia}, "", true, true))
		f.close()
		DirAccess.rename_absolute(onde + ".novo", onde)


## O resumo de um arquivo de partida, ou vazio.
static func resumo(bytes: PackedByteArray) -> Dictionary:
	var d := Salvo.abrir_selo(bytes)
	if d.get("formato", 0) != Salvo.FORMATO:
		return {}
	var p: Dictionary = d.partida
	return {"partida": str(p.get("numero", "")), "tempo": float(p.tempo), "fat": float(p.faturamento), "fim": float(p.get("tempo_final", 0.0)) > 0.0,
		"modo": str(p.get("modo", "")), "inicio": float(p.get("inicio", 0.0)), "tempo_final": float(p.get("tempo_final", 0.0)), "fora": str(p.get("fora", "")) != "" or p.get("mudou_versao", false)}


static func _mesma(a: Dictionary, b: Dictionary) -> bool:
	return a.partida == b.partida and absf(float(a.tempo) - float(b.tempo)) < 0.05


## Na tela de início, sem ter jogado nada desde que abriu: dá para trocar a partida sem perder nem um segundo.
func _parado(daqui: Dictionary) -> bool:
	var m := Rede.mundo
	return is_instance_valid(m) and not m.visitando and not m._apagada and not Partida.jogando and m.hud._tela.visible and absf(Partida.tempo - float(daqui.get("tempo", 0.0))) < 0.05


## A partida deste computador é de outra conta? Cada uma guarda a sua, e uma nunca vai para a conta da outra.
func _do_dono() -> bool:
	var antes := str(_ler_anota().get("jogador", ""))
	if antes == "" or antes == Rede.jogador():
		return true
	if not _parado(resumo(Salvo.bytes())):
		_falhou = "A partida aberta é de outra conta. Feche e abra o jogo para continuar a sua"
		return false
	Rede.mundo._apagada = true
	Salvo.esperar()
	for de: Array in [["", "." + antes], ["." + Rede.jogador(), ""]]:
		for fim: String in ["", ".nuvem"]:
			if FileAccess.file_exists(Salvo.arquivo + de[0] + fim):
				DirAccess.rename_absolute(Salvo.arquivo + de[0] + fim, Salvo.arquivo + de[1] + fim)
	if FileAccess.file_exists(Salvo.arquivo + ".copia"):      # a boa já foi guardada com o nome da dona
		DirAccess.remove_absolute(Salvo.arquivo + ".copia")
	_falhou = ""
	Rede.recarregar.call()
	return false


# ------------------------------------------------------------------ servidor

func _ver() -> void:
	_ocupada = true
	var de := de_agora()
	var r := await Rede._pedir("/nuvem", _pedido())
	_ocupada = false
	if de != de_agora():
		return
	if r.codigo == 404 or r.codigo == 200 and Rede.com_modos and not r.dados.has("modo"):      # um servidor antigo juntaria as duas fazendas em uma
		_sem = true
	if r.codigo != 200 or not vale():
		return
	_viu = true
	_espera = 0.0
	var tem: Dictionary = r.dados.tem if r.dados.get("tem") is Dictionary else {}
	if Rede.com_modos:
		na_conta = {}
		for x: Array in [[r.dados.modo, tem], ["livre" if r.dados.modo == "corrida" else "corrida", r.dados.get("outro")]]:
			if x[1] is Dictionary and not x[1].is_empty() and not x[1].get("vazia", false):
				na_conta[x[0]] = x[1]
		Rede.mudou.emit()
		if Rede.modo == "":
			return
	if not tem.is_empty():
		await _comparar(tem)
	elif int(_conhecida().vez) > 0:      # a conta foi esvaziada: começa de novo
		_anotar(0, "", -1.0)


func _comparar(tem: Dictionary) -> void:
	var c := _conhecida()
	var daqui := resumo(Salvo.bytes())
	if int(tem.vez) == int(c.vez):      # ninguém mexeu na conta desde então
		return
	if tem.get("vazia", false):      # foi apagada, ou levada para o outro modo, em outro computador: a cópia velha daqui não volta
		_anotar(int(tem.vez), "", -1.0)
		if not daqui.is_empty() and daqui.partida == c.partida and daqui.tempo - float(c.tempo) < ATRASO_S and _parado(daqui):
			Rede.mundo._apagada = true
			DirAccess.rename_absolute(Salvo.arquivo, Salvo.arquivo + ".antes_da_nuvem")
			Salvo.apagar()
			Rede.recarregar.call()
		return
	if not daqui.is_empty() and _mesma(daqui, tem) and roundi(daqui.fat) == int(tem.fat):
		_anotar(int(tem.vez), tem.partida, tem.tempo)
	elif (daqui.is_empty() or _mesma(daqui, c)) and _parado(daqui):      # aqui nada andou: continua de onde parou no outro
		var e := await _trazer(tem)
		if e != "":
			_viu = false
			_espera = DE_NOVO_S
	else:
		_perguntar(tem)


func _perguntar(tem: Dictionary) -> void:
	da_conta = tem
	if Partida.jogando:
		Partida.aviso.emit("A sua conta tem outra partida, de outro computador. Aperte ESC para escolher")
	Rede.mudou.emit()


## Texto do erro, ou vazio se deu certo. A partida que estava aqui fica em um arquivo à parte.
func _trazer(tem: Dictionary) -> String:
	_ocupada = true
	var de := de_agora()
	var r := await Rede._pedir("/nuvem", _pedido({"pegar": int(tem.vez)}))
	_ocupada = false
	if de != de_agora():
		return ""
	if r.codigo == 404 or r.codigo == 409:      # a conta andou de novo enquanto a pessoa pensava
		da_conta = {}
		_viu = false
		_espera = 0.0
	if r.codigo != 200:
		return r.dados.get("erro", "Sem internet: não consegui trazer a partida")
	var b := Marshalls.base64_to_raw(str(r.dados.dados)).decompress_dynamic(ABERTA, FileAccess.COMPRESSION_GZIP)
	var veio := resumo(b)
	if veio.is_empty():
		return "A partida da conta chegou com defeito. A deste computador continua aqui"
	var m := Rede.mundo
	if is_instance_valid(m):
		m._apagada = true
	if not Salvo.trocar(b):
		if is_instance_valid(m):
			m._apagada = false
		return "Não consegui gravar a partida. Veja se há espaço no disco"
	_anotar(int(r.dados.vez), veio.partida, veio.tempo)
	da_conta = {}
	trouxe = true
	_em = Time.get_unix_time_from_system()
	Rede.recarregar.call()
	return ""


## Manda a cópia, se a partida andou desde a última.
func enviar() -> void:
	var b := Salvo.bytes()
	var daqui := resumo(b)
	var c := _conhecida()
	if daqui.is_empty() or _mesma(daqui, c):
		_espera = DE_NOVO_S
		return
	var z := b.compress(FileAccess.COMPRESSION_GZIP)
	if z.size() > MAIOR:
		_falhou = "A partida ficou grande demais para a conta. Ela continua salva neste computador"
		_espera = ENVIAR_S
		return
	_ocupada = true
	var de := de_agora()
	var onde := _anota()
	var r := await Rede._pedir("/nuvem", _pedido({"guardar": Marshalls.raw_to_base64(z), "antes": int(c.vez), "partida": daqui.partida, "tempo": daqui.tempo, "fat": roundi(daqui.fat), "fim": daqui.fim, "outra": c.get("outra", false)}))
	_ocupada = false
	if r.codigo == 200:
		_anotar(int(r.dados.vez), daqui.partida, daqui.tempo, false, onde)
	if de != de_agora():
		return
	if r.codigo == 200:
		_em = Time.get_unix_time_from_system()
		_falhou = ""
		_espera = ENVIAR_S
	elif r.codigo == 409 and r.dados.get("tem") is Dictionary:
		_perguntar(r.dados.tem)
	else:
		_falhou = r.dados.get("erro", "sem internet")
		_espera = DE_NOVO_S


## Conta ao servidor que a fazenda de um modo foi apagada ou levada para o outro. Verdadeiro se havia o que contar.
func _esvaziar() -> bool:
	if not Rede.com_modos:
		return false
	for m: String in Rede.MODOS:
		var c := ler_anota(anota(m))
		if not c.get("vazia", false) or c.get("jogador", "") != Rede.jogador():
			continue
		var onde := anota(m)
		_ocupada = true
		var r := await Rede._pedir("/nuvem", _pedido({"esvaziar": true, "antes": int(c.vez)}, m))
		_ocupada = false
		if r.codigo == 200:
			_anotar(int(r.dados.vez), "", -1.0, false, onde)
			_espera = 0.0
		elif r.codigo == 409:      # outro computador andou com ela: na próxima vez que este modo abrir, vale a comparação de sempre
			_anotar(int(c.vez), "", -1.0, true, onde)
			_viu = _viu and m != Rede.modo
			_espera = 0.0
		return true
	return false


## Espera, por pouco tempo, terminar o pedido que está no meio.
func desocupar() -> void:
	var ate := Time.get_ticks_msec() + FECHAR_S * 1000.0
	while _ocupada and Time.get_ticks_msec() < ate:
		await get_tree().process_frame


## A fazenda deste modo foi apagada aqui.
func apagou(m: String) -> void:
	na_conta.erase(m)
	var c := ler_anota(anota(m))
	if c.get("jogador", "") == Rede.jogador() and int(c.vez) > 0:
		_anotar(int(c.vez), "", -1.0, true, anota(m), true)
		_espera = 0.0


## A da corrida passou para o Modo livre. A que estava lá fica à parte no servidor.
func levou() -> void:
	var c := ler_anota(anota("livre"))
	var vez: int = int(c.vez) if c.get("jogador", "") == Rede.jogador() else 0
	_anotar(maxi(vez, int(na_conta.get("livre", {}).get("vez", 0))), "", -1.0, true, anota("livre"))
	apagou("corrida")


## A pessoa escolheu. Texto do erro, ou vazio se deu certo.
func ficar_com(a_da_conta: bool) -> String:
	if a_da_conta:
		return await _trazer(da_conta)
	_anotar(int(da_conta.vez), "", -1.0, true)      # a da conta fica guardada à parte no servidor
	da_conta = {}
	_espera = 0.0
	Rede.mudou.emit()
	return ""


# ------------------------------------------------------------------ menu e fechar

func estado() -> String:
	if not vale():
		return ""
	if not da_conta.is_empty():
		return "A sua conta tem outra partida"
	if _falhou != "":
		return "Partida na conta: " + _falhou
	return "Partida guardada na sua conta há %d min" % int((Time.get_unix_time_from_system() - _em) / 60.0) if _em > 0.0 else "Partida na conta: em dia" if _viu and _mesma_de_antes() else "Partida na conta: enviando"


func _mesma_de_antes() -> bool:
	var d := resumo(Salvo.bytes())
	return not d.is_empty() and _mesma(d, _conhecida())


func _notification(o: int) -> void:
	if o != NOTIFICATION_WM_CLOSE_REQUEST or not is_inside_tree() or get_tree().auto_accept_quit:
		return
	if _fechando:      # clicou de novo: não espera
		get_tree().quit()
		return
	_fechando = true
	await get_tree().process_frame      # a fazenda grava o arquivo neste mesmo aviso, e é ele que vai para a conta: depois disso, não grava mais
	Rede._apagar_o_mundo()
	await Rede.fechar_a_porta()
	await _ultima()
	await Rede.esperar_despedida(FECHAR_S)
	get_tree().quit()


func _ultima() -> void:
	var ate := Time.get_ticks_msec() + FECHAR_S * 1000.0
	while _ocupada and Time.get_ticks_msec() < ate:
		await get_tree().process_frame
	if not vale() or not _viu or not da_conta.is_empty() or str(_ler_anota().get("jogador", Rede.jogador())) != Rede.jogador() or _mesma_de_antes():
		return
	enviar()
	while _ocupada and Time.get_ticks_msec() < ate:
		await get_tree().process_frame
