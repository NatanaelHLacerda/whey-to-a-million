extends Node
## A conta, as preferências e a versão do jogo. Conversa com o servidor sem nunca segurar a fazenda:
## sem internet, ou com o servidor fora do ar, quem já entrou joga igual.

signal mudou          # a conta ou as preferências
signal atualizar      # o servidor não aceita mais esta versão do jogo

var servidor := Dados.SERVIDOR
var compra := ""                         # o cupom do jogo. Só serve para baixar as versões novas
var minima := ""                         # a versão que o servidor exige. Fica guardada: desligar a internet não adianta
var site := ""                           # onde baixar
var arquivo := "user://jogador.cfg"      # fica fora da partida salva: vale para todas
var pasta := "user://enviar"             # tempos do Speed run que a versão antiga não enviou. Só muda de pasta com o dono
var chave: String                        # só quem tem esta chave usa o jogador
var conta_em := OS.get_data_dir().path_join("WheyToAMillion/conta.json")      # o lançador deixa aqui o acesso de quem entrou (ficha 09)
var exige_conta := true                  # só joga quem entrou pelo lançador. Na Steam, desligar
var gaveta := ""                         # a pasta de quem entrou: cada conta tem os seus arquivos, e nenhuma abre os da outra
var achada := {}                         # a fazenda que já estava neste computador quando a conta chegou. Só a pessoa diz se é dela
var recusou := ""                        # o jogador que ela disse que não é dela: a pergunta não volta
var acesso := ""                         # vale no lugar da chave. Não é copiado para o arquivo do jogador
var acesso_de := ""                      # o resumo do acesso que já foi ligado a um jogador
var conta := ""                          # o número do jogador da conta, ou vazio sem conta
var outro := ""                          # o nome que se usava neste computador, se a conta já tinha outro. A pessoa escolhe
var presa := ""                          # por que o servidor não aceita mais este jogador, ou vazio
var nome: String                         # aparece na parede da casa
var tirar_mapa := false                  # a pessoa desligou o envio em uma versão antiga, e o servidor ainda precisa apagar o que tem
var tirar_passos := false
var volume_sons := 0.8
var qualidade := Qualidade.MEDIA
var limite_fps := 0                     # imagens por segundo. 0: o que a tela aguentar
var tela_cheia := false
var relogio := Time.get_unix_time_from_system      # os testes trocam
var desvio := 0.0                        # a hora do servidor menos a deste computador
var limite := 10.0                       # segundos à espera de uma resposta
var recarregar := func() -> void: get_tree().reload_current_scene()      # os testes trocam
var abrir_cena := func(c: String) -> void: get_tree().change_scene_to_file(c)      # os testes trocam
var no_prototipo := false                # a fazenda (pasta prototipo) está aberta: ela não usa a internet, e a rede fica parada
var entrada := true                      # o jogo acabou de abrir: a pessoa cai direto na fazenda, sem passar pelo menu

var _antes := 0.0
var _espera_envio := 0.0
var _espera_versao := 0.0
var _espera_conta := 0.0
var _espera_marca := 0.0
var _viu_site := false     # o servidor já respondeu, desta vez
var _usuario := ""
var _comum := []           # os arquivos de antes das contas: jogador, partida e pasta de envio
var _estreia := false      # a primeira vez desta conta neste computador
var _ligando := false
var _tirando := false
var _sem_contas := false   # o servidor ainda não conhece as contas


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	carregar()


func _exit_tree() -> void:
	TelaAberto.soltar()      # o jogo fechou de vez


func ligada() -> bool:
	return servidor != "" and not no_prototipo


func _process(_dt: float) -> void:
	var agora_: float = relogio.call()
	var d := maxf(0.0, agora_ - _antes) if _antes > 0.0 else 0.0
	_antes = agora_
	_espera_marca -= d
	if _espera_marca <= 0.0 and no_prototipo:      # no menu, quem marca é a própria tela
		_espera_marca = TelaAberto.MARCA_S
		TelaAberto.manter()
	if not ligada():
		return
	_espera_versao -= d
	if _espera_versao <= 0.0:
		_ver_versao()
	_espera_conta -= d
	if _espera_conta <= 0.0 and not _ligando and _falta_conta():
		_acertar_conta()
	_espera_envio -= d
	if _espera_envio <= 0.0 and (tirar_mapa or tirar_passos) and not _tirando:
		_espera_envio = Dados.SINAL_S
		_tirar()


