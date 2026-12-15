extends SceneTree
## Exact raised-house stalls observed in a natural 25-bot match.
const Profile = preload("res://scripts/profile_009.gd")
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1
func run() -> void:
	set_meta("graphics_quality", "economy"); set_meta("grass_quality", 0); set_meta("view_distance", 120.0)
	if not Profile.has_nick(): Profile.create_nick("BotRecovery014")
	root.get_node("Session").set_game_mode("battle_royale")
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world); current_scene = world
	for _i in 5: await physics_frame
	world.battle.set_process(false)
	var rules: RefCounted = world.battle.rules
	var bot := 100001
	var actor: Dictionary = rules.actors[bot]
	var state: Dictionary = world.battle.registry.get_state(bot)
	var cases := [{"position": Vector3(-120.94, 3.715, -103.51), "goal": Vector3(-84, .736, -96)},
		{"position": Vector3(1.249, 3.276, -45.238), "goal": Vector3(0, .05, 0)}]
	for index in cases.size():
		var scenario: Dictionary = cases[index]
		state.position = scenario.position
		actor.flight_state = "ground"; actor.ground_fall = false
		actor.nav_path = PackedVector3Array(); actor.nav_goal = Vector3.INF; actor.nav_until = 0.0
		actor.stuck = 0.0; actor.path_progress_distance = INF; actor.roof_exit_target = Vector3.INF
		var path: PackedVector3Array = rules._find_navigation_path(state.position, scenario.goal)
		var previous: Vector3 = state.position
		var valid := not path.is_empty()
		for point in path:
			valid = valid and rules._navigation_segment(previous, point)
			previous = point
		check(valid, "Raised-house %d path edges see actual registered physics walls" % index)
		var reached := false
		var bounded := true
		var no_wall_crossing := true
		for step in 600:
			rules._now = 100.0 + step * 0.1
			var before: Vector3 = state.position
			var falling := bool(actor.ground_fall)
			if falling: rules._tick_short_bot_fall(bot, 0.1, rules._now)
			else: rules._move_bot(bot, scenario.goal, 0.1)
			var after: Vector3 = state.position
			bounded = bounded and Vector2(after.x - before.x, after.z - before.z).length() < 0.53
			if not falling: no_wall_crossing = no_wall_crossing and rules._walking_clear(before, after)
			if after.distance_to(scenario.goal) < 0.7: reached = true; break
		check(reached, "Raised-house %d leaves its observed stuck position through the real door and stairs" % index)
		check(bounded and no_wall_crossing, "Raised-house %d recovery uses bounded collision-checked movement" % index)
	world.queue_free()
	for _i in 3: await process_frame
	print("Bot recovery 0.1.5: ", checks - failures, "/", checks)
	quit(1 if failures else 0)
