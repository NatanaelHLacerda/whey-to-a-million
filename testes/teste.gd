extends Node
## Testes automáticos.
## Rodar tudo:     godot --headless --fixed-fps 60 res://testes/teste.tscn
## Rodar um grupo: godot --headless --fixed-fps 60 res://testes/teste.tscn -- menu
## Grupos: prototipo, menu, janelas, qualidade, som, ceu, casa, praca, atualizar, conta, contas, fluidez
## Os grupos atualizar, conta e contas sobem o servidor local: precisam de Python com boto3, moto e websockets (variável PYTHON, se não for python3).

var _falhas := 0
var _total := 0
var m: Inicio
var _recarregou := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var grupos := {"prototipo": _prototipo, "menu": _menu, "janelas": _janelas, "qualidade": _qualidade, "som": _som, "ceu": _ceu_novo, "casa": _casa, "praca": _pracinha, "atualizar": _atualizar, "conta": _conta, "contas": _contas, "fluidez": _fluidez}
	Salvo.arquivo = "user://teste_%d.save" % OS.get_process_id()      # nunca toca na partida de verdade
	Rede.servidor = ""
	Rede.exige_conta = false      # o grupo da conta liga
	Rede.entrada = false      # o grupo do menu liga
	Rede.arquivo = "user://teste_%d.cfg" % OS.get_process_id()
	Rede.pasta = "user://teste_%d_enviar" % OS.get_process_id()
	Rede.conta_em = "user://teste_%d_conta.json" % OS.get_process_id()
	Rede.carregar()
	var pedidos := OS.get_cmdline_user_args()
	for g: String in grupos:
		if pedidos.is_empty() or g in pedidos:
			await grupos[g].call()
	if is_instance_valid(m):
		m.free()
	print("\n%d de %d verificações passaram" % [_total - _falhas, _total])
	get_tree().quit(1 if _falhas else 0)


func ok(cond: bool, nome: String) -> void:
	_total += 1
	if not cond:
		_falhas += 1
	print(("  ok     " if cond else "  FALHOU ") + nome)


func perto(a: float, b: float, tol: float, nome: String) -> void:
	ok(absf(a - b) <= tol, "%s (esperado %s, veio %s)" % [nome, b, snappedf(a, 0.01)])


func passos(seg: float) -> void:
	for i in roundi(seg * 60.0):
		await get_tree().physics_frame


## A casa fica na cerca, com 30% para dentro, e a loja só abre perto dela.
## Anda em linha reta, com as colisões, por tantos segundos.
func _andar_reto(quem: CharacterBody3D, dir: Vector3, seg: float) -> void:
	for i in roundi(seg * 60.0):
		quem.velocity = dir * 5.0 + Vector3(0, -2, 0)
		quem.move_and_slide()


## Espera de verdade: a conversa com o servidor usa o relógio do computador, e o teste anda mais rápido que ele.
func _ate(cond: Callable, seg := 12.0) -> bool:
	var fim := Time.get_ticks_msec() + seg * 1000.0
	while Time.get_ticks_msec() < fim:
		if await cond.call():
			return true
		await get_tree().process_frame
		OS.delay_msec(2)
	return false


func _tecla(k: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.pressed = true
	get_viewport().push_input(e)


## Servidor local numa porta livre. Devolve o processo, ou -1 se ele não respondeu.
func _subir_servidor() -> int:
	var livre := TCPServer.new()
	livre.listen(0, "127.0.0.1")
	var porta := livre.get_local_port()
	livre.stop()
	var py := OS.get_environment("PYTHON") if OS.has_environment("PYTHON") else "python3"
	OS.set_environment("EXIGE", Rede.versao())      # como no ar: pedido sem a versão é recusado
	var pid := OS.create_process(py, [ProjectSettings.globalize_path("res://servidor/local.py"), str(porta)])
	Rede.limite = 0.0
	Rede.servidor = "http://127.0.0.1:%d" % porta
	var de_pe := false
	for i in 200:
		if (await Rede._pedir("/site")).codigo == 200:
			de_pe = true
			break
		OS.delay_msec(100)
	ok(de_pe, "servidor local de pé" + ("" if de_pe else ": falta Python com boto3, moto e websockets? (variável PYTHON)"))
	if not de_pe:
		OS.kill(pid)
	Rede._viu_site = false
	Rede._espera_versao = 0.0
	if de_pe:
		await _ate(func() -> bool: return Rede._viu_site, 14.0)
	return pid if de_pe else -1


func _baixar_servidor(pid: int) -> void:
	if pid > 0:
		OS.kill(pid)
	Rede.servidor = ""
	for f in DirAccess.get_files_at(Rede.pasta) if DirAccess.dir_exists_absolute(Rede.pasta) else PackedStringArray():
		DirAccess.remove_absolute(Rede.pasta.path_join(f))
	DirAccess.remove_absolute(Rede.pasta)
	DirAccess.remove_absolute(Rede.arquivo)


## O que o site e o lançador fazem: criam o acesso, ou tiram, e o arquivo some.
func _entrar_na_conta(qual: String, acesso: String) -> void:
	await Rede._pedir("/teste/acesso", {"acesso": acesso, "conta": qual})
	var f := FileAccess.open(Rede.conta_em, FileAccess.WRITE)
	f.store_string(JSON.stringify({"acesso": acesso, "email": qual + "@exemplo.com"}))
	f.close()


func _limpar_pasta(p: String) -> void:
	for d in DirAccess.get_directories_at(p):
		_limpar_pasta(p.path_join(d))
	for f in DirAccess.get_files_at(p):
		DirAccess.remove_absolute(p.path_join(f))
	DirAccess.remove_absolute(p)


func _prototipo() -> void:
	print("A fazenda (o protótipo dos 15 minutos)")
	var cenas := []
	var de_antes := Rede.abrir_cena
	var relogio := Rede.relogio
	Rede.abrir_cena = func(c: String) -> void: cenas.append(c)
	var p := Prototipo.new()
	ok(p.ceu is CeuMelhorado, "a fazenda usa o céu com nuvens")
	p.robo = true
	add_child(p)
	await passos(0.2)
	ok(Rede.relogio == relogio, "ela não mexe no relógio do servidor")
	perto(Partida.hora(), 8.5, 0.1, "o dia começa de manhã")
	p.leite = 5.0
	p.alvo = "venda"
	p.usar()
	ok(p.dinheiro == 5.0 and p.vendido == 5.0, "o leite vendido vira dinheiro")
	p.sair()
	ok(cenas == ["res://principal.tscn"] and not Rede.no_prototipo and not Rede.entrada, "sair abre o menu, e ele não volta sozinho para a fazenda")
	p.free()
	await get_tree().process_frame
	ok(Partida.hora_do_teste < 0.0, "e o sol volta a ser o do servidor")
	get_tree().paused = true
	p = Prototipo.new()
	p.process_mode = Node.PROCESS_MODE_PAUSABLE      # como na cena de verdade: aqui ele herdaria o modo do teste, que nunca para
	add_child(p)
	await passos(0.2)
	var comecar := p.telas._janela.find_children("*", "Button", true, false).filter(func(x: Button) -> bool: return x.text == "Começar")
	ok(not get_tree().paused and comecar.size() == 1 and comecar[0].can_process() and p.telas._meta.text != "", "quem é novo vê o botão Começar, e nada fica parado")
	comecar[0].pressed.emit()
	ok(not p.parado, "e o Começar começa")
	p.telas.pausa()
	ok(p.telas._janela.find_children("*", "Button", true, false).any(func(x: Button) -> bool: return x.text == "Menu, preferências e conta"), "a pausa leva ao menu")
	p.free()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# o progresso salvo
	p = Prototipo.new()
	add_child(p)
	p.telas.fechar()
	p.loja_aberta = true
	for id: String in ["mao", "balde", "carrinho", "banco", "panela"]:
		p.dinheiro = 1000.0
		ok(p.comprar(id), "compra: " + id)
	p.dinheiro = 77.5
	p.vendido = 300.0
	p.tempo = 321.0
	p.cargas = {"leite": 12.0}
	p.na_caixa.assign(p.e2.potes_de(2, 1, 0.1, false))
	p.no_balcao.assign(p.e2.potes_de(1, 0, 0.0, false))
	p.na_panela = 10.0
	p.jogador.position = Vector3(4, 0.1, -30)
	p._curral.position = Vector3(10, 0, -20)
	p.pegar("corda")
	p.soltar_vaca()
	p.jogador.position = Vector3(6, 0.1, -10)
	p._levar_vaca()
	var foto := Guardado.fotografar(p)
	p.free()      # fechar a janela salva
	p = Prototipo.new()
	add_child(p)
	var volta := Guardado.fotografar(p)
	ok(not p.parado and p.telas._qual == "", "quem volta cai direto no jogo, sem nenhuma tela")
	var difere := foto.keys().filter(func(k: String) -> bool: return str(foto[k]) != str(volta[k]))
	ok(difere.is_empty(), "e tudo está como ficou %s" % str(difere))
	ok(p.vaca_em().is_equal_approx(Vector3(10, 0, -20)) and not p.movendo, "a vaca que estava na corda volta para o lugar dela")
	ok(p._panela != null and p._maquina == null and p.telas._faixa.visible == false, "o que foi comprado está no lugar, sem repetir a festa")
	var esquecidas := []
	for v: Dictionary in p.get_script().get_script_property_list():
		if v.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and v.type in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_DICTIONARY, TYPE_ARRAY] \
				and not str(v.name).begins_with("_") and not v.name in Guardado.CAMPOS + ["tem", "leite", "potes", "potes_balcao", "parado", "robo", "alvo", "ritmo", "movendo", "levando", "pondo", "segurando", "cabe_aqui", "quer_correr", "pega_ja", "preparando", "aquecendo", "direto", "livre", "cego"]:
			esquecidas.append(v.name)
	for parte: String in Guardado.PARTES:
		for v: Dictionary in p.get(parte).get_script().get_script_property_list():
			if v.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and v.type in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_DICTIONARY, TYPE_ARRAY] \
					and not str(v.name).begins_with("_") and not v.name in Guardado.PARTES[parte] + ["pecas", "corpos", "linhas", "vacas", "rota", "moendo", "prensando", "carregando", "mudancas", "custo_da_mudanca"]:
				esquecidas.append(parte + "." + v.name)
	ok(esquecidas.is_empty(), "nenhuma variável do começo ficou fora do salvamento %s" % str(esquecidas))
	p.dinheiro = 5000.0
	p.tem.panelao = true
	p.comprar("ordenhadeira")
	p.free()
	p = Prototipo.new()
	add_child(p)
	ok(p.telas._qual == "ingrediente" and p._maquina != null, "quem fechou antes de escolher o ingrediente volta para a escolha")
	p.escolher("ovo")
	p.free()
	var arq := FileAccess.open(Guardado.arquivo(), FileAccess.WRITE)
	arq.store_string("estragado")
	arq.close()
	ok("ordenhadeira" in Guardado.ler().get("tem", []), "com o arquivo estragado, vale a cópia")
	Guardado.apagar()
	ok(Guardado.ler().is_empty() and FileAccess.file_exists(Guardado.arquivo() + ".antes"), "recomeçar guarda o de antes à parte")

	await _comeco_fabrica()
	Rede.abrir_cena = de_antes


