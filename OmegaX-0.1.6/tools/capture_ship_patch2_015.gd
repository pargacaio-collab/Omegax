extends SceneTree
const Models = preload("res://scripts/flight_models_012.gd")
const OUTPUT := "res://docs/validacao-015-p2/nave"
var camera: Camera3D

func _initialize() -> void: call_deferred("run")

func capture(label: String) -> void:
	for frame in 16: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUTPUT + "/" + label + ".png")
	print("SHIP_ENERGY_CAPTURE ", label)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT)
	root.size = Vector2i(1280, 720)
	var scene := Node3D.new()
	root.add_child(scene)
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color("111927")
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("B5BED8")
	settings.ambient_light_energy = 0.8
	settings.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = settings
	scene.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -30, 0)
	sun.light_energy = 1.6
	scene.add_child(sun)
	camera = Camera3D.new()
	camera.fov = 48
	camera.far = 140
	scene.add_child(camera)
	camera.make_current()
	var ship := Models.ship()
	scene.add_child(ship)
	camera.position = Vector3(-20, 11, 28)
	camera.look_at(Vector3(0, 0.1, 0))
	await capture("01-motores-energia")
	await create_timer(0.3).timeout
	await capture("02-motores-fluxo")
	camera.position = Vector3(21, 14, -29)
	camera.look_at(Vector3(0, 0.1, -1))
	await capture("03-frente-nivelada")
	camera.position = Vector3(8, 3.4, 17)
	camera.look_at(Vector3(2.0, -0.1, 8.1))
	await capture("04-bocais-conectados")
	var file := FileAccess.open(OUTPUT + "/render.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"engine": Engine.get_version_info().string, "renderer": RenderingServer.get_current_rendering_method(), "adapter": RenderingServer.get_video_adapter_name(), "particle_count": 28, "nozzle_local_positions": [[-4.65,-0.28,8.09],[4.65,-0.28,8.09],[0,-0.22,8.28]], "animated_node_transforms": false, "note": "Native OpenGL capture; not an Android/iOS performance measurement."}, "\t"))
	scene.free()
	quit()
