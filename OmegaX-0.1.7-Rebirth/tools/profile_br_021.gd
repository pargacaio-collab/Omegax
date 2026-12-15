extends SceneTree
## 0.2.1: mede o custo de processador da partida Battle Royale real (com bots) e
## quanto cada sistema pesa (desligando um por vez). Números do computador de
## desenvolvimento servem para comparar, não são o FPS de um celular.
## godot --headless --script res://tools/profile_br_021.gd [-- --frames=240]
const Profile = preload("res://scripts/profile_009.gd")
var frames := 240
var world: Node

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--frames="): frames = maxi(60, int(arg.trim_prefix("--frames=")))
	call_deferred("run")

func measure(label: String) -> float:
	var samples: Array = []
	for i in frames:
		var started := Time.get_ticks_usec()
		await process_frame
		samples.append((Time.get_ticks_usec() - started) / 1000.0)
	samples.sort()
	var total := 0.0
	for value in samples: total += float(value)
	var mean := total / samples.size()
	print("PERF %-28s media=%.2fms p95=%.2fms max=%.2fms" % [label, mean, float(samples[int(samples.size() * 0.95)]), float(samples[-1])])
	return mean

func toggle(nodes: Array, enabled: bool) -> void:
	for node in nodes:
		if is_instance_valid(node):
			node.set_process(enabled)
			node.set_physics_process(enabled)

func run() -> void:
	set_meta("graphics_quality", "economy"); set_meta("grass_quality", 1)
	if not Profile.has_nick(): Profile.create_nick("Perf021")
	root.get_node("Session").set_game_mode("battle_royale")
	world = load("res://scenes/main.tscn").instantiate(); root.add_child(world); current_scene = world
	for i in 90: await process_frame
	var battle = world.battle
	battle.rules.phase = "active"
	for id in battle.rules.actors: battle.rules.actors[id].flight_state = "ground"
	battle.registry.get_state(2).protected_until = 1.0e9
	for i in 120: await process_frame
	var base := await measure("partida completa")
	var groups := {
		"bots/regras": [battle],
		"zumbis": [world.get("zombie_world")],
		"grama": [world.get("grass")],
		"HUD": [world.online_world._hud],
		"tela de partida/minimapa": [world.get_node_or_null("HUD/MatchUI009"), world.get_node_or_null("HUD/OmegaMinimap")],
		"jogadores remotos": world.online_world._remotes.values(),
	}
	for name in groups:
		var nodes: Array = groups[name].filter(func(n): return n != null)
		toggle(nodes, false)
		var without := await measure("sem " + name)
		toggle(nodes, true)
		print("PESO %-26s %.2fms (%.0f%%)" % [name, base - without, (base - without) / maxf(0.001, base) * 100.0])
	quit()
