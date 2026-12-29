extends Control
## O lançador: procura a versão nova no site, baixa, confere e abre o jogo.
## O servidor do jogo diz onde fica o site; assim o site pode mudar de endereço sem trocar o lançador.
## Só joga quem entrou na conta, com usuário e senha. O cupom só é pedido se a conta ainda não tem o jogo. Com versão nova no site, a antiga não abre.
## Para testar neste computador: -- --site=http://127.0.0.1:8080 [--jogar]

const SERVIDOR := "https://1uu57oqzr8.execute-api.sa-east-1.amazonaws.com"
const COURO := Color("2a1c17")
const PASTO := Color("2f7a25")
const BRINCO := Color("ffc93c")
const CINZA := Color("66544c")
const FICHA := "user://instalado.json"
const CONTA := "user://conta.json"      # o acesso deste computador. O jogo também lê daqui
const PARTE := "user://baixando.parte"
const CASCA := "user://lancador.pck"       # o lançador mais novo que o instalado. Quem o abre é inicio.gd
const CASCA_FICHA := "user://lancador.json"
const TROQUEI := "--troquei"      # acabou de se atualizar: não tenta outra vez agora
const SEM_CUPOM := "cupom"
const SEM_CONTA := "conta"
const PARADO := 30.0       # segundos sem chegar nada: desiste e avisa
const ABRINDO := 5.0       # segundos que o jogo precisa ficar aberto para o lançador fechar

var tem := {}              # o que está instalado: versao, motor, jogo (as somas), o último site, quem entrou por último e o cupom, com o nome antigo: chave
var novo := {}             # o que o site oferece
var sistema := "windows" if OS.get_name() == "Windows" else "linux"
var ocupado := false
var _repetir := false       # o botão grande tenta atualizar de novo
var _aviso := ""            # por que a conta saiu sozinha
var _recusa := ""           # o que o site disse do último cupom
var _args := OS.get_cmdline_user_args()
var _cartaz: Font = load("res://bowlby-one-latin-400-normal.woff2")
var _texto: Font = load("res://instrument-sans-latin-400-normal.woff2")
var _forte: Font = load("res://instrument-sans-latin-700-normal.woff2")

var _versao: Label
var _estado: Label
var _barra: ProgressBar
var _jogar: Button
var _titulo: Label
var _lista: Label
var _site: Button
var _atalho: Button
var _sair: Button
var _certeza: Control
var _tudo: CheckBox
var _campo: LineEdit
var _usar: Button
var _entrar: Button
var _quem: Label
var _conta: Control        # a janela de entrar
var _c_erro: Label
var _c_usuario: LineEdit
var _c_senha: LineEdit
var _c_ir: Button
var _c_volta: Button
var eu := {}               # a conta: acesso e usuario. A senha nunca é guardada


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("user://jogo")
	_montar()
	tem = _ler(FICHA)
	eu = _ler(CONTA)
	if str(eu.get("acesso", "")).length() != 64:
		eu = {}
	if _instalado():
		_somar("motor", _exe())
		_somar("jogo", _pck())
	else:
		tem = _sem_jogo()
	if str(tem.get("chave", "")) == "":
		tem.chave = _cupom_do_jogo()
	_lembrar()
	await get_tree().process_frame
	await get_tree().process_frame
	var casca := _ler(CASCA_FICHA)
	if int(casca.get("tentou", 0)) > 0:      # abriu direito
		casca.tentou = 0
		_escrever(CASCA_FICHA, casca)
	procurar()


## O que fica guardado quando o jogo precisa ser baixado de novo.
func _sem_jogo() -> Dictionary:
	var d := {}
	for k: String in ["site", "chave", "semente", "usuario"]:
		d[k] = tem.get(k, "")
	return d


## Quem já digitou o cupom dentro do jogo não digita de novo aqui.
func _cupom_do_jogo() -> String:
	var c := ConfigFile.new()
	c.load(_dados_do_jogo().path_join("jogador.cfg"))
	var k := str(c.get_value("jogador", "compra", ""))
	return k if k.length() == 16 else ""


func _dados_do_jogo() -> String:
	return OS.get_data_dir().path_join("Godot" if sistema == "windows" else "godot").path_join("app_userdata/Whey to a Million")


## O jogo também se atualiza por dentro: se o arquivo mudou, vale a soma de agora.
func _somar(qual: String, arquivo: String) -> void:
	var hora := FileAccess.get_modified_time(arquivo)
	if int(tem.get("hora_" + qual, 0)) != hora:
		tem[qual] = FileAccess.get_sha256(arquivo)
		tem["hora_" + qual] = hora


# ------------------------------------------------------------------ atualizar