## O protótipo dos 15 minutos (pasta prototipo) abre pelo menu dos modos e não toca na fazenda, no relógio nem no dinheiro do jogo.
## A fábrica inteira do começo do jogo, nas 5 partidas prontas: fecha, abre e continua igual.
func _comeco_fabrica() -> void:
	for de: String in Prototipo.PARTIDAS:
		var p := Prototipo.new()
		add_child(p)
		p.partir_de(de)
		p.telas.fechar()
		await passos(3.0)
		if de == "ordenhadeira":      # comprado e ainda sem lugar
			p.dinheiro = 5000.0
			p.comprar("galinheiro")
		if de == "envasadora":
			p.e2._partir()
			await passos(1.0)
		if de == "exporta":
			p.dinheiro = 400000.0
			p.direto = true
			ok(p.comprar("conteiner") and p.comprar("doca2"), "compra os dois contêineres")
			await passos(0.1)
			ok(p.linhas.ligar("esteira", "envasadora", "conteiner") == "" and p.exporta.aceitar(0), "liga a esteira e aceita uma encomenda")
			await passos(4.0)
		var antes := p.linhas.linhas.map(func(l: Dictionary) -> Array: return l.trilho)
		p.telas._abrir("pausa", "Parado", 100)
		await passos(0.1)
		var foto := Guardado.fotografar(p)
		p.free()
		var t0 := Time.get_ticks_msec()
		p = Prototipo.new()
		add_child(p)
		var abriu := Time.get_ticks_msec() - t0
		var volta := Guardado.fotografar(p)
		var difere := foto.keys().filter(func(k: String) -> bool: return str(foto[k]) != str(volta[k]))
		ok(difere.is_empty(), "salva e volta igual: %s, em %d ms %s" % [de, abriu, difere])
		for k: String in difere:
			print("      ", k, "\n      ", str(foto[k]).left(600), "\n      ", str(volta[k]).left(600))
		ok(str(antes) == str(p.linhas.linhas.map(func(l: Dictionary) -> Array: return l.trilho)), "com %d ligações no mesmo caminho" % antes.size())
		var tinha := p.potes_feitos
		await passos(25.0 if antes else 0.5)
		ok(antes.is_empty() or p.potes_feitos > tinha, "e a fábrica continua fazendo potes (%d)" % (p.potes_feitos - tinha))
		p._pronto = false
		p.free()
		Guardado.apagar()
	ok(is_equal_approx(get_window().content_scale_factor, 1.0), "ao sair, o tamanho da tela volta ao da fábrica")

	# quem vem da 0.38.0
	DirAccess.remove_absolute(Guardado.arquivo() + ".antes")
	var velho := {"formato": 1, "diario": [], "lugar": Vector3(4, 0.1, -30), "giro": 0.5, "vaca": Transform3D(Basis(), Vector3(10, 0, -20)), "dinheiro": 321.0, "vendido": 2000.0,
		"cargas": {"balde": 3.0, "carrinho": 12.0}, "potes": 2, "potes_balcao": 1, "ferramenta": "caixa", "na_panela": 0.0, "mexido": 0.0, "tanque": 9.0,
		"tem": {"mao": true, "balde": true, "carrinho": true, "banco": true, "panela": true, "panelao": true, "ordenhadeira": true}, "loja_aberta": true, "tempo": 700.0,
		"diamantes": 0, "ingrediente": "ovo", "fim": true, "apertadas": 10, "viagens": 3, "metros": 50.0, "potes_feitos": 9, "renda": [[10.0, 5.0]], "sensibilidade": 1.25}
	var f := FileAccess.open(Guardado.arquivo_antigo(), FileAccess.WRITE)
	f.store_buffer(Salvo.selar(velho))
	f.close()
	var original := FileAccess.get_file_as_bytes(Guardado.arquivo_antigo())
	var p := Prototipo.new()
	add_child(p)
	ok(p.dinheiro == 321.0 and p.potes == 2 and p.potes_balcao == 1 and p.valor_na_mao() == 100.0 and p._maquina != null and not p.fim, "o progresso da 0.38.0 continua, com os potes e a ordenhadeira")
	ok(p.telas._qual == "" and p.vaca_em().is_equal_approx(Vector3(10, 0, -20)) and p.proxima().get("id") == "galinheiro", "e a próxima compra é o galinheiro")
	p.free()
	ok(FileAccess.get_file_as_bytes(Guardado.arquivo_antigo()) == original and FileAccess.file_exists(Guardado.arquivo()), "o arquivo da 0.38.0 fica como estava")
	Guardado.apagar()
	ok(Guardado.ler().is_empty(), "e recomeçar não traz ele de volta")

	# quem vem da 0.39.0: arquivos gravados por ela (testes/partidas_039), um de cada altura do começo
	for de: String in ["ordenhadeira", "envasadora", "fabrica", "cento", "exporta", "na_venda"]:
		for fim: String in ["", ".copia", ".antes"]:
			DirAccess.remove_absolute(Guardado.arquivo() + fim)
		var bytes := FileAccess.get_file_as_bytes("res://testes/partidas_039/%s.save" % de)
		f = FileAccess.open(Guardado.arquivo_da_039(), FileAccess.WRITE)
		f.store_buffer(bytes)
		f.close()
		var d := Salvo.abrir_selo(bytes)
		var leite: float = d.cargas.balde + d.cargas.carrinho
		p = Prototipo.new()
		add_child(p)
		ok(p.dinheiro == d.dinheiro and p.tem.keys().all(func(k: String) -> bool: return k in d.tem) and p.tem.size() == d.tem.size() and p.cargas.leite == minf(leite, p.cabe_em("leite")), "0.39.0, %s: o dinheiro, as compras e o leite continuam" % de)
		ok(p.linhas.linhas.size() == d.ligacoes.size() and p.potes == d.na_caixa.size() and p.e2.carga.size() == d.e2.carga.size(), "com as %d ligações, os potes e a carga" % d.ligacoes.size())
		if p.telas._qual != "":
			p.telas.fechar()
		await passos(1.0)
		ok(not p.preparando and not p.movendo and p.linhas.linhas.size() == d.ligacoes.size(), "nada fica na mão nem se desliga ao abrir")
		var venda := Rect2(Prototipo.VENDA.x - 2.5, Prototipo.VENDA.z - 1.5, 5.0, 2.9)
		ok(p.linhas.pecas.values().all(func(n: Node3D) -> bool: return not venda.has_point(Vector2(n.position.x, n.position.z))) and (p.sem_vaca or not venda.has_point(Vector2(p._curral.position.x, p._curral.position.z))), "nada fica dentro da venda, que mudou de lugar")
		var feitos := p.potes_feitos
		await passos(30.0 if "fabrica" in d.tem else 0.2)
		ok(not "fabrica" in d.tem or p.potes_feitos > feitos, "a fábrica continua fazendo potes (%d)" % (p.potes_feitos - feitos))
		p.tempo += 1.0
		p.free()
		ok(FileAccess.get_file_as_bytes(Guardado.arquivo_da_039()) == bytes and FileAccess.file_exists(Guardado.arquivo()) and Guardado.ler().dinheiro >= 0.0, "o arquivo da 0.39.0 fica como estava, e o novo foi gravado")
	DirAccess.remove_absolute(Guardado.arquivo_da_039())
	for fim: String in ["", ".copia", ".antes"]:
		DirAccess.remove_absolute(Guardado.arquivo() + fim)


