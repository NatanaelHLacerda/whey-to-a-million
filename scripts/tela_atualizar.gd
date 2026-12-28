class_name TelaAtualizar
extends ColorRect
## Saiu versão nova: a partida é salva e o jogo só continua depois de atualizado.

var hud: Hud
var _texto: Label
var _erro: Label
var _atualizar: Button


func _init(h: Hud) -> void:
	hud = h


func _ready() -> void:
	color = Hud.NAVY
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var c := CenterContainer.new()
	add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 760
	v.add_theme_constant_override("separation", 22)
	c.add_child(v)
	hud._rotulo(v, "ATUALIZE O JOGO", 40, Estilo.OURO, HORIZONTAL_ALIGNMENT_CENTER).add_theme_font_override("font", Estilo.forte())
	_texto = hud._rotulo(v, "", 20, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 18)
	v.add_child(h)
	_atualizar = hud._botao_grande(h, Hud.TEAL)
	_atualizar.pressed.connect(_ir)
	var sair := hud._botao_grande(h, Color("2f4c5a"))
	sair.text = "Sair"
	sair.pressed.connect(func() -> void: get_tree().quit())
	_erro = hud._rotulo(v, "", 16, Color("ffc46b"), HORIZONTAL_ALIGNMENT_CENTER)
	visible = false
	Rede.atualizar.connect(abrir)
	Rede.mudou.connect(func() -> void:
		if visible and not Rede.velha():      # o site voltou para a versão de antes
			visible = false
			if not hud._tela.visible:
				hud.pausar())
	if Rede.velha():
		abrir.call_deferred()


func abrir() -> void:
	if visible:
		return
	var salvou: bool = not hud.mundo.visitando and hud.mundo.salvar()
	Partida.jogando = false
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var t := "Saiu a versão %s, e a sua é a %s.\nPara continuar jogando, é preciso atualizar." % [Rede.minima, Rede.versao()]
	if salvou or hud.mundo.visitando or Partida.tempo > 0.0:
		t += "\n\n" + ("A sua partida está salva e continua de onde parou." if salvou or hud.mundo.visitando else "ATENÇÃO: não consegui salvar. Veja se há espaço no disco")
		if salvou and Partida.tempo_final <= 0.0:
			t += "\nO cronômetro continua andando."
	_texto.text = t
	_atualizar.text = "Atualizar agora" if Rede.lancador() != "" else "Baixar no site"
	_erro.text = "" if Rede.lancador() != "" else "Se você usa o lançador, feche o jogo e abra o lançador: ele atualiza sozinho."
	visible = true


## O lançador atualiza e abre o jogo de novo. Sem ele, o caminho é a página de baixar.
func _ir() -> void:
	var l := Rede.lancador()
	if l != "":
		if OS.create_process(l, ["--", "--jogar"]) > 0:
			get_tree().quit()
		else:
			_erro.text = "Não consegui abrir o lançador. Feche o jogo e abra o lançador."
	elif Rede.site == "" or OS.shell_open(Rede.site + "/baixar") != OK:
		_erro.text = "Não consegui abrir o site. Confira a internet e tente de novo."
