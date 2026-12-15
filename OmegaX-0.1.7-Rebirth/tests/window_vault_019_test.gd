extends SceneTree
## 0.1.9: pular pelas janelas das casas reais do mapa (de fora para dentro e de dentro para fora).

const Buildings = preload("res://scripts/abandoned_settlements.gd")
var checks := 0
var failures := 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL: ", message)


func _initialize() -> void:
	call_deferred("_run")


func _ground(at: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.2, at + Vector3.DOWN * 6.0)
	var hit := root.get_world_3d().direct_space_state.intersect_ray(query)
	return Vector3(at.x, float(hit.position.y) + 0.02, at.z) if not hit.is_empty() else Vector3.INF


func _run() -> void:
	var terrain = load("res://scripts/terrain.gd").new()
	root.add_child(terrain)
	terrain.setup(StandardMaterial3D.new())
	var forest = load("res://scripts/forest.gd").new()
	forest.trunk_collisions = false
	root.add_child(forest)
	forest.setup(terrain)
	var buildings = Buildings.new()
	root.add_child(buildings)
	buildings.setup(terrain, forest)
	var player: CharacterBody3D = load("res://scenes/player.tscn").instantiate()
	root.add_child(player)
	player.set_physics_process(false)
	await physics_frame
	await physics_frame
	var outside_ok := 0
	var inside_ok := 0
	var tried := 0
	var landed_inside := 0
	var unexplained: Array = []
	for building in buildings._buildings:
		var transform: Transform3D = building.transform
		var size: Vector2 = building.size
		for side in [-1.0, 1.0]:
			tried += 1
			var outward: Vector3 = (transform.basis * Vector3(side, 0, 0)).normalized()
			# De fora para dentro.
			var outside := _ground(transform * Vector3(side * (size.x * 0.5 + 0.6), 0.0, 0.0))
			if outside.is_finite():
				player.global_position = outside
				await physics_frame
				var vault: Dictionary = player.find_window_vault(-outward)
				if vault.is_empty():
					# Só pode recusar se o peitoril estiver alto demais (> 1,9 m acima do chão de fora).
					var sill_height: float = transform.origin.y + 1.0 - outside.y
					if sill_height <= 1.9: unexplained.append("%.2f %s" % [sill_height, player.last_vault_reason])
				if not vault.is_empty():
					outside_ok += 1
					var local: Vector3 = transform.affine_inverse() * Vector3(vault.target)
					if absf(local.x) < size.x * 0.5 and buildings.find_interior(Vector3(vault.target) + Vector3.UP * 0.08) >= 0:
						landed_inside += 1
			# De dentro para fora.
			var inside := _ground(transform * Vector3(side * (size.x * 0.5 - 0.6), 0.5, 0.0))
			if inside.is_finite():
				player.global_position = inside
				await physics_frame
				var from_inside: Dictionary = player.find_window_vault(outward)
				if not from_inside.is_empty():
					inside_ok += 1
	print("janelas laterais: %d; de fora: %d (caem dentro: %d); de dentro: %d" % [tried, outside_ok, landed_inside, inside_ok])
	check(outside_ok >= tried * 0.6, "a maioria das janelas dá para pular de fora (%d/%d)" % [outside_ok, tried])
	check(unexplained.is_empty(), "de fora só recusa janela alta demais: %s" % str(unexplained))
	check(landed_inside == outside_ok, "quem pula de fora cai dentro da casa")
	check(inside_ok == tried, "todas as janelas dão para pular de dentro (%d/%d)" % [inside_ok, tried])
	print("window_vault_019: %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