## Abre o jogo na tela de antes da fazenda.
func _abrir_menu() -> void:
	if is_instance_valid(m):
		m.free()
	m = load("res://principal.tscn").instantiate()
	add_child(m)


func _botao(texto: String) -> Button:
	var b := m.find_children("*", "Button", true, false).filter(func(x: Button) -> bool: return x.text == texto and x.is_visible_in_tree())
	return b[0] if b else null


func _menu() -> void:
	print("Menu")
	var cenas := []
	var de_antes := Rede.abrir_cena
	Rede.abrir_cena = func(c: String) -> void: cenas.append(c)
	Rede.entrada = true
	_abrir_menu()
	ok(m._entrada.visible, "ao abrir, o menu não aparece")
	ok(await _ate(func() -> bool: return not cenas.is_empty(), 3.0) and cenas == ["res://prototipo/jogo.tscn"] and not Rede.entrada and Rede.no_prototipo, "o jogo cai direto na fazenda, sem ninguém clicar")
	cenas.clear()
	Rede.fechar_prototipo()
	_abrir_menu()
	await passos(0.5)
	ok(cenas == ["res://principal.tscn"] and not m._entrada.visible, "ao sair da fazenda, o menu fica")
	var textos := "\n".join(m.find_children("*", "Button", true, false).map(func(b: Button) -> String: return b.text))
	ok(not "Speed" in textos and not "livre" in textos and not "anking" in textos and not "isitar" in textos, "sem nada da fábrica antiga")
	ok(_botao("Sair da conta") == null and _botao("Apagar meus dados") == null, "sem conta e sem servidor, não há do que sair nem o que apagar")
	var tela := m._menu.get_viewport_rect()
	ok(m.find_children("*", "Button", true, false).all(func(b: Button) -> bool: return not b.is_visible_in_tree() or tela.encloses(b.get_global_rect())), "tudo cabe na tela")
	m.perguntar("TESTE?", "", "Sim", func() -> void: pass)
	_tecla(KEY_ESCAPE)
	await get_tree().process_frame
	ok(not m._pergunta.visible, "o ESC fecha a pergunta")
	cenas.clear()
	_botao("JOGAR").pressed.emit()
	m.jogar()
	ok(cenas == ["res://prototipo/jogo.tscn"], "JOGAR abre a fazenda, uma vez só")
	Rede.no_prototipo = false
	Rede.abrir_cena = de_antes
	m.free()
	# a fazenda antiga fica guardada
	var f := FileAccess.open(Salvo.caminho("livre"), FileAccess.WRITE)
	f.store_buffer(Salvo.selar({"formato": Salvo.FORMATO, "partida": {"tempo": 90.0, "faturamento": 4321.0}}))
	f.close()
	var antiga := FileAccess.get_file_as_bytes(Salvo.caminho("livre"))
	var p := Prototipo.new()
	add_child(p)
	p.telas.fechar()
	p.tempo = 5.0
	p.free()
	Guardado.apagar()
	ok(FileAccess.get_file_as_bytes(Salvo.caminho("livre")) == antiga and Salvo.resumo(Salvo.caminho("livre")).fat == 4321.0, "a fazenda do Modo livre continua no computador, sem mudar")
	DirAccess.remove_absolute(Salvo.caminho("livre"))


func _janelas() -> void:
	print("Duas janelas")
	TelaAberto.ligada = true
	_abrir_menu()
	ok(not m._aberto.visible and FileAccess.file_exists(TelaAberto._arquivo()) and not TelaAberto.outra(), "a marca desta janela não vale contra ela mesma")
	var por := func(ha: float) -> void:
		var a := FileAccess.open(TelaAberto._arquivo(), FileAccess.WRITE)
		a.store_string("outrajanela %.1f" % (Time.get_unix_time_from_system() - ha))
		a.close()
	por.call(0.0)
	_abrir_menu()
	m.jogar()
	ok(m._aberto.visible and not m._abrindo, "com outra janela viva, a fazenda não abre")
	TelaAberto.manter()
	ok(TelaAberto.outra(), "e esta não toma a marca da outra")
	por.call(20.0)
	ok(await _ate(func() -> bool: return not m._aberto.visible, 4.0), "quando a outra fecha ou trava, esta continua sozinha")
	TelaAberto.soltar()
	ok(not FileAccess.file_exists(TelaAberto._arquivo()), "ao fechar, a marca sai")
	TelaAberto.ligada = false
	m.free()


