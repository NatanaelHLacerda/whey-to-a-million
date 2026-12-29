class_name TelaJogador
extends ColorRect
## Nome no ranking e permissão para enviar dados de jogo. Aparece uma vez e depois pelo menu.

const CONVITE := "Escolha um nome para entrar no ranking mundial e visitar as fazendas dos outros.\nNo ranking, todos verão o seu nome, o seu tempo, as skills e a planta da sua fábrica.\nNão pedimos e-mail nem senha, e recomendamos não usar o seu nome completo.\nCom um nome, a sua fazenda também recebe visitas. Para pôr campainha ou senha: tecla V, MINHA FAZENDA."
const DADOS := "Aceito enviar também dados de jogo: gargalo, skills escolhidas e velocidade do jogo no meu computador.\nEles são somados aos de todos os jogadores, sem o meu nome, e servem para melhorar o jogo."
const MAPA := "O mapa da sua fazenda também é enviado, sem o seu nome, para o futuro mentor do jogo aprender. Para desligar: tecla O."

var hud: Hud
var _nome := LineEdit.new()
var _aceito := CheckBox.new()
var _erro: Label
var _entrar: Button
var _sem: Button
var _apagar: Button
var _certeza := false
var _convite: Label
var _primeira := false         # abriu sozinha, porque ainda não havia resposta
var _codigo: Button            # copia o código do jogador, ou abre o campo para usar um
var _tenho: Button
var _campo := LineEdit.new()


func _init(h: Hud) -> void:
	hud = h


func _ready() -> void:
	color = Hud.NAVY
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var c := CenterContainer.new()
	add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 860
	v.add_theme_constant_override("separation", 18)
	c.add_child(v)
	hud._rotulo(v, "RANKING MUNDIAL", 40, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_convite = hud._rotulo(v, CONVITE, 17, Color("cfe6ee"), HORIZONTAL_ALIGNMENT_CENTER)
	_nome.placeholder_text = "Seu nome no ranking (3 a 16 letras)"
	_nome.max_length = 16
	_nome.custom_minimum_size = Vector2(420, 50)
	_nome.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nome.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_nome.add_theme_font_size_override("font_size", 20)
	_nome.add_theme_color_override("font_placeholder_color", Color("a3bac2"))
	for e: String in ["normal", "focus"]:
		var s := hud._fundo(Color("24404e"), 9, 10)
		s.set_border_width_all(2)
		s.border_color = Color("35c4c0") if e == "focus" else Color("55707c")
		_nome.add_theme_stylebox_override(e, s)
	_nome.text_submitted.connect(func(_t: String) -> void: _confirmar())
	v.add_child(_nome)
	_campo.placeholder_text = "Cole aqui o código, que começa com WHEY-"
	_campo.custom_minimum_size = Vector2(760, 50)
	_campo.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_campo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_campo.add_theme_font_size_override("font_size", 16)
	_campo.add_theme_color_override("font_placeholder_color", Color("a3bac2"))
	for e: String in ["normal", "focus"]:
		_campo.add_theme_stylebox_override(e, _nome.get_theme_stylebox(e))
	_campo.text_submitted.connect(func(_t: String) -> void: _confirmar())
	v.add_child(_campo)
	_aceito.text = DADOS
	_aceito.add_theme_font_size_override("font_size", 15)
	_aceito.add_theme_constant_override("h_separation", 14)
	for e: String in ["normal", "hover", "pressed", "hover_pressed"]:
		_aceito.add_theme_stylebox_override(e, hud._fundo(Color("24404e") if "hover" in e else Color("1c323d"), 9, 14))
	_aceito.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_aceito.add_theme_icon_override("unchecked", _caixa(false))
	_aceito.add_theme_icon_override("checked", _caixa(true))
	_aceito.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(_aceito)
	hud._rotulo(v, MAPA, 15, Color("cfe6ee"), HORIZONTAL_ALIGNMENT_CENTER)
	_erro = hud._rotulo(v, "", 16, Color("ffc46b"), HORIZONTAL_ALIGNMENT_CENTER)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 18)
	v.add_child(h)
	_entrar = hud._botao_grande(h, Hud.TEAL)
	_entrar.pressed.connect(_confirmar)
	_sem = hud._botao_grande(h, Color("2f4c5a"))
	_sem.pressed.connect(_sem_ranking)
	_apagar = hud._botao_grande(h, Color("7a2f28"))
	_apagar.pressed.connect(_apagar_dados)
	var hc := HBoxContainer.new()
	hc.alignment = BoxContainer.ALIGNMENT_CENTER
	hc.add_theme_constant_override("separation", 18)
	v.add_child(hc)
	_codigo = _botao_menor(hc)
	_codigo.pressed.connect(_copiar)
	_tenho = _botao_menor(hc)
	_tenho.pressed.connect(func() -> void: _pedir_codigo(not _campo.visible))
	hud._rotulo(v, "Você pode mudar isto ou apagar os seus dados quando quiser, no menu (Esc).", 14, Hud.CLARO, HORIZONTAL_ALIGNMENT_CENTER)
	visible = false
	Rede.mudou.connect(func() -> void:      # a conta respondeu com o jogador dela
		if visible and _primeira and Rede.respondeu:
			fechar())