## F11 vale no menu e na fazenda.
func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_F11:
		Qualidade.definir_tela_cheia(not tela_cheia)
		get_viewport().set_input_as_handled()


## O pedido de apagar que uma versão antiga deixou para trás.
func _tirar() -> void:
	_tirando = true
	for x: Array in [["tirar_mapa", "/mapa"], ["tirar_passos", "/passos"]]:
		if get(x[0]):
			var r := await _pedir(x[1], {"chave": chave, "tirar": true})
			if r.codigo in [200, 404]:
				set(x[0], false)
				gravar()
	_tirando = false


# ------------------------------------------------------------------ versão

func versao() -> String:
	return ProjectSettings.get_setting("application/config/version")


static func _em_ordem(v: String) -> int:
	var n := 0
	for i in 3:
		n = n * 1000 + v.get_slice(".", i).to_int()
	return n


func velha() -> bool:
	return ligada() and minima != "" and _em_ordem(versao()) < _em_ordem(minima)


## O caminho do lançador que abriu este jogo, ou vazio.
func lancador() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lancador=") and FileAccess.file_exists(a.trim_prefix("--lancador=")):
			return a.trim_prefix("--lancador=")
	return ""


## A hora de todos os jogadores: a deste computador, acertada pela do servidor.
func agora() -> float:
	return relogio.call() + desvio


func _ver_versao() -> void:
	_espera_versao = Dados.VERSAO_S
	var r := await _pedir("/site")
	if r.codigo != 200:
		_espera_versao = Dados.SINAL_S if _viu_site else Dados.SINAL_DE_NOVO_S
		return
	_viu_site = true
	var s := str(r.dados.get("site", ""))
	if s.begins_with("https://"):
		site = s.trim_suffix("/")
	_exigir(str(r.dados.get("versao", "")))


func _exigir(v: String) -> void:
	if v != minima:
		minima = v
		gravar()
	if velha():
		atualizar.emit()


# ------------------------------------------------------------------ conta

## Ninguém entrou neste computador. Com o acesso guardado, joga até sem internet.
func falta_entrar() -> bool:
	return exige_conta and ligada() and acesso == ""


func na_conta() -> bool:
	return acesso != "" and conta != "" and acesso_de == acesso.sha256_text()


## Entrou ou saiu pelo lançador, e o servidor ainda não respondeu quem é o jogador agora.
func _falta_conta() -> bool:
	return not falta_entrar() and not na_conta() and (conta != "" or acesso != "" and not _sem_contas)


## Enquanto não se sabe quem é o jogador, nada vai em nome dele. A partida segue igual.
func parada() -> bool:
	return presa != "" or falta_entrar() or _falta_conta()


## Primeira vez desta conta neste computador: antes de jogar, espera saber quem é o jogador.
func chegando() -> bool:
	return _estreia and ligada() and achada.is_empty() and not _sem_contas and presa == "" and not na_conta()


## Já se sabe de quem é a fazenda? Espera o servidor dizer a versão e quem é o jogador da conta.
func pronta() -> bool:
	return not ligada() or _viu_site and not _ligando and (acesso == "" or na_conta() or _sem_contas)


func _ver_conta() -> void:
	acesso = ""
	_usuario = ""
	presa = ""
	_sem_contas = false
	_espera_conta = 0.0
	var j := JSON.new()
	if FileAccess.file_exists(conta_em) and j.parse(FileAccess.get_file_as_string(conta_em)) == OK and j.data is Dictionary:
		var a := str(j.data.get("acesso", ""))
		if a.length() == 64 and a.is_valid_hex_number():
			acesso = a
			_usuario = str(j.data.get("usuario", ""))


## Os arquivos de quem entrou. Sem o nome de usuário, valem os comuns, como antes das contas.
func _abrir_gaveta() -> void:
	Salvo.arquivo = Salvo.caminho("corrida")
	if gaveta != "":
		arquivo = _comum[0]
		Salvo.arquivo = _comum[1]
		pasta = _comum[2]
	gaveta = ""
	if _usuario == "":
		return
	_comum = [arquivo, Salvo.arquivo, pasta]
	gaveta = arquivo.get_base_dir().path_join("contas").path_join(_usuario.sha256_text().left(24))
	DirAccess.make_dir_recursive_absolute(gaveta)
	arquivo = gaveta.path_join("jogador.cfg")
	Salvo.arquivo = gaveta.path_join("partida.save")
	pasta = gaveta.path_join("enviar")


