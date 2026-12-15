extends SceneTree
## 0.1.8: capturas das telas de vitória, derrota, espectador e morte sobre o mundo real.
## xvfb-run -a godot --rendering-driver opengl3 --script res://tools/rebirth/capture_results_018.gd -- <pasta_absoluta>
const Profile = preload("res://scripts/profile_009.gd")
var out := "/tmp/omega_results"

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
	if not Profile.has_nick(): Profile.create_nick("Rebirth")
	root.size = Vector2i(1280, 720)
	set_meta("graphics_quality", "balanced")
	root.get_node("Session").set_game_mode("battle_royale")
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world); current_scene = world
	for i in 90: await process_frame
	var ui: Control = world.match_ui
	for dims in [Vector2i(1280, 720), Vector2i(640, 360)]:
		root.size = dims; root.content_scale_size = dims
		var tag := str(dims.x)
		ui.show_match_result({"match_id": "v" + tag, "mode": "battle_royale", "won": true, "placement": 1, "kills": 7, "survival_seconds": 734,
			"rewards": {"victory_xp": 3000, "kill_xp": 350, "survival_xp": 120},
			"reward_receipt": {"xp": 3470, "before_level": 6, "after_level": 7, "before_xp": 2900, "after_xp": 3470}})
		await shot("vitoria-" + tag, 60)
		ui.clear_match_result()
		ui.show_match_result({"match_id": "d" + tag, "mode": "battle_royale", "won": false, "killer_nick": "NovaFox", "placement": 12, "kills": 2, "survival_seconds": 251,
			"rewards": {"kill_xp": 100, "placement_xp": 60, "survival_xp": 40},
			"reward_receipt": {"xp": 200, "before_level": 6, "after_level": 6, "before_xp": 2900, "after_xp": 3100}})
		await shot("derrota-" + tag, 60)
		ui.clear_match_result()
		ui.set_spectator_state({"active": true, "phase": "death", "killer": 19, "killer_nick": "NovaFox", "placement": 12, "xp": 200, "can_replay": false})
		await shot("morte-" + tag)
		ui.set_spectator_state({"active": true, "phase": "spectating", "nick": "NovaFox", "peer_id": 19, "kills": 5, "alive": 4, "can_replay": true})
		await shot("espectador-" + tag)
		ui.set_spectator_state({"active": false})
	quit()
