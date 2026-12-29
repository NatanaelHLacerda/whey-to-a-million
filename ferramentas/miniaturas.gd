extends Node3D
## Fotografa cada item da loja e guarda em imagens/loja, e cada ferramenta em imagens/mao. Rode de novo se um modelo mudar:
##   godot res://ferramentas/miniaturas.tscn [-- mao]      # mao: só as ferramentas
func _ready() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(400, 280)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var am := WorldEnvironment.new()
	am.environment = Environment.new()
	am.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	am.environment.ambient_light_color = Color("dfe9f2")
	am.environment.ambient_light_energy = 0.75
	vp.add_child(am)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-48, -152, 0)
	sol.light_energy = 1.0
	vp.add_child(sol)
	var cam := Camera3D.new()
	cam.fov = 24
	vp.add_child(cam)
	await _ferramentas(vp, cam)
	if "mao" in OS.get_cmdline_user_args():
		get_tree().quit()
		return
	vp.size = Vector2i(400, 280)
	for id: String in Dados.RACAS.keys() + Dados.PECAS.keys():
		var n := Node3D.new()
		vp.add_child(n)
		var tam := Vector3(0.9, 1.35, 1.7)
		if Dados.RACAS.has(id):
			Malhas.vaca(n, id)
		elif id == "vaga":
			var c := Caminhao.new()
			n.add_child(c)
			c.set_physics_process(false)
			c.position = Vector3.ZERO
			tam = Vector3(8, 2.7, 2.6)
		else:
			var quantos := 3 if id in Dados.POR_METRO else 1
			var t: Vector2i = Dados.PECAS[id].tam
			for i in quantos:
				var p := Peca.criar(id)
				n.add_child(p)
				p.position = Vector3(0, 0, i - (quantos - 1) / 2.0)
				if id == "tubo":
					p.desenhar_tubo([0, 0, 1, 1] as Array[int], false, false, true)
				elif id == "cruzamento":
					p.desenhar_cruzamento([1, 1, 1, 1] as Array[int], [true, false] as Array[bool])
			tam = Vector3(t.x, {"cercado": 2.5, "esteira": 0.6, "rapida": 0.6, "tubo": 0.6, "cruzamento": 0.8, "alimentador": 2.8, "posto": 2.6, "receptor": 2.9, "maquina": 3.4, "embaladora": 2.9}[id], t.y * quantos)
		var alvo := Vector3(0, tam.y * 0.47, 0)
		cam.position = alvo + Vector3(1.0, 0.62, -1.15).normalized() * (tam.length() * 0.5 / tan(deg_to_rad(12.0)) * 0.92)
		cam.look_at_from_position(cam.position, alvo)
		for i in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png("res://imagens/loja/%s.png" % id)
		n.queue_free()
		await get_tree().process_frame
	get_tree().quit()


## Quadradas, para os lugares da barra.
func _ferramentas(vp: SubViewport, cam: Camera3D) -> void:
	vp.size = Vector2i(320, 320)
	DirAccess.make_dir_recursive_absolute("res://imagens/mao")
	for i in [1, 2, 3]:
		var n := Node3D.new()
		vp.add_child(n)
		var alvo := Vector3(0, 0.0, 0)
		var de := Vector3(0.1, 0.12, -1.0)
		var longe := 1.7
		match i:
			1:
				Fazenda3D.por(n, "mao/puxador", Vector3.ZERO, false)
				alvo = Vector3(0, -0.06, 0.0)
				de = Vector3(-1.0, 0.3, -0.45)
			2:
				Fazenda3D.por(n, "mao/chave_inglesa", Vector3.ZERO, false)
				n.rotation_degrees.z = -50
			3:
				Jogador.por_martelo(n)
				n.rotation_degrees.z = -50
		cam.look_at_from_position(alvo + de.normalized() * longe, alvo)
		for q in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var foto := vp.get_texture().get_image()
		var usado := foto.get_used_rect()
		var lado := maxi(usado.size.x, usado.size.y) + 4
		var meio := Image.create_empty(lado, lado, false, foto.get_format())      # a ferramenta no meio, enchendo a foto
		meio.blit_rect(foto, usado, (Vector2i(lado, lado) - usado.size) / 2)
		meio.resize(128, 128, Image.INTERPOLATE_LANCZOS)
		meio.save_png("res://imagens/mao/%d.png" % i)
		n.queue_free()
		await get_tree().process_frame
