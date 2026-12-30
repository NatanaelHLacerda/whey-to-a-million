extends "res://tela.gd"
## O lançador: procura a versão nova no site, baixa, confere e abre o jogo. A tela é montada em tela.gd.
## O servidor do jogo diz onde fica o site; assim o site pode mudar de endereço sem trocar o lançador.
## Só joga quem entrou na conta, com usuário e senha. O cupom só é pedido se a conta ainda não tem o jogo. Com versão nova no site, a antiga não abre.
## Só um lançador fica aberto: o segundo avisa o primeiro, que vem para a frente, e fecha.
## Depois de --, aceita --jogar e --reparar, que o atalho usa. Para testar neste computador: --site=http://127.0.0.1:8080 [--servidor=http://127.0.0.1:8412]

const SERVIDOR := "https://1uu57oqzr8.execute-api.sa-east-1.amazonaws.com"
const FICHA := "user://instalado.json"
const CONTA := "user://conta.json"      # o acesso deste computador. O jogo também lê daqui
const AJUSTES := "user://ajustes.json"
const PEDACO := "user://baixando-%s.parte"      # o que já chegou de cada arquivo. Continua daí se a internet cair ou a pessoa pausar
const CASCA := "user://lancador.pck"       # o lançador mais novo que o instalado. Quem o abre é inicio.gd
const CASCA_FICHA := "user://lancador.json"
const TROQUEI := "--troquei"      # acabou de se atualizar: não tenta outra vez agora
const SEM_CUPOM := "cupom"
const SEM_CONTA := "conta"
const PAUSA := "pausa"
const VENCEU := "venceu"      # o endereço do arquivo só vale 5 minutos
const PARADO := 30.0       # segundos sem chegar nada: a conexão caiu
const TENTATIVAS := 4      # seguidas, sem chegar nada novo
const ABRINDO := 5.0       # segundos que o jogo precisa ficar aberto para o lançador fechar
const FOLGA := 30e6        # espaço que sobra no disco depois de instalar
const VERDE := Color("2fa84f")

var tem := {}              # o que está instalado: versao, motor, jogo (as somas), o último site, quem entrou por último e o cupom, com o nome antigo: chave
var novo := {}             # o que o site oferece
var eu := {}               # a conta: acesso e usuario. A senha nunca é guardada
var ajustes := {}
var sistema := "windows" if OS.get_name() == "Windows" else "linux"
var ocupado := false
var _repetir := false       # o botão grande tenta atualizar de novo
var _aviso := ""            # por que a conta saiu sozinha
var _recusa := ""           # o que o site disse do último cupom
var _args := OS.get_cmdline_user_args()
var _quer_jogar := "--jogar" in _args      # abre o jogo assim que estiver pronto
var _reparando := false
var _consertou := 0         # quantos arquivos o reparo trocou
var _parar := false         # a pessoa apertou Pausar ou fechou a janela
var _no_ar := false         # o servidor respondeu na última vez
var _enderecos := {}        # arquivo: [endereço, até quando vale]
var _porta := TCPServer.new()
var _visitas: Array[StreamPeerTCP] = []      # outros lançadores que acabaram de abrir


func _ready() -> void:
	if not await _sou_o_unico():
		print("lancador: já havia um aberto")
		_abriu_direito()
		get_tree().quit()
		return
	get_tree().auto_accept_quit = false
	DirAccess.make_dir_recursive_absolute("user://jogo")
	_montar()
	_arrumar_janela()
	_ligar_botoes()
	ajustes = _ler(AJUSTES)
	_fechar_ao_jogar.set_pressed_no_signal(ajustes.get("fechar", true) == true)
	tem = _ler(FICHA)
	_ler_conta()
	_pintar_conta()
	_pintar_ajustes()
	ocupado = true
	_botao("Procurando...", false)
	_diz("Procurando versão nova...")
	await get_tree().process_frame
	await get_tree().process_frame
	if _instalado():
		await _em_fundo(_somar_tudo)
	else:
		tem = _sem_jogo()
	if str(tem.get("chave", "")) == "":
		tem.chave = _cupom_do_jogo()
	_lembrar()
	_abriu_direito()
	ocupado = false
	if "--reparar" in _args:
		reparar()
	else:
		procurar()
	_vigiar()


