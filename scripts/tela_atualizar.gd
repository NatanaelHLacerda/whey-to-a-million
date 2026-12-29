class_name TelaAtualizar
extends ColorRect
## Saiu versão nova: a partida é salva e o jogo só continua depois de atualizado.

var hud: Hud
var _texto: Label
var _erro: Label
var _atualizar: Button
var _barra := ProgressBar.new()
var _pede := VBoxContainer.new()      # o cupom, pedido uma vez
var _campo := LineEdit.new()
var _dentro := Atualizador.new()
var _andava := false
var _salvou := false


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
	_erro = hud._rotulo(v, "", 18, Color("ffc46b"), HORIZONTAL_ALIGNMENT_CENTER)
	_barra.show_percentage = false
	_barra.max_value = 1.0
	_barra.custom_minimum_size = Vector2(500, 16)
	_barra.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_barra.add_theme_stylebox_override("background", Estilo.caixa(Color("0c1b24"), 8, 0))
	_barra.add_theme_stylebox_override("fill", Estilo.caixa(Estilo.OURO, 8, 0))
	_barra.visible = false
	v.add_child(_barra)
	_montar_cupom(v)
	add_child(_dentro)
	_dentro.andou.connect(func(t: String, parte: float) -> void:
		_erro.text = t
		_barra.value = parte)
	visible = false
	Rede.atualizar.connect(abrir)
	Rede.mudou.connect(func() -> void:
		if visible:      # pode ter saído outra versão com esta tela aberta
			_escrever()
		if visible and not Rede.velha():      # o site voltou para a versão de antes
			visible = false
			if _andava:
				Partida.jogando = true
				get_tree().paused = false
			if not hud._tela.visible:
				hud.abrir_menu())
	if Rede.velha():
		abrir.call_deferred()


func abrir() -> void:
	if visible:
		return
	_salvou = not hud.mundo.visitando and hud.mundo.salvar()
	_andava = Partida.jogando
	Partida.jogando = false
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_escrever()
	_esperar(false)
	_erro.text = ""
	_pede.visible = false
	visible = true


func _escrever() -> void:
	var t := "Saiu a versão %s, e a sua é a %s.\nPara continuar jogando, é preciso atualizar." % [Rede.minima, Rede.versao()]
	if _salvou or hud.mundo.visitando or Partida.tempo > 0.0:
		t += "\n\n" + ("A sua partida está salva e continua de onde parou." if _salvou or hud.mundo.visitando else "ATENÇÃO: não consegui salvar. Veja se há espaço no disco")
		if _salvou and Partida.tempo_final <= 0.0:
			t += "\nO cronômetro continua andando."
	_texto.text = t


func _montar_cupom(v: Control) -> void:
	v.add_child(_pede)
	_pede.add_theme_constant_override("separation", 14)
	_pede.visible = false
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 12)
	_pede.add_child(h)
	TelaFazendas._vestir_campo(_campo, "ABCD-2345-EFGH-6789", 40)
	_campo.custom_minimum_size = Vector2(320, 50)
	_campo.text_submitted.connect(func(_t: String) -> void: _usou_cupom())
	h.add_child(_campo)
	for x: Array in [["Usar cupom", Hud.TEAL, _usou_cupom], ["Ver o cupom no site", Color("2f4c5a"), func() -> void: OS.shell_open(Rede.site + "/baixar")]]:
		var b := Button.new()
		b.text = x[0]
		b.custom_minimum_size = Vector2(150, 50)
		Estilo.botao(b, x[1], 17)
		b.pressed.connect(x[2])
		h.add_child(b)


func escrevendo() -> bool:
	return _pede.visible


func _esperar(sim: bool) -> void:
	_atualizar.disabled = sim
	_atualizar.text = "Atualizando..." if sim else "Atualizar agora"
	_barra.visible = sim


func _usou_cupom() -> void:
	if _dentro.usar_cupom(_campo.text):
		_ir()
	else:
		_erro.text = "O cupom tem 16 letras e números, como ABCD-2345-EFGH-6789."


## Quem abriu pelo lançador volta para ele, que atualiza e abre o jogo. Sem lançador, o jogo troca os próprios arquivos.
func _ir() -> void:
	if _atualizar.disabled:
		return
	var l := Rede.lancador()
	if l != "" and OS.create_process(l, ["--", "--jogar"]) > 0:
		get_tree().quit()
		return
	_pede.visible = false
	_esperar(true)
	var erro := await _dentro.atualizar()
	_esperar(false)
	if erro == "":
		_atualizar.disabled = true
		_erro.text = "Pronto! Abrindo a versão nova..."
		if _dentro.reabrir():
			get_tree().quit()
		else:
			_erro.text = "O jogo foi atualizado. Feche e abra de novo."
	elif erro == Atualizador.SEM_CUPOM:
		_erro.text = (_dentro.recusa + "\n" if _dentro.recusa != "" else "") + "Cole o seu cupom do jogo. Ele só é pedido uma vez."
		_pede.visible = true
		_campo.grab_focus()
	else:
		_erro.text = erro
