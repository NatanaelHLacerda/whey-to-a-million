class_name TelaConta
extends ColorRect
## A conta já tem um jogador e este computador, outro; ou havia aqui uma fazenda de antes das contas. A pessoa escolhe: nada é juntado sozinho.
## O jogador que a conta deixa de usar sai do servidor 12 horas depois (LARGADO_MS, em servidor/funcao.py).

const ACHADA := "ESTA FAZENDA É SUA?"

var ini: Inicio
var _titulo: Label
var _texto: Label
var _erro: Label
var _da_conta: Button
var _daqui: Button


func _init(i: Inicio) -> void:
	ini = i


func _ready() -> void:
	color = Inicio.NAVY
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var c := CenterContainer.new()
	add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 760
	v.add_theme_constant_override("separation", 22)
	c.add_child(v)
	_titulo = ini._titulo(v, "")
	_texto = ini._rotulo(v, "", 20)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 18)
	v.add_child(h)
	_da_conta = ini._botao_grande(h, Inicio.TEAL)
	_da_conta.pressed.connect(_escolher.bind(false))
	_daqui = ini._botao_grande(h, Color("2f4c5a"))
	_daqui.pressed.connect(_escolher.bind(true))
	_erro = ini._rotulo(v, "", 18, Color("ffc46b"))
	visible = false
	Rede.mudou.connect(ver)
	ver.call_deferred()


func ver() -> void:
	if not Rede.achada.is_empty():
		if not visible or _titulo.text != ACHADA:
			_mostrar_achada()
	elif Rede.outro == "":
		visible = false
	elif not visible:
		_titulo.text = "COM QUAL JOGADOR?"
		var da_conta := Rede.nome if Rede.nome != "" else "jogador ainda sem nome"
		_texto.text = "A sua conta já joga como %s.\nNeste computador, você jogava como %s.\n\nSe você trocar, o nome e os dados do jogador da conta são apagados do servidor em 12 horas.\nCada jogador tem a sua fazenda neste computador, e nenhuma é apagada." % [da_conta, Rede.outro]
		_da_conta.text = "Usar " + (Rede.nome if Rede.nome != "" else "o da conta")
		_daqui.text = "Usar " + Rede.outro
		_erro.text = ""
		visible = true


func _mostrar_achada() -> void:
	var a := Rede.achada
	var troca: bool = not a.ligada and Rede.nome != ""
	var de: String = a.nome if a.nome != "" else "sem nome"
	_titulo.text = ACHADA
	_texto.text = "Já havia uma fazenda neste computador, de antes de cada conta ter a sua.\n\nJogador:  %s%s\nVocê entrou como:  %s\n\n" % [de, "" if a.partida.is_empty() else "\nPartida:  " + _resumo(a.partida), Rede.usuario()]
	_texto.text += "A sua conta já joga como %s.\nSe você trocar, ela passa a jogar como %s.\nO nome, a fazenda e os tempos de %s são apagados do servidor em 12 horas." % [Rede.nome, de, Rede.nome] if troca else "Se for sua, ela fica na sua conta. Se for de outra pessoa, ela continua guardada aqui\naté essa pessoa entrar, e você começa uma fazenda nova."
	_da_conta.text = ("Trocar para " + de) if troca else "É minha"
	_daqui.text = ("Continuar como " + Rede.nome) if troca else "Não é minha"
	_erro.text = ""
	visible = true


func _resumo(p: Dictionary) -> String:
	return "%s faturados em %s de jogo" % [Dados.dinheiro(float(p.fat)), Dados.relogio(float(p.tempo))]


func _escolher(este: bool) -> void:
	if _daqui.disabled:
		return
	_daqui.disabled = true
	_da_conta.disabled = true
	_erro.text = "Um momento..."
	var e: String = await Rede.responder(not este) if _titulo.text == ACHADA else await Rede.ficar_com(este)
	if not is_inside_tree():      # o jogo abriu de novo, com os arquivos certos
		return
	_erro.text = e
	_daqui.disabled = false
	_da_conta.disabled = false
	ver()
