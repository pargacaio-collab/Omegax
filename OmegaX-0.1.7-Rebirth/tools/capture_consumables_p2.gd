extends SceneTree
## Native OpenGL evidence of the actual camera-relative consumable helpers.
const Models = preload("res://scripts/item_models_011.gd")
const Hands = preload("res://scripts/consumable_hands_015.gd")
const OUTPUT := "res://docs/validacao-015-p2/consumiveis"
const SKINS := ["tuneco", "mr_shadow", "martin", "maino", "kuro"]
const ITEMS := ["mini_shield", "big_shield", "medkit"]
var cells: Array[Dictionary] = []
var canvas: Control

func _initialize() -> void: call_deferred("run")

func make_cell(skin: String, item: String, at: Vector2, phase: float, caption: String) -> void:
	var container := SubViewportContainer.new()
	container.position = at + Vector2(0, 35)
	container.size = Vector2(320, 295)
	canvas.add_child(container)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(320, 295)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(viewport)
	var scene := Node3D.new()
	viewport.add_child(scene)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("182331")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.88, 0.91, 1.0)
	environment.environment.ambient_light_energy = 0.70
	scene.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-30, -30, 0)
	light.light_energy = 0.9
	scene.add_child(light)
	var camera := Camera3D.new()
	camera.near = 0.035
	camera.fov = 72.0
	scene.add_child(camera)
	var prop := Models.create_item(item)
	scene.add_child(prop)
	var hands := Hands.new()
	prop.add_child(hands)
	Models.set_consumption_progress(prop, item, phase)
	hands.update_view(camera, skin, item, phase, true)
	cells.append({"prop":prop,"hands":hands,"camera":camera,"skin":skin,"item":item,"phase":phase})
	var label := Label.new()
	label.position = at + Vector2(8, 6)
	label.text = caption
	label.add_theme_font_size_override("font_size", 18)
	canvas.add_child(label)

func save(file: String) -> void:
	for frame in 6: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUTPUT + "/" + file + ".png")
	print("CONSUMABLE_CAPTURE ", file)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT)
	root.size = Vector2i(1600, 1040)
	root.content_scale_size = Vector2i.ZERO
	canvas = Control.new()
	root.add_child(canvas)
	for row in ITEMS.size():
		for column in SKINS.size():
			make_cell(SKINS[column], ITEMS[row], Vector2(column*320,row*340), 0.5, SKINS[column]+" · "+ITEMS[row])
	await save("01-cinco-skins-tres-consumiveis")
	for cell in cells: cell.hands.update_view(cell.camera,cell.skin,cell.item,0.13,true); Models.set_consumption_progress(cell.prop,cell.item,0.13)
	await save("02-preparacao-e-tampas")
	for cell in cells: cell.hands.update_view(cell.camera,cell.skin,cell.item,0.92,true); Models.set_consumption_progress(cell.prop,cell.item,0.92)
	await save("03-encerramento")
	var proof := {"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"actual_models_and_view_hands":true,"skins":SKINS,"items":ITEMS,"phases":[0.13,0.5,0.92],"existing_passed_checks_repeated":false,"mobile_device_tested":false}
	var file := FileAccess.open(OUTPUT+"/capturas.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(proof,"\t"))
	canvas.free()
	await process_frame
	quit()
