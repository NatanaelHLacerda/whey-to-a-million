class_name TelaFazendas
extends RefCounted
## Tecla V: o navegador de fazendas. Escolher uma da lista leva o jogador até ela.

const ABAS := ["TODAS", "COM GENTE", "MINHA FAZENDA"]
const AVISO := "A sua fazenda aparece na lista e recebe visitas, mesmo quando você não está jogando. Todos veem o seu nome e o faturamento. Quem entra vê o seu personagem, a fábrica, as vacas, as skills e as missões.\nAs visitas só andam e olham: ninguém pega, vende ou muda nada."
const PORTAS := [["Aberta", "Qualquer jogador entra."], ["Campainha", "Quem chega toca e espera. Você abre com Z ou recusa com X. Se você não estiver na fazenda, ninguém entra."], ["Senha", "Só entra quem souber a senha, mesmo quando você não está jogando."]]

var hud: Hud
var fundo: Control
var _aba := 0
var _abas: Array[Button] = []
var _procura := LineEdit.new()
var _estado: Label
var _rola: ScrollContainer
var _lista: VBoxContainer
var _minha: Control
var _caras: Array[Button] = []
var _situacao: Label
var _portas: Array[Button] = []
var _porta_t: Label
var _trava: Control            # onde o dono escreve a senha
var _trava_campo: LineEdit
var _porta := 0                # a escolhida na tela: a senha só vale depois de guardada
var _pede: Control             # onde a visita escreve a senha
var _pede_t: Label
var _pede_campo: LineEdit
var _pede_f := {}
var _pede_erro: Label          # logo abaixo do campo
var _voltar: Button
var _erro: Label
var _dados: Array = []
var _pedido := 0
var _entrando := false
var _de_novo := 0.0


func _init(h: Hud) -> void:
	hud = h
	var j := hud._cortina(func() -> void: hud.abrir_fazendas(false), "VISITAR FAZENDAS", "V")
	fundo = j[0]
	var topo := HBoxContainer.new()
	topo.add_theme_constant_override("separation", 8)
	j[1].add_child(topo)
	for i in ABAS.size():
		var b := Button.new()
		b.text = ABAS[i]
		b.custom_minimum_size = Vector2(180, 44)
		b.pressed.connect(func() -> void: trocar(i))
		topo.add_child(b)
		_abas.append(b)
	_vestir_campo(_procura, "Procurar pelo nome do jogador", 16)
	_procura.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_procura.text_submitted.connect(func(_t: String) -> void:
		_procura.release_focus()
		atualizar())
	topo.add_child(_procura)
	_estado = Estilo.texto(j[1], "", 16, Estilo.TINTA_2, false, true)
	_montar_senha(j[1])
	_rola = ScrollContainer.new()
	_rola.custom_minimum_size = Vector2(960, 420)
	_rola.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	j[1].add_child(_rola)
	_lista = VBoxContainer.new()
	_lista.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lista.add_theme_constant_override("separation", 6)
	_rola.add_child(_lista)
	_montar_minha(j[1])
	fundo.visible = false


static func _vestir_campo(c: LineEdit, dica: String, maximo: int) -> void:
	c.placeholder_text = dica
	c.max_length = maximo
	c.custom_minimum_size.y = 44
	c.add_theme_font_size_override("font_size", 16)
	c.add_theme_color_override("font_color", Estilo.TINTA)
	c.add_theme_color_override("caret_color", Estilo.TINTA)
	c.add_theme_color_override("font_placeholder_color", Estilo.TINTA_2)
	for e: String in ["normal", "focus"]:
		c.add_theme_stylebox_override(e, Estilo.caixa(Estilo.CARTAO, 10, 10, Estilo.VERDE if e == "focus" else Estilo.BEIRA, 3))


