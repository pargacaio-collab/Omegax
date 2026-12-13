extends SceneTree
## Rebirth 0.1.7: poses de lobby (base e gesto de tédio) de todas as skins.
## xvfb-run -a godot --rendering-driver opengl3 --script res://tools/rebirth/capture_poses.gd -- <pasta> [t1,t2,...] [yaw]
const Avatar = preload("res://scripts/skin_avatar.gd")
const Catalog = preload("res://scripts/cosmetic_catalog.gd")
var out := "/tmp/omega_poses"
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: out = args[0]
	var times := [0.6, 7.6]
	if args.size() > 1:
		times = []
		for v in args[1].split(","): times.append(float(v))
	var yaw := float(args[2]) if args.size() > 2 else 0.0
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1800, 420)
	var scene := Node3D.new(); root.add_child(scene)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR; env.background_color = Color("8fa6c4")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.70, 0.78, 1.0); env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC; env.tonemap_white = 5.0
	var we := WorldEnvironment.new(); we.environment = env; scene.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-38, 205, 0); sun.light_energy = 1.7; scene.add_child(sun)
	var cam := Camera3D.new(); cam.fov = 22; scene.add_child(cam); cam.make_current()
	var avatars: Array = []
	var count := Catalog.SKINS.size()
	for index in count:
		var avatar: SkinAvatar = Avatar.new(); avatar.set_skin(str(Catalog.SKINS[index].id))
		avatar.position.x = (index - (count - 1) * 0.5) * 1.0
		avatar.rotation.y = yaw
		scene.add_child(avatar); avatar.set_process(false)
		avatar.animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		avatar.set_preview_pose(true); avatar.set_motion(0.0)
		avatars.append(avatar)
	cam.position = Vector3(0, 1.0, -26.0); cam.look_at(Vector3(0, 1.0, 0)); cam.fov = 10.6
	for t in times:
		for avatar: SkinAvatar in avatars:
			var clip: String = "presentation_idle_" + avatar.skin_id
			avatar.animation_player.play(clip, 0.0); avatar.animation_player.seek(t, true); avatar._process(0.0)
		for i in 6: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out + "/pose_%.1f.png" % t)
		print("CAPTURE ", t)
	quit()
