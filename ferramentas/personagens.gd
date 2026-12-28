extends Node
## Fotos dos personagens para o menu de visitas. Uso: godot res://ferramentas/personagens.tscn

func _ready() -> void:
	var s := SubViewport.new()
	s.size = Vector2i(160, 160)
	s.transparent_bg = true
	s.own_world_3d = true
	s.msaa_3d = Viewport.MSAA_4X
	s.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(s)
	var a := WorldEnvironment.new()
	a.environment = Environment.new()
	a.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	a.environment.ambient_light_color = Color.WHITE
	a.environment.ambient_light_energy = 0.55
	s.add_child(a)
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-40, 30, 0)
	s.add_child(l)
	var c := Camera3D.new()
	c.projection = Camera3D.PROJECTION_ORTHOGONAL
	c.size = 2.25
	s.add_child(c)
	c.look_at_from_position(Vector3(1.2, 1.7, 4), Vector3(0, 0.95, 0))
	DirAccess.make_dir_recursive_absolute("res://imagens/personagens")
	for i in Dados.PERSONAGENS:
		var m := Visitante.modelo(i)
		s.add_child(m)
		(m.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer).play("idle")
		for n in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		s.get_texture().get_image().save_png("res://imagens/personagens/%d.png" % i)
		m.free()
	get_tree().quit()
