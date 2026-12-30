extends Node
## Fotos do site, tiradas dentro do jogo e guardadas em site/estatico/img. Rode de novo se a cara do jogo mudar:
##   godot --resolution 1280x960 res://ferramentas/site.tscn
## O fundo do lançador (lancador/capa.webp) sai com: godot --resolution 1920x1106 res://ferramentas/site.tscn -- --capa
## Não usa a internet nem a partida salva neste computador.
const PASTA := "res://site/estatico/img/%s.webp"
const PATENTES := ["bronze", "prata", "ouro", "diamante"]
## Quem aparece na foto das visitas: nome, personagem, lugar, giro em graus e fala (0 = calado).
const GENTE := [["Zé", 0, Vector3(-1.0, 0, 14.6), 20, 0], ["Lia", 1, Vector3(0.9, 0, 15.2), -20, 2], ["Nico", 17, Vector3(2.7, 0, 14.2), -40, 0], ["Duda", 9, Vector3(-2.9, 0, 14.0), 45, 0]]

var m
var _cam := Camera3D.new()


func _ready() -> void:
	Rede.servidor = ""
	Salvo.arquivo = "user://foto_do_site.save"
	Salvo.apagar()
	m = load("res://principal.tscn").instantiate()
	add_child(m)
	m.hud.continuar()
	m.hud.visible = false
	m.jogador.visible = false
	_cam.far = 2200
	add_child(_cam)
	_cam.make_current()
	_fabrica()
	for i in 1500:      # a esteira se enche e as luzes ficam verdes
		await get_tree().physics_frame

	if "--capa" in OS.get_cmdline_user_args():
		await _capa()
		Salvo.apagar()
		get_tree().quit()
		return
	await _foto("fabrica", 9.4, Vector3(8.6, 3.9, 0.6), Vector3(0.2, 1.0, 4.4), 56, Vector2i(1047, 900))
	var gente := []
	for g: Array in GENTE:
		var v := Visitante.criar(m, g[0], g[1], g[0] == "Zé")
		v.position = g[2]
		v.rotation_degrees.y = g[3]
		v._anima.play("idle")
		if g[4]:
			v.falar(g[4])
		gente.append(v)
	await _foto("visita", 8.6, Vector3(0.6, 2.2, 20.6), Vector3(0.1, 1.35, 12.0), 46, Vector2i(1280, 720))
	for v: Node in gente:
		v.free()
	m.paisagem.enfeitar(14)      # sem o balão, que ficaria cortado no alto
	for i in 4:
		m.paisagem.promover(i)
		await _foto(PATENTES[i], 15.0 if i < 3 else 18.6, Vector3(-21, 10, -28), Vector3(-25, 3.4, -88), 48, Vector2i(800, 600))
	Salvo.apagar()
	get_tree().quit()


## Fim de tarde, com a fábrica e as pessoas à direita: a esquerda fica livre para os textos do lançador.
func _capa() -> void:
	for g: Array in [["Lia", 1, Vector3(-4.4, 0, 15.0), -8], ["Nico", 17, Vector3(2.7, 0, 15.2), -40]]:
		var v := Visitante.criar(m, g[0], g[1], false)
		v.position = g[2]
		v.rotation_degrees.y = g[3]
		v._anima.play("idle")
	for l: Node in m.find_children("*", "Label3D", true, false):
		l.visible = false
	await _foto("../../../lancador/capa", 17.4, Vector3(-8.3, 3.8, 25.0), Vector3(-2.9, 1.4, 8.0), 44, Vector2i(1920, 1106))


## Quatro vacas, a linha completa e a esteira até o caminhão.
func _fabrica() -> void:
	Partida.saldo = 1e6
	for z in range(-2, -8, -1):
		m.colocar("esteira", Vector2i(0, z), 0)
	for x in range(-3, 7):
		if x != 0:
			m.colocar("tubo", Vector2i(x, 9), 0)
	for v: Array in [[-4, "holandesa"], [2, "girolando"], [5, "holandesa"]]:
		m.prender_vaca(m.chegar_vaca(v[1]), m.colocar("cercado", Vector2i(v[0], 10), 0))


func _foto(nome: String, hora: float, de: Vector3, para: Vector3, angulo: float, tam: Vector2i) -> void:
	Rede.relogio = func() -> float: return hora * Dados.SEGUNDOS_POR_HORA      # a hora da foto: o sol sai do relógio
	_cam.fov = angulo
	_cam.look_at_from_position(de, para)
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var f := get_viewport().get_texture().get_image()
	var t := f.get_size()      # corta do centro, na proporção da foto
	var c := Vector2i(mini(t.x, t.y * tam.x / tam.y), mini(t.y, t.x * tam.y / tam.x))
	f = f.get_region(Rect2i((t - c) / 2, c))
	f.resize(tam.x, tam.y, Image.INTERPOLATE_LANCZOS)
	f.save_webp(PASTA % nome, true, 0.84)