## Sem isto, inicio.gd acha que este lançador não abre e volta para o instalado.
func _abriu_direito() -> void:
	var casca := _ler(CASCA_FICHA)
	if int(casca.get("tentou", 0)) > 0:
		casca.tentou = 0
		_escrever(CASCA_FICHA, casca)


func _ligar_botoes() -> void:
	_jogar.pressed.connect(_apertou)
	_pausar.pressed.connect(func() -> void: _parar = true)
	_campo.text_submitted.connect(func(_t: String) -> void: _usou_cupom())
	_usar.pressed.connect(_usou_cupom)
	_tudo_no_site.pressed.connect(func() -> void: _abrir_no_site("/novidades"))
	_quem.pressed.connect(func() -> void:
		if eu.is_empty():
			_abrir_conta()
		else:
			_mostrar(_menu, true)
			_minha.grab_focus())
	_engrenagem.pressed.connect(func() -> void:
		_pintar_ajustes()
		_mostrar(_ajustes, true)
		_reparar_b.grab_focus())
	_minha.pressed.connect(func() -> void:
		_mostrar(_menu, false)
		_abrir_no_site("/conta"))
	_sair_conta.pressed.connect(_sair_da_conta)
	_c_usuario.text_submitted.connect(func(_t: String) -> void: _c_senha.grab_focus())
	_c_senha.text_submitted.connect(func(_t: String) -> void: _conta_ir())
	_c_ir.pressed.connect(_conta_ir)
	_c_criar.pressed.connect(func() -> void: _abrir_no_site("/criar-conta"))
	_c_esqueci.pressed.connect(func() -> void: _abrir_no_site("/entrar/senha"))
	_c_volta.pressed.connect(func() -> void: _mostrar(_conta, false))
	_reparar_b.pressed.connect(reparar)
	_fechar_ao_jogar.toggled.connect(func(sim: bool) -> void:
		ajustes.fechar = sim
		_escrever(AJUSTES, ajustes))
	_pasta.pressed.connect(func() -> void: OS.shell_open(ProjectSettings.globalize_path("user://jogo")))
	_copiar.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(_resumo())
		_copiar.text = "Copiado")
	_ajuda.pressed.connect(func() -> void: _abrir_no_site("/ajuda"))
	_atalho.pressed.connect(_criar_atalho)
	_sair.pressed.connect(_quer_desinstalar)
	_sim.pressed.connect(_desinstalar)


func _abrir_no_site(pagina: String) -> void:
	if str(tem.get("site", "")) != "":
		OS.shell_open(str(tem.site) + pagina)


## Fechar a janela no meio do download guarda o que já chegou.
func _notification(o_que: int) -> void:
	if o_que == NOTIFICATION_WM_CLOSE_REQUEST:
		_parar = true
		await get_tree().create_timer(0.3 if _linha_barra and _linha_barra.visible else 0.0).timeout
		get_tree().quit()


## Contas e arquivos grandes não travam a janela.
func _em_fundo(f: Callable) -> Variant:
	var h := Thread.new()
	h.start(f)
	while h.is_alive():
		await get_tree().process_frame
	return h.wait_to_finish()


# ------------------------------------------------------------------ um lançador só

## Cada pessoa do computador tem a sua porta. Só este computador consegue falar com ela.
func _minha_porta() -> int:
	return 47000 + absi(OS.get_user_data_dir().hash()) % 2000


func _sou_o_unico() -> bool:
	for i in 2:
		if _porta.listen(_minha_porta(), "127.0.0.1") == OK:
			return true
		var c := StreamPeerTCP.new()
		c.connect_to_host("127.0.0.1", _minha_porta())
		var ate := Time.get_ticks_msec() + 1500
		var falei := false
		while Time.get_ticks_msec() < ate:
			c.poll()
			if c.get_status() == StreamPeerTCP.STATUS_CONNECTED:
				if not falei:
					falei = true
					c.put_data((_senha_da_porta() + "|" + " ".join(_args) + "\n").to_utf8_buffer())
				elif c.get_available_bytes() >= 2:
					return c.get_string(2) != "ok"
			elif c.get_status() != StreamPeerTCP.STATUS_CONNECTING:
				break
			await get_tree().process_frame
	return true      # a porta é de outro programa: melhor abrir dois do que nenhum