func _qualidade() -> void:
	print("Qualidade da imagem")
	_abrir_menu()
	ok(Rede.qualidade == Qualidade.MEDIA, "o jogo começa na Média")
	m._prefs.abrir()
	await get_tree().process_frame
	var tela := m._prefs.get_viewport_rect()
	ok(m._prefs.find_children("*", "Control", true, false).all(func(c: Control) -> bool: return not c.is_visible_in_tree() or tela.encloses(c.get_global_rect())), "as preferências cabem na tela")
	var p := Prototipo.new()
	p.robo = true
	add_child(p)
	await passos(0.2)
	var v := p.get_viewport()
	var sol: DirectionalLight3D = p.ceu._sol
	ok(v.msaa_3d == Viewport.MSAA_2X and v.scaling_3d_scale == 1.0 and sol.directional_shadow_max_distance == 70.0 and sol.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "a imagem de sempre é a da Média")
	# as montanhas: a rocha está lá, e o chão onde há árvore (até 640 m) fica abaixo do que o shader levanta
	var serra: MeshInstance3D = p.paisagem._serra
	ok(serra.material_override.get_shader_parameter("rocha") is Texture2D, "as montanhas têm a textura da rocha")
	var alta := 0.0
	for f: Vector3 in serra.mesh.get_faces():
		if Vector2(f.x, f.z).length() < 645.0:
			alta = maxf(alta, f.y)
	ok(alta > 10.0 and alta < 90.0, "nenhuma árvore fica enterrada no pico (o chão dela vai até %d m)" % alta)
	for n in [Qualidade.BAIXA, Qualidade.ALTA, Qualidade.MEDIA]:
		m._prefs._qualidade.item_selected.emit(n)
		Qualidade.aplicar(p)
		var q: Dictionary = Qualidade.NIVEIS[n]
		var capim: MultiMeshInstance3D = p.paisagem.gramado._blocos[0][0]
		ok(v.msaa_3d == q.msaa and v.scaling_3d_scale == q.escala and sol.shadow_enabled and sol.directional_shadow_max_distance == q.sombra and capim.material_override.get_shader_parameter("some") == q.grama[1], "%s muda a imagem da fazenda, sem tirar a sombra" % Qualidade.NOMES[n])
	var gr: Gramado = p.paisagem.gramado
	var cheias := gr._voltas.keys().filter(func(a: Array) -> bool: return gr._voltas[a] != null)
	ok(cheias and cheias.all(func(a: Array) -> bool: return gr._voltas[a].get_children().all(func(n: Node) -> bool: return gr._blocos.any(func(b: Array) -> bool: return b[0] == n and b[1].has_point((a[0] as Transform2D).origin)))), "as plantas em volta das construções também rareiam de longe, medidas do lugar certo")
	var boi := Node3D.new()
	p.add_child(boi)
	var anda := Malhas.vaca(boi, "gir")
	var ritmo: Malhas.Ritmo = anda.get_child(-1)
	var passos_dados := []
	for longe: float in [5.0, 20.0, 60.0]:
		boi.global_position = p.camera.global_position + Vector3(longe, 0, 0)
		ritmo.junto = 0.0
		var n := 0
		for i in 60:
			ritmo._process(1.0 / 60.0)
			n += int(ritmo.junto == 0.0)
		passos_dados.append(n)
	ok(passos_dados == [60, 30, 15], "a vaca longe se mexe com menos passos: %s por segundo" % str(passos_dados))
	p.free()
	m._prefs._qualidade.item_selected.emit(Qualidade.ALTA)
	m._prefs._limite.item_selected.emit(2)
	ok(Engine.max_fps == 60, "o limite de imagens vale na hora")
	Rede.qualidade = Qualidade.MEDIA
	Rede.limite_fps = 0
	Rede.carregar()
	ok(Rede.qualidade == Qualidade.ALTA and Rede.limite_fps == 60, "a escolha fica salva")
	m._prefs._limite.item_selected.emit(0)
	m._prefs._qualidade.item_selected.emit(Qualidade.MEDIA)
	_tecla(KEY_F11)
	await get_tree().process_frame
	ok(Rede.tela_cheia and m._prefs._cheia.text.begins_with("Sair"), "F11 liga a tela cheia")
	_tecla(KEY_F11)
	await get_tree().process_frame
	ok(not Rede.tela_cheia, "e desliga")
	_tecla(KEY_ESCAPE)
	await get_tree().process_frame
	ok(not m._prefs.visible, "o ESC fecha as preferências")
	m.free()
	# de verdade, trocando de cena: a fazenda já abre com a qualidade escolhida
	var de_antes := Rede.abrir_cena
	Rede.qualidade = Qualidade.BAIXA
	var eu := get_tree().current_scene
	Rede.abrir_cena = func(c: String) -> void:
		get_tree().current_scene = null      # a cena do teste continua viva
		get_tree().change_scene_to_file(c)
	await Rede.abrir_prototipo()
	var aberta := get_tree().current_scene as Prototipo
	ok(aberta != null and aberta.get_viewport().scaling_3d_scale == 0.75 and aberta.ceu._sol.directional_shadow_max_distance == 35.0, "ao abrir, a fazenda já vem na qualidade escolhida")
	Guardado.apagar()
	if aberta:
		aberta._pronto = false
		aberta.free()
	get_tree().current_scene = eu
	Rede.abrir_cena = de_antes
	Rede.no_prototipo = false
	Rede.qualidade = Qualidade.MEDIA


func _casa() -> void:
	print("A casa por dentro")
	var q := CharacterBody3D.new()
	q.collision_mask = 1 | 16 | Praca.CAMADA
	Malhas.colisao(q, Vector3(0.6, 1.7, 0.6), Vector3(0, 0.85, 0))
	var ps := Paisagem.new()
	ps.quem = func() -> Node3D: return q
	add_child(ps)
	add_child(q)
	for n in 4:
		ps.promover(n)
		q.global_position = ps.porta() + Vector3(0, 0.1, 1.2)
		q.rotation.y = PI
		ok(not ps.na_porta(q), "casa %d: de costas para a porta, nada" % n)
		q.rotation.y = 0.0
		ok(ps.na_porta(q), "de frente, dá para entrar")
		ps.passar_porta(q, "Ana")
		var corpo: Rect2 = Interior.CORPO[n]
		var sala := Rect2(corpo.position + Vector2(ps._casa.position.x, ps._casa.position.z), corpo.size)
		var onde := func() -> Vector2: return Vector2(q.global_position.x, q.global_position.z)
		ok(ps.dentro and sala.has_point(onde.call()) and "Fazenda de\nAna" in ps._interior.find_children("*", "Label3D", true, false).map(func(l: Label3D) -> String: return l.text), "por dentro, com o nome do dono na parede")
		await passos(0.1)
		var de := q.global_position
		var fugiu := []
		for a in 12:
			q.global_position = de
			_andar_reto(q, Vector3.FORWARD.rotated(Vector3.UP, a * TAU / 12.0), 6.0)
			_andar_reto(q, Vector3.FORWARD.rotated(Vector3.UP, a * TAU / 12.0 + 1.9), 6.0)
			if not sala.has_point(onde.call()) or absf(q.global_position.y - Interior.PISO[n]) > 0.15:
				fugiu.append([a, q.global_position])
		ok(fugiu.is_empty(), "ninguém atravessa as paredes nem sobe nos móveis %s" % [fugiu])
		q.global_position = de
		ps.passar_porta(q)
		ok(not ps.dentro and ps._interior == null and not Paisagem.casa_em(n).has_point(onde.call()), "e sai na frente da porta")
		await passos(0.05)
	ps.free()
	q.free()
	# na fazenda
	var p := Prototipo.new()
	p.robo = true
	add_child(p)
	await passos(0.1)
	p.jogador.global_position = p.paisagem.porta() + Vector3(0, 0.1, 1.0)
	p.jogador.rotation.y = 0.0
	p._mirar()
	ok(p.alvo == "porta" and p.telas._comandos() == [["E", "Entrar em casa"]], "a dica aparece de frente para a porta")
	p.usar()
	p._mirar()
	ok(p.paisagem.dentro and p.alvo == "", "e o E entra")
	var salvo := Guardado.fotografar(p)
	p.jogador.rotation.y = PI
	p._mirar()
	ok(p.telas._comandos() == [["E", "Sair de casa"]], "e sai")
	p.usar()
	ok(not p.paisagem.dentro, "pela mesma porta")
	Guardado.por(p, salvo)
	ok(not Paisagem.casa_em(0).has_point(Vector2(p.jogador.position.x, p.jogador.position.z)), "quem salvou lá dentro volta do lado de fora")
	p.jogador.global_position = Vector3(0, 0.1, -42)
	_andar_reto(p.jogador, Vector3.FORWARD, 5.0)
	ok(p.jogador.global_position.z > Paisagem.casa_em(0).end.y - 0.1, "e ninguém atravessa a casa por fora")
	p.free()


func _pracinha() -> void:
	print("Pracinha")
	var p := Prototipo.new()
	p.robo = true
	add_child(p)
	await passos(0.1)
	var pr := p.paisagem.praca
	pr.conferir()
	ok(pr.patente == 0 and pr.enfeites.all(func(e: StaticBody3D) -> bool: return e.visible), "a praça aparece inteira")
	p.jogador.global_position = Praca.CENTRO + Vector3(0, 0.1, Praca.RAIOS[0] * 0.62)
	_andar_reto(p.jogador, Vector3.FORWARD, 3.0)
	ok(absf(p.jogador.global_position.z) > 0.4 or absf(p.jogador.global_position.x - Praca.CENTRO.x) > 0.4, "e o jogador não atravessa o meio dela")
	p._curral.position = Praca.CENTRO
	pr.conferir()
	ok(not pr.enfeites[0].visible, "ela abre espaço para a vaca")
	p._curral.position = Vector3(20, 0, 20)
	p.jogador.global_position = Praca.CENTRO + Vector3(0, 0.1, 0)
	pr.conferir()
	ok(not pr.enfeites[0].visible, "não volta em cima do jogador")
	p.jogador.global_position = Vector3(25, 0.1, 20)
	pr.conferir()
	ok(pr.enfeites[0].visible and pr.enfeites[0].collision_layer == Praca.CAMADA, "e volta quando ele sai")
	p.free()