func _botao_menor(pai: Control) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(260, 42)
	Estilo.botao(b, Color("24404e"), 16)
	pai.add_child(b)
	return b


func _copiar() -> void:
	if Rede.presa != "":
		Rede.novo_jogador()
		abrir()
		return
	DisplayServer.clipboard_set(Rede.codigo())
	_erro.text = "Código copiado. Guarde em um lugar seguro: ele traz o seu nome e os seus tempos em outro computador.\nNão mostre a ninguém. Quem tiver o código fica com o seu nome."


## Troca o campo do nome pelo do código.
func _pedir_codigo(abre: bool) -> void:
	_campo.visible = abre
	_nome.visible = not abre
	_aceito.visible = not abre
	_campo.text = ""
	_erro.text = "O nome, os tempos do ranking e a fazenda aberta vêm do código. A partida deste computador não muda." if abre else ""
	_entrar.text = "Usar o código" if abre else "Guardar" if Rede.nome != "" else "Entrar no ranking"
	_tenho.text = "Voltar ao nome" if abre else "Tenho um código"
	_sem.visible = not abre
	_apagar.visible = not abre and (Rede.nome != "" or Rede.metrica or (Rede.respondeu and Rede.mapa))
	if abre and is_visible_in_tree():
		_campo.grab_focus()


## Caixa de marcar bem visível no fundo escuro.
static func _caixa(marcada: bool) -> ImageTexture:
	var i := Image.create(26, 26, false, Image.FORMAT_RGBA8)
	i.fill(Color("cfe6ee"))
	i.fill_rect(Rect2i(2, 2, 22, 22), Color("142b38"))
	if marcada:
		i.fill_rect(Rect2i(6, 6, 14, 14), Color("35c4c0"))
	return ImageTexture.create_from_image(i)


func abrir() -> void:
	_primeira = not Rede.respondeu
	_convite.text = CONVITE.replace("Não pedimos e-mail nem senha, e recomendamos", "Este computador está na sua conta. O usuário dela não aparece para ninguém. Recomendamos") if Rede.na_conta() else CONVITE
	_nome.text = Rede.nome if Rede.nome != "" or Rede.gaveta == "" else Rede.usuario().left(16)      # uma sugestão: dá para trocar
	_aceito.button_pressed = Rede.metrica
	_erro.text = ""
	_certeza = false
	_codigo.text = "Copiar o meu código" if Rede.presa == "" else "Começar outro jogador"
	_codigo.visible = not Rede.exige_conta and (Rede.presa != "" or Rede.nome != "" and Rede.conta == "")      # com conta, quem traz o nome é ela
	_pedir_codigo(false)
	_erro.text = Rede.presa
	_sem.text = "Voltar" if Rede.nome != "" else "Jogar sem ranking"
	_apagar.text = "Apagar meus dados"
	visible = true


func _confirmar() -> void:
	if _entrar.disabled:
		return
	_entrar.disabled = true
	_erro.text = "Um momento..."
	var e: String = await Rede.recuperar(_campo.text) if _campo.visible else await Rede.escolher(_nome.text, _aceito.button_pressed) if _nome.text.strip_edges() != "" else "Escreva um nome, ou use o botão ao lado"
	_entrar.disabled = false
	_erro.text = e
	if e == "":
		fechar()


func _sem_ranking() -> void:
	if Rede.nome == "":
		Rede.sem_ranking(_aceito.button_pressed)
	fechar()


func _apagar_dados() -> void:
	if not _certeza:
		_certeza = true
		_apagar.text = "Clique de novo"
		_erro.text = "Apaga o seu nome, todos os seus tempos do ranking, a sua fazenda aberta e o mapa dela. Não dá para desfazer."
		return
	_erro.text = "Um momento..."
	var e := await Rede.apagar_dados()
	abrir()
	_erro.text = "Os seus dados foram apagados." if e == "" else e


func fechar() -> void:
	visible = false
