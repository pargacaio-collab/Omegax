extends SceneTree
## 0.1.9: personagem do jogo em close para compor o novo ícone (fundo transparente).
## xvfb-run -a godot --rendering-driver opengl3 --script res://tools/rebirth/render_icon_019.gd -- <skin> <saida.png>
const Avatar = preload("res://scripts/skin_avatar.gd")
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var args := OS.get_cmdline_user_args()
	var skin := args[0] if args.size() > 0 else "martin"
	var out := args[1] if args.size() > 1 else "/tmp/icon_hero.png"
	root.size = Vector2i(1280, 1280)
	root.transparent_bg = true
	var scene := Node3D.new(); root.add_child(scene)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.55, 0.45, 0.85); env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC; env.tonemap_white = 5.0
	var we := WorldEnvironment.new(); we.environment = env; scene.add_child(we)
	var key := DirectionalLight3D.new(); key.rotation_degrees = Vector3(-22, 205, 0); key.light_energy = 1.9; key.light_color = Color(1.0, 0.93, 0.88); scene.add_child(key)
	var rim := DirectionalLight3D.new(); rim.rotation_degrees = Vector3(-10, 35, 0); rim.light_energy = 2.6; rim.light_color = Color(0.78, 0.35, 1.0); scene.add_child(rim)
	var rim2 := DirectionalLight3D.new(); rim2.rotation_degrees = Vector3(-5, -40, 0); rim2.light_energy = 1.6; rim2.light_color = Color(0.45, 0.55, 1.0); scene.add_child(rim2)
	var cam := Camera3D.new(); cam.fov = 24; scene.add_child(cam); cam.make_current()
	var avatar: SkinAvatar = Avatar.new(); avatar.set_skin(skin); scene.add_child(avatar)
	avatar.set_process(false)
	avatar.animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	avatar.set_motion(0.0)
	avatar.animation_player.play(&"idle", 0.0)
	avatar.animation_player.seek(0.0, true); avatar._process(0.0)
	avatar.rotation_degrees.y = 14.0
	# close de rosto e ombros, câmera um pouco abaixo (personagem "heroico")
	var head := 1.53 + float(args[2]) if args.size() > 2 else 1.53
	cam.position = Vector3(0.30, head + 0.03, -2.05 - (float(args[3]) if args.size() > 3 else 0.0)); cam.look_at(Vector3(0.02, head, 0))
	for i in 10: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("ICON_HERO ", out)
	quit()
