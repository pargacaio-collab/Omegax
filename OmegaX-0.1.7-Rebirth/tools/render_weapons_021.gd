extends SceneTree
## 0.2.1: folha de contato das armas e facas novas (vista lateral e 3/4).
const Models = preload("res://scripts/weapon_models_015.gd")
var out_path := "res://docs/validacao-021/armas.png"
func _initialize() -> void: call_deferred("run")
func shot(id: String, melee: String, wrap: String, direction: Vector3, size: Vector2i) -> Image:
	var viewport := SubViewport.new()
	viewport.size = size; viewport.own_world_3d = true; viewport.transparent_bg = false
	viewport.msaa_3d = Viewport.MSAA_4X; viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var world := Node3D.new(); viewport.add_child(world)
	var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color("1d2330")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color("D9E5F3"); env.ambient_light_energy = .7
	var we := WorldEnvironment.new(); we.environment = env; world.add_child(we)
	for spec in [[Vector3(-40,-30,0),1.5,Color("FFF4E8")],[Vector3(35,125,0),.7,Color("A4C9FF")]]:
		var light := DirectionalLight3D.new(); light.rotation_degrees = spec[0]; light.light_energy = spec[1]; light.light_color = spec[2]; world.add_child(light)
	var model := Models.create_weapon(id, wrap, melee); world.add_child(model)
	var bounds: AABB = model.get_child(0).mesh.get_aabb()
	var camera := Camera3D.new(); camera.projection = Camera3D.PROJECTION_ORTHOGONAL; world.add_child(camera)
	camera.look_at_from_position(bounds.get_center() + direction.normalized() * 3.0, bounds.get_center(), Vector3.UP)
	camera.size = maxf(bounds.size.z, bounds.size.y) * 1.15
	camera.make_current()
	for frame in 6: await process_frame
	var image := viewport.get_texture().get_image()
	viewport.queue_free()
	return image
func run() -> void:
	var rows := [["rifle","classic","classic"],["smg","classic","classic"],["shotgun","classic","classic"],["sniper","classic","classic"],["heavy","classic","classic"],
		["melee","classic","classic"],["melee","circuit","classic"],["melee","solstice","classic"],["rifle","classic","ember"],["rifle","classic","arctic"],["rifle","classic","nebula"]]
	if OS.get_cmdline_user_args().size() > 0: out_path = OS.get_cmdline_user_args()[0]
	var cell := Vector2i(420, 240)
	var sheet := Image.create(cell.x * 2, cell.y * rows.size(), false, Image.FORMAT_RGBA8)
	for i in rows.size():
		var r: Array = rows[i]
		var side: Image = await shot(r[0], r[1], r[2], Vector3(1, 0.05, 0), cell)
		var three: Image = await shot(r[0], r[1], r[2], Vector3(0.8, 0.45, -0.6), cell)
		side.convert(Image.FORMAT_RGBA8); three.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(side, Rect2i(Vector2i.ZERO, cell), Vector2i(0, i * cell.y))
		sheet.blit_rect(three, Rect2i(Vector2i.ZERO, cell), Vector2i(cell.x, i * cell.y))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_path).get_base_dir())
	sheet.save_png(out_path)
	print("saved ", out_path)
	quit()