func _senha_da_porta() -> String:
	return "whey " + OS.get_user_data_dir().sha256_text().left(16)


func _process(delta: float) -> void:
	while _porta.is_connection_available():
		_visitas.append(_porta.take_connection())
	for c: StreamPeerTCP in _visitas.duplicate():
		c.poll()
		if c.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_visitas.erase(c)
		elif c.get_available_bytes() > 0:
			var t := c.get_utf8_string(mini(c.get_available_bytes(), 2000))
			if t.begins_with(_senha_da_porta() + "|"):
				c.put_data("ok".to_utf8_buffer())
				_vir_para_a_frente(t)
			else:
				_visitas.erase(c)
	if _leite and _linha_barra.visible and not _parar:
		_onda += delta * 1.6
		_leite.queue_redraw()


## Alguém clicou no ícone de novo, ou o jogo chamou o lançador.
func _vir_para_a_frente(pedido: String) -> void:
	print("lancador: chamado de novo")
	if DisplayServer.get_name() != "headless":
		var w := get_window()
		if w.mode == Window.MODE_MINIMIZED:
			w.mode = Window.MODE_WINDOWED
		w.move_to_foreground()
		w.request_attention()
	_quer_jogar = _quer_jogar or "--jogar" in pedido
	if not ocupado:
		if "--reparar" in pedido:
			reparar()
		elif not _aberta() or _aberta() == _conta:
			_ler_conta()      # o jogo pode ter saído da conta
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


func _somar_tudo() -> void:
	_somar("motor", _exe())
	_somar("jogo", _pck())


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
	_repetir = false
	_parar = false
	_botao("Procurando..." if not _reparando else "Reparando...", false)
	_diz("Procurando versão nova...")
	_aviso = ""
	var erro := await _atualizar()
	ocupado = false
	_linha_barra.visible = false
	_leite.queue_redraw()
	_linha_cupom.visible = erro == SEM_CUPOM
	_pintar_conta()
	_pintar_ajustes()
	var versao := ("Versão %s" % tem.versao) if _instalado() else ""
	if erro == SEM_CONTA:
		_diz(_aviso + "Entre na sua conta para jogar.", versao)
		_botao("Entrar")
		_abrir_conta()
	elif erro == "":
		if _do_instalador():
			_apagar(_coisas_velhas(), DirAccess.open("user://"))
		_apagar(_pedacos(), DirAccess.open("user://"))
		_diz(_aviso + ("Tudo pronto para jogar." if not _reparando else "Os arquivos estão certos." if _consertou == 0 else "Pronto: 1 arquivo foi consertado." if _consertou == 1 else "Pronto: %d arquivos foram consertados." % _consertou), versao + ", a mais nova")
		_botao("Jogar")
	elif erro == PAUSA:
		_diz("Download pausado.", "O que já chegou está guardado.")
		_botao("Continuar")
		_repetir = true
	elif _falta_conta():      # sem internet, não dá para conferir a senha
		_diz(erro, "Para jogar, é preciso entrar na conta.")
		_botao("Tentar de novo")
		_repetir = true
	elif _instalado() and not novo.has("versao"):      # sem internet ou com o site fora do ar
		_diz(erro, "Dá para jogar a versão %s, que você já tem." % tem.versao)
		_botao("Jogar")
	elif erro == SEM_CUPOM:
		_diz(_recusa if _recusa != "" else "Saiu a versão %s. Cole o seu cupom para atualizar." % novo.versao if _instalado() else ("" if eu.is_empty() else "A sua conta ainda não tem o jogo. ") + "Cole o cupom que apareceu no site quando você comprou, ou que você ganhou.")
		_botao("Jogar", false)
		if not _aberta():
			_campo.grab_focus()
	else:
		_diz(erro, versao)
		_botao("Tentar de novo")
		_repetir = true
	_reparando = false
	print("lancador: ", (_estado.text + " " + _detalhe.text).strip_edges())
	if _quer_jogar and erro == "":
		_quer_jogar = false
		_apertou()


## Confere os arquivos de verdade, um por um. O que não bate com o do site é baixado de novo.
func reparar() -> void:
	if ocupado:
		return
	_mostrar(_ajustes, false)
	_reparando = true
	_consertou = 0
	if _instalado():
		ocupado = true
		_linha_cupom.visible = false
		_botao("Reparando...", false)
		_diz("Conferindo os arquivos do jogo...")
		for q: String in ["motor", "jogo"]:
			tem.erase("hora_" + q)
		await _em_fundo(_somar_tudo)
		_gravar()
		ocupado = false
	procurar()


