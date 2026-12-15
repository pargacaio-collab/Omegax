extends SceneTree
## Native rendering of shared equipped/loot meshes; icons use alpha bounds, not square padding.
const Models = preload("res://scripts/weapon_models_015.gd")
const Gun = preload("res://scripts/simple_gun.gd")
const OUT := "res://docs/validacao-015-p2/armas"
var results: Dictionary = {}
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
	results[path] = {"pixels": [icon.get_width(),icon.get_height()],"visible_rect": [used.position.x,used.position.y,used.size.x,used.size.y],"native_model_render":true}
func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.size = Vector2i(1600, 1200)
	root.content_scale_size = Vector2i.ZERO
	var overlay := Control.new(); root.add_child(overlay)
	var bg := ColorRect.new(); bg.color = Color("172333"); bg.size = Vector2(1600,1200); overlay.add_child(bg)
	var directions := [["Lateral",Vector3(-3,.24,0)],["Superior",Vector3(0,3,.01)],["Inferior",Vector3(0,-3,.01)],["Frente / boca",Vector3(0,.09,-3)],["Tres quartos",Vector3(-2.4,1.3,-1.7)]]
	var ids := ["rifle","smg","shotgun","sniper","heavy"]
	for row in directions.size():
		for col in ids.size():
			var image := await rendered(ids[col],directions[row][1],320,216)
			var texture := TextureRect.new(); texture.texture = ImageTexture.create_from_image(image)
			texture.position = Vector2(col*320,row*240+24); texture.size = Vector2(320,216); overlay.add_child(texture)
			var label := Label.new(); label.text = ids[col].to_upper()+"  /  "+str(directions[row][0]); label.position = Vector2(col*320+12,row*240+4); label.add_theme_font_size_override("font_size",16); overlay.add_child(label)
			if ids[col] == "sniper": image.save_png(OUT+"/sniper-"+str(row)+".png")
	for _frame in 5: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT+"/01-modelos-cinco-vistas.png")
	for id in Gun.WEAPON_IDS:
		var image := await rendered(id,Vector3(-3,1.15,-.40),512,512,"classic","classic",.65 if id == "melee" else .24)
		save_icon(image,"res://art/ui/wardrobe/weapon_"+id+".png")
	for variant in ["classic","circuit","solstice"]:
		var image := await rendered("melee",Vector3(-3,1.15,-.40),512,512,"classic",variant,.65)
		save_icon(image,"res://art/ui/wardrobe/melee_"+variant+".png")
	for variant in ["classic","ember","arctic","nebula"]:
		var image := await rendered("rifle",Vector3(-3,1.15,-.40),512,512,variant,"classic",.24)
		save_icon(image,"res://art/ui/wardrobe/wrap_"+variant+".png")
	var file := FileAccess.open(OUT+"/icones.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(results,"\t"))
	overlay.free()
	print("Weapon renders: five real mesh views, six cropped weapon icons and existing wrap/melee variants.")
	quit()