## O que havia neste computador antes de cada conta ter a sua pasta. O que já era desta conta vem sozinho. O que não se sabe
## de quem é fica onde está, e o jogo pergunta: a conta de uma pessoa nunca leva a fazenda de outra em silêncio.
func _ver_guardada() -> void:
	achada = {}
	if gaveta == "" or not na_conta():
		return
	var c := _lido(_comum[0])[0] as ConfigFile
	var k := str(c.get_value("jogador", "chave", ""))
	var dela := k.sha256_text().left(24) if k != "" else ""
	var ligado := str(c.get_value("jogador", "conta", ""))
	if ligado == conta and dela != conta or ligado == "" and dela == conta:
		_levar()
	elif FileAccess.file_exists(_comum[1] + "." + conta) and not FileAccess.file_exists(Salvo.caminho("corrida")):
		for fim: String in ["", ".nuvem"]:
			_mover(_comum[1] + "." + conta + fim, Salvo.caminho("corrida") + fim)
		recarregar.call()
	elif dela != recusou and (ligado == "" or ligado == conta):
		var p := Salvo.resumo(_comum[1]) if _dono_da_antiga(_comum[1]) in ["", dela] else {}
		var n := str(c.get_value("jogador", "nome", ""))
		if n != "" or not p.is_empty():
			achada = {"chave": k, "jogador": dela, "nome": n, "partida": p, "ligada": ligado == conta}


## De quem era a fazenda antiga, pela nota que a cópia na conta deixava ao lado dela.
static func _dono_da_antiga(caminho: String) -> String:
	var j := JSON.new()
	if FileAccess.file_exists(caminho + ".nuvem") and j.parse(FileAccess.get_file_as_string(caminho + ".nuvem")) == OK and j.data is Dictionary:
		return str(j.data.get("jogador", ""))
	return ""


func _mover(de: String, para: String) -> void:
	if not FileAccess.file_exists(de):
		return
	if FileAccess.file_exists(para):
		DirAccess.rename_absolute(para, para + ".antes")
	DirAccess.rename_absolute(de, para)


## Os arquivos de antes das contas passam para a pasta desta.
func _levar() -> void:
	var j := conta
	for fim: String in [".copia", ""]:
		_mover(_comum[0] + fim, arquivo + fim)
	if _dono_da_antiga(_comum[1]) in ["", j]:
		for fim: String in [".copia", ".nuvem", ""]:
			_mover(_comum[1] + fim, Salvo.caminho("corrida") + fim)
			_mover(_comum[1].get_basename() + "_livre.save" + fim, Salvo.caminho("livre") + fim)
	if DirAccess.dir_exists_absolute(_comum[2]):
		DirAccess.make_dir_recursive_absolute(pasta)
		for f in DirAccess.get_files_at(_comum[2]):
			_mover(_comum[2].path_join(f), pasta.path_join(f))
	carregar()
	conta = j
	acesso_de = acesso.sha256_text()
	outro = ""
	gravar()
	recarregar.call()


## A pessoa disse de quem é a fazenda achada. Texto do erro, ou vazio se deu certo.
func responder(minha: bool) -> String:
	var a := achada
	if minha and a.ligada:
		achada = {}
		_levar()
	elif minha:
		return await _ligar(a.chave)      # ligado, os arquivos vêm sozinhos
	else:
		if a.ligada:      # a versão antiga juntou sem perguntar: esta conta ganha um jogador só dela, e o outro volta a esperar o dono
			var e := await _ligar(chave)
			if e != "":
				return e
			for fim: String in ["", ".copia"]:
				var c := ConfigFile.new()
				if c.load(_comum[0] + fim) == OK:
					c.set_value("jogador", "conta", "")
					c.set_value("jogador", "acesso_de", "")
					c.save(_comum[0] + fim)
		recusou = a.jogador
		achada = {}
		gravar()
	return ""


func _acertar_conta() -> void:
	_espera_conta = Dados.SINAL_DE_NOVO_S
	_ligando = true
	if acesso != "":
		await _ligar()
	else:
		await _sair_da_conta()
	_ligando = false
	mudou.emit()


