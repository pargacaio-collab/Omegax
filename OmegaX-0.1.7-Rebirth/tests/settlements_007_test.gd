extends SceneTree
## Distribuição real e portas/paredes/telhados físicos, sem rede.
const Buildings = preload("res://scripts/abandoned_settlements.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func ray(from: Vector3, to: Vector3) -> Dictionary:
	return root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


func visual_ray(mesh: Mesh, from: Vector3, to: Vector3) -> bool:
	# Verifica faces realmente voltadas para a câmera, como o culling do renderer.
	var direction: Vector3 = to - from
	for surface in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for triangle in range(0, indices.size(), 3):
			var a: Vector3 = vertices[indices[triangle]]
			var b: Vector3 = vertices[indices[triangle + 1]]
			var c: Vector3 = vertices[indices[triangle + 2]]
			if (b - a).cross(c - a).dot(direction) <= 0:
				continue
			if Geometry3D.segment_intersects_triangle(from, to, a, b, c) != null:
				return true
	return false


func run() -> void:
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
	await physics_frame
	await physics_frame
	await process_frame
	check(buildings.get_building_count() == 9, "A 0.0.8 substitui todos os modelos antigos por nove casas novas.")
	check(buildings.get_triangle_count() < 30000, "As construções respeitam um orçamento leve de triângulos.")
	check(buildings.get_interior_triangle_count() > 0 and buildings.get_interior_triangle_count() < 12000, "0.2.4: móveis internos ficam numa malha separada e leve (%d)." % buildings.get_interior_triangle_count())
	check(buildings._interior_visuals.size() == buildings.get_building_count() and buildings._interior_visuals.all(func(v): return v.visibility_range_end <= 60.0 and v.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF),
			"0.2.4: interiores só são desenhados de perto e sem sombra.")
	check(buildings.get_collision_shape_count() < 600, "Colisões usam poucas caixas compartilhadas.")
	check(not buildings.is_processing() and not buildings.is_physics_processing(), "As construções não processam geometria por quadro.")
	check(buildings.get_zombie_spawn_points().size() >= 21, "Há vários pontos externos para zumbis perto dos abrigos.")
	var near_center := false
	var houses := 0
	var cabins := 0
	for building in buildings._buildings:
		var transform: Transform3D = building.transform
		var size: Vector2 = building.size
		var point: Vector3 = transform.origin
		near_center = near_center or Vector2(point.x, point.z).length() < 55.0
		if building.house: houses += 1
		else: cabins += 1
		check(Vector2(point.x, point.z).length() >= 23 and not terrain.is_water(point.x, point.z),
				"Construção não ocupa o spawn nem fica dentro de lago/rios.")
		var node: Node3D = building.node
		var visual: MeshInstance3D = node.get_node("CombinedVisual")
		check(visual.mesh.get_surface_count() == 9 and visual.visibility_range_end == 260.0,
				"Cada casa combina nove materiais em uma malha com alcance visual limitado.")
		check(visual.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				"Abrigos não adicionam sombras dinâmicas.")
		var door_from: Vector3 = transform * Vector3(0, 1.0, -size.y * 0.5 - 0.8)
		var door_to: Vector3 = transform * Vector3(0, 1.0, -size.y * 0.5 + 0.8)
		check(ray(door_from, door_to).is_empty(), "A abertura da porta permite entrar, sem parede invisível.")
		var wall_from: Vector3 = transform * Vector3(size.x * 0.35, 1.0, -size.y * 0.5 - 0.8)
		var wall_to: Vector3 = transform * Vector3(size.x * 0.35, 1.0, -size.y * 0.5 + 0.8)
		check(not ray(wall_from, wall_to).is_empty(), "A parede ao lado da porta bloqueia tiros e personagens.")
		var roof_peak: float = float(building.wall_height) + size.x * 0.5 * tan(float(building.pitch))
		var roof: Dictionary = ray(transform * Vector3(0, roof_peak + 2.0, 0), transform * Vector3(0, 1.8, 0))
		check(not roof.is_empty() and float(roof.position.y) > point.y + 2.6,
				"O telhado tem colisão física sobre o interior.")
		var wall_height: float = building.wall_height
		var gable_height: float = size.x * 0.5 * tan(float(building.pitch))
		var physical_gables := true
		var visual_gables := true
		for side in [-1.0, 1.0]:
			var inside := Vector3(-size.x * 0.20, wall_height + gable_height * 0.35, 0)
			var outside := Vector3(inside.x, inside.y, side * (size.y * 0.5 + 0.8))
			for reverse in [false, true]:
				var start: Vector3 = outside if reverse else inside
				var end: Vector3 = inside if reverse else outside
				var hit: Dictionary = ray(transform * start, transform * end)
				physical_gables = physical_gables and not hit.is_empty()
				visual_gables = visual_gables and visual_ray(visual.mesh, start, end)
		check(physical_gables, "Os frontões bloqueiam tiros de dentro e de fora, acima das paredes.")
		check(visual_gables, "Os frontões fecham o telhado com faces visíveis tanto no interior quanto no exterior.")
		var floor_hit: Dictionary = ray(transform * Vector3(0, 0.5, 0), transform * Vector3(0, -0.5, 0))
		check(not floor_hit.is_empty() and absf(float(floor_hit.position.y) - point.y) < 0.02,
				"O piso visual apoia fisicamente o personagem.")
		check(not floor_hit.is_empty() and floor_hit.collider.get_meta(&"surface_type", &"") == &"wood"
				and floor_hit.collider.is_in_group(&"wood_floor"),
				"O contato no interior identifica madeira, sem depender apenas da posição no mapa.")
		# 0.1.9: o vidro das casas abandonadas está quebrado para permitir pular pela
		# janela. Antes este teste exigia vidro físico; agora o vão precisa estar livre
		# (e os cacos são só visuais), sem as tábuas antigas.
		var open_windows := 0
		for side in [-1.0, 1.0]:
			var hit: Dictionary = ray(transform * Vector3(side * (size.x * 0.5 + 0.6), 1.65, 0.35),
					transform * Vector3(side * (size.x * 0.5 - 0.6), 1.65, 0.35))
			if hit.is_empty():
				open_windows += 1
		check(open_windows == 2, "Janelas têm caixilhos e vidro quebrado: o vão fica livre para pular, sem as tábuas antigas.")
		check(absf(buildings.get_walkable_height(point.x, point.z) - point.y) < 0.001,
				"A consulta de altura dos zumbis acompanha o piso levantado.")
	check(near_center and houses == 9 and cabins == 0, "Há novas casas próximas do centro e nos nove lotes; não restam cabanas antigas.")
	var valid_spawns := true
	for at in buildings.get_zombie_spawn_points():
		valid_spawns = valid_spawns and at.is_finite() and not terrain.is_water(at.x, at.z)
	check(valid_spawns, "Spawns de zumbis são finitos e ficam em terreno seco.")
	var worst: Dictionary = buildings._buildings[0]
	for candidate in buildings._buildings:
		if float(candidate.steps[0].low) < float(worst.steps[0].low):
			worst = candidate
	await _walk_into_building(worst, terrain)
	await _walk_against_wall(buildings._buildings[0])
	var duplicate = Buildings.new()
	root.add_child(duplicate)
	duplicate.setup(terrain, forest)
	check(duplicate.get_building_positions() == buildings.get_building_positions(),
			"A distribuição independe de FPS, renderer ou instância do mapa.")
	var before: int = buildings.get_child_count()
	buildings.setup(terrain, forest)
	check(buildings.get_child_count() == before, "Repetir setup não duplica construções nem colisões.")
	check(buildings.get_obstacle_boxes().size() > 80, "Paredes e telhados fornecem caixas para a navegação dos zumbis.")
	print("Construções 0.0.8: ", checks - failures, "/", checks, " verificações aprovadas; ", buildings.get_building_count(), " abrigos, ", buildings.get_triangle_count(), " triângulos.")
	duplicate.queue_free()
	buildings.queue_free()
	forest.queue_free()
	terrain.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)