func _atualizar_com_servidor(minha: String) -> void:
	var t := m._atualize
	Rede._espera_versao = 0.0
	ok(await _ate(func() -> bool: return Rede.minima == minha) and not t.visible and Rede.site == "https://site.exemplo", "na versão certa, nada muda")
	ok((await Rede._pedir("/fazendas")).codigo == 200, "e o servidor responde")
	ProjectSettings.set_setting("application/config/version", "0.0.9")
	Rede.minima = ""
	ok((await Rede._pedir("/fazendas")).codigo == 426, "com o jogo antigo, o servidor recusa")
	m.jogar()
	ok(t.visible and not m._abrindo, "a tela de atualizar aparece, e a fazenda não abre")
	ok("está salva" in t._texto.text and minha in t._texto.text and "0.0.9" in t._texto.text, "ela diz as duas versões")
	Rede._exigir("77.0.0")
	ok(t.visible and "77.0.0" in t._texto.text and not minha in t._texto.text, "se sai outra versão com a tela aberta, o número acompanha")
	Rede._exigir(minha)
	_tecla(KEY_ESCAPE)
	await get_tree().process_frame
	ok(t.visible and t._atualizar.text == "Atualizar agora" and not t._pede.visible, "o ESC não escapa, e o botão é de atualizar")
	await _atualizar_sozinho(t)
	ok((await Rede._pedir("/fazendas")).codigo == 0, "o jogo antigo não insiste com o servidor")
	Rede.minima = ""
	Rede.carregar()
	ok(Rede.velha(), "a exigência fica guardada: abrir sem internet não adianta")
	_abrir_menu()
	await get_tree().process_frame
	ok(m._atualize.visible, "e ao abrir de novo, a tela já aparece")
	ProjectSettings.set_setting("application/config/version", "99.0.0")
	ok(not Rede.velha(), "uma versão mais nova que a do site joga normalmente")
	Rede.gravar()
	ok(not m._atualize.visible, "e a tela sai se o servidor deixar de exigir")


func _conta() -> void:
	print("Conta: o jogo usa o acesso que o lançador deixou")
	_abrir_menu()
	var pid := await _subir_servidor()
	if pid > 0:
		await _conta_com_servidor()
	m.free()
	DirAccess.remove_absolute(Rede.conta_em)
	_baixar_servidor(pid)
	Rede.carregar()


## Fecha o jogo e abre de novo, lendo tudo do disco.
func _abrir_com_conta() -> void:
	m.free()
	Rede.carregar()
	_abrir_menu()
	await _ate(func() -> bool: return not Rede._falta_conta() and not Rede._ligando, 14.0)
	await get_tree().process_frame


## O nome era escolhido no jogo antigo. Quem já tem continua com ele.
func _dar_nome(n: String) -> Dictionary:
	var r := await Rede._pedir("/nome", {"chave": Rede.chave, "nome": n})
	if r.codigo == 200:
		Rede.nome = r.dados.nome
		Rede.gravar()
	return r


func _conta_com_servidor() -> void:
	await _dar_nome("Rita")
	var chave := Rede.chave
	var numero := Rede.jogador()
	var a1 := "1".repeat(64)
	await _entrar_na_conta("rita", a1)
	ok(Rede.acesso == "" or not Rede.pronta(), "sem a resposta da conta, a fazenda espera")
	await _abrir_com_conta()
	ok(Rede.na_conta() and Rede.pronta() and Rede.jogador() == numero and Rede.nome == "Rita", "o jogador deste computador passa a ser o da conta, com o nome e a mesma fazenda")
	ok(not m._conta.visible and not m._entre.visible and _botao("Sair da conta") != null, "sem pergunta nenhuma, e dá para sair da conta")
	ok(not a1 in FileAccess.get_file_as_string(Rede.arquivo), "o acesso não é copiado para o arquivo do jogador")

	# sem o acesso, a chave antiga não serve
	Rede.acesso = ""
	Rede.conta = ""
	await _dar_nome("Ladra")
	ok("é de uma conta" in Rede.presa and Rede.nome == "Rita" and "é de uma conta" in m._quem.text, "a chave antiga não abre mais este jogador, e o menu explica por quê")

	# outro computador, com outro jogador
	DirAccess.remove_absolute(Rede.conta_em)
	Rede.carregar()
	Rede.novo_jogador()
	await _dar_nome("Beto")
	var beto := Rede.chave
	var a2 := "2".repeat(64)
	await _entrar_na_conta("rita", a2)
	await _abrir_com_conta()
	ok(Rede.nome == "Rita" and Rede.jogador() == numero and m._conta.visible and "Beto" in m._conta._texto.text and "Rita" in m._conta._texto.text, "a conta já tinha a Rita: o jogo mostra os dois e pergunta")
	m.jogar()
	ok(m._conta.visible and not m._abrindo, "e espera a resposta")
	await m._conta._escolher(false)
	ok(not m._conta.visible and Rede.nome == "Rita", "escolher a da conta fica com ela")
	await _abrir_com_conta()
	ok(not m._conta.visible and Rede.nome == "Rita", "e a pergunta não volta")

	# saiu pelo lançador
	DirAccess.remove_absolute(Rede.conta_em)
	await _abrir_com_conta()
	ok(Rede.conta == "" and Rede.nome == "Beto" and Rede.chave == beto, "saindo da conta, volta o Beto")
	await _entrar_na_conta("rita", a2)
	await _abrir_com_conta()
	await m._conta._escolher(true)
	ok(Rede.nome == "Beto" and Rede.jogador() == beto.sha256_text().left(24) and Rede.outro == "", "a pessoa pode ficar com o Beto na conta")
	DirAccess.remove_absolute(Rede.conta_em)
	await _abrir_com_conta()
	ok(Rede.conta == "" and Rede.nome == "" and Rede.chave != beto, "saindo agora, o Beto é da conta, e começa um jogador novo")

	# a fazenda abriu antes de a conta responder
	await _entrar_na_conta("rita", a2)
	m.free()
	Rede.carregar()
	var antes := Rede.jogador()
	Rede._ligar()
	Rede.no_prototipo = true
	await passos(2.0)
	OS.delay_msec(300)
	await passos(0.5)
	ok(Rede.jogador() == antes, "com a fazenda aberta, o dono dos arquivos não troca no meio")
	Rede.no_prototipo = false
	_abrir_menu()
	ok(await _ate(func() -> bool: return Rede.na_conta(), 14.0) and Rede.nome == "Beto", "na volta ao menu, a conta se acerta")

	# os pedidos de apagar
	Rede.tirar_mapa = true
	Rede.tirar_passos = true
	Rede._espera_envio = 0.0
	ok(await _ate(func() -> bool: return not Rede.tirar_mapa and not Rede.tirar_passos, 14.0), "o pedido de apagar de uma versão antiga chega ao servidor")
	var de := Rede.jogador()
	_botao("Apagar meus dados").pressed.emit()
	ok(m._pergunta.visible and Rede.nome == "Beto", "apagar os dados pede um segundo clique")
	await m._apagar_dados()
	ok(Rede.nome == "" and Rede.jogador() == de and "foram apagados" in m._p_texto.text and not m._p_sim.visible, "o nome sai, e a fazenda continua sendo a mesma")
	m._pergunta.visible = false

	# desconectado pela página da conta
	await Rede._pedir("/teste/acesso", {"acesso": a2})
	await _dar_nome("Beto Novo")
	ok("saiu da" in Rede.presa and not FileAccess.file_exists(Rede.conta_em), "computador desconectado não muda mais nada")

	# sem conta, ninguém joga
	Rede.exige_conta = true
	m.free()
	Rede.carregar()
	_abrir_menu()
	await get_tree().process_frame
	m.jogar()
	_tecla(KEY_ESCAPE)
	await get_tree().process_frame
	ok(m._entre.visible and not m._abrindo and "Baixar o lançador" in m._entre._ir.text and "guardada" in m._entre._texto.text, "sem entrar na conta, a fazenda não abre, e a tela diz o que fazer")
	Rede.servidor += "0"
	await _entrar_na_conta("rita", "8".repeat(64))
	m.free()
	Rede.carregar()
	_abrir_menu()
	await get_tree().process_frame
	ok(not m.ocupado(), "quem já entrou joga até sem internet")
	Rede.servidor = Rede.servidor.trim_suffix("0")
	Rede.exige_conta = false

	# servidor que ainda não conhece as contas
	DirAccess.remove_absolute(Rede.conta_em)
	Rede.conta = ""
	Rede.novo_jogador()
	Rede.acesso = "3".repeat(64)
	ok(Rede.parada(), "enquanto a conta não responde, nada vai pela metade")
	Rede._sem_contas = true
	ok(not Rede.parada() and Rede.pronta(), "com o servidor antigo, tudo segue como antes")


