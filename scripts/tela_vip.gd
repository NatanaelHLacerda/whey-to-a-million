class_name TelaVip
extends RefCounted
## Pela pausa ou pelo começo: o que o VIP dá, até quando vale e o caminho para o site. A compra é só no site.

const DA := [["Nome dourado com coroa", "Em cima do seu personagem, para todos verem nas visitas"], ["Moldura dourada", "A sua fazenda se destaca na lista de quem procura onde visitar"]]

var hud: Hud
var fundo: Control
var abrir_pagina := func(url: String) -> void: OS.shell_open(url)      # os testes trocam
var _situacao: Label
var _aviso: Label
var _ir: Button


func _init(h: Hud) -> void:
	hud = h
	var j := hud._cortina(func() -> void: fundo.visible = false, "FAZENDA VIP", "ESC")
	fundo = j[0]
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(620, 0)
	v.add_theme_constant_override("separation", 12)
	j[1].add_child(v)
	_situacao = Estilo.etiqueta(v, "", 18, Estilo.CINZA)
	for x: Array in DA:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", Estilo.caixa(Estilo.CARTAO, 10, 12, Color("e09a12"), 3))
		v.add_child(p)
		var l := HBoxContainer.new()
		l.add_theme_constant_override("separation", 14)
		p.add_child(l)
		coroa(l, 40)
		var t := VBoxContainer.new()
		t.add_theme_constant_override("separation", 0)
		l.add_child(t)
		Estilo.texto(t, x[0], 18, Estilo.TINTA, true)
		Estilo.texto(t, x[1], 15, Estilo.TINTA_2)
	Estilo.texto(v, "O VIP é só aparência. Não dá dinheiro, velocidade, skill nem lugar no ranking.", 16, Estilo.TINTA, true, true)
	_ir = Button.new()
	_ir.custom_minimum_size.y = 56
	Estilo.botao(_ir, Estilo.VERDE, 20)
	_ir.pressed.connect(ir)
	v.add_child(_ir)
	_aviso = Estilo.texto(v, "", 16, Estilo.TINTA_2, false, true)
	fundo.visible = false


static func coroa(pai: Control, tam: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load("res://imagens/coroa.svg")
	t.custom_minimum_size = Vector2(tam, tam * 0.75)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pai.add_child(t)
	return t


func abrir() -> void:
	fundo.visible = true
	_ir.text = "Ir para o site"
	_ir.disabled = false
	_aviso.text = "O site abre no navegador, já com o seu nome do jogo."
	_pintar()
	var r := await Rede.ver_vip()
	if r.has("erro"):
		_aviso.text = r.erro
	_pintar()


func _pintar() -> void:
	var dias := ceili(Rede.vip_falta() / 86400.0)
	_situacao.text = "VOCÊ É VIP. %s" % ("ACABA HOJE" if dias <= 1 else "FALTAM %d DIAS" % dias) if dias > 0 else "VOCÊ AINDA NÃO É VIP"
	Estilo.pintar(_situacao, Color("b87708") if dias > 0 else Estilo.CINZA)


func ir() -> void:
	if Rede.nome == "":
		fundo.visible = false
		hud._jogador.abrir()
		return
	_ir.disabled = true
	_aviso.text = "Um momento..."
	var r := await Rede.ver_vip(true)
	_ir.disabled = false
	if r.has("erro"):
		_aviso.text = r.erro
		return
	_aviso.text = "Se o navegador não abrir, entre em %s/vip e digite o código  %s-%s.  Ele vale por 15 minutos e só uma vez. Não mostre para ninguém." % [r.site, r.codigo.left(4), r.codigo.right(4)]
	abrir_pagina.call("%s/vip#%s" % [r.site, r.codigo])