## Texto do erro, ou vazio se deu certo. com: a chave do jogador que passa a ser o da conta, se a pessoa escolheu.
func _ligar(com := "") -> String:
	var c := {"acesso": acesso, "chave": chave if com == "" else com}
	if com != "":
		c.usar = "este"
	var r := await _pedir("/conta", c)
	if no_prototipo:      # a fazenda abriu enquanto a resposta vinha: trocar o dono agora misturaria os arquivos
		return ""
	if r.codigo == 404:
		_sem_contas = true
	if r.codigo != 200:
		return r.dados.get("erro", "Sem internet: não consegui entrar na conta")
	if conta == "" and gaveta == "" and FileAccess.file_exists(arquivo):      # como era antes da conta, para o caso de algo dar errado
		DirAccess.copy_absolute(arquivo, arquivo + ".sem_conta")
	var mesmo: bool = r.dados.jogador == jogador()
	conta = r.dados.jogador
	acesso_de = acesso.sha256_text()
	outro = r.dados.get("outro", "")
	if not mesmo:
		_vestir(r.dados.nome)
	elif r.dados.nome != "":
		nome = r.dados.nome
	gravar()
	_ver_guardada()
	return ""


## Saiu da conta pelo lançador: volta o jogador deste computador. Se ele é o da conta, começa um novo.
func _sair_da_conta() -> void:
	var r := await _pedir("/recuperar", {"chave": chave})
	if no_prototipo:
		return
	if r.codigo == 200:
		conta = ""
		_vestir(r.dados.nome)
		gravar()
	elif r.codigo == 401 or r.codigo == 404:
		novo_jogador()


## O nome de usuário com que este jogo abriu, ou vazio.
func usuario() -> String:
	return _usuario


## O lançador pode já ter entrado em outra conta com este jogo aberto: a entrada dela fica.
func _esquecer_acesso() -> void:
	var j := JSON.new()
	if FileAccess.file_exists(conta_em) and (j.parse(FileAccess.get_file_as_string(conta_em)) != OK or not j.data is Dictionary or str(j.data.get("acesso", "")) == acesso):
		DirAccess.remove_absolute(conta_em)


## Sair pelo menu do jogo. A fazenda continua neste computador, guardada para quando a pessoa entrar de novo.
func deixar_conta() -> void:
	await _avisar_site("/api/sair", {"acesso": acesso})      # se não chegar, dá para desligar em Minha conta
	_esquecer_acesso()
	var l := lancador()
	if l != "" and OS.create_process(l, []) > 0:
		get_tree().quit()
		return
	TelaAberto.soltar()
	entrada = true
	carregar()
	recarregar.call()


func _avisar_site(rota: String, corpo: Dictionary) -> void:
	if site == "":
		return
	var h := HTTPRequest.new()
	h.timeout = 4.0
	h.use_threads = true
	h.max_redirects = 0
	add_child(h)
	if h.request(site + rota, ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(corpo)) == OK:
		await h.request_completed
	h.queue_free()


func _vestir(n: String) -> void:
	nome = n
	outro = "" if conta == "" else outro


## O jogador de antes continua com quem tem a conta dele.
func novo_jogador() -> void:
	chave = Crypto.new().generate_random_bytes(32).hex_encode()
	acesso = ""
	acesso_de = ""
	conta = ""
	presa = ""
	tirar_mapa = false
	tirar_passos = false
	_vestir("")
	_esquecer_chave()


func _esquecer_chave() -> void:
	gravar()
	gravar()      # nem na cópia fica a chave de antes
	if FileAccess.file_exists(arquivo + ".sem_conta"):
		DirAccess.remove_absolute(arquivo + ".sem_conta")


## A conta já tinha um jogador e este computador, outro.
func ficar_com(este: bool) -> String:
	if este:
		var e := await _ligar(chave)
		if e != "":
			return e
	outro = ""
	gravar()
	return ""


## Quem está na conta não mostra a chave.
func assinar(corpo: Dictionary) -> Dictionary:
	if not na_conta() or corpo.has("acesso") or corpo.get("chave", "") != chave:
		return corpo
	corpo = corpo.merged({"acesso": acesso})
	corpo.erase("chave")
	return corpo


# ------------------------------------------------------------------ os dois modos (ficha 10)

const MODOS := {"livre": "Modo livre", "corrida": "Speed run"}


# ------------------------------------------------------------------ a fazenda

## Abre a fazenda (pasta prototipo), já com a qualidade da imagem escolhida.
func abrir_prototipo() -> void:
	no_prototipo = true
	entrada = false
	abrir_cena.call("res://prototipo/jogo.tscn")
	await get_tree().scene_changed
	if get_tree().current_scene is Prototipo:
		Qualidade.aplicar(get_tree().current_scene)
		(get_tree().current_scene as Prototipo).aquecer()