func procurar() -> void:
	if ocupado:
		return
	ocupado = true
	_botao("Procurando...", false)
	_diz("Procurando versão nova...")
	_aviso = ""
	var erro := await _atualizar()
	ocupado = false
	_barra.visible = false
	_pedir_cupom(erro == SEM_CUPOM)
	_pintar_conta()
	_versao.text = ("beta " + str(tem.versao)) if _instalado() else "beta"
	_sair.visible = _do_instalador() or _instalado()
	if erro == SEM_CONTA:
		_diz(_aviso + "Entre na sua conta para jogar.")
		_botao("Entrar")
		_abrir_conta()
	elif erro == "":
		if _do_instalador():
			_apagar(_coisas_velhas(), DirAccess.open("user://"))
		_diz(_aviso + "Tudo pronto. Você está na versão mais nova.")
		_botao("Jogar")
	elif _falta_conta():      # sem internet, não dá para conferir a senha
		_diz(erro + " Para jogar, é preciso entrar na conta.")
		_botao("Tentar de novo")
		_repetir = true
	elif _instalado() and not novo.has("versao"):      # sem internet ou com o site fora do ar
		_diz(erro + " Dá para jogar a versão que você já tem.")
		_botao("Jogar")
	elif erro == SEM_CUPOM:
		_diz(_recusa if _recusa != "" else "Saiu a versão %s. Cole o seu cupom para atualizar." % novo.versao if _instalado() else ("" if eu.is_empty() else "A sua conta ainda não tem o jogo. ") + "Cole o cupom que apareceu no site quando você comprou, ou que você ganhou.")
		_botao("Jogar", false)
		_campo.grab_focus()
	else:
		_diz(erro)
		_botao("Tentar de novo")
		_repetir = true
	print("lancador: ", _estado.text)
	if "--jogar" in _args and erro == "":
		_apertou()


## Devolve o que deu errado, ou nada.
func _atualizar() -> String:
	var site := await _achar_site()
	if site == "":
		return "Não consegui falar com o servidor. Confira a internet."
	tem.site = site
	_site.disabled = false
	novo = await _perguntar(site + "/versao.json")
	if not (novo.get("jogo") is Dictionary and novo.get("motor") is Dictionary and novo.motor.get(sistema) is Dictionary):
		return "O site não respondeu agora." if novo.is_empty() else "A versão nova ainda está sendo preparada."
	_noticias()
	if await _trocar_a_mim(site):
		return "O lançador vai abrir de novo, já atualizado."
	if not eu.is_empty() and novo.get("login") == true:
		var c := await _mandar("/api/conta", {"acesso": eu.acesso, "chave": str(tem.get("chave", "")), "semente": _semente()})
		if c.codigo == 200:
			eu.usuario = str(c.dados.get("usuario", ""))
			_gravar_conta()
			_lembrar()
		elif c.codigo == 401:
			_esquecer_conta()
			_aviso = "Este computador saiu da conta. Entre de novo. "
	if _falta_conta():
		return SEM_CONTA
	var motor: Dictionary = novo.motor[sistema]
	var jogo: Dictionary = novo.jogo
	var falta := []
	if tem.get("motor") != motor.sha256:
		falta.append(["motor", motor])
	if tem.get("jogo") != jogo.sha256:
		falta.append(["jogo", jogo])
	if falta and str(tem.get("chave", "")) == "" and eu.is_empty():
		return SEM_CUPOM
	var total := 0.0
	for f: Array in falta:
		total += float(f[1].get("baixar", f[1].tamanho))
	var feito := 0.0
	for f: Array in falta:
		var x: Dictionary = f[1]
		var r := await _pedir_arquivo(site, str(x.arquivo))
		var erro: String = r.erro if r.erro != "" else await _baixar(r.url, x, feito, total)
		if erro == "":
			erro = _guardar(x, _exe() if f[0] == "motor" else _pck())
		DirAccess.remove_absolute(PARTE)
		if erro != "":
			return erro
		feito += float(x.get("baixar", x.tamanho))
		tem[f[0]] = x.sha256
		tem["hora_" + f[0]] = FileAccess.get_modified_time(_exe() if f[0] == "motor" else _pck())
		_gravar()
	tem.versao = str(novo.versao)
	_gravar()
	return ""


## O site tem um lançador mais novo que este? Baixa, confere e abre de novo com ele. Se algo der errado, este continua servindo.
func _trocar_a_mim(site: String) -> bool:
	var x: Dictionary = novo.casca if novo.get("casca") is Dictionary else {}
	var ficha := _ler(CASCA_FICHA)
	var v := int(x.get("versao", 0))
	var motor := Engine.get_version_info()
	if v <= int(Engine.get_meta("lancador", 1 << 30)) or v == int(ficha.get("ruim", 0)) or TROQUEI in _args or str(x.get("motor", "")) != "%d.%d" % [motor.major, motor.minor]:
		return false
	var erro := await _baixar(site + "/lancador.pck", x, 0.0, float(x.get("tamanho", 0)), "Atualizando o lançador")
	if erro == "":
		erro = _guardar(x, CASCA)
	DirAccess.remove_absolute(PARTE)
	_barra.visible = false
	if erro != "":
		print("lancador: não troquei: ", erro)
		return false
	_escrever(CASCA_FICHA, {"versao": v, "sha256": str(x.sha256), "tentou": 0})
	if OS.create_process(OS.get_executable_path(), PackedStringArray(["--"]) + _args + PackedStringArray([TROQUEI])) <= 0:
		return false      # fica para a próxima vez que a pessoa abrir
	get_tree().quit()
	return true