## Com o lançador parado, olha de vez em quando se o servidor voltou ou se saiu versão nova.
func _vigiar() -> void:
	while true:
		await get_tree().create_timer(300.0 if _no_ar and novo.has("versao") else 25.0).timeout
		if ocupado or _aberta() or _linha_cupom.visible:
			continue
		var site := await _achar_site()
		var d := await _perguntar(site + "/versao.json") if site != "" else {}
		if d.has("versao") and not novo.has("versao") and not ocupado and not _aberta():
			procurar()
			continue
		if not ocupado and _instalado() and d.has("versao") and d.versao != tem.get("versao") and not _repetir:
			_diz("Saiu a versão %s." % d.versao, "Você tem a %s." % tem.versao)
			_botao("Atualizar")
			_repetir = true


## Devolve o que deu errado, ou nada.
func _atualizar() -> String:
	var site := await _achar_site()
	if site == "":
		novo = {}
		return "Não consegui falar com o servidor. Confira a internet."
	tem.site = site
	novo = await _perguntar(site + "/versao.json")
	if not (novo.get("jogo") is Dictionary and novo.get("motor") is Dictionary and novo.motor.get(sistema) is Dictionary):
		return "O site não respondeu agora." if novo.is_empty() else "A versão nova ainda está sendo preparada."
	if novo.get("novidades") is Array:
		_mostrar_noticias(novo.novidades)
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
	if tem.get("motor") != motor.sha256 or not FileAccess.file_exists(_exe()):
		falta.append(["motor", motor])
	if tem.get("jogo") != jogo.sha256 or not FileAccess.file_exists(_pck()):
		falta.append(["jogo", jogo])
	if falta and str(tem.get("chave", "")) == "" and eu.is_empty():
		return SEM_CUPOM
	var total := 0.0
	var espaco := 0.0
	for f: Array in falta:
		var x: Dictionary = f[1]
		total += _peso(x)
		espaco += float(x.tamanho) + (_peso(x) if str(x.arquivo).ends_with(".gz") else 0.0) - _ja_chegou(x)
	var livre := float(DirAccess.open("user://").get_space_left())
	if falta and livre < espaco + FOLGA:
		return "Falta espaço no disco. Libere mais %d MB e tente de novo." % ceili((espaco + FOLGA - livre) / 1e6)
	var feito := 0.0
	for f: Array in falta:
		var x: Dictionary = f[1]
		var erro := VENCEU
		for i in 3:
			var r := await _pedir_arquivo(site, str(x.arquivo))
			erro = r.erro if r.erro != "" else await _baixar(r.url, x, feito, total)
			if erro != VENCEU:
				break
			_enderecos.erase(str(x.arquivo))
		if erro == VENCEU:
			return "O site não entregou o arquivo agora. Tente mais tarde."
		if erro == "":
			_pausar.disabled = true
			_diz("Conferindo e instalando...")
			erro = await _em_fundo(_guardar.bind(x, _exe() if f[0] == "motor" else _pck()))
			_pausar.disabled = false
		if erro != "":
			return erro
		feito += _peso(x)
		_consertou += 1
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
	_linha_barra.visible = false
	if erro != "":
		print("lancador: não troquei: ", erro)
		return false
	_escrever(CASCA_FICHA, {"versao": v, "sha256": str(x.sha256), "tentou": 0})
	_porta.stop()      # o que vai abrir agora é que fica com ela
	if OS.create_process(OS.get_executable_path(), PackedStringArray(["--"]) + _args + PackedStringArray([TROQUEI])) <= 0:
		_porta.listen(_minha_porta(), "127.0.0.1")
		return false      # fica para a próxima vez que a pessoa abrir
	get_tree().quit()
	return true


