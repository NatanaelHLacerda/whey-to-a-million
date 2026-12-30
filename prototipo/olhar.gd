extends Node
## Confere olhar e andar: gira pelo mouse, anda para onde olha, sem tremer, e prende o mouse de novo.

var j: Prototipo


func _tecla(k: Key, ap: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = ap
	Input.parse_input_event(e)


func _ready() -> void:
	j = Prototipo.new()
	add_child(j)
	for i in 60:
		await get_tree().process_frame
	j.telas.fechar()
	for k: Key in [KEY_W, KEY_UP]:
		_tecla(k, true)
		await get_tree().create_timer(0.3).timeout
		var parados := 0
		var a := j.jogador.rotation.y
		for i in 90:
			var e := InputEventMouseMotion.new()
			e.relative = Vector2(6, 0)
			Input.parse_input_event(e)
			var p := j.jogador.position
			await get_tree().process_frame
			if j.jogador.position.distance_to(p) < 0.001:
				parados += 1
		var v := j.jogador.velocity.normalized()
		print("tecla ", k, " girou ", snappedf(rad_to_deg(angle_difference(a, j.jogador.rotation.y)), 0.1), " anda/olha ", snappedf(v.dot(-j.jogador.global_basis.z), 0.001), " imagens sem andar ", parados, " de 90, fps ", Engine.get_frames_per_second())
		_tecla(k, false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var c := InputEventMouseButton.new()
	c.button_index = MOUSE_BUTTON_LEFT
	c.pressed = true
	Input.parse_input_event(c)
	for i in 3:
		await get_tree().process_frame
	print("clique prende o mouse ", Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	j.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	print("perdeu o foco: parou ", j.parado)
	for i in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("user://pausa.jpg", 0.85)
	get_tree().quit()
