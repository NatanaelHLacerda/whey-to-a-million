class_name TelaFazendas
extends RefCounted
## Tecla V: o navegador de fazendas. Escolher uma da lista leva o jogador até ela.

const ABAS := ["TODAS", "COM GENTE", "MINHA FAZENDA"]
const AVISO := "Com a fazenda aberta, qualquer jogador pode entrar nela, mesmo quando você não está jogando. Todos veem o seu nome, o seu personagem, a fábrica, as vacas, as skills, as missões e o faturamento.\nAs visitas só andam e olham: ninguém pega, vende ou muda nada."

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
var _abrir: Button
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
	_procura.placeholder_text = "Procurar pelo nome do jogador"
	_procura.max_length = 16
	_procura.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_procura.custom_minimum_size.y = 44
	_procura.add_theme_font_size_override("font_size", 16)
	_procura.add_theme_color_override("font_color", Estilo.TINTA)
	_procura.add_theme_color_override("caret_color", Estilo.TINTA)
	_procura.add_theme_color_override("font_placeholder_color", Estilo.TINTA_2)
	for e: String in ["normal", "focus"]:
		_procura.add_theme_stylebox_override(e, Estilo.caixa(Estilo.CARTAO, 10, 10, Estilo.VERDE if e == "focus" else Estilo.BEIRA, 3))
	_procura.text_submitted.connect(func(_t: String) -> void:
		_procura.release_focus()
		atualizar())
	topo.add_child(_procura)
	_estado = Estilo.texto(j[1], "", 16, Estilo.TINTA_2, false, true)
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
	_abrir = Button.new()
	_abrir.custom_minimum_size.y = 52
	_abrir.pressed.connect(_abrir_ou_fechar)
	dir.add_child(_abrir)
	_voltar = Button.new()
	_voltar.text = "Voltar para a minha fazenda"
	_voltar.custom_minimum_size.y = 52
	Estilo.botao(_voltar, Estilo.MADEIRA, 18)
	_voltar.pressed.connect(func() -> void: Rede.voltar())
	dir.add_child(_voltar)
	_erro = Estilo.texto(dir, "", 16, Color("a63a28"), true, true)


func escrevendo() -> bool:
	return fundo.visible and _procura.has_focus()


func abrir() -> void:
	_erro.text = ""
	trocar(_aba)


func trocar(i: int) -> void:
	_aba = i
	for n in _abas.size():
		Estilo.botao(_abas[n], Estilo.VERDE if n == i else Color("a07a4c"), 17)
	_procura.visible = i != 2
	_rola.visible = i != 2
	_estado.visible = i != 2
	_minha.visible = i == 2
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
	_pintar()


func _pintar() -> void:
	for c in _lista.get_children():
		c.queue_free()
	var lista := _dados.filter(func(f: Dictionary) -> bool: return _aba == 0 or f.gente > 0)
	if lista.is_empty():
		_estado.text = "Nenhuma fazenda aberta com este nome." if _procura.text.strip_edges() != "" else "Ninguém está nas fazendas agora." if _aba == 1 else "Nenhuma fazenda aberta ainda. Abra a sua em MINHA FAZENDA."
	else:
		_estado.text = "%d %s. Clique em Entrar para visitar. A sua partida fica salva e parada enquanto isso." % [lista.size(), "fazenda aberta" if lista.size() == 1 else "fazendas abertas"]
	for f: Dictionary in lista:
		_linha(f)


func _linha(f: Dictionary) -> void:
	var p := PanelContainer.new()
	var aqui: bool = Rede.visita.get("jogador", "") == f.jogador
	var minha: bool = f.jogador == Rede.jogador()
	var vip: bool = f.get("vip", false)
	p.add_theme_stylebox_override("panel", Estilo.caixa(Color("fff0c2") if vip else Estilo.CARTAO, 12, 8, Color("e0a512") if vip else Estilo.VERDE if aqui else Estilo.BEIRA, 4 if vip else 3))
	_lista.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	p.add_child(h)
	var n := Estilo.etiqueta(h, "%d/12" % int(f.gente), 17, Estilo.VERDE if f.gente > 0 else Estilo.CINZA)
	n.custom_minimum_size.x = 66
	n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var pat := 0
	while pat + 1 < Dados.PATENTES.size() and f.fat >= Dados.PATENTES[pat + 1].meta:
		pat += 1
	Medalha.criar(h, 38, pat)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	var nome := HBoxContainer.new()
	v.add_child(nome)
	Estilo.texto(nome, "Fazenda de " + f.nome, 18, Color("8a5a00") if vip else Estilo.TINTA, true)
	if vip:
		TelaVip.coroa(nome, 26)
	Estilo.texto(v, "%s   •   faturou %s   •   %d de %d missões%s" % [Dados.PATENTES[pat].nome, Dados.dinheiro(f.fat), int(f.missao), Missoes.LISTA.size(), "   •   o dono está lá" if f.dono and not minha else ""], 14, Estilo.TINTA_2)
	var b := Button.new()
	b.custom_minimum_size = Vector2(130, 44)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.text = "Você está aqui" if aqui or (minha and Rede.visita.is_empty()) else "Voltar" if minha else "Entrar"
	Estilo.botao(b, Estilo.VERDE, 17)
	b.disabled = aqui or (minha and Rede.visita.is_empty())
	b.add_theme_stylebox_override("disabled", Estilo.caixa(Color("e6d9bf"), 10, 10))
	b.add_theme_color_override("font_disabled_color", Estilo.TINTA_2)
	b.pressed.connect(func() -> void:
		if minha:
			Rede.voltar()
		else:
			entrar(f))
	h.add_child(b)


func entrar(f: Dictionary) -> void:
	if _entrando:
		return
	if Rede.nome == "":
		hud._jogador.abrir()
		return
	_entrando = true
	_estado.text = "Indo para a fazenda de %s..." % f.nome
	var e := await Rede.visitar(f.jogador)
	_entrando = false
	if e != "":
		_estado.text = e
		_de_novo = 10.0


func _abrir_ou_fechar() -> void:
	if Rede.nome == "":
		hud._jogador.abrir()
		return
	_abrir.disabled = true
	_erro.text = ""
	var e := await Rede.abrir_fazenda(not Rede.aberta)
	_abrir.disabled = false
	_pintar_minha()
	_erro.text = e


func _pintar_minha() -> void:
	for i in _caras.size():
		for e: String in ["normal", "hover", "pressed"]:
			_caras[i].add_theme_stylebox_override(e, Estilo.caixa(Color("ffe9a8") if i == Rede.cara else Estilo.CARTAO, 12, 4, Color("e09a12") if i == Rede.cara else Estilo.VERDE if e == "hover" else Estilo.BEIRA, 4 if i == Rede.cara else 3))
	_situacao.text = "ABERTA PARA VISITAS" if Rede.aberta else "FECHADA"
	Estilo.pintar(_situacao, Estilo.VERDE if Rede.aberta else Estilo.CINZA)
	_abrir.text = "Escolher um nome para abrir" if Rede.nome == "" else "Fechar a fazenda" if Rede.aberta else "Abrir para visitas"
	Estilo.botao(_abrir, Color("b4452f") if Rede.aberta else Estilo.VERDE, 18)
	_abrir.visible = Rede.ligada()
	_voltar.visible = not Rede.visita.is_empty()