## O site só dá o endereço do arquivo a quem entrou em uma conta com o jogo ou tem um cupom que vale agora.
func _pedir_arquivo(site: String, arquivo: String) -> Dictionary:
	if _enderecos.has(arquivo) and Time.get_ticks_msec() < _enderecos[arquivo][1]:      # pausar e continuar não gasta outro download da conta
		return {"erro": "", "url": _enderecos[arquivo][0]}
	var c := {"chave": str(tem.get("chave", "")), "arquivo": arquivo, "semente": _semente()}
	if not eu.is_empty():
		c.acesso = eu.acesso
	var r := await _mandar("/api/baixar", c, site)
	var d: Dictionary = r.dados
	if r.codigo == 200 and str(d.get("url", "")).begins_with("http"):
		_enderecos[arquivo] = [str(d.url), Time.get_ticks_msec() + 280_000]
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


## Também diz se o servidor do jogo está no ar.
func _achar_site() -> String:
	var servidor := SERVIDOR
	var teste := ""
	for a in _args:
		if a.begins_with("--servidor=http://127.0.0.1:"):
			servidor = a.trim_prefix("--servidor=")
		elif a.begins_with("--site=http://127.0.0.1:"):
			teste = a.trim_prefix("--site=")
	var r := await _perguntar(teste + "/versao.json" if teste != "" and servidor == SERVIDOR else servidor + "/site")
	_no_ar = not r.is_empty()
	var s := teste if teste != "" else str(r.get("site", ""))
	if teste == "" and not s.begins_with("https://"):
		s = str(tem.get("site", ""))
	if _no_ar:
		_mostrar_situacao("Servidor no ar", VERDE)
	else:      # o site responde e o servidor não: o problema não é a internet da pessoa
		var internet := s != "" and not (await _perguntar(s + "/versao.json")).is_empty()
		_mostrar_situacao("Servidor fora do ar" if internet else "Sem conexão", TELHA)
	return s.trim_suffix("/")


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


func _peso(x: Dictionary) -> float:
	return float(x.get("baixar", x.tamanho))


func _pedaco(x: Dictionary) -> String:
	return PEDACO % str(x.sha256).left(16)


func _ja_chegou(x: Dictionary) -> float:
	return float(FileAccess.get_size(_pedaco(x))) if FileAccess.file_exists(_pedaco(x)) else 0.0


## Os pedaços de downloads, que só servem até o jogo ficar pronto.
func _pedacos() -> Array:
	return Array(DirAccess.get_files_at("user://")).filter(func(f: String) -> bool: return f.begins_with("baixando")).map(func(f: String) -> String: return "user://" + f)


## Baixa o que falta do arquivo. Se a conexão cai, tenta de novo de onde parou, esperando cada vez um pouco mais.
func _baixar(url: String, x: Dictionary, feito: float, total: float, dizendo := "") -> String:
	_linha_barra.visible = true
	_pausar.visible = dizendo == ""
	_botao("Reparando..." if _reparando else "Atualizando..." if _instalado() else "Instalando...", false)
	var falhas := 0
	while _ja_chegou(x) < _peso(x):
		var antes := _ja_chegou(x)
		var erro := await _baixar_uma_vez(url, x, feito, total, dizendo)
		if erro in [PAUSA, VENCEU] or erro.begins_with("Falta"):
			return erro
		if _ja_chegou(x) >= _peso(x):
			break
		falhas = falhas + 1 if _ja_chegou(x) <= antes else 1
		if falhas >= TENTATIVAS:
			return erro if erro != "" else "O download parou no meio."
		_diz("A conexão caiu. Tentando de novo...", "O que já chegou está guardado.")
		var ate := Time.get_ticks_msec() + 1000 * (1 << falhas)
		while Time.get_ticks_msec() < ate:
			if _parar:
				return PAUSA
			await get_tree().create_timer(0.1).timeout
	return ""


