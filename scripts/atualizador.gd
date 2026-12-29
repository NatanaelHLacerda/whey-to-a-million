class_name Atualizador
extends Node
## O jogo se atualiza sozinho: baixa do site, confere a soma, troca os próprios arquivos e abre de novo.
## O site só entrega o arquivo a quem entrou na conta ou mostra o cupom. Ele é pedido uma vez e fica guardado.
## Para testar neste computador: -- --site=http://127.0.0.1:8080

signal andou(texto: String, parte: float)

const SEM_CUPOM := "chave"
const PARADO := 30.0       # segundos sem chegar nada: desiste e avisa

var exe := OS.get_executable_path()      # guardado antes da troca: depois dela, o Linux responde outro nome
var pode := OS.has_feature("template")   # no editor não há o que trocar
var site := ""                           # só nos testes: fora deles, quem diz é o servidor do jogo
var ficha := OS.get_data_dir().path_join("WheyToAMillion/instalado.json")      # onde o lançador guarda o cupom, com o nome antigo: chave
var recusa := ""                         # o que o site disse do último cupom
var sistema := "windows" if OS.get_name() == "Windows" else "linux"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--site=http://127.0.0.1:"):
			site = a.trim_prefix("--site=")
	if pode:
		limpar()


func pck() -> String:
	return exe.get_basename() + ".pck"


## Sobras de uma atualização: o Windows só deixa apagar o arquivo antigo depois que o jogo fecha.
func limpar() -> void:
	for c: String in [exe, pck()]:
		for fim: String in [".velho", ".novo", ".parte"]:
			if FileAccess.file_exists(c + fim):
				DirAccess.remove_absolute(c + fim)


## Devolve o que deu errado, SEM_CUPOM, ou nada. Depois de dar certo, só resta reabrir: os arquivos já são outros.
func atualizar() -> String:
	if not pode:
		return "Esta cópia do jogo não se atualiza sozinha."
	var erro := await _tentar()
	if erro != "":
		for c: String in [exe, pck()]:
			for fim: String in [".novo", ".parte"]:
				if FileAccess.file_exists(c + fim):
					DirAccess.remove_absolute(c + fim)
	return erro


func reabrir() -> bool:
	return OS.create_process(exe, []) > 0


func _tentar() -> String:
	andou.emit("Procurando a versão nova...", 0.0)
	var s := site
	if s == "":
		await Rede._ver_versao()
		s = Rede.site
	if s == "":
		return "Não consegui falar com o servidor. Confira a internet e tente de novo."
	var r := await _pedir(s + "/versao.json")
	var novo: Dictionary = r.dados
	if r.codigo != 200:
		return "O site não respondeu agora. Confira a internet e tente de novo."
	if not (novo.get("jogo") is Dictionary and novo.get("motor") is Dictionary and novo.motor.get(sistema) is Dictionary) or Rede._em_ordem(str(novo.get("versao", ""))) < Rede._em_ordem(Rede.minima):
		return "A versão nova ainda está sendo preparada. Tente de novo daqui a pouco."
	var falta := []
	var total := 0.0
	for x: Array in [[pck(), novo.jogo], [exe, novo.motor[sistema]]]:
		if not FileAccess.file_exists(x[0]) or FileAccess.get_sha256(x[0]) != str(x[1].sha256):
			falta.append(x)
			total += float(x[1].get("baixar", x[1].tamanho))
	var feito := 0.0
	for x: Array in falta:
		var f := FileAccess.open(x[0] + ".parte", FileAccess.WRITE)
		if not f:
			return "Não consigo gravar na pasta do jogo. Mude o jogo para outra pasta e tente de novo."
		f.close()
		var u := await _endereco(s, str(x[1].arquivo))
		var erro: String = u.erro if u.erro != "" else await _baixar(u.url, x[0] + ".parte", str(novo.versao), feito, total)
		if erro == "":
			erro = _conferir(x[0], x[1])
		if erro != "":
			return erro
		feito += float(x[1].get("baixar", x[1].tamanho))
	andou.emit("Trocando os arquivos...", 1.0)
	return _trocar(falta.map(func(x: Array) -> String: return x[0]))


## Tudo já chegou e foi conferido. Se um arquivo não puder ser trocado, os outros voltam ao que eram.
func _trocar(arquivos: Array) -> String:
	var feitos := []
	for c: String in arquivos:
		if FileAccess.file_exists(c + ".velho"):
			DirAccess.remove_absolute(c + ".velho")
		var havia := FileAccess.file_exists(c)
		# o Windows não apaga um programa aberto, mas deixa mudar o nome dele
		if havia and DirAccess.rename_absolute(c, c + ".velho") != OK or DirAccess.rename_absolute(c + ".novo", c) != OK:
			if havia and not FileAccess.file_exists(c):
				DirAccess.rename_absolute(c + ".velho", c)
			for a: String in feitos:
				DirAccess.remove_absolute(a)
				if FileAccess.file_exists(a + ".velho"):
					DirAccess.rename_absolute(a + ".velho", a)
			return "Não consegui trocar os arquivos do jogo. Feche outras janelas do jogo e tente de novo."
		feitos.append(c)
	if sistema == "linux":
		limpar()
	return ""


