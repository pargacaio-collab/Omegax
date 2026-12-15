extends SceneTree
## Rebirth 0.1.7: capturas comparativas reais (lobby, armário, mundo). Uso:
## xvfb-run -a godot --rendering-driver opengl3 --script res://tools/rebirth/capture_baseline.gd -- <pasta_absoluta>
const Launcher = preload("res://scripts/launcher.gd")
const Profile = preload("res://scripts/profile_009.gd")
var out := "/tmp/omega_capture"
func _initialize() -> void: call_deferred("run")
func shot(id: String, frames := 30) -> void:
	for i in frames: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + id + ".png")
	print("CAPTURE ", id)
func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	if not Profile.has_nick(): Profile.create_nick("Rebirth")
	root.size = Vector2i(1280, 720)
	var menu: Control = Launcher.new()
	root.add_child(menu); current_scene = menu
	await shot("01-lobby", 60)
	menu._show_page("locker")
	await shot("02-armario")
	menu.queue_free()
	await process_frame
	set_meta("graphics_quality", "balanced")
	root.get_node("Session").set_game_mode("explore")
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world); current_scene = world
	await shot("03-jogo-terceira-pessoa", 90)
	if world.get("atmosphere") != null: world.atmosphere.cycle_enabled = false
	var cam := Camera3D.new(); cam.far = 1800; cam.fov = 68; world.add_child(cam); cam.make_current()
	cam.position = Vector3(420, 260, 420); cam.look_at(Vector3(0, 8, 0))
	await shot("04-ilha-aerea")
	var p: Vector3 = world.player.global_position
	cam.position = p + Vector3(8, 4, 10); cam.look_at(p + Vector3.UP * 1.5)
	await shot("05-solo-proximo")
	quit()
