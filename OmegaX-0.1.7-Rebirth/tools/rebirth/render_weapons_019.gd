extends SceneTree
## 0.1.9: ícones das 3 armas novas a partir do modelo 3D real (mesmo enquadramento de
## tools/render_weapon_models_p2.gd) e uma folha de conferência opcional.
## Uso: godot --rendering-driver opengl3 --script res://tools/rebirth/render_weapons_019.gd [-- --sheet=caminho.png]
const Models = preload("res://scripts/weapon_models_015.gd")
const NEW := ["dmr", "tactical_shotgun", "compact_smg"]
func _initialize() -> void: call_deferred("run")
func rendered(id: String, direction: Vector3, width: int, height: int, wrap_id := "classic", melee_id := "classic", roll := 0.0) -> Image:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(width, height)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var world := Node3D.new(); viewport.add_child(world)
	var env := Environment.new(); env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("D9E5F3"); env.ambient_light_energy = .75
	var environment := WorldEnvironment.new(); environment.environment = env; world.add_child(environment)
	for spec in [[Vector3(-40,-30,0),1.4,Color("FFF4E8")],[Vector3(35,125,0),.65,Color("A4C9FF")]]:
		var light := DirectionalLight3D.new(); light.rotation_degrees = spec[0]; light.light_energy = spec[1]; light.light_color = spec[2]; world.add_child(light)
	var model := Models.create_weapon(id, wrap_id, melee_id); world.add_child(model)
	var mesh: MeshInstance3D = model.get_child(0)
	var bounds := mesh.mesh.get_aabb()
	var center := bounds.get_center()
	var camera := Camera3D.new(); camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	world.add_child(camera)
	var up := Vector3.FORWARD if absf(direction.normalized().dot(Vector3.UP)) > .95 else Vector3.UP
	camera.look_at_from_position(center + direction.normalized() * 3.0, center, up)
	camera.rotate_object_local(Vector3.FORWARD, roll)
	var view_inverse := camera.global_transform.affine_inverse()
	var projected := Rect2()
	for i in 8:
		var point: Vector3 = view_inverse * bounds.get_endpoint(i)
		if i == 0: projected = Rect2(Vector2(point.x,point.y),Vector2.ZERO)
		else: projected = projected.expand(Vector2(point.x,point.y))
	camera.size = maxf(projected.size.y, projected.size.x * float(height) / float(width)) * 1.10
	camera.make_current()
	for frame in 5: await process_frame
	await RenderingServer.frame_post_draw
	var image: Image = viewport.get_texture().get_image()
	viewport.free()
	return image
func save_icon(image: Image, path: String) -> void:
	var used := image.get_used_rect()
	var crop := used.grow(3).intersection(Rect2i(Vector2i.ZERO,image.get_size()))
	var icon := image.get_region(crop)
	icon.save_png(path)
func run() -> void:
	root.size = Vector2i(1536, 900)
	for id in NEW:
		var image := await rendered(id,Vector3(-3,1.15,-.40),512,512,"classic","classic",.24)
		save_icon(image,"res://art/ui/wardrobe/weapon_"+id+".png")
	var sheet := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--sheet="): sheet = arg.substr(8)
	if not sheet.is_empty():
		var canvas := Image.create(1536, 900, false, Image.FORMAT_RGBA8)
		canvas.fill(Color("172333"))
		var ids := ["rifle", "dmr", "shotgun", "tactical_shotgun", "smg", "compact_smg"]
		for index in ids.size():
			var shot := await rendered(ids[index], Vector3(-3,.24,0), 512, 300)
			canvas.blend_rect(shot, Rect2i(Vector2i.ZERO, shot.get_size()), Vector2i((index % 3) * 512, (index / 3) * 300))
		for index in NEW.size():
			var shot := await rendered(NEW[index], Vector3(-2.4,1.3,-1.7), 512, 300)
			canvas.blend_rect(shot, Rect2i(Vector2i.ZERO, shot.get_size()), Vector2i(index * 512, 600))
		canvas.save_png(sheet)
	print("render_weapons_019: ", NEW)
	quit()