## Da fazenda para o menu.
func fechar_prototipo() -> void:
	no_prototipo = false
	entrada = false
	abrir_cena.call("res://principal.tscn")


# ------------------------------------------------------------------ jogador

## O arquivo aberto e quanto ele vale: 2 inteiro, 1 de antes da 0.18 ou cortado depois da chave, 0 perdido.
static func _ler_jogador(caminho: String) -> Array:
	var c := ConfigFile.new()
	if not FileAccess.file_exists(caminho) or c.load(caminho) != OK or str(c.get_value("jogador", "chave", "")).length() != 64:
		return [ConfigFile.new(), 0]
	return [c, 2 if c.get_value("jogador", "inteiro", false) else 1]


## Se o arquivo estragou, vale a cópia.
static func _lido(caminho: String) -> Array:
	var lido := _ler_jogador(caminho)
	if lido[1] < 2:
		var copia := _ler_jogador(caminho + ".copia")
		if copia[1] > lido[1]:
			lido = copia
	return lido


func carregar() -> void:
	_ver_conta()
	_abrir_gaveta()
	achada = {}
	var lido := _lido(arquivo)
	if gaveta != "" and lido[1] == 0:      # conta nova aqui: do computador, só o que é do aparelho
		var do_computador := _lido(_comum[0])[0] as ConfigFile
		for k: String in ["volume_sons", "qualidade", "limite_fps", "tela_cheia", "minima", "site"]:
			if do_computador.has_section_key("jogador", k):
				(lido[0] as ConfigFile).set_value("jogador", k, do_computador.get_value("jogador", k))
	if lido[1] == 0 and FileAccess.file_exists(arquivo):
		DirAccess.copy_absolute(arquivo, arquivo + ".defeito")
	var c: ConfigFile = lido[0]
	chave = c.get_value("jogador", "chave", "")
	nome = c.get_value("jogador", "nome", "")
	tirar_mapa = c.get_value("jogador", "tirar_mapa", false)
	tirar_passos = c.get_value("jogador", "tirar_passos", false)
	volume_sons = clampf(c.get_value("jogador", "volume_sons", 0.8), 0.0, 1.0)
	qualidade = clampi(c.get_value("jogador", "qualidade", Qualidade.MEDIA), Qualidade.BAIXA, Qualidade.ALTA)
	limite_fps = c.get_value("jogador", "limite_fps", 0)
	if not limite_fps in Qualidade.LIMITES:
		limite_fps = 0
	tela_cheia = c.get_value("jogador", "tela_cheia", false)
	compra = c.get_value("jogador", "compra", "")
	minima = c.get_value("jogador", "minima", "")
	site = c.get_value("jogador", "site", "")
	if chave.length() != 64:
		chave = Crypto.new().generate_random_bytes(32).hex_encode()
	conta = c.get_value("jogador", "conta", "")
	acesso_de = c.get_value("jogador", "acesso_de", "")
	outro = c.get_value("jogador", "outro", "")
	recusou = c.get_value("jogador", "recusou", "")
	_estreia = gaveta != "" and conta == ""
	if gaveta != "" and na_conta():
		_ver_guardada()


func gravar() -> void:
	var c := ConfigFile.new()
	for k: String in ["chave", "nome", "tirar_mapa", "tirar_passos", "volume_sons", "qualidade", "limite_fps", "tela_cheia", "compra", "minima", "site", "conta", "acesso_de", "outro", "recusou"]:
		c.set_value("jogador", k, get(k))
	c.set_value("jogador", "inteiro", true)      # o último: se falta, o arquivo foi cortado
	_trocar_arquivo(c.encode_to_text())
	mudou.emit()


## O novo só toma o lugar do anterior depois de pronto, e o anterior fica como cópia. A chave é o que prova de quem é o nome.
func _trocar_arquivo(texto: String) -> bool:
	var f := FileAccess.open(arquivo + ".novo", FileAccess.WRITE)
	if not f:
		return false
	f.store_string(texto)
	f.flush()
	f.close()
	if _ler_jogador(arquivo + ".novo")[1] < 2:
		return false
	var vale: int = _ler_jogador(arquivo)[1]
	if vale > 0 and vale >= _ler_jogador(arquivo + ".copia")[1]:      # um arquivo cortado não toma o lugar da cópia boa
		DirAccess.rename_absolute(arquivo, arquivo + ".copia")
	return DirAccess.rename_absolute(arquivo + ".novo", arquivo) == OK


