extends SceneTree
## 0.2.1: folha de contato da asa-delta nova (cores e abertura).
const Models = preload("res://scripts/flight_models_012.gd")
var out_path := "res://docs/validacao-021/asa_delta.png"
func _initialize() -> void: call_deferred("run")
func shot(color: String, direction: Vector3, deployment: float, size: Vector2i) -> Image:
	var viewport := SubViewport.new()
	viewport.size = size; viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X; viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var world := Node3D.new(); viewport.add_child(world)
	var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color("7FB4E6")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color("D9E5F3"); env.ambient_light_energy = .7
	var we := WorldEnvironment.new(); we.environment = env; world.add_child(we)
	for spec in [[Vector3(-50,-30,0),1.4,Color("FFF4E8")],[Vector3(35,125,0),.6,Color("A4C9FF")]]:
		var light := DirectionalLight3D.new(); light.rotation_degrees = spec[0]; light.light_energy = spec[1]; light.light_color = spec[2]; world.add_child(light)
	var glider := Models.glider(color); world.add_child(glider)
	Models.animate_glider(glider, deployment, 0.0, 0.1, true)
	var camera := Camera3D.new(); camera.fov = 40; world.add_child(camera)
	camera.look_at_from_position(Vector3(0, .1, 0) + direction.normalized() * 6.4, Vector3(0, .1, 0), Vector3.UP)
	camera.make_current()
	for frame in 6: await process_frame
	var image := viewport.get_texture().get_image()
	viewport.queue_free()
	return image
func run() -> void:
	if OS.get_cmdline_user_args().size() > 0: out_path = OS.get_cmdline_user_args()[0]
	var cells := [["violet", Vector3(0.9, 0.7, -1.0), 1.0], ["cyan", Vector3(0, 1, 0.05), 1.0], ["ember", Vector3(0, 0.15, -1), 1.0],
		["gold", Vector3(-1, 0.2, 0.6), 1.0], ["prism", Vector3(0.7, -0.5, -0.8), 1.0], ["jade", Vector3(0.9, 0.7, -1.0), 0.45]]
	var cell := Vector2i(480, 300)
	var sheet := Image.create(cell.x * 2, cell.y * 3, false, Image.FORMAT_RGBA8)
	for i in cells.size():
		var c: Array = cells[i]
		var image: Image = await shot(c[0], c[1], c[2], cell)
		image.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, cell), Vector2i((i % 2) * cell.x, (i / 2) * cell.y))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_path).get_base_dir())
	sheet.save_png(out_path)
	print("saved ", out_path)
	quit()
