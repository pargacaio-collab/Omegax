extends SceneTree
## Actual wave simulation, presentation snapshot reconciliation and HUD counters.
const Rules = preload("res://network/zombie_rules.gd")
const World = preload("res://scripts/zombie_world.gd")
const HUD = preload("res://scripts/game_hud.gd")
var checks := 0
var failures := 0
var now := 0.0

class Presentation extends Node3D:
	var state: Dictionary = {}
	func apply_snapshot(data: Dictionary) -> void: state = data.duplicate(true)

class Combat extends Node:
	var state: Dictionary = {}
	func set_zombie_status(data: Dictionary) -> void: state = data.duplicate(true)

func _initialize() -> void: call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func tick(rules: RefCounted, count: int = 1) -> void:
	for index in count:
		now += 0.1
		rules.step(0.1, {1: {"position": Vector3.ZERO, "alive": true}}, now)

func run() -> void:
	var rules := Rules.new()
	rules.configure(func(_x: float, _z: float): return 0.0)
	rules.set_mode("zombies")
	var wave_events := 0
	var finish_events := 0
	for expected in range(1, 11):
		for guard in 150:
			if rules.wave >= expected: break
			tick(rules)
		check(rules.wave == expected, "Next wave starts after the legitimate cleared interval.")
		for guard in 1000:
			if rules._pending_spawn == 0: break
			tick(rules)
			if rules._pending_spawn > 0:
				rules.radial_damage(Vector3.ZERO, 1000.0, 100000, now)
		check(rules._pending_spawn == 0 and rules.alive_count() == 1, "Real queue drains leaving its final living enemy.")
		tick(rules, 90)
		var held := rules.snapshot()
		check(held.wave == expected and held.waves_completed == expected - 1 and not held.completed,
			"A living survivor blocks wave advancement and final victory beyond the entire interval.")
		check(held.alive == 1 and held.remaining == 1 and held.pending_spawn == 0 and held.countdown == 0,
			"Drained spawn queue still reports its living survivor and no countdown.")
		rules.radial_damage(Vector3.ZERO, 1000.0, 100000, now)
		tick(rules)
		var clear := rules.snapshot()
		check(clear.remaining == 0 and clear.waves_completed == expected and clear.completed == (expected == 10),
			"Only eliminating the final enemy clears the wave or awards the final victory.")
		check((clear.countdown > 0) == (expected < 10), "Only cleared nonfinal waves show a next-wave countdown.")
		for event in rules.take_events():
			if event.kind == "wave_completed": wave_events += 1
			if event.kind == "match_finished": finish_events += 1
	tick(rules, 200)
	check(rules.wave == 10 and wave_events == 10 and finish_events == 1 and rules.take_events().is_empty(),
		"All ten real waves finish exactly once and never create an eleventh wave.")
	# A blocked spawn remains required even with no living enemies on screen.
	var blocked := Rules.new()
	blocked.configure(func(_x: float, _z: float): return INF)
	blocked.set_mode("zombies")
	tick(blocked, 100)
	var queued := blocked.snapshot()
	check(queued.wave == 1 and queued.alive == 0 and queued.pending_spawn == 8 and queued.remaining == 8
		and queued.countdown == 0 and queued.waves_completed == 0, "Unspawned enemies block clearance and remain in the counter.")
	await _test_snapshot_and_hud()
	print("Zombie wave counter 0.1.5: ", checks - failures, "/", checks, " checks passed.")
	quit(1 if failures > 0 else 0)

func _test_snapshot_and_hud() -> void:
	var world := World.new()
	root.add_child(world)
	var presentation := Presentation.new()
	var combat := Combat.new()
	world.add_child(presentation)
	world.add_child(combat)
	world._configured = true
	world._presentation = presentation
	world._combat = combat
	var enemy := {"id": 1, "alive": true, "hp": 60, "position": [0, 0, 0]}
	world._apply_snapshot({"sequence": 1, "enemies": [enemy], "mode": "zombies", "wave": 4,
		"alive": 0, "remaining": 0, "countdown": 6.0, "completed": true})
	check(combat.state.alive == 1 and combat.state.remaining == 1 and combat.state.countdown == 0
		and not combat.state.completed, "Legacy or stale counters reconcile against actual living enemies before reaching the HUD.")
	world._apply_snapshot({"sequence": 2, "enemies": [enemy], "mode": "zombies", "wave": 4,
		"alive": 1, "remaining": 3, "pending_spawn": 2, "countdown": 6.0})
	check(combat.state.remaining == 3 and combat.state.pending_spawn == 2 and presentation.state == combat.state,
		"Enemy presentation and HUD receive one consistent alive-plus-queue snapshot.")
	world._apply_snapshot({"sequence": 1, "enemies": [], "mode": "zombies", "remaining": 0, "countdown": 7})
	check(world.get_snapshot().remaining == 3, "Delayed snapshots cannot restore obsolete countdowns or counters.")
	var hud := HUD.new()
	root.add_child(hud)
	await process_frame
	hud.hud_layout.set_option("zombie_mode", 2)
	hud.set_zombie_status(4, 1, 3, 6.0)
	check(hud._zombie_full_text.contains("Vivos: 1") and hud._zombie_full_text.contains("A surgir: 2")
		and hud._zombie_full_text.contains("3 restantes") and not hud._zombie_full_text.contains("Próxima"),
		"Detailed HUD separates living enemies and queued spawns and suppresses impossible countdowns.")
	hud.set_zombie_status(4, 30, 0, 6.0, "zombies", 10, true)
	check(hud._zombie_compact_text.contains("30 restantes") and not hud._zombie_full_text.contains("CONCLUÍDAS")
		and not hud._zombie_full_text.contains("Próxima"), "Living enemies cannot appear as zero remaining or completed even with stale scalar fields.")
	hud.set_zombie_status(4, 0, 0, 4.2)
	check(hud._zombie_full_text.contains("Próxima em 5 s"), "Legitimate cleared-wave countdown remains visible.")
	hud.queue_free()
	world.queue_free()
	await process_frame
