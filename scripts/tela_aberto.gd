class_name TelaAberto
extends ColorRect
## O jogo já está aberto em outra janela. Com duas, a última a fechar passaria por cima da partida da outra.
## Cada janela deixa a hora em um arquivo, de 2 em 2 segundos. Se a hora é velha, a outra já fechou ou travou.

const MARCA_S := 2.0
const VELHA_S := 8.0

static var ligada := DisplayServer.get_name() != "headless"      # os testes abrem muitos jogos ao mesmo tempo
static var eu := ""

var hud: Hud
var _texto: Label
var _espera := 0.0
var _presa := false        # fechou a outra: abre de novo com a partida dela


func _init(h: Hud) -> void:
	hud = h


static func _arquivo() -> String:
	return Salvo.caminho("corrida") + ".aberto"      # a mesma marca nos dois modos: é um jogo só


## Há outra janela do jogo viva neste computador?
static func outra() -> bool:
	var p := FileAccess.get_file_as_string(_arquivo()).split(" ") if FileAccess.file_exists(_arquivo()) else PackedStringArray()
	return p.size() == 2 and p[0] != eu and absf(Time.get_unix_time_from_system() - p[1].to_float()) < VELHA_S


static func marcar() -> void:
	var f := FileAccess.open(_arquivo(), FileAccess.WRITE)
	if f:
		f.store_string("%s %.1f" % [eu, Time.get_unix_time_from_system()])


static func soltar() -> void:
	if ligada and eu != "" and FileAccess.file_exists(_arquivo()) and FileAccess.get_file_as_string(_arquivo()).begins_with(eu + " "):
		DirAccess.remove_absolute(_arquivo())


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
	hud._rotulo(v, "O JOGO JÁ ESTÁ ABERTO", 40, Estilo.OURO, HORIZONTAL_ALIGNMENT_CENTER).add_theme_font_override("font", Estilo.forte())
	_texto = hud._rotulo(v, "", 20, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	var b := hud._botao_grande(v, Color("2f4c5a"))
	b.text = "Fechar esta janela"
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func() -> void: get_tree().quit())
	visible = false
	if eu == "":
		eu = Crypto.new().generate_random_bytes(8).hex_encode()
	if not ligada:
		return
	if outra():
		abrir("Ele está em outra janela deste computador.\nJogue nela, ou feche-a: esta continua sozinha em seguida.")
	else:
		marcar()


## Esta janela para aqui e não grava mais nada.
func abrir(t: String) -> void:
	_texto.text = t
	visible = true
	_presa = true
	hud.mundo._apagada = true
	Partida.jogando = false
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(dt: float) -> void:
	if not ligada:
		return
	_espera -= dt
	if _espera > 0.0:
		return
	_espera = 1.0 if visible else MARCA_S
	if not visible:
		if outra():      # o computador dormiu, ou as duas abriram juntas: fica a que marcou por último
			abrir("Ele está em outra janela deste computador.\nJogue nela, ou feche-a: esta continua sozinha em seguida.")
		else:
			marcar()
	elif _presa and not outra():
		_presa = false
		get_tree().paused = false
		get_tree().reload_current_scene()
