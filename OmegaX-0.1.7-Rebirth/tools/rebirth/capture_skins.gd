extends SceneTree
## Rebirth 0.1.7: retrato de frente/costas de todas as skins (validação visual).
## xvfb-run -a godot --rendering-driver opengl3 --script res://tools/rebirth/capture_skins.gd -- <pasta> [skin,...]
const Avatar = preload("res://scripts/skin_avatar.gd")
var out := "/tmp/omega_skins"
func _initialize() -> void: call_deferred("run")
func shot(id: String) -> void:
	for i in 20: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + id + ".png")
	print("CAPTURE ", id)
func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: out = args[0]
	var skins: Array = ["tuneco", "martin", "mr_shadow", "kuro", "maino"]
	if args.size() > 1: skins = args[1].split(",")
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1600, 800)
	var scene := Node3D.new(); root.add_child(scene)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR; env.background_color = Color("8fa6c4")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.70, 0.78, 1.0); env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC; env.tonemap_white = 5.0
	var we := WorldEnvironment.new(); we.environment = env; scene.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-38, 205, 0); sun.light_energy = 1.7; sun.light_color = Color(1.0, 0.95, 0.86); scene.add_child(sun)
	var rim := DirectionalLight3D.new(); rim.rotation_degrees = Vector3(-20, 20, 0); rim.light_energy = 0.6; rim.light_color = Color(0.7, 0.75, 1.0); scene.add_child(rim)
	var cam := Camera3D.new(); cam.fov = 30 if skins.size() > 2 else 20; scene.add_child(cam); cam.make_current()
	var avatars: Array = []
	for index in skins.size():
		var avatar = Avatar.new(); avatar.set_skin(str(skins[index]))
		avatar.position.x = (index - (skins.size() - 1) * 0.5) * 1.15
		scene.add_child(avatar); avatar.set_preview_pose(true); avatars.append(avatar)
	var width := skins.size() * 1.15
	cam.position = Vector3(0, 0.98, -maxf(6.6, width * 1.55)); cam.look_at(Vector3(0, 1.0, 0))
	await create_timer(0.6).timeout
	if skins.size() <= 2:
		cam.fov = 14; cam.position = Vector3(0, 0.95, -8.0); cam.look_at(Vector3(0, 0.93, 0))
	await shot("frente")
	for avatar in avatars: avatar.rotation.y = PI
	await shot("costas")
	for avatar in avatars: avatar.rotation.y = 0
	cam.fov = 18
	for index in avatars.size():
		var ax: float = avatars[index].position.x
		cam.position = Vector3(ax, 1.62, -2.2); cam.look_at(Vector3(ax, 1.6, 0))
		await shot("rosto_" + str(skins[index]))
	quit()