## O número público do jogador, que o servidor também calcula a partir da chave.
func jogador() -> String:
	return conta if conta != "" else chave.sha256_text().left(24)


## O que o servidor tem deste jogador: o nome e, das versões antigas, os tempos, a fazenda aberta às visitas, o mapa e as ações.
func apagar_dados() -> String:
	var r := await _pedir("/apagar", {"chave": chave})
	if r.codigo != 200:
		return r.dados.get("erro", "Sem internet: não consegui apagar")
	for f in DirAccess.get_files_at(pasta) if DirAccess.dir_exists_absolute(pasta) else PackedStringArray():
		DirAccess.remove_absolute(pasta.path_join(f))
	nome = ""
	tirar_mapa = false
	tirar_passos = false
	_esquecer_chave()
	return ""


# ------------------------------------------------------------------ servidor

## Codigo 0 = não chegou ao servidor.
func _pedir(rota: String, corpo = null) -> Dictionary:
	var nada := {"codigo": 0, "dados": {}}
	if not ligada() or velha() and rota not in ["/site", "/fim", "/apagar"]:
		return nada
	if corpo is Dictionary and rota != "/fim":      # o tempo guardado já vem assinado por quem o fez
		if parada() and not (rota == "/conta" or rota == "/recuperar" and (_ligando or presa != "")):
			return {"codigo": 0, "dados": {"erro": presa if presa != "" else "Entrando na sua conta. Tente de novo em alguns segundos"}}
		corpo = assinar(corpo)
	var h := HTTPRequest.new()
	h.timeout = limite
	h.use_threads = true
	h.max_redirects = 0
	h.body_size_limit = 4_000_000
	add_child(h)
	var cab := cabecalhos()
	if relogio.get_object() != Time:
		cab.append("X-Agora: %.3f" % relogio.call())
	var r := nada
	var saiu: float = relogio.call()
	if h.request(servidor + rota, cab, HTTPClient.METHOD_GET if corpo == null else HTTPClient.METHOD_POST, "" if corpo == null else JSON.stringify(corpo)) == OK:
		var v: Array = await h.request_completed
		if v[0] == HTTPRequest.RESULT_SUCCESS:
			# o que não é resposta do servidor (página de login de um Wi-Fi, por exemplo) vale como sem internet
			var j := JSON.new()
			if j.parse((v[3] as PackedByteArray).get_string_from_utf8()) == OK and j.data is Dictionary:
				r = {"codigo": v[1], "dados": j.data}
				_acertar_relogio(v[2], saiu)
	h.queue_free()
	conferir(r, rota)
	return r


## Toda resposta traz a hora do servidor, com precisão de 1 segundo. Diferença pequena é só o caminho da resposta.
func _acertar_relogio(cab: PackedStringArray, saiu: float) -> void:
	if relogio.get_object() != Time:      # nos testes, o relógio é outro
		return
	for l: String in cab:
		if l.to_lower().begins_with("date:"):
			var p := l.substr(5).strip_edges().split(" ", false)      # Wed, 30 Dec 2026 12:34:56 GMT
			var mes := ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"].find(p[2].to_lower()) + 1 if p.size() >= 5 else 0
			var hms := p[4].split(":") if mes > 0 else PackedStringArray()
			if hms.size() == 3:
				var la := Time.get_unix_time_from_datetime_dict({"year": p[3].to_int(), "month": mes, "day": p[1].to_int(), "hour": hms[0].to_int(), "minute": hms[1].to_int(), "second": hms[2].to_int()})
				var novo: float = la + 0.5 - (saiu + relogio.call()) / 2.0
				if absf(novo - desvio) > 1.5:
					desvio = novo
			return


## Vão em todo pedido: sem a versão, o servidor recusa.
func cabecalhos() -> PackedStringArray:
	return ["Content-Type: application/json", "X-Jogo: " + versao()]


## O servidor não aceita mais esta versão do jogo.
func conferir(r: Dictionary, rota := "") -> void:
	if r.codigo == 401 and rota != "/fim" and presa == "":
		if r.dados.get("acesso", true) == false:
			presa = "Este computador saiu da sua conta. Entre de novo pelo lançador"
			_esquecer_acesso()
		elif r.dados.get("conta", false) and rota != "/recuperar":
			presa = "Este jogador é de uma conta. Entre nela pelo lançador"
		if presa != "":
			mudou.emit()
	if r.codigo == 426:
		if site == "":
			_espera_versao = 0.0
		_exigir(str(r.dados.get("atualizar", "")))
