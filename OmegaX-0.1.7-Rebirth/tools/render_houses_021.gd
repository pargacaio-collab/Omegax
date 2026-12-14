extends SceneTree
## 0.2.1: fotos das casas comuns (os três estilos) de frente e de lado.
## xvfb-run -a godot --rendering-driver opengl3 --script res://tools/render_houses_021.gd -- saida.png
var out_path := "res://docs/validacao-021/casas.png"
func _initialize() -> void: call_deferred("run")
func run() -> void:
	if OS.get_cmdline_user_args().size() > 0: out_path = OS.get_cmdline_user_args()[0]
	var world := Node3D.new(); root.add_child(world)
	var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color("8DBCE6")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color("D9E5F3"); env.ambient_light_energy = .5
	var we := WorldEnvironment.new(); we.environment = env; world.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-45, -30, 0); sun.light_energy = 1.0; sun.shadow_enabled = true; world.add_child(sun)
	var terrain := CartoonTerrain.new(); terrain.name = "Terrain"; world.add_child(terrain)
	var forest := CartoonForest.new(); forest.name = "Forest"; forest.trunk_collisions = false; world.add_child(forest); forest.setup(terrain)
	var houses: Node3D = load("res://scripts/abandoned_settlements.gd").new(); houses.name = "AbandonedSettlements"; world.add_child(houses); houses.setup(terrain, forest)
	houses.configure_quality("high")
	var camera := Camera3D.new(); camera.fov = 50; camera.far = 500; world.add_child(camera); camera.make_current()
	var picks: Array = []
	for i in houses._buildings.size():
		var b: Dictionary = houses._buildings[i]
		if not bool(b.get("house", false)): continue
		if picks.filter(func(p): return int(houses._buildings[p].style) == int(b.style)).is_empty(): picks.append(i)
	var cell := Vector2i(560, 360)
	var shots: Array = []
	for i in picks:
		var b: Dictionary = houses._buildings[i]
		var t: Transform3D = b.transform
		var size: Vector2 = b.size
		for view in [Vector3(-0.55, 0.32, -1.0), Vector3(1.0, 0.45, 0.5)]:
			var focus := t * Vector3(0, 2.2, 0)
			var dir: Vector3 = (t.basis * view).normalized()
			camera.look_at_from_position(focus + dir * (size.length() * 1.15 + 4.0), focus, Vector3.UP)
			for f in 8: await process_frame
			var image := root.get_viewport().get_texture().get_image()
			image.resize(cell.x, cell.y)
			image.convert(Image.FORMAT_RGBA8)
			shots.append(image)
	var sheet := Image.create(cell.x * 2, cell.y * ceili(shots.size() / 2.0), false, Image.FORMAT_RGBA8)
	for i in shots.size():
		sheet.blit_rect(shots[i], Rect2i(Vector2i.ZERO, cell), Vector2i((i % 2) * cell.x, (i / 2) * cell.y))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_path).get_base_dir())
	sheet.save_png(out_path)
	print("saved ", out_path, " houses=", picks, " tris=", houses.get_triangle_count())
	quit()
