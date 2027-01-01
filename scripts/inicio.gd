class_name Inicio
extends CanvasLayer
## O que vem antes da fazenda e o menu dela: a conta, a atualização, as preferências e sair. A fazenda fica em prototipo/.
## Ao abrir o jogo, a pessoa cai direto na fazenda. O menu aparece ao sair dela, pela pausa, ou se algo pede uma resposta.

const NAVY := Color("142b38")
const TEAL := Color("0b7e86")
const ESCURO := Color("2f4c5a")
const ENTRADA_S := 6.0         # sem resposta do servidor até aqui, abre com o que há neste computador

var _menu: ColorRect
var _quem: Label
var _sair: Button
var _apagar: Button
var _pergunta: ColorRect       # sair da conta ou apagar os dados: pede um segundo clique
var _p_titulo: Label
var _p_texto: Label
var _p_sim: Button
var _p_nao: Button
var _sim := Callable()
var _entrada: ColorRect
var _entrada_ms := 0           # desde quando espera, no relógio de verdade
var _abrindo := false
var _prefs: TelaPreferencias
var _conta: TelaConta
var _entre: TelaEntrar
var _atualize: TelaAtualizar
var _aberto: TelaAberto


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = false
	Partida.jogando = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_montar_menu()
	_montar_pergunta()
	_prefs = TelaPreferencias.new(self)
	add_child(_prefs)
	_entrada = _fundo()
	_rotulo(_coluna(_entrada, 760), "Abrindo a sua fazenda...", 26)
	_entrada.visible = Rede.entrada
	_conta = TelaConta.new(self)
	add_child(_conta)
	_entre = TelaEntrar.new(self)
	add_child(_entre)
	_atualize = TelaAtualizar.new(self)
	add_child(_atualize)
	_aberto = TelaAberto.new(self)
	add_child(_aberto)
	Rede.mudou.connect(pintar)
	pintar()
	Qualidade.aplicar_tela()


func _process(_dt: float) -> void:
	if not Rede.entrada or _abrindo:
		return
	if ocupado():
		_entrada_ms = 0
		return
	if _entrada_ms == 0:
		_entrada_ms = Time.get_ticks_msec()
	if Rede.pronta() or Time.get_ticks_msec() - _entrada_ms >= ENTRADA_S * 1000.0:
		jogar()


## Há uma tela que precisa de resposta antes da fazenda?
func ocupado() -> bool:
	return _entre.visible or _conta.visible or _atualize.visible or _aberto.visible or _pergunta.visible


func jogar() -> void:
	if _abrindo or ocupado():
		return
	_abrindo = true
	_entrada.visible = true
	Rede.abrir_prototipo()


func pintar() -> void:
	var u := Rede.usuario()
	_quem.text = Rede.presa if Rede.presa != "" else "Você entrou como %s. A sua fazenda está salva neste computador." % u if u != "" else "A sua fazenda está salva neste computador."
	_sair.visible = Rede.acesso != ""
	_apagar.visible = Rede.ligada()


# ------------------------------------------------------------------ montagem

func _fundo(pai: Node = self) -> ColorRect:
	var f := ColorRect.new()
	f.color = NAVY
	pai.add_child(f)
	f.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return f


func _coluna(pai: Control, largura: float, vao := 22) -> VBoxContainer:
	var c := CenterContainer.new()
	pai.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = largura
	v.add_theme_constant_override("separation", vao)
	c.add_child(v)
	return v


func _rotulo(pai: Node, t: String, tam: int, cor := Color.WHITE) -> Label:
	var l := Estilo.texto(pai, t, tam, cor, false, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _titulo(pai: Node, t: String, tam := 40) -> Label:
	var l := _rotulo(pai, t, tam, Estilo.OURO)
	l.add_theme_font_override("font", Estilo.forte())
	return l


func _botao_grande(pai: Control, cor: Color, texto := "", faz := Callable()) -> Button:
	var b := Button.new()
	b.text = texto
	b.custom_minimum_size = Vector2(240, 56)
	Estilo.botao(b, cor, 21, 12)
	if faz.is_valid():
		b.pressed.connect(faz)
	pai.add_child(b)
	return b


func _montar_menu() -> void:
	_menu = _fundo()
	var v := _coluna(_menu, 480, 14)
	_titulo(v, "WHEY TO A MILLION", 46)
	_quem = _rotulo(v, "", 18, Color("e4eef2"))
	var b := _botao_grande(v, Estilo.VERDE, "JOGAR", jogar)
	b.custom_minimum_size.y = 76
	b.add_theme_font_size_override("font_size", 28)
	_botao_grande(v, ESCURO, "Preferências", func() -> void: _prefs.abrir())
	_apagar = _botao_grande(v, ESCURO, "Apagar meus dados", func() -> void:
		perguntar("APAGAR OS SEUS DADOS?", "Apaga do servidor o seu nome e o que ficou das versões antigas: os tempos do ranking, a fazenda aberta a visitas, o mapa dela e o registro das suas ações. Não dá para desfazer.\n\nA sua conta, os seus cupons e a fazenda deste computador continuam.", "Apagar", _apagar_dados))
	_sair = _botao_grande(v, ESCURO, "Sair da conta", func() -> void:
		perguntar("SAIR DA CONTA?", "%sA fazenda fica guardada neste computador. Para continuar, entre de novo com o mesmo usuário." % ("Você entrou como %s.\n\n" % Rede.usuario() if Rede.usuario() != "" else ""), "Sair da conta", _sair_da_conta))
	_botao_grande(v, Color("7a3b2c"), "Fechar o jogo", func() -> void: get_tree().quit())


func _montar_pergunta() -> void:
	_pergunta = _fundo()
	var v := _coluna(_pergunta, 760)
	_p_titulo = _titulo(v, "")
	_p_texto = _rotulo(v, "", 20)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 18)
	v.add_child(h)
	_p_nao = _botao_grande(h, Estilo.VERDE, "Voltar", func() -> void: _pergunta.visible = false)
	_p_sim = _botao_grande(h, Color("7a3b2c"), "", func() -> void: _sim.call())
	_pergunta.visible = false


func perguntar(titulo: String, texto: String, sim: String, faz: Callable) -> void:
	_p_titulo.text = titulo
	_p_texto.text = texto
	_p_sim.text = sim
	_p_sim.visible = true
	_sim = faz
	_pergunta.visible = true


func _esperar(sim: bool, texto: String) -> void:
	_p_sim.disabled = sim
	_p_nao.disabled = sim
	_p_texto.text = texto


func _apagar_dados() -> void:
	_esperar(true, "Um momento...")
	var e := await Rede.apagar_dados()
	_esperar(false, "Os seus dados foram apagados." if e == "" else e)
	_p_sim.visible = e != ""


func _sair_da_conta() -> void:
	_esperar(true, "Saindo...")
	await Rede.deixar_conta()      # fecha o jogo, ou abre esta cena de novo sem a conta


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_ESCAPE:
		if _pergunta.visible and not _p_nao.disabled:
			_pergunta.visible = false
		elif _prefs.visible:
			_prefs.fechar()
