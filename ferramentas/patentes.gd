extends Node
## Fotografa o prêmio de cada patente e guarda em imagens/patentes. Rode de novo se um prêmio mudar:
##   godot --resolution 1280x720 res://ferramentas/patentes.tscn
const OLHO := [[Vector3(38, 3.6, -2), Vector3(50, 1.4, -10)], [Vector3(39, 3.4, -4), Vector3(50, 2.6, -9)], [Vector3(-12, 6.5, -20), Vector3(0, 4.2, -52)], [Vector3(-36, 8, -54), Vector3(-46, 6, -88)]]


func _ready() -> void:
	var ceu := CeuMelhorado.new()
	add_child(ceu)
	ceu.atualizar(10.0)
	var p := Paisagem.new()
	add_child(p)
	var cam := Camera3D.new()
	cam.fov = 58
	cam.far = 2200
	add_child(cam)
	cam.make_current()
	Partida.tempo = 240.0
	for i in 4:
		p.promover(i)
		cam.look_at_from_position(OLHO[i][0], OLHO[i][1])
		for k in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var f := get_viewport().get_texture().get_image()
		f.resize(640, 360, Image.INTERPOLATE_LANCZOS)
		f.save_jpg("res://imagens/patentes/%d.jpg" % i, 0.9)
	get_tree().quit()