var _pc := "user://pc_%d" % OS.get_process_id()


## Várias pessoas no mesmo computador: nenhuma conta vê, joga ou muda o que é da outra.
func _contas() -> void:
	print("Várias contas no mesmo computador")
	_abrir_menu()
	var pid := await _subir_servidor()
	var antes := [Rede.arquivo, Salvo.arquivo, Rede.pasta, Rede.conta_em]
	var recarregar := Rede.recarregar
	Rede.recarregar = func() -> void: _recarregou = true
	if pid > 0:
		await _contas_com_servidor()
	if is_instance_valid(m):
		m.free()
	Rede.exige_conta = false
	Rede.recarregar = recarregar
	_limpar_pasta(_pc)
	DirAccess.remove_absolute(Rede.conta_em)
	Rede.carregar()
	Rede.arquivo = antes[0]
	Salvo.arquivo = antes[1]
	Rede.pasta = antes[2]
	Rede.conta_em = antes[3]
	_baixar_servidor(pid)
	Rede.carregar()


## O lançador entra na conta e abre o jogo. Vazio: ninguém entrou.
func _abrir_como(usuario: String, acesso := "") -> void:
	if usuario != "":
		var f := FileAccess.open(Rede.conta_em, FileAccess.WRITE)
		f.store_string(JSON.stringify({"acesso": acesso, "usuario": usuario}))
		f.close()
	elif FileAccess.file_exists(Rede.conta_em):
		DirAccess.remove_absolute(Rede.conta_em)
	await _abrir_de_novo()


func _abrir_de_novo() -> void:
	m.free()
	_recarregou = false
	Rede.carregar()
	_abrir_menu()
	await _assentar()


func _assentar() -> void:
	await _ate(func() -> bool: return _recarregou or not m._entre._esperando and not Rede._ligando, 14.0)
	while _recarregou:
		_recarregou = false
		_abrir_menu()
		await _ate(func() -> bool: return _recarregou or not m._entre._esperando and not Rede._ligando, 14.0)
	await get_tree().process_frame


func _responder(minha: bool) -> void:
	await m._conta._escolher(not minha)
	await _assentar()


## Joga um pouco na fazenda de quem entrou e sai: ela salva sozinha.
func _jogar(dinheiro: float) -> void:
	var p := Prototipo.new()
	add_child(p)
	p.telas.fechar()
	p.dinheiro = dinheiro
	p.tempo = 10.0
	p.free()


func _dinheiro() -> float:
	return Guardado.ler().get("dinheiro", -1.0)


func _contas_com_servidor() -> void:
	var a := {}
	for n: String in ["natan", "natanael", "bia", "caio"]:
		a[n] = n.sha256_text()
		await Rede._pedir("/teste/acesso", {"acesso": a[n], "conta": n})
	# o computador de quem jogava antes das contas, com uma fazenda do Speed run que a 0.23 deu à primeira conta que entrou
	DirAccess.make_dir_recursive_absolute(_pc)
	Rede.arquivo = _pc + "/jogador.cfg"
	Salvo.arquivo = _pc + "/partida.save"
	Rede.pasta = _pc + "/enviar"
	Rede.conta_em = _pc + "/conta.json"
	Rede.carregar()
	await _dar_nome("Natanael")
	var antiga := Salvo.selar({"formato": Salvo.FORMATO, "partida": {"tempo": 2000.0, "faturamento": 4321.0}})
	var f := FileAccess.open(Salvo.arquivo, FileAccess.WRITE)
	f.store_buffer(antiga)
	f.close()
	var chave := Rede.chave
	var natanael := Rede.jogador()
	await Rede._pedir("/conta", {"acesso": a.natan, "chave": chave})
	Rede.conta = natanael
	Rede.acesso_de = str(a.natan).sha256_text()
	Rede.gravar()
	Rede.exige_conta = true

	await _abrir_como("")
	ok(m._entre.visible and Rede.parada() and Rede.chave == chave and (await Rede._pedir("/nome", {"chave": chave, "nome": "X Y Z"})).codigo == 0, "sem entrar, nada sai em nome de quem jogava aqui")

	await _abrir_como("natan", a.natan)
	var tc := m._conta
	ok(tc.visible and tc._titulo.text == TelaConta.ACHADA and "Natanael" in tc._texto.text and "natan" in tc._texto.text and "4.321" in tc._texto.text, "o jogo pergunta de quem é a fazenda que já estava aqui")
	m.jogar()
	ok(not m._abrindo, "sem resposta, ninguém joga")
	await _abrir_de_novo()
	ok(m._conta.visible, "fechar o jogo sem responder não decide nada")
	await _responder(false)
	ok(Rede.na_conta() and Rede.jogador() != natanael and Rede.nome == "" and not m.ocupado(), "quem diz que não é dele ganha um jogador novo, e já pode jogar")
	var natan := Rede.jogador()
	_jogar(77.0)
	ok(_dinheiro() == 77.0 and FileAccess.get_file_as_bytes(_pc + "/partida.save") == antiga, "a fazenda dele salva, e a antiga não muda")

	await _abrir_como("natanael", a.natanael)
	ok(m._conta.visible and "Você entrou como:  natanael" in m._conta._texto.text and _dinheiro() < 0.0, "a outra conta também é perguntada, e não vê nada do Natan")
	await _responder(true)
	ok(Rede.jogador() == natanael and Rede.nome == "Natanael" and FileAccess.get_file_as_bytes(Salvo.caminho("corrida")) == antiga, "e recebe o nome e a fazenda antiga, guardada na pasta dela")
	ok(not m.ocupado() and not FileAccess.file_exists(_pc + "/partida.save") and not FileAccess.file_exists(_pc + "/jogador.cfg"), "sem mais perguntas, e nada dela fica solto no computador")
	_jogar(500.0)

	await _abrir_como("natan", a.natan)
	ok(Rede.jogador() == natan and _dinheiro() == 77.0 and not m.ocupado(), "o Natan volta para a fazenda dele")
	var srv := Rede.servidor
	Rede.servidor = "http://127.0.0.1:9"
	Rede.limite = 1.0
	await _abrir_como("natanael", a.natanael)
	ok(Rede.nome == "Natanael" and _dinheiro() == 500.0 and not m.ocupado(), "sem internet, a troca também abre a fazenda certa")
	await _abrir_como("caio", a.caio)
	m.jogar()
	ok(m._entre.visible and "CAIO" in m._entre._titulo.text and not m._abrindo and _dinheiro() < 0.0, "e a primeira vez de uma conta espera a internet, sem mostrar a fazenda de ninguém")
	Rede.servidor = srv
	Rede.limite = 0.0
	Rede._espera_conta = 0.0
	await _assentar()
	ok(not m.ocupado() and Rede.nome == "", "quando ela volta, a conta nova começa do zero, sem pergunta nenhuma")

	# o lançador entra em outra conta com o jogo aberto
	await _abrir_como("natan", a.natan)
	f = FileAccess.open(Rede.conta_em, FileAccess.WRITE)
	f.store_string(JSON.stringify({"acesso": a.natanael, "usuario": "natanael"}))
	f.close()
	await Rede._pedir("/teste/acesso", {"acesso": a.natan})
	await _dar_nome("Natan Dois")
	ok(Rede.usuario() == "natan" and Rede.presa != "" and "natanael" in FileAccess.get_file_as_string(Rede.conta_em), "perder o acesso não tira a outra conta do lançador")

	# sair pelo menu
	await _abrir_como("natanael", a.natanael)
	_botao("Sair da conta").pressed.emit()
	ok(m._pergunta.visible and "natanael" in m._p_texto.text, "sair da conta pede um segundo clique")
	await m._sair_da_conta()
	await _assentar()
	ok(m._entre.visible and Rede.nome == "" and _dinheiro() < 0.0 and not FileAccess.file_exists(Rede.conta_em), "sair fecha a fazenda, e o próximo não vê nada dela")
	await _abrir_como("natanael", a.natanael)
	ok(_dinheiro() == 500.0, "e ela volta ao entrar de novo")

	# a partida que uma versão anterior guardou à parte, com o número do jogador
	DirAccess.rename_absolute(Salvo.caminho("corrida"), _pc + "/partida.save." + natanael)
	await _abrir_de_novo()
	ok(FileAccess.get_file_as_bytes(Salvo.caminho("corrida")) == antiga and not FileAccess.file_exists(_pc + "/partida.save." + natanael), "a fazenda antiga deixada à parte também volta para a dona")


