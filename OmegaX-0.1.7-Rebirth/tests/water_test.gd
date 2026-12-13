extends SceneTree
## Hidrologia, leito físico e malha opaca precisam concordar entre renderers.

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
	terrain.setup(StandardMaterial3D.new())
	var water = load("res://scripts/water_features.gd").new()
	root.add_child(water)
	water.setup(terrain)
	await physics_frame
	await physics_frame
	await process_frame
	check(water.get_body_count() == 3, "Dois lagos e um rio devem usar três lotes de água.")
	check(water.get_mesh_triangle_count() > 300 and water.get_mesh_triangle_count() < 6000,
			"A malha de água deve existir dentro de um orçamento pequeno.")
	check(not water.is_processing() and not water.is_physics_processing(), "A água não deve gerar geometria continuamente.")
	check(not terrain.is_water(0.0, 0.0) and not is_finite(terrain.get_water_level(0.0, 0.0)), "O início deve permanecer seco.")
	# 0.1.2+: (250, 250) virou oceano da ilha; o contrato vale para terra seca
	# fora dos lagos/rio.
	var dry := Vector2.INF
	for candidate in [Vector2(40, -40), Vector2(-60, 30), Vector2(80, 80), Vector2(-90, -90)]:
		if terrain.is_inside_map(candidate.x, candidate.y, 20.0) and not terrain.is_water(candidate.x, candidate.y):
			dry = candidate
			break
	check(dry.is_finite() and not water.is_in_water(dry.x, dry.y) and water.get_water_depth(dry.x, dry.y) == 0.0,
			"Consultar água fora das regiões deve ser seguro.")
	var centers_wet: bool = true
	for center in CartoonTerrain.LAKE_CENTERS:
		centers_wet = centers_wet and water.is_in_water(center.x, center.y)
		centers_wet = centers_wet and absf(water.get_water_depth(center.x, center.y) - 0.60) < 0.02
	check(centers_wet, "Os dois lagos precisam de leito raso real.")
	var connected: bool = true
	for index in CartoonTerrain.RIVER_POINTS.size() - 1:
		for subdivision in 12:
			var at: Vector2 = CartoonTerrain.RIVER_POINTS[index].lerp(CartoonTerrain.RIVER_POINTS[index + 1], float(subdivision) / 12.0)
			connected = connected and water.is_in_water(at.x, at.y)
	check(connected, "O rio deve ligar os lagos sem interrupções na linha central.")
	var depth_bounded: bool = true
	var wet_samples: int = 0
	var physics_matches: bool = true
	var water_not_solid: bool = true
	var min_bank_normal_y: float = 1.0
	var space: PhysicsDirectSpaceState3D = root.world_3d.direct_space_state
	for z_index in range(40, 121, 3):
		for x_index in range(-140, 161, 3):
			var x: float = float(x_index)
			var z: float = float(z_index)
			var depth: float = terrain.get_water_depth(x, z)
			depth_bounded = depth_bounded and depth >= 0.0 and depth <= 0.605
			var signed_distance: float = terrain.get_water_signed_distance(x, z)
			if signed_distance > 0.0 and signed_distance < 10.0:
				min_bank_normal_y = minf(min_bank_normal_y, terrain.get_normal(x, z).y)
			if depth < 0.10 or wet_samples % 13 != 0:
				if depth >= 0.10:
					wet_samples += 1
				continue
			wet_samples += 1
			var query := PhysicsRayQueryParameters3D.create(Vector3(x, 80.0, z), Vector3(x, -10.0, z), 1)
			var hit: Dictionary = space.intersect_ray(query)
			physics_matches = physics_matches and not hit.is_empty()
			if not hit.is_empty():
				physics_matches = physics_matches and absf(hit.position.y - terrain.get_height(x, z)) < 0.025
				water_not_solid = water_not_solid and hit.position.y < CartoonTerrain.WATER_LEVEL - 0.07
	check(wet_samples > 200, "A hidrologia precisa ocupar áreas navegáveis além de pequenas poças.")
	check(depth_bounded, "A profundidade deve ficar limitada a 0,60 m.")
	check(physics_matches, "O leito sob os lagos e o rio deve coincidir com a colisão física.")
	check(water_not_solid, "A superfície visual não pode bloquear o personagem como um chão sólido.")
	check(min_bank_normal_y > 0.60, "As margens devem conectar o leito por rampas suaves.")
	var mesh_vertices: int = 0
	var no_above_bank: bool = true
	var level_constant: bool = true
	var material: Material
	var shared_material: bool = true
	for body in water._bodies:
		var arrays: Array = body.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		mesh_vertices += vertices.size()
		for vertex in vertices:
			level_constant = level_constant and absf(vertex.y - (CartoonTerrain.WATER_LEVEL + 0.004)) < 0.001
			no_above_bank = no_above_bank and terrain.get_height(vertex.x, vertex.z) <= CartoonTerrain.WATER_LEVEL + 0.025
		if material == null:
			material = body.material_override
		else:
			shared_material = shared_material and material == body.material_override
	check(mesh_vertices > 900 and level_constant, "Os lotes devem compartilhar a mesma superfície visual horizontal.")
	check(no_above_bank, "A malha deve ser recortada antes das margens acima da água.")
	check(shared_material, "Todos os lotes devem compartilhar um material leve.")
	var before: int = water.get_child_count()
	water.setup(terrain)
	check(water.get_child_count() == before, "Repetir setup não deve duplicar água.")
	print("Água e leito: ", checks - failures, "/", checks, " verificações aprovadas; ", water.get_mesh_triangle_count(), " triângulos; menor normal da margem ", min_bank_normal_y, ".")
	water.queue_free()
	terrain.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)