## A visita chegou a uma fazenda com senha.
func _montar_senha(pai: Control) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Estilo.caixa(Color("ffe9a8"), 12, 10, Color("e09a12"), 3))
	pai.add_child(p)
	_pede = p
	var coluna := VBoxContainer.new()
	p.add_child(coluna)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	coluna.add_child(h)
	_pede_t = Estilo.texto(h, "", 17, Estilo.TINTA, true)
	_pede_t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pede_campo = LineEdit.new()
	_vestir_campo(_pede_campo, "Senha", 20)
	_pede_campo.custom_minimum_size.x = 220
	_pede_campo.text_submitted.connect(func(_t: String) -> void: entrar(_pede_f, _pede_campo.text))
	h.add_child(_pede_campo)
	for x: Array in [["Entrar", Estilo.VERDE, func() -> void: entrar(_pede_f, _pede_campo.text)], ["Cancelar", Estilo.MADEIRA, func() -> void: _pede.visible = false]]:
		var b := Button.new()
		b.text = x[0]
		b.custom_minimum_size = Vector2(110, 44)
		Estilo.botao(b, x[1], 17)
		b.pressed.connect(x[2])
		h.add_child(b)
	_pede_erro = Estilo.texto(coluna, "", 19, Color("b4281c"), true, true)
	_pede_erro.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pede_erro.visible = false
	_pede.visible = false


func _montar_minha(pai: Control) -> void:
	var h := HBoxContainer.new()
	h.custom_minimum_size = Vector2(960, 420)
	h.add_theme_constant_override("separation", 28)
	pai.add_child(h)
	_minha = h
	var esq := VBoxContainer.new()
	esq.add_theme_constant_override("separation", 10)
	h.add_child(esq)
	Estilo.texto(esq, "O SEU PERSONAGEM", 18, Estilo.TINTA, true)
	var g := GridContainer.new()
	g.columns = 5
	esq.add_child(g)
	for i in Dados.PERSONAGENS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(92, 92)
		b.focus_mode = Control.FOCUS_NONE
		b.icon = load("res://imagens/personagens/%d.png" % i)
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.pressed.connect(func() -> void:
			Rede.cara = i
			Rede.gravar()
			_pintar_minha())
		g.add_child(b)
		_caras.append(b)
	var dir := VBoxContainer.new()
	dir.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dir.add_theme_constant_override("separation", 14)
	h.add_child(dir)
	Estilo.texto(dir, "A SUA FAZENDA", 18, Estilo.TINTA, true)
	_situacao = Estilo.etiqueta(dir, "", 18, Estilo.CINZA)
	Estilo.texto(dir, AVISO, 16, Estilo.TINTA_2, false, true)
	Estilo.texto(dir, "QUEM PODE ENTRAR", 18, Estilo.TINTA, true)
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 8)
	dir.add_child(fila)
	for i in PORTAS.size():
		var b := Button.new()
		b.text = PORTAS[i][0]
		b.custom_minimum_size.y = 48
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: escolher_porta(i))
		fila.add_child(b)
		_portas.append(b)
	_porta_t = Estilo.texto(dir, "", 16, Estilo.TINTA, false, true)
	var ht := HBoxContainer.new()
	ht.add_theme_constant_override("separation", 8)
	dir.add_child(ht)
	_trava = ht
	_trava_campo = LineEdit.new()
	_vestir_campo(_trava_campo, "Escolha a senha (5 a 20 letras)", 20)
	_trava_campo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_trava_campo.text_submitted.connect(func(_t: String) -> void: _guardar_porta(2))
	ht.add_child(_trava_campo)
	var gs := Button.new()
	gs.text = "Guardar senha"
	gs.custom_minimum_size = Vector2(150, 44)
	Estilo.botao(gs, Estilo.VERDE, 17)
	gs.pressed.connect(func() -> void: _guardar_porta(2))
	ht.add_child(gs)
	_voltar = Button.new()
	_voltar.text = "Voltar para a minha fazenda"
	_voltar.custom_minimum_size.y = 52
	Estilo.botao(_voltar, Estilo.MADEIRA, 18)
	_voltar.pressed.connect(func() -> void: Rede.voltar())
	dir.add_child(_voltar)
	_erro = Estilo.texto(dir, "", 16, Color("a63a28"), true, true)


func escrevendo() -> bool:
	return fundo.visible and (_procura.has_focus() or _pede_campo.has_focus() or _trava_campo.has_focus())


func abrir() -> void:
	_erro.text = ""
	_porta = Rede.porta
	_pede.visible = false
	trocar(_aba)