func _som() -> void:
	print("Sons")
	var p := Prototipo.new()
	p.robo = true
	add_child(p)
	var s := Som.eu()
	await passos(0.3)
	for n: String in Som.SONS:
		ok(Som.SONS[n].arquivos.all(func(a: String) -> bool: return s._abrir(a) != null), "os arquivos de \"%s\" existem" % n)
	ok(Som.FUNDO.keys().all(func(n: String) -> bool: return s._abrir(n + ".ogg").loop), "os sons de fundo repetem")
	var calar := func() -> void:
		for t in s._vozes:
			t.stop()
		s._ultimo.clear()
	var o := s._ouvido()
	for n: String in ["vaca", "jato", "moeda", "partida"]:
		var a: float = Som.SONS[n].alcance
		calar.call()
		var longe := Som.aqui(n, o + Vector3(a + 0.5, 0, 0))
		var perto := Som.aqui(n, o + Vector3(a - 0.5, 0, 0))
		ok(not longe and perto, "\"%s\" só toca a menos de %d m" % [n, a])
	ok(s._vozes.all(func(t: AudioStreamPlayer3D) -> bool: return not t.playing or t.max_distance > 0.0), "todo som do mundo tem um alcance")
	calar.call()
	for i in 50:
		s._ultimo.clear()
		for n: String in ["jato", "por", "tirar", "vaca", "passo", "moeda", "despejar", "partida"]:
			Som.aqui(n, o)
	var t := s.tocando()
	ok(t.size() <= Som.VOZES and t.count("vaca") == 1 and t.count("jato") <= 2, "400 pedidos de uma vez: %d sons, uma vaca só" % t.size())
	ok("moeda" in t, "com tudo ocupado, o som importante entra no lugar do passo")
	calar.call()
	ok(Som.aqui("vaca", o) and not Som.aqui("vaca", o), "a mesma coisa não repete colada")
	# a volta contínua: 200 esteiras são um som só, o da mais perto
	var fila: Array[Node3D] = []
	for i in 200:
		var e := Node3D.new()
		p.add_child(e)
		e.global_position = o + Vector3(4.0 + i, 0, 0)
		fila.append(e)
		Som.fonte(e, "esteira")
	await passos(0.6)
	ok(s.tocando().count("esteira") == 1 and s._voltas.esteira[0][1] == fila[0], "200 esteiras: um som, na mais perto")
	var t0 := Time.get_ticks_usec()
	for i in 20:
		s._escolher()
	var ms := (Time.get_ticks_usec() - t0) / 20000.0
	ok(ms < 1.0, "escolher entre 200 esteiras leva %.2f ms, 5 vezes por segundo" % ms)
	for e in fila:
		e.global_position.x += 30.0
	await passos(1.2)
	ok(s.tocando().count("esteira") == 0, "longe de todas, a esteira para")
	for e in fila:
		e.free()
	await passos(0.4)
	ok(s._fontes.esteira.all(func(f: Array) -> bool: return is_instance_valid(f[0])), "o que foi demolido sai da lista")
	# o fundo
	Som.ambiente(12.0)
	s._passar_fundo(5.0)
	ok(s._fundo.passaros.volume_linear > 0.0 and s._fundo.grilos.volume_linear == 0.0, "de dia, pássaros")
	Som.ambiente(0.0)
	s._passar_fundo(5.0)
	ok(s._fundo.passaros.volume_linear == 0.0 and s._fundo.grilos.volume_linear > 0.0, "de noite, grilos")
	var fora: float = s._fundo.vento.volume_linear
	Som.ambiente(0.0, true)
	s._passar_fundo(5.0)
	ok(s._fundo.vento.volume_linear < fora * 0.5, "dentro de casa, o fundo fica baixo")
	# o volume
	var antes: float = Rede.volume_sons
	Rede.volume_sons = 0.0
	s._volumes()
	ok(AudioServer.is_bus_mute(AudioServer.get_bus_index("Sons")), "com o volume em zero, nada soa")
	Rede.volume_sons = 0.35
	Rede.gravar()
	Rede.volume_sons = 1.0
	Rede.carregar()
	ok(is_equal_approx(Rede.volume_sons, 0.35), "o volume escolhido fica salvo")
	Rede.volume_sons = antes
	Rede.gravar()
	# a esteira comprida soa do ponto dela mais perto do jogador
	calar.call()
	var pai := Node3D.new()
	p.add_child(pai)
	pai.global_position = o
	var c := Som.Caminho.new()
	c.pontos.assign([Vector3(-40, 0, 3), Vector3(40, 0, 3), Vector3(40, 0, 60)])
	pai.add_child(c)
	c.chegar(o)
	ok(c.global_position.distance_to(o + Vector3(0, 0, 3)) < 0.01, "a esteira de 80 m soa ao lado do jogador, e não no meio dela")
	pai.free()
	# a porta, e as habilidades com um som para ligar e outro para desligar
	p.paisagem.passar_porta(p.jogador)
	ok("porta" in s.tocando(), "a porta soa ao entrar")
	calar.call()
	await passos(0.4)
	p.paisagem.passar_porta(p.jogador)
	ok("porta" in s.tocando(), "e ao sair")
	p.telas.arvore()
	var liga: Array = p.telas.find_children("*", "Button", true, false).filter(func(x: Button) -> bool: return x.has_meta("toca") and not x.disabled)
	var era := p.planta.skill.size()
	s._ultimo.clear()
	for t2 in s._telas:
		t2.stop()
	liga[0].pressed.emit()
	ok(p.planta.skill.size() == era + 1 and s._ultimo.has("ligar") and not s._ultimo.has("clique"), "ligar uma habilidade tem o seu som, no lugar do clique")
	liga[0].pressed.emit()
	ok(p.planta.skill.size() == era and s._ultimo.has("desligar"), "e desligar, outro")
	p.telas.fechar()
	var b := Button.new()
	for i in 3:
		Estilo.botao(b, Color.RED)
	ok(b.pressed.get_connections().size() == 1, "o botão repintado clica uma vez só")
	b.free()
	p.free()


func _ceu_novo() -> void:
	print("Céu")
	var c := CeuMelhorado.new()
	add_child(c)
	ok(c._amb.sky.sky_material == c._mat, "o céu tem nuvens")
	var v := func(nome: String) -> Variant: return c._mat.get_shader_parameter(nome)
	for h: float in [0.0, 6.0, 9.0, 12.0, 17.5, 18.0, 21.0]:
		c.atualizar(h)
		ok(v.call("dir_sol").dot(c._sol.global_basis.z) > 0.999, "%sh: o sol aparece de onde vem a luz dele" % h)
		ok(v.call("nuvem").get_luminance() > v.call("nuvem_sombra").get_luminance(), "e a nuvem é mais clara do lado do sol")
	c.atualizar(17.5)
	ok(v.call("cor_sol").get_luminance() > 0.5 and v.call("brilho") > 0.3, "no fim da tarde o sol é claro e brilha")
	c.atualizar(12.0)
	ok(v.call("brilho") == 0.0, "e ao meio-dia o brilho do horizonte some")
	c.atualizar(0.0)
	var cedo: Vector2 = v.call("vento")
	c.atualizar(24.0)
	var volta: Vector2 = v.call("vento") - cedo
	ok(volta.is_equal_approx(volta.round()), "as nuvens não pulam à meia-noite")
	c.free()


func _atualizar() -> void:
	print("Atualização obrigatória")
	var minha := Rede.versao()
	_abrir_menu()
	var pid := await _subir_servidor()
	if pid > 0:
		await _atualizar_com_servidor(minha)
	ProjectSettings.set_setting("application/config/version", minha)
	Rede.minima = ""
	Rede.site = ""
	if is_instance_valid(m):
		m.free()
	_baixar_servidor(pid)


