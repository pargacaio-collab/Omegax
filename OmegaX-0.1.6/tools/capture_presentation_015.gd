extends SceneTree
## Native GL evidence of the actual preview clip, meshes and restrained lighting.
const Avatar = preload("res://scripts/skin_avatar.gd")
const Catalog = preload("res://scripts/cosmetic_catalog.gd")
const OUTPUT := "res://docs/validacao-015-p1/pose-universal"
var actors: Array[SkinAvatar] = []
var heading: Label

func _initialize() -> void: call_deferred("run")

func capture(camera: Camera3D, phase: float, suffix: String, angle: float) -> void:
	for actor in actors:
		actor.rotation.y = angle
		actor.animation_player.play("presentation_idle", 0.0)
		actor.animation_player.seek(phase, true)
		actor._process(0.0)
	heading.text = "Omega X 0.1.5 | Pose universal de lobby e vestiário | %s | %.1f s / 4.8 s" % ["Frente" if angle == 0.0 else "Três quartos", phase]
	camera.make_current()
	for _frame in 5: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUTPUT + "/" + suffix + ".png")
	print("PRESENTATION_CAPTURE ", OUTPUT + "/" + suffix + ".png")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT)
	root.size = Vector2i(1600, 800)
	root.content_scale_size = Vector2i.ZERO
	var scene := Node3D.new()
	root.add_child(scene)
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color("182331")
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color(0.88, 0.91, 1.0)
	settings.ambient_light_energy = 0.65
	settings.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world := WorldEnvironment.new()
	world.environment = settings
	scene.add_child(world)
	for spec in [[Vector3(-35,145,0),Color(1,.97,.94),1.1], [Vector3(-20,-30,0),Color(.70,.77,1),.65], [Vector3(-15,10,0),Color(.70,.45,1),.35]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = spec[0]
		light.light_color = spec[1]
		light.light_energy = spec[2]
		scene.add_child(light)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.7
	camera.position = Vector3(0, 1.18, -8)
	scene.add_child(camera)
	camera.look_at(Vector3(0, 1.18, 0))
	var overlay := Control.new()
	root.add_child(overlay)
	heading = Label.new()
	heading.position = Vector2(24, 18)
	heading.add_theme_font_size_override("font_size", 24)
	for index in Catalog.SKINS.size():
		var actor := Avatar.new()
		actor.set_skin(str(Catalog.SKINS[index].id))
		scene.add_child(actor)
		actor.position = Vector3((index - 2) * 1.16, 0, 0)
		actor.set_process(false)
		actor.animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		actor.set_preview_pose(true)
		for _frame in 30:
			actor.animation_player.advance(1.0 / 60.0)
			actor._process(1.0 / 60.0)
		actors.append(actor)
		var label := Label.new()
		label.text = str(Catalog.SKINS[index].name)
		label.position = Vector2(camera.unproject_position(actor.position).x - 100, 760)
		label.size = Vector2(200, 32)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 22)
		overlay.add_child(label)
	overlay.add_child(heading)
	await capture(camera, 1.2, "01-frente-inspiracao", 0.0)
	await capture(camera, 3.6, "02-frente-expiracao", 0.0)
	await capture(camera, 1.2, "03-tres-quartos", -0.35)
	var file := FileAccess.open(OUTPUT + "/render.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"engine": Engine.get_version_info().string, "renderer": RenderingServer.get_current_rendering_method(), "adapter": RenderingServer.get_video_adapter_name(), "resolution": "1600x800", "animation": "presentation_idle", "cycle_seconds": 4.8, "phases_seconds": [1.2, 3.6], "all_five_actual_glbs": true, "light_setup": "same as SkinPreview", "limits": "Native OpenGL llvmpipe capture; visual evidence, not Android FPS measurement."}, "\t"))
	scene.free()
	overlay.free()
	quit()