## O site só dá o endereço do arquivo a quem entrou em uma conta com o jogo ou tem um cupom que vale agora.
func _pedir_arquivo(site: String, arquivo: String) -> Dictionary:
	var c := {"chave": str(tem.get("chave", "")), "arquivo": arquivo, "semente": _semente()}
	if not eu.is_empty():
		c.acesso = eu.acesso
	var r := await _mandar("/api/baixar", c, site)
	var d: Dictionary = r.dados
	if r.codigo == 200 and str(d.get("url", "")).begins_with("http"):
		return {"erro": "", "url": str(d.url)}
	if d.get("chave", true) == false:      # apagado só quando o site diz que ele não vale
		tem.chave = ""
		_gravar()
		_recusa = str(d.get("erro", ""))
		return {"erro": SEM_CUPOM}
	return {"erro": str(d.get("erro", "O site não respondeu agora."))}


## Diz qual é o computador: um cupom de várias pessoas conta cada um uma vez só.
func _semente() -> String:
	if str(tem.get("semente", "")) == "":
		tem.semente = Crypto.new().generate_random_bytes(16).hex_encode()
		_gravar()
	return tem.semente


## Codigo 0 = o site não respondeu.
func _mandar(rota: String, corpo: Dictionary, site := str(tem.get("site", ""))) -> Dictionary:
	var h := HTTPRequest.new()
	h.timeout = 20
	h.body_size_limit = 1 << 20
	h.max_redirects = 0
	add_child(h)
	var r := [HTTPRequest.RESULT_CANT_CONNECT, 0, [], PackedByteArray()]
	if h.request(site + rota, ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(corpo)) == OK:
		r = await h.request_completed
	h.queue_free()
	var j := JSON.new()
	if r[0] == HTTPRequest.RESULT_SUCCESS and j.parse((r[3] as PackedByteArray).get_string_from_utf8()) == OK and j.data is Dictionary:
		return {"codigo": r[1], "dados": j.data}
	return {"codigo": 0, "dados": {}}


func _achar_site() -> String:
	for a in _args:
		if a.begins_with("--site=http://127.0.0.1:"):
			return a.trim_prefix("--site=")
	var r := await _perguntar(SERVIDOR + "/site")
	var s := str(r.get("site", ""))
	if s.begins_with("https://"):
		return s.trim_suffix("/")
	return str(tem.get("site", ""))


func _perguntar(url: String) -> Dictionary:
	for i in 2:
		var h := HTTPRequest.new()
		h.timeout = 12
		h.body_size_limit = 1 << 20
		add_child(h)
		var r := [HTTPRequest.RESULT_CANT_CONNECT, 0, [], PackedByteArray()]
		if h.request(url) == OK:
			r = await h.request_completed
		h.queue_free()
		if r[0] == HTTPRequest.RESULT_SUCCESS and r[1] == 200:
			var d: Variant = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
			if d is Dictionary:
				return d
		await get_tree().create_timer(1.0).timeout
	return {}


func _baixar(url: String, x: Dictionary, feito: float, total: float, dizendo := "") -> String:
	var h := HTTPRequest.new()
	h.download_file = PARTE
	h.download_chunk_size = 1 << 18
	h.use_threads = true
	h.accept_gzip = false
	add_child(h)
	var fim := []
	h.request_completed.connect(func(a: int, b: int, _c: PackedStringArray, _d: PackedByteArray) -> void: fim.append_array([a, b]))
	if h.request(url) != OK:
		h.queue_free()
		return "Não consegui começar o download."
	_barra.visible = true
	_botao("Atualizando..." if _instalado() else "Instalando...", false)
	var antes := -1
	var quieto := 0.0
	var t := Time.get_ticks_msec()
	while fim.is_empty():
		await get_tree().create_timer(0.1).timeout
		var agora := h.get_downloaded_bytes()
		var dt := (Time.get_ticks_msec() - t) / 1000.0
		t = Time.get_ticks_msec()
		quieto = quieto + dt if agora == antes else 0.0
		antes = agora
		if quieto > PARADO:
			h.cancel_request()
			break
		_barra.value = 100.0 * (feito + agora) / maxf(total, 1.0)
		_diz(dizendo + "..." if dizendo != "" else "Baixando a versão %s: %.0f de %.0f MB" % [novo.versao, (feito + agora) / 1e6, total / 1e6])
	h.queue_free()
	if fim.is_empty() or fim[0] != HTTPRequest.RESULT_SUCCESS:
		return "Falta espaço no disco para instalar." if not fim.is_empty() and fim[0] == HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR else "O download parou no meio."
	if fim[1] != 200:
		return "O site não entregou o arquivo agora. Tente mais tarde."
	return ""