func _baixar_uma_vez(url: String, x: Dictionary, feito: float, total: float, dizendo: String) -> String:
	var c := {"veio": 0, "de": 0, "erro": "", "pare": false}      # a conversa com quem baixa: ele escreve, a janela lê
	var h := Thread.new()
	h.start(_puxar.bind(url, _pedaco(x), int(_ja_chegou(x)), int(_peso(x)), c))
	var antes := 0
	var quieto := 0.0
	var t := Time.get_ticks_msec()
	var medidas := [[t, 0]]      # hora e quanto já veio, dos últimos segundos
	while h.is_alive() and not _parar and quieto < PARADO:
		await get_tree().create_timer(0.1).timeout
		var agora: int = c.veio
		var ja := Time.get_ticks_msec()
		quieto = quieto + (ja - t) / 1000.0 if agora == antes else 0.0
		t = ja
		antes = agora
		medidas.append([t, agora])
		while medidas.size() > 2 and t - medidas[0][0] > 4000:
			medidas.pop_front()
		var chegou: float = feito + c.de + agora
		var ritmo: float = (agora - medidas[0][1]) * 1000.0 / maxf(t - medidas[0][0], 1.0)
		_barra.value = 100.0 * chegou / maxf(total, 1.0)
		_diz((dizendo if dizendo != "" else "Reparando o jogo" if _reparando else "Baixando a versão %s" % novo.versao) + ": %d%%" % int(_barra.value), _andamento(chegou, total, ritmo, t - medidas[0][0] > 1500))
	c.pare = true
	while h.is_alive():
		await get_tree().process_frame
	h.wait_to_finish()
	return PAUSA if _parar else c.erro


## Roda fora da janela. Grava direto no fim do pedaço: o que chegou fica, mesmo se a luz acabar.
func _puxar(url: String, pedaco: String, tinha: int, peso: int, c: Dictionary) -> void:
	c.de = tinha
	c.erro = "O download parou no meio."
	var forma := RegEx.create_from_string("^(https?)://([^/:]+)(?::([0-9]+))?(/.*)?$")
	for salto in 5:
		var u := forma.search(url)
		if not u:
			return
		var h := HTTPClient.new()
		h.read_chunk_size = 1 << 18
		var tls := TLSOptions.client() if u.get_string(1) == "https" else null
		if h.connect_to_host(u.get_string(2), int(u.get_string(3)) if u.get_string(3) != "" else -1, tls) != OK:
			return
		if not _esperar_passar(h, [HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING], c) or h.get_status() != HTTPClient.STATUS_CONNECTED:
			return
		h.request(HTTPClient.METHOD_GET, u.get_string(4) if u.get_string(4) != "" else "/", ["Range: bytes=%d-" % tinha] if tinha > 0 else [])
		if not _esperar_passar(h, [HTTPClient.STATUS_REQUESTING], c) or not h.has_response():
			return
		var codigo := h.get_response_code()
		if codigo in [301, 302, 303, 307, 308]:
			var para := ""
			for l in h.get_response_headers():
				if l.to_lower().begins_with("location:"):
					para = l.substr(9).strip_edges()
			url = para if para.begins_with("http") else url.left(url.length() - u.get_string(4).length()) + para
			continue
		if codigo == 200:      # sem retomada, o site manda tudo de novo
			tinha = 0
			c.de = 0
		if not codigo in [200, 206] or h.get_response_body_length() != peso - tinha:
			c.erro = VENCEU if codigo == 403 else "O site não entregou o arquivo agora. Tente mais tarde."
			return
		var f := FileAccess.open(pedaco, FileAccess.READ_WRITE if tinha > 0 else FileAccess.WRITE)
		if not f:
			c.erro = "Não consegui gravar no disco."
			return
		f.seek_end()
		while c.veio < peso - tinha and not c.pare:
			h.poll()
			var b := h.read_response_body_chunk() if h.get_status() == HTTPClient.STATUS_BODY else PackedByteArray()
			if b.is_empty():
				if h.get_status() != HTTPClient.STATUS_BODY:
					return
				OS.delay_msec(4)
			elif not f.store_buffer(b):
				c.erro = "Falta espaço no disco para instalar."
				return
			else:
				c.veio += b.size()
		if c.veio == peso - tinha:
			c.erro = ""
		return


func _esperar_passar(h: HTTPClient, fases: Array, c: Dictionary) -> bool:
	while h.get_status() in fases:
		if c.pare:
			return false
		h.poll()
		OS.delay_msec(4)
	return true


func _andamento(chegou: float, total: float, ritmo: float, sabe: bool) -> String:
	var s := "%.0f de %.0f MB" % [chegou / 1e6, total / 1e6]
	if not sabe or ritmo < 1000.0:
		return s
	s += ", " + (("%.1f MB" % (ritmo / 1e6)).replace(".", ",") if ritmo >= 1e6 else "%.0f KB" % (ritmo / 1e3)) + " por segundo"
	var falta := (total - chegou) / ritmo
	var n := ceili(falta) if falta < 60.0 else roundi(falta / 60.0)
	return s + (", falta" if n == 1 else ", faltam") + " %d %s" % [n, ("segundo" if falta < 60.0 else "minuto") + ("" if n == 1 else "s")]