func trocar(i: int) -> void:
	_aba = i
	for n in _abas.size():
		Estilo.botao(_abas[n], Estilo.VERDE if n == i else Color("a07a4c"), 17)
	_procura.visible = i != 2
	_rola.visible = i != 2
	_estado.visible = i != 2
	_minha.visible = i == 2
	_pede.visible = _pede.visible and i != 2
	if i == 2:
		_pintar_minha()
	else:
		_pintar()
		atualizar()


## A lista se renova sozinha enquanto está aberta.
func passar(dt: float) -> void:
	_de_novo -= dt
	if fundo.visible and _aba != 2 and _de_novo <= 0.0 and not _entrando:
		atualizar()


func atualizar() -> void:
	_de_novo = 10.0
	_pedido += 1
	var este := _pedido
	if not Rede.ligada():
		_estado.text = "O modo online não está ligado nesta versão do jogo."
		return
	if _dados.is_empty():
		_estado.text = "Procurando fazendas..."
	var nome := _procura.text.strip_edges()
	var d := await Rede.fazendas(nome)
	if este != _pedido:
		return
	if d.has("erro"):
		_estado.text = d.erro
		return
	_dados = d.lista
	for f: Dictionary in _dados:      # o servidor leva alguns segundos para contar quem chegou
		if f.jogador == Rede.visita.get("jogador", Rede.jogador()):
			f.gente = maxi(int(f.gente), 1)
		if f.jogador == Rede.jogador() and Rede.visita.is_empty():      # a minha, como está agora
			f.fat = Partida.faturamento
			f.missao = Partida.missao
			f.modo = Partida.modo
	_pintar()


## A minha corrida até a meta ainda está valendo?
func _corre() -> bool:
	return Rede.meu_inicio > 0.0 if not Rede.visita.is_empty() else Partida.corre()


func _pintar() -> void:
	for c in _lista.get_children():
		c.queue_free()
	var lista := _dados.filter(func(f: Dictionary) -> bool: return _aba == 0 or f.gente > 0)
	if lista.is_empty():
		_estado.text = "Nenhuma fazenda com este nome." if _procura.text.strip_edges() != "" else "Ninguém está nas fazendas agora." if _aba == 1 else "Nenhuma fazenda ainda."
	else:
		_estado.text = "%d %s. Clique em Entrar para visitar. A sua fábrica continua trabalhando enquanto você visita%s." % [lista.size(), "fazenda" if lista.size() == 1 else "fazendas", ", e o cronômetro da corrida também" if _corre() else ""]
	for f: Dictionary in lista:
		_linha(f)


func _linha(f: Dictionary) -> void:
	var p := PanelContainer.new()
	var aqui: bool = Rede.visita.get("jogador", "") == f.jogador
	var minha: bool = f.jogador == Rede.jogador()
	p.add_theme_stylebox_override("panel", Estilo.caixa(Estilo.CARTAO, 12, 8, Estilo.VERDE if aqui else Estilo.BEIRA, 3))
	_lista.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	p.add_child(h)
	var n := Estilo.etiqueta(h, "%d/12" % int(f.gente), 17, Estilo.VERDE if f.gente > 0 else Estilo.CINZA)
	n.custom_minimum_size.x = 66
	n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var modo := str(f.get("modo", ""))
	var pat := Partida.patente_de(f.fat)
	Medalha.criar(h, 38, pat).modulate.a = 0.0 if modo == "corrida" else 1.0      # o Speed run não tem patente, mas a linha fica alinhada
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	var nome := HBoxContainer.new()
	v.add_child(nome)
	nome.add_theme_constant_override("separation", 10)
	Estilo.texto(nome, "Fazenda de " + f.nome, 18, Estilo.TINTA, true)
	var tranca := int(f.get("porta", 0))
	if tranca > 0:
		Estilo.etiqueta(nome, ["", "CAMPAINHA", "SENHA"][tranca], 13, Color("b87708"))
	if Rede.MODOS.has(modo):
		Estilo.etiqueta(nome, Rede.MODOS[modo].to_upper(), 13, Estilo.VERDE if modo == "livre" else Color("8a4b10"))
	Estilo.texto(v, "%sfaturou %s   •   %d de %d missões%s" % [Dados.PATENTES[pat].nome + "   •   " if modo != "corrida" else "", Dados.dinheiro(f.fat), int(f.missao), Missoes.LISTA.size(), "   •   o dono está lá" if f.dono and not minha else ""], 14, Estilo.TINTA_2)
	var b := Button.new()
	b.custom_minimum_size = Vector2(130, 44)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var toco: bool = Rede.batendo == f.jogador and tranca == 1
	b.text = "Cancelar" if toco else "Você está aqui" if aqui or (minha and Rede.visita.is_empty()) else "Voltar" if minha else "Tocar" if tranca == 1 else "Entrar"
	Estilo.botao(b, Estilo.MADEIRA if toco else Estilo.VERDE, 17)
	b.disabled = aqui or (minha and Rede.visita.is_empty())
	b.add_theme_stylebox_override("disabled", Estilo.caixa(Color("e6d9bf"), 10, 10))
	b.add_theme_color_override("font_disabled_color", Estilo.TINTA_2)
	b.pressed.connect(func() -> void:
		if toco:
			Rede.batendo = ""
		elif minha:
			Rede.voltar()
		else:
			entrar(f))
	h.add_child(b)


