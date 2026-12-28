class_name Boneco
extends Node3D
## O personagem de um jogador: o corpo e os movimentos. Serve para as visitas e para se ver em terceira pessoa.

const ALTURA := 1.75

var cara := -1: set = _vestir
var _anima: AnimationPlayer
var _corpo: Node3D
var _gesto_ate := 0


static func modelo(aparencia: int) -> Node3D:
	var c: Node3D = load("res://modelos/kenney/personagens/%d.glb" % clampi(aparencia, 0, Dados.PERSONAGENS - 1)).instantiate()
	c.scale = Vector3.ONE * 2.5
	return c


func _vestir(n: int) -> void:
	if n == cara:
		return
	cara = n
	if _corpo:
		_corpo.queue_free()
	_corpo = modelo(n)
	add_child(_corpo)
	_anima = _corpo.find_children("*", "AnimationPlayer", true, false)[0]
	for a in ["idle", "walk", "sprint"]:
		_anima.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	_anima.play("idle")


func _mexer(chao: float, subida: float) -> void:
	if chao < 0.3 and subida < 0.8 and Time.get_ticks_msec() < _gesto_ate:
		return
	var n := "jump" if subida > 1.2 else "sprint" if chao > 3.0 else "walk" if chao > 0.3 else "idle"
	if _anima.current_animation != n and not (n == "jump" and _anima.assigned_animation == "jump"):
		_anima.play(n, 0.15)