## Confere se o arquivo é exatamente o publicado e só então troca o antigo.
func _guardar(x: Dictionary, destino: String) -> String:
	var fresco := destino + ".novo"
	if str(x.arquivo).ends_with(".gz"):
		var b := FileAccess.get_file_as_bytes(PARTE).decompress(int(x.tamanho), FileAccess.COMPRESSION_GZIP)
		var f := FileAccess.open(fresco, FileAccess.WRITE)
		if not f or not f.store_buffer(b):
			return "Falta espaço no disco para instalar."
		f.close()
	elif DirAccess.rename_absolute(PARTE, fresco) != OK:
		return "Não consegui gravar o jogo no disco."
	if FileAccess.get_sha256(fresco) != str(x.sha256):
		DirAccess.remove_absolute(fresco)
		return "O arquivo chegou estragado."
	if sistema == "linux":
		FileAccess.set_unix_permissions(fresco, 0x1ed)      # 755
	if DirAccess.rename_absolute(fresco, destino) != OK:
		DirAccess.remove_absolute(fresco)
		return "Feche o jogo para ele poder ser atualizado."
	return ""


# ------------------------------------------------------------------ jogar

func _exe() -> String:
	return "user://jogo/WheyToAMillion" + (".exe" if sistema == "windows" else ".x86_64")


func _pck() -> String:
	return "user://jogo/WheyToAMillion.pck"


func _instalado() -> bool:
	return tem.has("versao") and FileAccess.file_exists(_exe()) and FileAccess.file_exists(_pck())


func _apertou() -> void:
	if _falta_conta() and not _repetir:
		_abrir_conta()
		return
	if not _instalado() or _repetir:
		_repetir = false
		procurar()
		return
	var pid := OS.create_process(ProjectSettings.globalize_path(_exe()), ["--", "--lancador=" + OS.get_executable_path()])
	if pid > 0:
		if await _ficou_aberto(pid):
			get_tree().quit()
			return
		for q: String in ["motor", "jogo"]:      # soma de novo: o que estiver estragado é baixado na próxima tentativa
			tem.erase("hora_" + q)
			_somar(q, _exe() if q == "motor" else _pck())
		_gravar()
		_repetir = true
		_diz("O jogo não abriu, ou fechou logo depois de abrir. Clique para conferir os arquivos e tentar de novo.")
		_botao("Tentar de novo")
		print("lancador: ", _estado.text)
	else:
		tem = _sem_jogo()      # some a ficha para baixar tudo de novo
		_gravar()
		_diz("O jogo não abriu. Clique para instalar de novo.")
		_botao("Instalar de novo")


## No Linux, create_process dá certo até quando o programa não abre. Por isso olha se ele continua lá.
func _ficou_aberto(pid: int) -> bool:
	ocupado = true
	_botao("Abrindo...", false)
	_diz("Abrindo o jogo...")
	var ate := Time.get_ticks_msec() + ABRINDO * 1000.0
	while OS.is_process_running(pid) and Time.get_ticks_msec() < ate:
		await get_tree().create_timer(0.1).timeout
	ocupado = false
	return OS.is_process_running(pid) or OS.get_process_exit_code(pid) == 0      # zero: a própria pessoa fechou o jogo


func _ler(caminho: String) -> Dictionary:
	if not FileAccess.file_exists(caminho):
		return {}
	var j := JSON.new()      # não reclama no registro se o arquivo estiver cortado
	return j.data if j.parse(FileAccess.get_file_as_string(caminho)) == OK and j.data is Dictionary else {}


func _gravar() -> void:
	_escrever(FICHA, tem)


func _escrever(caminho: String, d: Dictionary) -> void:
	var f := FileAccess.open(caminho, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))


## No Linux o arquivo não mostra ícone: o atalho põe a vaquinha no menu do sistema.
func _criar_atalho() -> void:
	var eu := ProjectSettings.globalize_path("user://lancador.x86_64")
	var icone := ProjectSettings.globalize_path("user://vaca.png")
	(load("res://vaca.png") as Texture2D).get_image().save_png(icone)
	if OS.get_executable_path() != eu:
		DirAccess.copy_absolute(OS.get_executable_path(), eu + ".novo", 0x1ed)
		DirAccess.rename_absolute(eu + ".novo", eu)
	DirAccess.make_dir_recursive_absolute(_atalho_velho().get_base_dir())
	var f := FileAccess.open(_atalho_velho(), FileAccess.WRITE)
	if not f:
		_diz("Não consegui criar o atalho.")
		return
	f.store_string("[Desktop Entry]\nType=Application\nName=Whey to a Million\nComment=Monte a sua fábrica de whey\nExec=\"%s\"\nIcon=%s\nCategories=Game;\nTerminal=false\n" % [eu, icone])
	f.close()
	FileAccess.set_unix_permissions(_atalho_velho(), 0x1ed)
	_diz("Atalho criado. Procure a vaquinha no menu do sistema.")


# ------------------------------------------------------------------ desinstalar

