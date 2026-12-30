class_name TelaConta
extends ColorRect
## A conta já tem um jogador e este computador, outro; ou os dois têm partidas diferentes. A pessoa escolhe: nada é juntado sozinho.
## O jogador que a conta deixa de usar sai do servidor 12 horas depois (LARGADO_MS, em servidor/funcao.py).

const PARTIDA := "QUAL PARTIDA CONTINUAR?"
const ACHADA := "ESTA FAZENDA É SUA?"

var hud: Hud
var _titulo: Label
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
	_titulo = hud._rotulo(v, "", 40, Estilo.OURO, HORIZONTAL_ALIGNMENT_CENTER)
	_titulo.add_theme_font_override("font", Estilo.forte())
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
	if not Rede.achada.is_empty() and hud._tela.visible and not hud.mundo.visitando:
		if not visible or _titulo.text != ACHADA:
			_mostrar_achada()
	elif Rede.outro == "" and Rede.nuvem.da_conta.is_empty():
		visible = false
	elif Rede.outro == "" and hud._tela.visible and not hud.mundo.visitando:
		if not visible or _titulo.text != PARTIDA:
			_mostrar_partidas()
	elif not visible and hud._tela.visible and not hud.mundo.visitando:
		_titulo.text = "COM QUAL JOGADOR?"
		var da_conta := Rede.nome if Rede.nome != "" else "jogador ainda sem nome"
		_texto.text = "A sua conta já joga como %s.\nNeste computador, você jogava como %s.\n\nSe você trocar, o nome, a fazenda e os tempos do jogador da conta são apagados do servidor em 12 horas.\nA partida salva neste computador não muda." % [da_conta, Rede.outro]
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


func _mostrar_partidas() -> void:
	var c: Dictionary = Rede.nuvem.da_conta
	var a := Nuvem.resumo(Salvo.bytes())
	if a.is_empty():      # aqui ainda não há partida gravada
		a = {"partida": Partida.numero, "tempo": Partida.tempo, "fat": Partida.faturamento, "fim": false}
	_titulo.text = PARTIDA
	_texto.text = ("" if not Rede.com_modos else Rede.MODOS[Rede.modo] + "\n\n") + "A sua conta tem uma partida, e este computador tem outra.\n\nNa conta:  %s, salva %s\nNeste computador:  %s, salva %s\n\nA que você não escolher deixa de aparecer no jogo." % [_resumo(c), _quando(float(c.quando) / 1000.0), _resumo(a), _quando(FileAccess.get_modified_time(Salvo.arquivo))]
	if c.partida == a.partida and Partida.corre() and not a.fim and absf(float(a.tempo) - float(c.tempo)) > 30.0:
		_texto.text += "\nÉ a mesma corrida: continuar pela mais atrasada tira o tempo dela do ranking."
	_da_conta.text = "Usar a da conta"
	_daqui.text = "Usar a deste computador"
	_erro.text = ""
	visible = true


func _resumo(p: Dictionary) -> String:
	return "%s faturados em %s de jogo" % [Dados.dinheiro(float(p.fat)), Dados.relogio(float(p.tempo))]


func _quando(unix: float) -> String:
	if unix <= 0.0:
		return "agora"
	var t := Time.get_datetime_dict_from_unix_time(int(unix) + int(Time.get_time_zone_from_system().bias) * 60)
	return "em %02d/%02d às %02d:%02d" % [t.day, t.month, t.hour, t.minute]


func _escolher(este: bool) -> void:
	if _daqui.disabled:
		return
	_daqui.disabled = true
	_da_conta.disabled = true
	_erro.text = "Um momento..."
	var e: String = await Rede.responder(not este) if _titulo.text == ACHADA else await Rede.ficar_com(este) if _titulo.text != PARTIDA else await Rede.nuvem.ficar_com(not este)
	if not is_inside_tree():      # a partida escolhida já abriu no lugar desta
		return
	_erro.text = e
	_daqui.disabled = false
	_da_conta.disabled = false
	ver()
	if not visible:
		hud._entre.perguntar_nome()
