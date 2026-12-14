extends SceneTree
## Queda da nave até o chão, só com a grama: mede o custo por tick de física
## (o travamento de "a grama aparece de uma vez"). Sem renderizador: CPU pura.
## Uso: godot --headless --script res://tools/rebirth/grass_descent_019.gd -- --grass=0..5 --profile=economy

var _grass_quality := 1
var _profile := "economy"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--grass="): _grass_quality = clampi(int(arg.trim_prefix("--grass=")), 0, 5)
		elif arg.begins_with("--profile="): _profile = arg.trim_prefix("--profile=")
	call_deferred("_run")


static func descend(field: GrassField, terrain: CartoonTerrain, player: Node3D, ticks_air: int, ticks_ground: int) -> Dictionary:
	var dt := 1.0 / 60.0
	var start := Vector3(-150.0, 0.0, -120.0)
	var target := Vector3(40.0, 0.0, 35.0)
	var samples: Array[float] = []
	var first_visible_tick := -1
	for tick in ticks_air + ticks_ground:
		var at: Vector3
		if tick < ticks_air:
			var t := float(tick) / float(ticks_air)
			at = start.lerp(target, t)
			var ground := terrain.get_height(at.x, at.z)
			at.y = ground + lerpf(220.0, 1.0, t)
		else:
			at = target + Vector3(float(tick - ticks_air) * dt * 6.0, 0.0, float(tick - ticks_air) * dt * 2.0)
			at.y = terrain.get_height(at.x, at.z) + 1.0
			if tick == ticks_air: field.set_aerial_view(false)
		player.global_position = at
		var begin := Time.get_ticks_usec()
		field._physics_process(dt)
		samples.append(float(Time.get_ticks_usec() - begin) / 1000.0)
		if first_visible_tick < 0 and field.visible:
			for chunk in field.get_children():
				if chunk is MultiMeshInstance3D and chunk.visible:
					first_visible_tick = tick
					break
	var sorted := samples.duplicate()
	sorted.sort()
	return {"max_ms": snappedf(sorted[-1], 0.01), "p99_ms": snappedf(sorted[int(sorted.size() * 0.99)], 0.01),
		"mean_ms": snappedf(samples.reduce(func(a, b): return a + b, 0.0) / samples.size(), 0.001),
		"ticks_over_4ms": samples.filter(func(v): return v > 4.0).size(),
		"ticks_over_2ms": samples.filter(func(v): return v > 2.0).size(),
		"first_visible_tick": first_visible_tick, "stats": field.get_preload_stats()}


func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var terrain := CartoonTerrain.new()
	holder.add_child(terrain)
	terrain._ensure_height_data()
	var player := Node3D.new()
	holder.add_child(player)
	player.global_position = terrain.get_spawn_position()
	var field := GrassField.new()
	field.distance_quality = _grass_quality
	field.blades_per_side = [4, 8, 10, 12][maxi(0, ["economy", "balanced", "high", "ultra"].find(_profile))]
	field.configure_quality(_profile)
	holder.add_child(field)
	field.configure(player, terrain)
	field.set_physics_process(false)
	await field.prepare_initial_data()
	field.set_aerial_view(true)
	var result := descend(field, terrain, player, 900, 300)
	result["grass_quality"] = _grass_quality
	result["profile"] = _profile
	print("OMEGA_GRASS_DESCENT ", JSON.stringify(result))
	quit()