## Este lançador veio do instalador (.exe ou .deb), e não de uma pasta solta.
func _do_instalador() -> bool:
	var eu := OS.get_executable_path()
	return eu.begins_with("/opt/whey-to-a-million/") if sistema == "linux" else FileAccess.file_exists(eu.get_base_dir().path_join("Desinstalar.exe"))


func _atalho_velho() -> String:
	return OS.get_data_dir().path_join("applications/whey-to-a-million.desktop")


## O ícone feito antes de existir o instalador, e a cópia que ele abria. A partida é a mesma para as duas.
func _coisas_velhas() -> Array:
	if sistema != "linux" or not FileAccess.file_exists(_atalho_velho()):
		return []
	var solta := OS.get_data_dir().path_join("whey-to-a-million")
	var t := FileAccess.get_file_as_string(_atalho_velho())
	if t.contains("\"%s/WheyToAMillion.x86_64\"" % solta):
		return ["WheyToAMillion.x86_64", "WheyToAMillion.pck", "vaca.svg", "LEIA-ME.txt", "LICENCAS.txt"].map(func(f: String) -> String: return solta.path_join(f)) + [solta, _atalho_velho()]
	return [_atalho_velho()] if t.contains("\"%s\"" % ProjectSettings.globalize_path("user://lancador.x86_64")) else []      # outro atalho não é nosso


func _quer_sair() -> void:
	if ocupado:
		_diz("Espere terminar antes de desinstalar.")
	elif sistema == "windows" and _do_instalador():      # ele mesmo pergunta sobre a partida
		if OS.create_process(OS.get_executable_path().get_base_dir().path_join("Desinstalar.exe"), []) > 0:
			get_tree().quit()
	else:
		_tudo.button_pressed = false
		_certeza.visible = true


func _desinstalar() -> void:
	_certeza.visible = false
	ocupado = true
	_botao("Desinstalando...", false)
	# a lista é feita antes: depois que o pacote sai, a pasta em que este programa roda não existe mais e o Godot não abre outras
	var meu := ProjectSettings.globalize_path("user://")
	var lista := _coisas_velhas()
	for f: String in ["jogo", "logs", "shader_cache"]:
		lista.append_array(_dentro(meu.path_join(f)))
	for f: String in ["baixando.parte", "lancador.x86_64", "vaca.png", "lancador.pck", "lancador.pck.novo", "lancador.json"]:
		lista.append(meu.path_join(f))
	if _tudo.button_pressed:
		lista.append(meu.path_join("instalado.json"))
		lista.append(meu.path_join("conta.json"))
		if not eu.is_empty():
			await _mandar("/api/sair", {"acesso": eu.acesso})
		lista.append_array(_dentro(_dados_do_jogo()))
	lista.append(meu.trim_suffix("/"))      # só sai se ficou vazia
	var mao := DirAccess.open("user://")
	if _do_instalador():
		_diz("Digite a sua senha do computador na janela que abriu.")
		var h := Thread.new()
		h.start(func() -> int: return OS.execute("pkexec", ["/usr/bin/dpkg", "--remove", "whey-to-a-million"]))
		while h.is_alive():
			await get_tree().create_timer(0.1).timeout
		if h.wait_to_finish() != 0:
			ocupado = false
			_botao("Jogar" if _instalado() else "Tentar de novo")
			_repetir = not _instalado()
			_diz("Nada foi removido. Para desinstalar, é preciso digitar a senha do computador.")
			return
	_apagar(lista, mao)
	_quem.visible = false
	for b: Button in [_sair, _atalho, _site, _usar, _entrar]:
		b.visible = false
	_campo.visible = false
	_versao.text = ""
	_titulo.text = "Desinstalado"
	_lista.text = "O jogo saiu deste computador." + ("" if _tudo.button_pressed else "\nA sua partida e o cupom continuam guardados, para quando você instalar de novo.")
	_diz("")
	_botao("Fechar")
	_jogar.pressed.disconnect(_apertou)
	_jogar.pressed.connect(func() -> void: get_tree().quit())
	print("lancador: desinstalado")


## Tudo que há em uma pasta, com ela por último. Nunca segue um atalho para fora dela.
func _dentro(p: String) -> Array:
	var d := DirAccess.open(p)
	if not d:
		return []
	d.include_hidden = true
	var l := Array(d.get_files()).map(func(f: String) -> String: return p.path_join(f))
	for f in d.get_directories():
		if d.is_link(f):
			l.append(p.path_join(f))
		else:
			l.append_array(_dentro(p.path_join(f)))
	return l + [p]


func _apagar(lista: Array, mao: DirAccess) -> void:
	for p: String in lista:
		if mao.file_exists(p) or mao.dir_exists(p) or mao.is_link(p):
			mao.remove(p)


