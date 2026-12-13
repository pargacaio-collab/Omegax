extends SceneTree
## Rebirth 0.1.7: retratos do armário renderizados com o shader real do jogo.
## xvfb-run -a godot --rendering-driver opengl3 --script res://tools/rebirth/render_portraits.gd
const Avatar = preload("res://scripts/skin_avatar.gd")
const Catalog = preload("res://scripts/cosmetic_catalog.gd")
func _initialize() -> void: call_deferred("run")
func run() -> void:
	root.size = Vector2i(512, 512)
	root.transparent_bg = true
	var scene := Node3D.new(); root.add_child(scene)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.72, 0.80, 1.0); env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC; env.tonemap_white = 5.0
	var we := WorldEnvironment.new(); we.environment = env; scene.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-30, 215, 0); sun.light_energy = 1.8; sun.light_color = Color(1.0, 0.95, 0.88); scene.add_child(sun)
	var rim := DirectionalLight3D.new(); rim.rotation_degrees = Vector3(-15, 30, 0); rim.light_energy = 0.9; rim.light_color = Color(0.70, 0.62, 1.0); scene.add_child(rim)
	var cam := Camera3D.new(); cam.fov = 20; scene.add_child(cam); cam.make_current()
	# Enquadramento idêntico e frontal para todos: ícones simétricos e alinhados.
	for skin in Catalog.SKINS:
		var avatar: SkinAvatar = Avatar.new(); avatar.set_skin(str(skin.id)); scene.add_child(avatar)
		avatar.set_process(false)
		avatar.animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		avatar.set_preview_pose(true); avatar.set_motion(0.0)
		avatar.animation_player.play("presentation_idle_" + str(skin.id), 0.0)
		avatar.animation_player.seek(0.0, true); avatar._process(0.0)
		cam.position = Vector3(0, 1.66, -2.75); cam.look_at(Vector3(0, 1.66, 0))
		for i in 8: await process_frame
		await RenderingServer.frame_post_draw
		var path := "res://art/models/%s_portrait.png" % str(skin.id)
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path(path))
		print("PORTRAIT ", path)
		# miniatura do armário: corpo até a coxa, rosto sempre na mesma altura
		cam.position = Vector3(0, 1.56, -3.25); cam.look_at(Vector3(0, 1.56, 0))
		for i in 6: await process_frame
		await RenderingServer.frame_post_draw
		var thumb := root.get_texture().get_image()
		thumb.resize(320, 320, Image.INTERPOLATE_LANCZOS)
		thumb.save_png(ProjectSettings.globalize_path("res://art/ui/wardrobe/skin_%s.png" % str(skin.id)))
		avatar.free()
	quit()
