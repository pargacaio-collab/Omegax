extends SceneTree
## 0.2.1: folha de contato dos 8 emotes novos (4 momentos de cada).
## xvfb-run -a godot --rendering-driver opengl3 --script res://tools/render_emotes_021.gd -- <png>
const Avatar = preload("res://scripts/skin_avatar.gd")
const Catalog = preload("res://scripts/cosmetic_catalog.gd")
var out := "/tmp/omega_emotes.png"
func _initialize() -> void: call_deferred("run")
func run() -> void:
	if OS.get_cmdline_user_args().size() > 0: out = OS.get_cmdline_user_args()[0]
	root.size = Vector2i(1600, 900)
	var scene := Node3D.new(); root.add_child(scene)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR; env.background_color = Color("8fa6c4")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.70, 0.78, 1.0); env.ambient_light_energy = 0.75
	var we := WorldEnvironment.new(); we.environment = env; scene.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-38, 205, 0); sun.light_energy = 1.7; scene.add_child(sun)
	var cam := Camera3D.new(); scene.add_child(cam); cam.make_current()
	var emotes: Array = []
	for e in Catalog.EMOTES: emotes.append(str(e.id))
	var phases := [0.15, 0.4, 0.65, 0.9]
	var avatars: Array = []
	for row in emotes.size():
		for col in phases.size():
			var avatar: SkinAvatar = Avatar.new(); avatar.set_skin(str(Catalog.SKINS[0].id))
			avatar.position = Vector3((col - 1.5) * 1.6 + (row % 2) * 6.6 - 3.3, -(row / 2) * 2.3, 0)
			scene.add_child(avatar); avatar.set_process(false)
			avatar.animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			avatars.append([avatar, emotes[row], phases[col]])
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 9.6
	cam.position = Vector3(0, -2.5, -30); cam.look_at(Vector3(0, -2.5, 0))
	for item in avatars:
		var avatar: SkinAvatar = item[0]
		var clip := StringName("emote_" + str(item[1]))
		var length: float = avatar.animation_player.get_animation(clip).length
		avatar.animation_player.play(clip, 0.0); avatar.animation_player.seek(length * float(item[2]), true); avatar._process(0.0)
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("saved ", out, " ", emotes)
	quit()