func _walk_against_wall(building: Dictionary) -> void:
	var transform: Transform3D = building.transform
	var walker := CharacterBody3D.new()
	walker.collision_layer = 2
	walker.collision_mask = 1
	walker.floor_snap_length = 0.55
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.78
	capsule.radius = 0.30
	var collision := CollisionShape3D.new()
	collision.shape = capsule
	collision.position.y = 0.90
	walker.add_child(collision)
	root.add_child(walker)
	walker.global_position = transform * Vector3(0, 0.04, -float(building.size.y) * 0.35)
	await physics_frame
	var direction: Vector3 = transform.basis.x.normalized()
	for tick in 120:
		walker.velocity.x = direction.x * 4.0
		walker.velocity.z = direction.z * 4.0
		walker.velocity.y = -0.1 if walker.is_on_floor() else walker.velocity.y - 9.8 / 60.0
		walker.move_and_slide()
		await physics_frame
	var local: Vector3 = transform.affine_inverse() * walker.global_position
	check(local.x < float(building.size.x) * 0.5 - 0.25 and local.x > 1.0,
			"Um personagem em movimento colide com a parede lateral e não atravessa a casa.")
	check(walker.is_on_floor() and absf(local.y) < 0.12,
			"O piso de madeira mantém apoio físico enquanto o personagem pressiona a parede.")
	walker.queue_free()
	await process_frame


func _walk_into_building(building: Dictionary, terrain: Node3D) -> void:
	var transform: Transform3D = building.transform
	var ramp: Dictionary = building.steps[0]
	var region: AABB = ramp.region
	var start: Vector3 = transform * Vector3(0, 0, region.position.z - 0.50)
	start.y = float(terrain.get_height(start.x, start.z)) + 0.06
	var walker := CharacterBody3D.new()
	walker.collision_layer = 2
	walker.collision_mask = 1
	walker.floor_snap_length = 0.55
	walker.floor_max_angle = deg_to_rad(46.0)
	walker.floor_constant_speed = true
	var shape := CapsuleShape3D.new()
	shape.radius = 0.30
	shape.height = 1.78
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position.y = 0.90
	walker.add_child(collision)
	root.add_child(walker)
	walker.global_position = start
	await physics_frame
	var direction: Vector3 = transform.basis.z.normalized()
	for tick in 160:
		walker.velocity.x = direction.x * 2.2
		walker.velocity.z = direction.z * 2.2
		walker.velocity.y = -0.1 if walker.is_on_floor() else walker.velocity.y - 9.8 / 60.0
		walker.move_and_slide()
		await physics_frame
	var local: Vector3 = transform.affine_inverse() * walker.global_position
	check(local.z > -float(building.size.y) * 0.5 + 0.5,
			"Um CharacterBody real sobe a entrada mais alta e cruza a porta sem saltar.")
	check(absf(walker.global_position.y - transform.origin.y) < 0.12,
			"Ao entrar, os pés permanecem apoiados no piso da casa.")
	walker.queue_free()
	await process_frame