func entrar(f: Dictionary, senha := "") -> void:
	if _entrando:
		return
	if Rede.nome == "":
		hud._jogador.abrir()
		return
	var tranca := int(f.get("porta", 0))
	if tranca == 2 and senha.strip_edges() == "":
		_pede_f = f
		_pede_t.text = "Senha da fazenda de " + f.nome
		_pede_campo.text = ""
		_pede_erro.visible = false
		_pede.visible = true
		_pede_campo.grab_focus()
		return
	_entrando = true
	Rede.batendo = f.jogador
	_pintar()
	_estado.text = "Tocando a campainha de %s. Espere ele abrir..." % f.nome if tranca == 1 else "Indo para a fazenda de %s..." % f.nome
	var e := await Rede.visitar(f.jogador, senha)
	_entrando = false
	if e != "":
		_pintar()
		_de_novo = 10.0
		_pede_erro.visible = tranca == 2 and _pede.visible
		if _pede_erro.visible:
			_pede_erro.text = e
			_pede_campo.select_all()
			_pede_campo.grab_focus()
		else:
			_estado.text = e


func escolher_porta(i: int) -> void:
	if Rede.nome == "":
		hud._jogador.abrir()
		return
	_porta = i
	_erro.text = ""
	if i == 2:      # vale quando a senha for guardada
		_trava_campo.text = Rede.senha_porta
		_pintar_minha()
		_trava_campo.grab_focus()
	else:
		await _guardar_porta(i)


func _guardar_porta(i: int) -> void:
	_trava_campo.release_focus()
	_erro.text = "Um momento..."
	var e := await Rede.definir_porta(i, _trava_campo.text)
	if e != "" and i != 2:
		_porta = Rede.porta
	_pintar_minha()
	_erro.text = e if e != "" else "Senha guardada. Passe para quem você quer receber." if i == 2 else ""


func _pintar_minha() -> void:
	for i in _caras.size():
		for e: String in ["normal", "hover", "pressed"]:
			_caras[i].add_theme_stylebox_override(e, Estilo.caixa(Color("ffe9a8") if i == Rede.cara else Estilo.CARTAO, 12, 4, Color("e09a12") if i == Rede.cara else Estilo.VERDE if e == "hover" else Estilo.BEIRA, 4 if i == Rede.cara else 3))
	var sem := Rede.nome == ""
	var falta := _porta == 2 and Rede.porta != 2      # escolheu a senha e ainda não guardou
	_situacao.text = "ESCOLHA UM NOME PARA RECEBER VISITAS" if sem else ["ABERTA PARA TODOS", "COM CAMPAINHA", "COM SENHA"][Rede.porta] + (" ATÉ VOCÊ GUARDAR A SENHA" if falta else "")
	Estilo.pintar(_situacao, Estilo.CINZA if sem else Color("b4452f") if falta else Estilo.VERDE if Rede.porta == 0 else Color("b87708"))
	for i in _portas.size():
		Estilo.botao(_portas[i], Estilo.VERDE if i == _porta else Color("a07a4c"), 17)
	_porta_t.text = PORTAS[_porta][1]
	_trava.visible = _porta == 2
	_voltar.visible = not Rede.visita.is_empty()