## O jogo troca os próprios arquivos. Aqui, dois arquivos de mentira no lugar dele.
func _atualizar_sozinho(t: TelaAtualizar) -> void:
	var a := t._dentro
	ok(await a.atualizar() != "" and not a.pode, "no editor, o jogo não troca nada")
	var livre := TCPServer.new()
	livre.listen(0, "127.0.0.1")
	var porta := livre.get_local_port()
	livre.stop()
	var pid := OS.create_process(OS.get_environment("PYTHON") if OS.has_environment("PYTHON") else "python3", [ProjectSettings.globalize_path("res://testes/site_falso.py"), str(porta), Rede.minima])
	a.pode = true
	a.site = "http://127.0.0.1:%d" % porta
	a.ficha = ProjectSettings.globalize_path("user://teste_ficha.json")
	a.exe = ProjectSettings.globalize_path("user://teste_troca/Jogo.x86_64")
	Rede.compra = ""
	DirAccess.make_dir_recursive_absolute(a.exe.get_base_dir())
	var por := func(c: String, texto: String) -> void: FileAccess.open(c, FileAccess.WRITE).store_string(texto)
	var tem := func(c: String) -> String: return FileAccess.get_file_as_bytes(c).slice(0, 10).get_string_from_utf8()
	var arquivos := func() -> int: return DirAccess.get_files_at(a.exe.get_base_dir()).size()
	por.call(a.exe, "motor velho")
	por.call(a.pck(), "jogo velho")
	ok(await _ate(func() -> bool: return (await a._pedir(a.site + "/versao.json")).codigo == 200), "site de mentira de pé")

	await t._ir()
	ok(t._pede.visible and "Cole o seu cupom" in t._erro.text and not t._atualizar.disabled, "sem cupom, a tela pede o cupom")
	t._campo.text = "ABCD"
	await t._usou_cupom()
	ok("16 letras" in t._erro.text and Rede.compra == "", "cupom curto nem sai daqui")
	ok(a.usar_cupom("zzzz-2345-efgh-6789") and await a.atualizar() == Atualizador.SEM_CUPOM and "não vale" in a.recusa and Rede.compra == "", "cupom errado é esquecido")
	ok(tem.call(a.exe) == "motor velh" and tem.call(a.pck()) == "jogo velho" and arquivos.call() == 2, "e nada foi trocado")

	por.call(a.ficha, JSON.stringify({"chave": "ABCD2345EFGH6789"}))
	a.recusa = ""
	await a._pedir(a.site + "/torto")
	ok("estragado" in await a.atualizar() and tem.call(a.pck()) == "jogo velho" and arquivos.call() == 2, "arquivo estragado não entra, e não sobra lixo")
	await a._pedir(a.site + "/certo")
	ok(a._trocar([a.pck(), a.exe]) != "" and tem.call(a.exe) == "motor velh" and tem.call(a.pck()) == "jogo velho", "se a troca falha, volta tudo ao que era")
	var partes := []
	a.andou.connect(func(_t: String, p: float) -> void: partes.append(p))
	ok(await a.atualizar() == "" and tem.call(a.exe) == "motor novo" and tem.call(a.pck()) == "jogo novoj" and arquivos.call() == 2, "com o cupom que o lançador guardou, troca os dois arquivos")
	ok(partes[-1] == 1.0 and partes.min() >= 0.0 and partes.max() <= 1.0, "a barra anda até o fim")
	ok(OS.get_name() != "Linux" or FileAccess.get_unix_permissions(a.exe) & 0x40, "o programa novo pode ser executado")
	var site_antes := Rede.site
	Rede.site = a.site
	await Rede._avisar_site("/api/sair", {"acesso": "9".repeat(64)})
	Rede.site = site_antes
	ok((await a._pedir(a.site + "/pedidos")).dados.saiu == ["9".repeat(64)], "ao sair da conta, o jogo avisa o site")
	por.call(a.pck(), "jogo velho")
	DirAccess.remove_absolute(a.ficha)
	ok(a.usar_cupom("abcd-2345-efgh-6789") and await a.atualizar() == "", "o cupom digitado também serve")
	ok((await a._pedir(a.site + "/pedidos")).dados.pedidos.slice(-1) == ["jogo.pck"] and (await a._pedir(a.site + "/pedidos")).dados.pedidos.count("motor.gz") == 1, "o que não mudou não é baixado de novo")
	Rede.compra = ""
	Rede.carregar()
	ok(Rede.compra == "ABCD2345EFGH6789", "e ele fica guardado para a próxima")
	OS.kill(pid)
	OS.delay_msec(200)
	ok("internet" in await a.atualizar(), "site fora do ar: avisa e deixa tentar de novo")
	Rede.compra = ""
	Rede.gravar()
	for c: String in DirAccess.get_files_at(a.exe.get_base_dir()):
		DirAccess.remove_absolute(a.exe.get_base_dir().path_join(c))
	DirAccess.remove_absolute(a.exe.get_base_dir())
	await get_tree().process_frame


## O que anda nas esteiras, na fazenda completa.
func _fluidez() -> void:
	print("\n== Fluidez ==")
	var p := Prototipo.new()
	add_child(p)
	p.telas.fechar()
	await p.partir_completa()
	p.telas.fechar()
	await passos(6.0)
	# cada máquina tem o seu som, e só soa a que trabalha
	var soa := Som.eu()
	for tipo: String in Maquinas.SOM:
		var n := p.planta.fichas.keys().filter(func(q: String) -> bool: return p.planta.fichas[q].tipo == tipo)
		ok(not n.is_empty() and n.all(func(q: String) -> bool: return soa._fontes[Maquinas.SOM[tipo]].any(func(x: Array) -> bool: return is_same(x[0], p.linhas.pecas[q]))), "o som de \"%s\" sai de cada uma das %d" % [tipo, n.size()])
	var anda: String = p.planta.fichas.keys().filter(func(q: String) -> bool: return p.planta.fichas[q].tipo == "envase" and p.planta.fichas[q].get("anda", false))[0]
	p.camera.global_position = p.linhas.pecas[anda].global_position + Vector3(0, 1.6, 2.5)
	p.camera.make_current()
	soa._escolher()
	ok("embaladora" in soa.tocando(), "ao lado da envasadora que trabalha, ela soa")
	ok(soa._perto("esteira", 9.0, 1).size() == 1, "e a esteira dela também")
	p.planta.fichas[anda].anda = false
	ok(soa._perto("embaladora", 3.5, 1).is_empty(), "parada, ela se cala")
	p.planta.fichas[anda].anda = true
	var t0 := Time.get_ticks_usec()
	for i in 20:
		soa._escolher()
	var ms := (Time.get_ticks_usec() - t0) / 20000.0
	ok(ms < 1.5, "escolher o que soa na fábrica cheia leva %.2f ms, 5 vezes por segundo" % ms)
	# a terra das construções abre aos poucos, e fica igual
	var gs: Array[Gramado] = [Gramado.new(), Gramado.new()]
	for g in gs:
		add_child(g)
	var chao := []
	for i in 120:
		chao.append([Transform2D(i * 0.3, Vector2(i % 12 * 7 - 40, i / 12 * 7 - 35)), Vector2(4, 5)])
	for g in gs:
		g.construido = func() -> Array: return chao
		g.set_process(false)
		g.conferir()
	gs[0].conferir()
	gs[1].conferir(0.5)
	var vezes := 1
	while gs[1]._faltam:
		gs[1]._abrir(0.5)
		vezes += 1
	ok(vezes > 5 and gs[1]._voltas.size() == 120, "a terra de 120 construções abre em %d vezes, sem parar o jogo" % vezes)
	ok(gs[0]._img.get_data() == gs[1]._img.get_data(), "e fica igual à feita de uma vez")
	for g in gs:
		g.free()
	# a conta rápida das esteiras põe cada coisa no mesmo lugar que a conta ponto a ponto
	var longe := 0.0
	var linhas := 0
	for l: Dictionary in p.linhas.linhas:
		if not l.has("leva") or l.leva.is_empty() or l.leva[0][4] != "":
			continue
		linhas += 1
		var total: float = l.marcos[-1]
		for andou: float in [total * 0.371, total * 1.513, total * 7.0 + 0.31]:
			l.andou = andou
			l.posto = -1.0
			p.camera.look_at_from_position(l.trilho[0] + Vector3(0, 60, 0.1), l.trilho[0])
			p.linhas._levar(l)
			for i: int in l.quantos:
				var s: float = andou - i * total / l.quantos
				var deve := Vector3(0, -50, 0) if s < 0.0 else Linhas._no_trilho(l.trilho, fposmod(s, total)) + Vector3(0, 0.137, 0)
				var b: PackedFloat32Array = l.leva[0][3]
				var foi: Vector3 = Vector3(b[i * 12 + 3], b[i * 12 + 7], b[i * 12 + 11]) - l.leva[0][1]
				longe = maxf(longe, foi.distance_to(deve))
	ok(linhas > 5 and longe < 0.01, "o que anda na esteira está no lugar certo (%d linhas, erro de %.4f m)" % [linhas, longe])
	p._pronto = false
	p.free()
