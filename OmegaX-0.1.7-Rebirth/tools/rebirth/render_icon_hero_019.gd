extends SceneTree
## 0.1.9: personagem armado (mesmo boneco/arma do jogo) em close para o ícone. Fundo transparente.
## xvfb-run -a godot --rendering-driver opengl3 --script res://tools/rebirth/render_icon_hero_019.gd -- <skin> <arma> <saida.png> [yaw] [cam_x,cam_y,cam_z] [alvo_x,alvo_y,alvo_z] [fov]
func _initialize() -> void: call_deferred("run")
func _vec(text: String, fallback: Vector3) -> Vector3:
	var p := text.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2])) if p.size() == 3 else fallback
func run() -> void:
	var a := OS.get_cmdline_user_args()
	var skin := a[0] if a.size() > 0 else "mr_shadow"
	var weapon := a[1] if a.size() > 1 else "rifle"
	var out := a[2] if a.size() > 2 else "/tmp/hero.png"
	var yaw := float(a[3]) if a.size() > 3 else 200.0
	var cam_at := _vec(a[4], Vector3(0.9, 1.25, -1.9)) if a.size() > 4 else Vector3(0.9, 1.25, -1.9)
	var target := _vec(a[5], Vector3(0.05, 1.45, 0)) if a.size() > 5 else Vector3(0.05, 1.45, 0)
	root.size = Vector2i(2048, 2048)  # renderiza grande e reduz depois: bordas lisas
	root.transparent_bg = true
	root.msaa_3d = Viewport.MSAA_4X
	var scene := Node3D.new(); root.add_child(scene)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.50, 0.40, 0.80); env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC; env.tonemap_white = 4.0
	var we := WorldEnvironment.new(); we.environment = env; scene.add_child(we)
	var key := DirectionalLight3D.new(); key.rotation_degrees = Vector3(-28, 160, 0); key.light_energy = 2.0; key.light_color = Color(1.0, 0.94, 0.90); scene.add_child(key)
	var rim := DirectionalLight3D.new(); rim.rotation_degrees = Vector3(-12, 20, 0); rim.light_energy = 3.2; rim.light_color = Color(0.80, 0.30, 1.0); scene.add_child(rim)
	var rim2 := DirectionalLight3D.new(); rim2.rotation_degrees = Vector3(-8, -50, 0); rim2.light_energy = 2.2; rim2.light_color = Color(1.0, 0.25, 0.35); scene.add_child(rim2)
	var cam := Camera3D.new(); cam.fov = float(a[6]) if a.size() > 6 else 30.0; scene.add_child(cam); cam.make_current()
	var hero: Node3D = load("res://scenes/remote_player.tscn").instantiate()
	scene.add_child(hero)
	hero.set_cosmetics({"skin": skin, "wrap": "classic", "melee": "classic"})
	hero.set_equipment(weapon, 0.05, OS.get_environment("ICON_AIM") != "0")
	hero.set_snapshot(Vector3.ZERO, deg_to_rad(yaw), 0, 100, true, 1)
	for i in 50: await process_frame
	cam.position = cam_at; cam.look_at(target)
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.resize(1280, 1280, Image.INTERPOLATE_LANCZOS)
	image.save_png(out)
	print("ICON_HERO ", out)
	quit()
