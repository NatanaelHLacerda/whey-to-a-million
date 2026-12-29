class_name TelaConta
extends ColorRect
## A conta já tem um jogador, e neste computador se joga com outro. A pessoa escolhe; nada é juntado nem apagado sozinho.

var hud: Hud
var _texto: Label
var _erro: Label
var _da_conta: Button
var _daqui: Button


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
	hud._rotulo(v, "COM QUAL JOGADOR?", 40, Estilo.OURO, HORIZONTAL_ALIGNMENT_CENTER).add_theme_font_override("font", Estilo.forte())
	_texto = hud._rotulo(v, "", 20, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 18)
	v.add_child(h)
	_da_conta = hud._botao_grande(h, Hud.TEAL)
	_da_conta.pressed.connect(_escolher.bind(false))
	_daqui = hud._botao_grande(h, Color("2f4c5a"))
	_daqui.pressed.connect(_escolher.bind(true))
	_erro = hud._rotulo(v, "", 18, Color("ffc46b"), HORIZONTAL_ALIGNMENT_CENTER)
	visible = false
	Rede.mudou.connect(ver)
	ver.call_deferred()


## Só aparece por cima do menu: nunca no meio do trabalho.
func ver() -> void:
	if Rede.outro == "":
		visible = false
	elif not visible and hud._tela.visible and not hud.mundo.visitando:
		var da_conta := Rede.nome if Rede.nome != "" else "jogador ainda sem nome"
		_texto.text = "A sua conta já joga como %s.\nNeste computador, você jogava como %s.\n\nO nome e os tempos do outro não são apagados. A partida salva neste computador não muda." % [da_conta, Rede.outro]
		_da_conta.text = "Usar " + (Rede.nome if Rede.nome != "" else "o da conta")
		_daqui.text = "Usar " + Rede.outro
		_erro.text = ""
		visible = true


func _escolher(este: bool) -> void:
	if _daqui.disabled:
		return
	_daqui.disabled = true
	_da_conta.disabled = true
	_erro.text = "Um momento..."
	_erro.text = await Rede.ficar_com(este)
	_daqui.disabled = false
	_da_conta.disabled = false
