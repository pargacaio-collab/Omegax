extends SceneTree
## 0.2.0: fotos do menu e da partida em telas de tablet e celular.
## uso: godot --script res://tools/rebirth/capture_tablet_020.gd -- <pasta> [LxA ...]
const Profile = preload("res://scripts/profile_009.gd")
var out := "/tmp"
var world: Node


func _initialize() -> void:
	call_deferred("run")


func frame() -> void:
	await process_frame
	await RenderingServer.frame_post_draw


func capture(name: String) -> void:
	for _i in 6: await frame()
	var path := out.path_join(name + ".png")
	print("TABLET020 ", name, " ", root.get_texture().get_image().save_png(path), " ", root.get_visible_rect().size)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty(): out = args[0]
	var sizes: Array = []
	for index in range(1, args.size()):
		var parts: PackedStringArray = str(args[index]).split("x")
		sizes.append(Vector2i(int(parts[0]), int(parts[1])))
	if sizes.is_empty(): sizes = [Vector2i(1024, 768), Vector2i(1280, 800), Vector2i(1600, 720)]
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	set_meta("graphics_quality", "economy"); set_meta("grass_quality", 0); set_meta("view_distance", 120)
	if not Profile.has_nick(): Profile.create_nick("Tablet020")
	var session: Node = root.get_node_or_null("Session")
	for size in sizes:
		var tag := "%dx%d" % [size.x, size.y]
		root.size = size
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
		root.content_scale_size = Vector2i(1280, 720)
		var launcher: Node = load("res://scenes/launcher.tscn").instantiate()
		root.add_child(launcher); current_scene = launcher
		await capture("menu-" + tag)
		launcher.queue_free(); await process_frame
		if session != null: session.set_game_mode("explore")
		world = load("res://scenes/main.tscn").instantiate()
		root.add_child(world); current_scene = world
		for _i in 20: await frame()
		await capture("partida-" + tag)
		var ui: Node = world.get("match_ui")
		if ui != null and ui.get("minimap") != null:
			ui.minimap.set_expanded(true)
			await capture("mapa-" + tag)
			ui.minimap.set_expanded(false)
		var online: Node = world.get("online_world")
		if online != null and online.get("_hud") != null:
			online._hud._set_inventory_open(true)
			await capture("inventario-" + tag)
			online._hud._set_inventory_open(false)
		world.queue_free(); await process_frame; await process_frame
	quit()
