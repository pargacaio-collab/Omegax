extends SceneTree
## Renderiza o marcador azul do mapa visto de perto e de longe (validação visual 0.2.1).

const Marker = preload("res://scripts/world_marker_009.gd")


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var out := "res://docs/validacao-021/marcador_021.png"
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out = args[0]
	var shots: Array[Image] = []
	for distance in [18.0, 70.0, 220.0]:
		var vp := SubViewport.new()
		vp.size = Vector2i(560, 360)
		vp.own_world_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode = Environment.BG_COLOR
		env.environment.background_color = Color(0.53, 0.75, 0.95)
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color(0.8, 0.8, 0.8)
		vp.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-50, 30, 0)
		vp.add_child(sun)
		var ground := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(900, 900)
		ground.mesh = plane
		var green := StandardMaterial3D.new()
		green.albedo_color = Color(0.30, 0.62, 0.25)
		ground.material_override = green
		vp.add_child(ground)
		var player := Node3D.new()
		vp.add_child(player)
		player.position = Vector3(0, 1.7, distance)
		var marker := Marker.new()
		vp.add_child(marker)
		marker.configure({"peer_id": 2, "position": Vector3.ZERO, "nick": "Aliado"}, null, player)
		var cam := Camera3D.new()
		cam.fov = 70
		vp.add_child(cam)
		cam.position = player.position
		cam.look_at(Vector3(0, 6.0 + distance * 0.06, 0))
		cam.current = true
		for frame in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		shots.append(vp.get_texture().get_image())
	var sheet := Image.create(560 * shots.size(), 360, false, Image.FORMAT_RGBA8)
	for i in shots.size():
		var img := shots[i]
		img.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(img, Rect2i(0, 0, 560, 360), Vector2i(560 * i, 0))
	sheet.save_png(out)
	print("saved ", out)
	quit()