func _montar_certeza() -> void:
	_certeza = ColorRect.new()
	(_certeza as ColorRect).color = Color.WHITE
	_por(_certeza, 0, 0, 860, 500)
	var por := func(c: Control, x: float, y: float) -> void:
		c.reparent(_certeza, false)
		c.position = Vector2(x, y)
	por.call(_rotulo("Desinstalar o jogo?", 0, 0, 700, 34, _cartaz, COURO), 80, 96)
	var l := _rotulo("O jogo sai deste computador. A compra continua sua: com o mesmo cupom, você instala de novo quando quiser.", 0, 0, 700, 19, _texto, COURO)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	por.call(l, 80, 160)
	l.size = Vector2(700, 60)
	_tudo = CheckBox.new()
	_tudo.text = "Apagar também as partidas deste computador e o cupom guardado"
	_tudo.add_theme_font_override("font", _forte)
	_tudo.add_theme_font_size_override("font_size", 19)
	for e: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		_tudo.add_theme_color_override(e, COURO)
	_tudo.add_theme_constant_override("h_separation", 12)
	for e: String in ["unchecked", "checked"]:
		var i := Image.new()
		i.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="28" height="28"><rect x="2" y="2" width="24" height="24" rx="6" fill="#fff" stroke="#2a1c17" stroke-width="3"/>%s</svg>' % ('<path d="M8 14l4 5 8-10" fill="none" stroke="#b3382c" stroke-width="4"/>' if e == "checked" else ""))
		_tudo.add_theme_icon_override(e, ImageTexture.create_from_image(i))
	_por(_tudo, 0, 0, 640, 44)
	por.call(_tudo, 76, 240)
	var nao := _novo_botao("Voltar", 0, 0, 200, 56, 21, Color("dff0d3"), COURO)
	nao.pressed.connect(func() -> void: _certeza.visible = false)
	por.call(nao, 80, 330)
	var sim := _novo_botao("Desinstalar", 0, 0, 230, 56, 21, Color("b3382c"), Color.WHITE)
	sim.pressed.connect(_desinstalar)
	por.call(sim, 300, 330)
	_certeza.visible = false


# ------------------------------------------------------------------ conta

## Só quem entrou joga. O site pode desligar as contas, e aí vale só o cupom, como antes.
func _falta_conta() -> bool:
	return eu.is_empty() and novo.get("login", true) == true


## O nome de quem entrou por último já vem escrito na próxima vez. A senha, nunca.
func _lembrar() -> void:
	if str(eu.get("usuario", "")) != "" and tem.get("usuario", "") != eu.usuario:
		tem.usuario = str(eu.usuario)
		_gravar()


func _gravar_conta() -> void:
	var f := FileAccess.open(CONTA + ".novo", FileAccess.WRITE)
	if not f:
		return
	if sistema == "linux":      # só o dono do computador lê
		FileAccess.set_unix_permissions(CONTA + ".novo", 0x180)
	f.store_string(JSON.stringify(eu))
	f.close()
	DirAccess.rename_absolute(CONTA + ".novo", CONTA)


func _esquecer_conta() -> void:
	eu = {}
	DirAccess.remove_absolute(CONTA)


func _pintar_conta() -> void:
	_entrar.visible = not eu.is_empty()      # para entrar, serve o botão grande
	_quem.visible = not eu.is_empty()
	_quem.text = ("Conta: " + str(eu.get("usuario", ""))) if not eu.is_empty() else ""


func _apertou_conta() -> void:
	if ocupado or eu.is_empty():
		return
	ocupado = true
	_entrar.disabled = true
	await _mandar("/api/sair", {"acesso": eu.acesso})      # sem internet, o acesso some daqui e dá para desligar em Minha conta
	_entrar.disabled = false
	ocupado = false
	_esquecer_conta()
	procurar()


func _abrir_conta() -> void:
	_c_senha.text = ""
	_c_erro.text = _aviso
	if _c_usuario.text == "":
		_c_usuario.text = str(tem.get("usuario", ""))
	_conta.visible = true
	(_c_usuario if _c_usuario.text == "" else _c_senha).grab_focus()


func _conta_ir() -> void:
	if _c_ir.disabled:
		return
	var u := _c_usuario.text.strip_edges()
	if u == "" or _c_senha.text == "":
		_c_erro.text = "Digite o nome de usuário e a senha."
		return
	_c_ir.disabled = true
	_c_erro.text = "Um momento..."
	var r := await _mandar("/api/entrar", {"usuario": u, "senha": _c_senha.text, "computador": _nome_do_computador()})
	_c_ir.disabled = false
	_c_senha.text = ""
	if r.codigo == 200 and str(r.dados.get("acesso", "")).length() == 64:
		eu = {"acesso": r.dados.acesso, "usuario": str(r.dados.get("usuario", ""))}
		_gravar_conta()
		_lembrar()
		_conta.visible = false
		_recusa = ""
		_c_erro.text = ""
		procurar()
		return
	_c_erro.text = str(r.dados.get("erro", "O site não respondeu agora. Tente de novo."))
	_c_senha.grab_focus()


## Para a pessoa reconhecer em Minha conta.
func _nome_do_computador() -> String:
	var n := OS.get_environment("COMPUTERNAME") if sistema == "windows" else FileAccess.get_file_as_string("/etc/hostname").strip_edges() if FileAccess.file_exists("/etc/hostname") else ""
	return n if n != "" else "Computador " + sistema.capitalize()