## Confere se o arquivo é exatamente o publicado e só então troca o antigo. Roda fora da janela, por isso não mexe nela.
func _guardar(x: Dictionary, destino: String) -> String:
	var fresco := destino + ".novo"
	var parte := _pedaco(x)
	if str(x.arquivo).ends_with(".gz"):
		var b := FileAccess.get_file_as_bytes(parte).decompress(int(x.tamanho), FileAccess.COMPRESSION_GZIP)
		DirAccess.remove_absolute(parte)
		var f := FileAccess.open(fresco, FileAccess.WRITE)
		if not f or not f.store_buffer(b):
			return "Falta espaço no disco para instalar."
		f.close()
	elif DirAccess.rename_absolute(parte, fresco) != OK:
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
	if ocupado:
		return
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
			if ajustes.get("fechar", true) == true:
				get_tree().quit()
			else:
				_esperar_o_jogo(pid)
			return
		for q: String in ["motor", "jogo"]:      # soma de novo: o que estiver estragado é baixado na próxima tentativa
			tem.erase("hora_" + q)
		await _em_fundo(_somar_tudo)
		_gravar()
		_repetir = true
		_diz("O jogo não abriu, ou fechou logo depois de abrir.", "Clique para conferir os arquivos e tentar de novo.")
		_botao("Tentar de novo")
		print("lancador: ", _estado.text)
	else:
		tem = _sem_jogo()      # some a ficha para baixar tudo de novo
		_gravar()
		_diz("O jogo não abriu.", "Clique para instalar de novo.")
		_botao("Instalar de novo")


## Para quem prefere o lançador aberto: ele espera minimizado e volta quando o jogo fecha.
func _esperar_o_jogo(pid: int) -> void:
	ocupado = true
	_botao("Jogando", false)
	_diz("O jogo está aberto.", "Versão %s" % tem.versao)
	if DisplayServer.get_name() != "headless":
		get_window().mode = Window.MODE_MINIMIZED
	while OS.is_process_running(pid):
		await get_tree().create_timer(1.0).timeout
	ocupado = false
	if DisplayServer.get_name() != "headless" and get_window().mode == Window.MODE_MINIMIZED:
		get_window().mode = Window.MODE_WINDOWED
	_ler_conta()      # dá para sair da conta por dentro do jogo
	await _em_fundo(_somar_tudo)      # e atualizar também
	procurar()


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
	var aqui := ProjectSettings.globalize_path("user://lancador.x86_64")
	var icone := ProjectSettings.globalize_path("user://vaca.png")
	(load("res://vaca.png") as Texture2D).get_image().save_png(icone)
	if OS.get_executable_path() != aqui:
		DirAccess.copy_absolute(OS.get_executable_path(), aqui + ".novo", 0x1ed)
		DirAccess.rename_absolute(aqui + ".novo", aqui)
	DirAccess.make_dir_recursive_absolute(_atalho_velho().get_base_dir())
	var f := FileAccess.open(_atalho_velho(), FileAccess.WRITE)
	if not f:
		_diz("Não consegui criar o atalho.")
		_mostrar(_ajustes, false)
		return
	f.store_string("[Desktop Entry]\nType=Application\nName=Whey to a Million\nComment=Monte a sua fábrica de whey\nExec=\"%s\"\nIcon=%s\nCategories=Game;\nTerminal=false\nActions=jogar;reparar;\n\n[Desktop Action jogar]\nName=Jogar\nExec=\"%s\" -- --jogar\n\n[Desktop Action reparar]\nName=Reparar o jogo\nExec=\"%s\" -- --reparar\n" % [aqui, icone, aqui, aqui])
	f.close()
	FileAccess.set_unix_permissions(_atalho_velho(), 0x1ed)
	_atalho.text = "Criado"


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


