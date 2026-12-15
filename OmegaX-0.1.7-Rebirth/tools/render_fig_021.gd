extends SceneTree
## Renderiza a árvore de cura 0.2.1 (viva e queimada) de longe e de perto.

const Fig = preload("res://scripts/mystic_fig_sculpture_015.gd")


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var out := "res://docs/validacao-021/arvore_cura_021.png"
	var args := OS.get_cmdline_user_args()
	if not args.is_empty(): out = args[0]
	var views := [[Vector3(0, 6, 30), Vector3(0, 5, 0), false], [Vector3(9, 2.2, 10), Vector3(0, 5.2, 0), false], [Vector3(-3, 1.7, 6.5), Vector3(0.3, 5.3, 1.0), false], [Vector3(0, 6, 30), Vector3(0, 5, 0), true]]
	var shots: Array[Image] = []
	for view in views:
		var vp := SubViewport.new()
		vp.size = Vector2i(560, 420)
		vp.msaa_3d = Viewport.MSAA_2X
		vp.own_world_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var env := WorldEnvironment.new()
		env.environment = Environment.new()
		env.environment.background_mode = Environment.BG_COLOR
		env.environment.background_color = Color(0.55, 0.76, 0.95)
		env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.environment.ambient_light_color = Color(0.62, 0.74, 1.0)
		env.environment.ambient_light_energy = 0.7
		vp.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-48, 35, 0)
		sun.light_energy = 1.1
		vp.add_child(sun)
		var ground := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(200, 200)
		ground.mesh = plane
		var green := StandardMaterial3D.new()
		green.albedo_color = Color(0.32, 0.58, 0.26)
		ground.material_override = green
		vp.add_child(ground)
		var tree := Fig.create(false)
		Fig.apply_draw_range(tree, 3)
		vp.add_child(tree)
		if view[2]:
			Fig.set_burning(tree, true)
		var cam := Camera3D.new()
		cam.fov = 62
		vp.add_child(cam)
		cam.position = view[0]
		cam.look_at(view[1])
		cam.current = true
		for frame in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		shots.append(img)
	var sheet := Image.create(560 * 2, 420 * 2, false, Image.FORMAT_RGBA8)
	for i in shots.size():
		sheet.blit_rect(shots[i], Rect2i(0, 0, 560, 420), Vector2i(560 * (i % 2), 420 * (i / 2)))
	sheet.save_png(out)
	print("saved ", out)
	quit()