func _montar_conta() -> void:
	_conta = ColorRect.new()
	(_conta as ColorRect).color = Color.WHITE
	_por(_conta, 0, 0, 860, 500)
	var por := func(c: Control, x: float, y: float) -> void:
		c.reparent(_conta, false)
		c.position = Vector2(x, y)
	por.call(_rotulo("Entrar na sua conta", 0, 0, 700, 34, _cartaz, COURO), 80, 70)
	var l := _rotulo("Para jogar, use o usuário e a senha que você criou no site.", 0, 0, 700, 19, _texto, COURO)
	por.call(l, 80, 126)
	_c_usuario = _novo_campo("nome de usuário", 20)
	_por(_c_usuario, 0, 0, 440, 52)
	por.call(_c_usuario, 80, 176)
	_c_senha = _novo_campo("senha", 100)
	_c_senha.secret = true
	_por(_c_senha, 0, 0, 440, 52)
	por.call(_c_senha, 80, 242)
	_c_usuario.text_submitted.connect(func(_t: String) -> void: _c_senha.grab_focus())
	_c_senha.text_submitted.connect(func(_t: String) -> void: _conta_ir())
	_c_ir = _novo_botao("Entrar", 0, 0, 220, 52, 21, PASTO, Color.WHITE)
	_c_ir.pressed.connect(_conta_ir)
	por.call(_c_ir, 536, 242)
	_c_erro = _rotulo("", 0, 0, 700, 17, _forte, Color("b3382c"))
	_c_erro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	por.call(_c_erro, 80, 308)
	_c_erro.size = Vector2(700, 50)
	var criar := _novo_botao("Criar conta no site", 0, 0, 240, 48, 18, BRINCO, COURO)
	criar.pressed.connect(func() -> void: OS.shell_open(str(tem.site) + "/criar-conta"))
	por.call(criar, 80, 380)
	var esqueci := _novo_botao("Esqueci a senha", 0, 0, 210, 48, 18, Color("dff0d3"), COURO)
	esqueci.pressed.connect(func() -> void: OS.shell_open(str(tem.site) + "/entrar/senha"))
	por.call(esqueci, 336, 380)
	_c_volta = _novo_botao("Voltar", 0, 0, 210, 48, 18, Color("dff0d3"), COURO)
	_c_volta.pressed.connect(func() -> void:
		_conta.visible = false)
	por.call(_c_volta, 562, 380)
	_conta.visible = false


# ------------------------------------------------------------------ tela

func _montar() -> void:
	var vaca := TextureRect.new()
	vaca.texture = load("res://vaca.svg")
	vaca.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_por(vaca, 44, 38, 132, 132)
	_rotulo("Whey to a\nMillion", 200, 40, 340, 40, _cartaz, COURO).add_theme_constant_override("line_spacing", -22)
	_versao = _rotulo("beta", 0, 0, 0, 20, _cartaz, COURO)
	_versao.position = Vector2(203, 134)
	_titulo = _rotulo("", 44, 206, 440, 22, _cartaz, COURO)
	_lista = _rotulo("", 44, 242, 440, 17, _texto, COURO)
	_lista.size.y = 118
	_lista.clip_text = false
	_lista.max_lines_visible = 5
	_lista.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_estado = _rotulo("", 44, 386, 470, 16, _texto, CINZA)
	_estado.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_estado.size.y = 46
	_barra = ProgressBar.new()
	_barra.show_percentage = false
	_barra.visible = false
	_barra.add_theme_stylebox_override("background", _caixa(Color("dff0d3"), 8))
	_barra.add_theme_stylebox_override("fill", _caixa(Color("2f86c9"), 8))
	_por(_barra, 44, 442, 470, 16)
	_campo = _novo_campo("ABCD-2345-EFGH-6789", 40)
	_campo.text_submitted.connect(func(_t: String) -> void: _usou_cupom())
	_por(_campo, 44, 430, 330, 46)
	_usar = _novo_botao("Usar cupom", 384, 430, 140, 46, 17, PASTO, Color.WHITE)
	_usar.pressed.connect(_usou_cupom)
	_pedir_cupom(false)
	_jogar = _novo_botao("Jogar", 566, 398, 250, 64, 26, PASTO, Color.WHITE)
	_jogar.pressed.connect(_apertou)
	_site = _novo_botao("Abrir o site", 566, 36, 250, 42, 17, BRINCO, COURO)
	_site.disabled = true
	_site.pressed.connect(func() -> void: OS.shell_open(str(tem.site)))
	_atalho = _novo_botao("Criar atalho", 566, 90, 250, 42, 17, Color("dff0d3"), COURO)
	_atalho.visible = sistema == "linux" and not _do_instalador()
	_atalho.pressed.connect(_criar_atalho)
	_sair = _novo_botao("Desinstalar", 566, 144 if _atalho.visible else 90, 250, 42, 17, Color("dff0d3"), COURO)
	_sair.visible = _do_instalador() or _instalado()
	_sair.pressed.connect(_quer_sair)
	_entrar = _novo_botao("Sair da conta", 566, _sair.position.y + 54, 250, 42, 17, Color("dff0d3"), COURO)
	_entrar.pressed.connect(_apertou_conta)
	_quem = _rotulo("", 44, 178, 470, 15, _texto, CINZA)
	_quem.size.x = 470
	_quem.clip_text = true
	_quem.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_montar_conta()
	_montar_certeza()
	_pintar_conta()


