class_name TelaEntrar
extends ColorRect
## Só joga quem entrou na conta, e é o lançador que faz a entrada. Sem o acesso que ele deixa, o jogo para aqui, antes de começar.
## Quem já entrou joga sem internet. Na Steam, basta Rede.exige_conta = false.
## Na primeira vez da conta neste computador, espera aqui a resposta de quem é o jogador e se há uma partida na conta.

var hud: Hud
var _texto: Label
var _erro: Label
var _ir: Button
var _criar: Button
var _titulo: Label
var _esperando := false
var _espera := 0.0


func _init(h: Hud) -> void:
	hud = h


func _ready() -> void:
	color = Hud.NAVY
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var c := CenterContainer.new()
	add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 820
	v.add_theme_constant_override("separation", 22)
	c.add_child(v)
	_titulo = hud._rotulo(v, "ENTRE NA SUA CONTA", 40, Estilo.OURO, HORIZONTAL_ALIGNMENT_CENTER)
	_titulo.add_theme_font_override("font", Estilo.forte())
	_texto = hud._rotulo(v, "", 20, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 18)
	v.add_child(h)
	_ir = hud._botao_grande(h, Estilo.VERDE)
	_ir.pressed.connect(_abrir_lancador)
	_criar = hud._botao_grande(h, Hud.TEAL)
	_criar.text = "Criar conta"
	_criar.pressed.connect(_no_site.bind("/criar-conta"))
	var sair := hud._botao_grande(h, Color("2f4c5a"))
	sair.text = "Sair"
	sair.pressed.connect(func() -> void: get_tree().quit())
	_erro = hud._rotulo(v, "", 18, Color("ffc46b"), HORIZONTAL_ALIGNMENT_CENTER)
	_esperando = Rede.chegando()
	visible = _esperando or Rede.falta_entrar()
	if not visible:
		return
	hud.mundo._apagada = not _esperando      # sem conta, nada é gravado
	Partida.jogando = false
	get_tree().paused = true
	if _esperando:
		_titulo.text = "ENTRANDO COMO " + Rede.usuario().to_upper()
		_texto.text = "Procurando a sua fazenda..."
		_ir.visible = false
		_criar.visible = false
		return
	var tem := Rede.lancador() != ""
	_ir.text = "Entrar" if tem else "Baixar o lançador"
	_texto.text = "Para jogar, entre com o seu usuário e a sua senha%s." % (" no lançador" if tem else ". Quem faz isso é o lançador, o programa que abre e atualiza o jogo")
	if Partida.tempo > 0.0:
		_texto.text += "\n\nA partida deste computador está guardada e não se perde."


func _process(dt: float) -> void:
	if visible and not _esperando:
		return
	_espera += dt
	if Rede.chegando():
		if _espera > 6.0:
			_texto.text = "Procurando a sua fazenda...\n\nA internet está demorando. Só a primeira vez neste computador precisa dela."
		return
	_esperando = false
	visible = false
	if Rede._falta_conta():      # ainda não se sabe quem é: a pergunta do nome espera
		return
	hud._conta.ver()
	set_process(false)
	if Rede.achada.is_empty():
		perguntar_nome()
	hud.entrar_direto()


## A primeira pergunta de quem é novo. Espera a conta: quem já tem jogador não a vê.
func perguntar_nome() -> void:
	if Rede.ligada() and not Rede.respondeu and hud._tela.visible and not hud._conta.visible and not visible:
		hud._jogador.abrir()


func _abrir_lancador() -> void:
	var l := Rede.lancador()
	if l == "":
		_no_site("/baixar")
	elif OS.create_process(l, []) > 0:
		get_tree().quit()
	else:
		_erro.text = "O lançador não abriu. Feche o jogo e abra o lançador pelo menu do computador."


func _no_site(pagina: String) -> void:
	if Rede.site == "":
		_erro.text = "Um momento..."
		await Rede._ver_versao()
	_erro.text = "" if Rede.site != "" else "Sem internet. Confira a conexão e tente de novo."
	if Rede.site != "":
		OS.shell_open(Rede.site + pagina)
