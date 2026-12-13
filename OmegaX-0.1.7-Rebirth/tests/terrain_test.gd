extends SceneTree
## Colisão e amostragem precisam concordar nas encostas e nas junções dos chunks.

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func run() -> void:
	var terrain = load("res://scripts/terrain.gd").new()
	root.add_child(terrain)
	var material := StandardMaterial3D.new()
	terrain.setup(material)
	await physics_frame
	await physics_frame
	await process_frame
	check(terrain.get_chunk_count() == 64, "Devem existir 64 chunks de terreno.")
	check(terrain.get_mesh_triangle_count() == 32768, "O terreno deve manter o orçamento de 32.768 triângulos.")
	check(not terrain.is_processing() and not terrain.is_physics_processing(), "O terreno deve ficar estático após a geração.")
	check(terrain.get_spawn_position().distance_to(Vector3(0, 0.05, 0)) < 0.001, "O ponto inicial deve ficar na clareira plana.")
	# Ilha (0.1.2+): 576 m de lado, mas os cantos do quadrado são oceano.
	check(is_equal_approx(terrain.get_map_half_extent(), 288.0) and terrain.is_inside_map(0.0, 0.0) and not terrain.is_inside_map(282.0, -282.0) and not terrain.is_inside_map(290.0, 0.0), "Os limites devem corresponder ao mapa ampliado de 576 m.")
	check(not terrain.is_inside_map(282.0, 0.0, 8.0), "A margem deve restringir o limite de colocação.")
	check(is_finite(terrain.get_height(10000.0, -10000.0)), "Consultar altura fora do mapa deve ser seguro.")
	var rng := RandomNumberGenerator.new()
	rng.seed = 91271
	var space: PhysicsDirectSpaceState3D = root.world_3d.direct_space_state
	var max_height: float = 0.0
	var collision_matches: bool = true
	var max_error: float = 0.0
	var normals_valid: bool = true
	for sample in 256:
		var x: float = rng.randf_range(-280.0, 280.0)
		var z: float = rng.randf_range(-280.0, 280.0)
		var expected: float = terrain.get_height(x, z)
		max_height = maxf(expected, max_height)
		var query := PhysicsRayQueryParameters3D.create(Vector3(x, 100.0, z), Vector3(x, -30.0, z), 1)
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			collision_matches = false
		else:
			var error: float = absf(hit.position.y - expected)
			max_error = maxf(error, max_error)
			collision_matches = collision_matches and error < 0.025
		var normal: Vector3 = terrain.get_normal(x, z)
		normals_valid = normals_valid and normal.y > 0.0 and absf(normal.length() - 1.0) < 0.001
	check(collision_matches, "A altura consultada deve coincidir com a colisão em 256 pontos; erro máximo: %f" % max_error)
	check(max_height > 45.0, "O mapa deve conter montanhas altas, além de ondulações.")
	check(normals_valid, "As normais devem ser unitárias e apontar para cima.")
	var seams_match: bool = true
	for x in [-216.0, -144.0, -72.0, 0.0, 72.0, 144.0, 216.0]:
		for z in [-173.2, -89.1, 18.3, 127.6, 214.1]:
			var query := PhysicsRayQueryParameters3D.create(Vector3(x, 100.0, z), Vector3(x, -30.0, z), 1)
			var hit: Dictionary = space.intersect_ray(query)
			seams_match = seams_match and not hit.is_empty()
			if not hit.is_empty():
				seams_match = seams_match and absf(hit.position.y - terrain.get_height(x, z)) < 0.025
	check(seams_match, "A colisão deve continuar presente nas junções entre chunks.")
	var flat: bool = true
	for point in [Vector2(0, 0), Vector2(12, -10), Vector2(-16, 8), Vector2(0, -20)]:
		flat = flat and absf(terrain.get_height(point.x, point.y)) < 0.001
	check(flat, "A clareira de início deve permitir testar o movimento em área plana.")
	var before: int = terrain.get_child_count()
	terrain.setup(material)
	check(terrain.get_child_count() == before, "Chamar setup novamente não deve duplicar os recursos físicos.")
	var ground_hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0, 2, 0), Vector3(0, -2, 0), 1))
	check(not ground_hit.is_empty() and ground_hit.collider.get_meta(&"surface_type", &"") == &"grass",
			"O terreno fornece uma identificação explícita de superfície para os passos.")
	var object := RigidBody3D.new()
	object.collision_layer = 4
	object.collision_mask = 1
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 0.5, 0.5)
	var collision := CollisionShape3D.new()
	collision.shape = box
	object.add_child(collision)
	root.add_child(object)
	object.position = Vector3(0, 1.4, 0)
	for tick in 90:
		await physics_frame
	check(absf(object.position.y - 0.25) < 0.06 and object.linear_velocity.length() < 0.15,
			"Um objeto físico cai e repousa sobre o terreno sem atravessá-lo.")
	object.queue_free()
	print("Terreno: ", checks - failures, "/", checks, " verificações aprovadas; 256 raios, erro máximo ", max_error, " m.")
	terrain.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)