## O campo do cupom fica no lugar da barra, só quando faz falta.
func _pedir_cupom(sim: bool) -> void:
	_campo.visible = sim
	_usar.visible = sim


func _usou_cupom() -> void:
	var limpa := ""
	for c in _campo.text.to_upper():
		if c in "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789":
			limpa += c
	if limpa.length() != 16:
		_diz("O cupom tem 16 letras e números, como ABCD-2345-EFGH-6789.")
		return
	tem.chave = limpa
	_recusa = ""
	_gravar()
	_pedir_cupom(false)
	procurar()


func _noticias() -> void:
	var n: Variant = novo.get("novidades")
	if n is Array and not n.is_empty() and n[0] is Dictionary:
		_titulo.text = "O que mudou na " + str(n[0].get("versao", ""))
		var l := []
		for i: Variant in n[0].get("itens", []):
			l.append("• " + str(i))
		_lista.text = "\n".join(l)


## As manchas da vaca no canto da janela.
func _draw() -> void:
	_mancha([Vector2(700, 190), Vector2(770, 165), Vector2(880, 175), Vector2(880, 350), Vector2(800, 345), Vector2(745, 300), Vector2(690, 270)])
	_mancha([Vector2(585, 268), Vector2(640, 262), Vector2(662, 300), Vector2(640, 345), Vector2(590, 338), Vector2(566, 305)])


func _mancha(p: Array) -> void:
	var c := Curve2D.new()
	for i in p.size():
		var t: Vector2 = (p[(i + 1) % p.size()] - p[i - 1]) / 6.0
		c.add_point(p[i], -t, t)
	c.add_point(p[0], -(p[1] - p[-1]) / 6.0)
	draw_colored_polygon(c.tessellate(), COURO)


func _por(c: Control, x: float, y: float, l: float, a: float) -> void:
	add_child(c)
	c.position = Vector2(x, y)
	c.size = Vector2(l, a)


func _rotulo(t: String, x: float, y: float, l: float, tam: int, fonte: Font, cor: Color) -> Label:
	var r := Label.new()
	r.text = t
	r.add_theme_font_override("font", fonte)
	r.add_theme_font_size_override("font_size", tam)
	r.add_theme_color_override("font_color", cor)
	_por(r, x, y, l, 0)
	return r


func _caixa(cor: Color, raio: int, pe := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = cor
	s.set_corner_radius_all(raio)
	s.border_color = cor.darkened(0.3)
	s.border_width_bottom = pe
	return s


func _novo_botao(t: String, x: float, y: float, l: float, a: float, tam: int, cor: Color, letra: Color) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_override("font", _forte)
	b.add_theme_font_size_override("font_size", tam)
	for e: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(e, letra)
	b.add_theme_color_override("font_disabled_color", Color(letra, 0.75))
	b.add_theme_stylebox_override("normal", _caixa(cor, 12, 5))
	b.add_theme_stylebox_override("hover", _caixa(cor.lightened(0.1), 12, 5))
	b.add_theme_stylebox_override("pressed", _caixa(cor.darkened(0.1), 12, 1))
	b.add_theme_stylebox_override("disabled", _caixa(cor.lerp(Color.GRAY, 0.35), 12, 5))
	var foco := _caixa(Color.TRANSPARENT, 14)
	foco.set_border_width_all(3)
	foco.border_color = Color("2f86c9")
	foco.set_expand_margin_all(4)
	b.add_theme_stylebox_override("focus", foco)
	_por(b, x, y, l, a)
	return b


func _novo_campo(exemplo: String, letras: int) -> LineEdit:
	var l := LineEdit.new()
	l.placeholder_text = exemplo
	l.max_length = letras
	l.add_theme_font_override("font", _forte)
	l.add_theme_font_size_override("font_size", 18)
	for e: String in ["font_color", "caret_color"]:
		l.add_theme_color_override(e, COURO)
	l.add_theme_color_override("font_placeholder_color", Color(CINZA, 0.7))
	for e: String in ["normal", "focus"]:
		var c := _caixa(Color.WHITE, 10)
		c.set_border_width_all(3)
		c.border_color = Color("2f86c9") if e == "focus" else COURO
		c.content_margin_left = 12
		l.add_theme_stylebox_override(e, c)
	return l


func _botao(t: String, pode := true) -> void:
	_jogar.text = t
	_jogar.disabled = not pode
	if pode:
		_jogar.grab_focus()


func _diz(t: String) -> void:
	_estado.text = t
