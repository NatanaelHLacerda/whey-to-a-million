class_name TelaEntrar
extends ColorRect
## Só joga quem entrou na conta, e é o lançador que faz a entrada. Sem o acesso que ele deixa, o jogo para aqui, antes de começar.
## Quem já entrou joga sem internet. Na Steam, basta Rede.exige_conta = false.
## Na primeira vez da conta neste computador, espera aqui a resposta de quem é o jogador e se ele já tinha uma fazenda aqui.

var ini: Inicio
var _texto: Label
var _erro: Label
var _ir: Button
var _criar: Button
var _titulo: Label
var _esperando := false
var _espera := 0.0


func _init(i: Inicio) -> void:
	ini = i


func _ready() -> void:
	color = Inicio.NAVY
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var c := CenterContainer.new()
	add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 820
	v.add_theme_constant_override("separation", 22)
	c.add_child(v)
	_titulo = ini._titulo(v, "ENTRE NA SUA CONTA")
	_texto = ini._rotulo(v, "", 20)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 18)
	v.add_child(h)
	_ir = ini._botao_grande(h, Estilo.VERDE)
	_ir.pressed.connect(_abrir_lancador)
	_criar = ini._botao_grande(h, Inicio.TEAL)
	_criar.text = "Criar conta"
	_criar.pressed.connect(_no_site.bind("/criar-conta"))
	var sair := ini._botao_grande(h, Color("2f4c5a"))
	sair.text = "Sair"
	sair.pressed.connect(func() -> void: get_tree().quit())
	_erro = ini._rotulo(v, "", 18, Color("ffc46b"))
	_esperando = Rede.chegando()
	visible = _esperando or Rede.falta_entrar()
	if not visible:
		return
	if _esperando:
		_titulo.text = "ENTRANDO COMO " + Rede.usuario().to_upper()
		_texto.text = "Procurando a sua fazenda..."
		_ir.visible = false
		_criar.visible = false
		return
	var tem := Rede.lancador() != ""
	_ir.text = "Entrar" if tem else "Baixar o lançador"
	_texto.text = "Para jogar, entre com o seu usuário e a sua senha%s." % (" no lançador" if tem else ". Quem faz isso é o lançador, o programa que abre e atualiza o jogo")
	_texto.text += "\n\nA fazenda salva neste computador continua guardada."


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
	ini._conta.ver()
	set_process(false)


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
