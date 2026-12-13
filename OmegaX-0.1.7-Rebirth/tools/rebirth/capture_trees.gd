extends SceneTree
## Rebirth 0.1.7: close das árvores e de uma encosta rochosa no mundo real.
const Profile = preload("res://scripts/profile_009.gd")
var out := "/tmp/omega_trees"
func _initialize() -> void: call_deferred("run")
func shot(id: String, frames := 20) -> void:
	for i in frames: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + id + ".png")
	print("CAPTURE ", id)
func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	set_meta("graphics_quality", args[1] if args.size() > 1 else "balanced")
	root.get_node("Session").set_game_mode("explore")
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world); current_scene = world
	await shot("warm", 60)
	if world.get("atmosphere") != null: world.atmosphere.cycle_enabled = false
	for child in world.find_children("*", "CanvasLayer", true, false): child.visible = false
	var cam := Camera3D.new(); cam.far = 1800; cam.fov = 60; world.add_child(cam); cam.make_current()
	var forest = world.find_children("*", "", true, false).filter(func(n): return n.has_method("get_tree_positions"))[0]
	var trees: PackedVector3Array = forest.get_tree_positions()
	var p: Vector3 = world.player.global_position
	var best := trees[0]
	for t in trees:
		if t.distance_to(p) < best.distance_to(p): best = t
	cam.position = best + Vector3(9, 4.5, 11); cam.look_at(best + Vector3.UP * 4.0)
	await shot("arvores_perto")
	cam.position = best + Vector3(26, 9, 30); cam.look_at(best + Vector3.UP * 3.0)
	await shot("arvores_medio")
	cam.position = Vector3(60, 70, 190); cam.look_at(Vector3(0, 30, 0))
	await shot("encostas")
	quit()