func _quer_desinstalar() -> void:
	_mostrar(_ajustes, false)
	if ocupado:
		_diz("Espere terminar antes de desinstalar.")
	elif sistema == "windows" and _do_instalador():      # ele mesmo pergunta sobre a partida
		if OS.create_process(OS.get_executable_path().get_base_dir().path_join("Desinstalar.exe"), []) > 0:
			get_tree().quit()
	else:
		_tudo.button_pressed = false
		_mostrar(_certeza, true)
		_nao.grab_focus()


func _desinstalar() -> void:
	_mostrar(_certeza, false)
	ocupado = true
	_botao("Desinstalando...", false)
	# a lista é feita antes: depois que o pacote sai, a pasta em que este programa roda não existe mais e o Godot não abre outras
	var meu := ProjectSettings.globalize_path("user://")
	var lista := _coisas_velhas()
	for f: String in ["jogo", "logs", "shader_cache"]:
		lista.append_array(_dentro(meu.path_join(f)))
	for f: String in ["lancador.x86_64", "vaca.png", "lancador.pck", "lancador.pck.novo", "lancador.json", "ajustes.json"]:
		lista.append(meu.path_join(f))
	for f: String in _pedacos():
		lista.append(ProjectSettings.globalize_path(f))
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
	for b: Control in [_quem, _engrenagem, _tudo_no_site, _linha_cupom]:
		b.visible = false
	_diz("O jogo saiu deste computador.", "" if _tudo.button_pressed else "A sua partida e a conta continuam guardadas, para quando você instalar de novo.")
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


# ------------------------------------------------------------------ conta

## Só quem entrou joga. O site pode desligar as contas, e aí vale só o cupom, como antes.
func _falta_conta() -> bool:
	return eu.is_empty() and novo.get("login", true) == true


func _ler_conta() -> void:
	eu = _ler(CONTA)
	if str(eu.get("acesso", "")).length() != 64:
		eu = {}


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
	_quem.visible = not eu.is_empty() or _falta_conta()
	_quem.icon = null if eu.is_empty() else _seta
	_quem.text = "Entrar" if eu.is_empty() else str(eu.get("usuario", ""))


func _pintar_ajustes() -> void:
	_versoes.text = "Lançador %s" % Engine.get_meta("lancador", "de teste") + (", jogo %s" % tem.versao if _instalado() else "")
	_reparar_b.disabled = ocupado
	_copiar.text = "Copiar resumo"
	_atalho.text = "Criar atalho"
	_linha_atalho.visible = sistema == "linux" and not _do_instalador()
	_linha_sair.visible = _do_instalador() or _instalado()


## Para o pedido de ajuda. Nada daqui serve para entrar na conta de alguém.
func _resumo() -> String:
	var l := ["Whey to a Million", _versoes.text, "%s %s" % [OS.get_distribution_name(), OS.get_version()], "Vídeo: " + RenderingServer.get_video_adapter_name(), "Situação: %s. %s %s" % [_situacao.text, _estado.text, _detalhe.text]]
	for r: Array in [["lançador", "user://logs/godot.log"], ["jogo", _dados_do_jogo().path_join("logs/godot.log")]]:
		if FileAccess.file_exists(r[1]):
			l.append("\nÚltimos avisos do %s:" % r[0])
			l.append_array(Array(FileAccess.get_file_as_string(r[1]).strip_edges().split("\n")).slice(-40))
	var segredo := RegEx.create_from_string("[0-9A-Fa-f]{24,}|[A-Z0-9]{4}(-?[A-Z0-9]{4}){3}")
	var casa := OS.get_environment("USERPROFILE" if sistema == "windows" else "HOME")
	var t := segredo.sub("\n".join(l), "(escondido)", true)
	return t.replace(casa, "~") if casa != "" else t


func _sair_da_conta() -> void:
	_mostrar(_menu, false)
	if ocupado or eu.is_empty():
		return
	ocupado = true
	_botao("Saindo...", false)
	await _mandar("/api/sair", {"acesso": eu.acesso})      # sem internet, o acesso some daqui e dá para desligar em Minha conta
	ocupado = false
	_esquecer_conta()
	procurar()


func _abrir_conta() -> void:
	_c_senha.text = ""
	_c_erro.text = _aviso
	if _c_usuario.text == "":
		_c_usuario.text = str(tem.get("usuario", ""))
	_esconder_senha(true)
	_mostrar(_conta, true)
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
		_mostrar(_conta, false)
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
	_linha_cupom.visible = false
	procurar()