func _conferir(destino: String, x: Dictionary) -> String:
	if str(x.arquivo).ends_with(".gz"):
		var b := FileAccess.get_file_as_bytes(destino + ".parte").decompress(int(x.tamanho), FileAccess.COMPRESSION_GZIP)
		var f := FileAccess.open(destino + ".novo", FileAccess.WRITE)
		if not f or not f.store_buffer(b):
			return "Falta espaço no disco para atualizar."
		f.close()
	elif DirAccess.rename_absolute(destino + ".parte", destino + ".novo") != OK:
		return "Falta espaço no disco para atualizar."
	if FileAccess.get_sha256(destino + ".novo") != str(x.sha256):
		return "O arquivo chegou estragado. Tente de novo."
	if sistema == "linux":
		FileAccess.set_unix_permissions(destino + ".novo", 0x1ed)      # 755
	return ""


# ------------------------------------------------------------------ site

func _cupom() -> String:
	if Rede.compra != "":
		return Rede.compra
	if recusa == "" and FileAccess.file_exists(ficha):
		var j := JSON.new()
		if j.parse(FileAccess.get_file_as_string(ficha)) == OK and j.data is Dictionary:
			return str(j.data.get("chave", ""))
	return ""


## Aceita com ou sem traços. Falso se não tem jeito de cupom.
func usar_cupom(texto: String) -> bool:
	var limpa := ""
	for c in texto.to_upper():
		if c in "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789":
			limpa += c
	if limpa.length() != 16:
		return false
	Rede.compra = limpa
	Rede.gravar()
	recusa = ""
	return true


func _endereco(s: String, arquivo: String) -> Dictionary:
	var k := _cupom()
	if k == "" and Rede.acesso == "":
		return {"erro": SEM_CUPOM}
	# A semente diz qual é o computador: um cupom de várias pessoas conta cada um uma vez só.
	var c := {"chave": k, "arquivo": arquivo, "semente": (Rede.chave + "cupom").sha256_text()}
	if Rede.acesso != "":      # quem entrou na conta não precisa do cupom
		c.acesso = Rede.acesso
	var r := await _pedir(s + "/api/baixar", c)
	if r.codigo == 200 and str(r.dados.get("url", "")).begins_with("http"):
		return {"erro": "", "url": str(r.dados.url)}
	if r.dados.get("chave", true) == false:      # esquecido só quando o site diz que ele não vale
		recusa = str(r.dados.get("erro", "Este cupom não vale."))
		Rede.compra = ""
		Rede.gravar()
		return {"erro": SEM_CUPOM}
	return {"erro": str(r.dados.get("erro", "O site não respondeu agora. Tente de novo."))}


func _pedir(url: String, corpo = null) -> Dictionary:
	var h := HTTPRequest.new()
	h.timeout = 20
	h.body_size_limit = 1 << 20
	add_child(h)
	var r := [HTTPRequest.RESULT_CANT_CONNECT, 0, [], PackedByteArray()]
	if h.request(url, ["Content-Type: application/json"], HTTPClient.METHOD_GET if corpo == null else HTTPClient.METHOD_POST, "" if corpo == null else JSON.stringify(corpo)) == OK:
		r = await h.request_completed
	h.queue_free()
	var j := JSON.new()
	var bom: bool = r[0] == HTTPRequest.RESULT_SUCCESS and j.parse((r[3] as PackedByteArray).get_string_from_utf8()) == OK and j.data is Dictionary
	return {"codigo": r[1] if bom else 0, "dados": j.data if bom else {}}


func _baixar(url: String, para: String, versao: String, feito: float, total: float) -> String:
	var h := HTTPRequest.new()
	h.download_file = para
	h.download_chunk_size = 1 << 18
	h.use_threads = true
	h.accept_gzip = false
	add_child(h)
	var fim := []
	h.request_completed.connect(func(a: int, b: int, _c: PackedStringArray, _d: PackedByteArray) -> void: fim.append_array([a, b]))
	if h.request(url) != OK:
		h.queue_free()
		return "Não consegui começar o download. Tente de novo."
	var antes := -1
	var chegou := Time.get_ticks_msec()
	while fim.is_empty():
		await get_tree().process_frame
		var agora := h.get_downloaded_bytes()
		if agora != antes:
			antes = agora
			chegou = Time.get_ticks_msec()
		elif Time.get_ticks_msec() - chegou > PARADO * 1000.0:
			h.cancel_request()
			break
		andou.emit("Baixando a versão %s: %.0f de %.0f MB" % [versao, (feito + agora) / 1e6, total / 1e6], (feito + agora) / maxf(total, 1.0))
	h.queue_free()
	if fim.is_empty() or fim[0] != HTTPRequest.RESULT_SUCCESS:
		return "Falta espaço no disco para atualizar." if not fim.is_empty() and fim[0] == HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR else "O download parou no meio. Tente de novo."
	return "" if fim[1] == 200 else "O site não entregou o arquivo agora. Tente mais tarde."
