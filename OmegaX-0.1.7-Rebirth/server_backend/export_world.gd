extends SceneTree
## Execute no Godot para reconstruir dados autoritativos após editar o terreno/floresta.
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var terrain := CartoonTerrain.new()
	root.add_child(terrain)
	var heights: Array = []
	for z in CartoonTerrain.GRID_SAMPLES:
		for x in CartoonTerrain.GRID_SAMPLES:
			heights.append(snappedf(terrain.get_height(float(x) * CartoonTerrain.GRID_STEP - CartoonTerrain.HALF_EXTENT,
					float(z) * CartoonTerrain.GRID_STEP - CartoonTerrain.HALF_EXTENT), 0.00001))
	var forest := CartoonForest.new()
	forest.trunk_collisions = false
	root.add_child(forest)
	forest.setup(terrain)
	var trees: Array = []
	for i in forest.get_tree_count():
		var p: Vector3 = forest.get_tree_positions()[i]
		trees.append([p.x, p.y, p.z, float(forest._scales[i]), int(forest._varieties[i])])
	var houses: Node3D = load("res://scripts/abandoned_settlements.gd").new()
	root.add_child(houses)
	houses.setup(terrain, forest)
	var props: Node3D = load("res://scripts/world_props_009.gd").new()
	root.add_child(props)
	props.setup(terrain, houses, forest)
	var floors: Array = []
	for building in houses._buildings:
		var placement: Transform3D = building.transform
		var steps: Array = []
		for step in building.steps:
			var region: AABB = step.region
			steps.append({"region": [region.position.x, region.position.z, region.size.x, region.size.z], "low": step.low, "high": step.high})
		floors.append({"origin": _vector(placement.origin), "yaw": placement.basis.get_euler().y,
				"size": [building.size.x, building.size.y], "steps": steps})
	# 0.2.1: piso/rampas dos locais novos, pontos de navegação e áreas ocupadas (bots online).
	var poi_floors: Array = []
	for item in props.poi_sites.get_floors():
		var placement: Transform3D = item.transform
		var entry := {"origin": _vector(placement.origin), "yaw": placement.basis.get_euler().y, "half": [item.half.x, item.half.y], "y": item.y}
		if item.has("y_end"): entry["y_end"] = item.y_end
		poi_floors.append(entry)
	var poi_nav_points: Array = []
	for point in props.get_poi_navigation_points(): poi_nav_points.append(_vector(point))
	var poi_footprints: Array = []
	for item in props.poi_sites.get_footprints():
		var placement: Transform3D = item.transform
		poi_footprints.append({"origin": _vector(placement.origin), "yaw": placement.basis.get_euler().y, "half": [item.half.x, item.half.y]})
	var obstacles: Array = []
	var solid_boxes: Array = houses.get_obstacle_boxes()
	solid_boxes.append_array(props.get_obstacle_boxes())
	for obstacle in solid_boxes:
		var placement: Transform3D = obstacle.transform
		obstacles.append({"origin": _vector(placement.origin), "basis": [_vector(placement.basis.x), _vector(placement.basis.y), _vector(placement.basis.z)], "size": _vector(obstacle.size)})
	var convexes: Array = []
	var solid_convexes: Array = houses.get_convex_obstacles()
	solid_convexes.append_array(props.get_convex_obstacles())
	for obstacle in solid_convexes:
		var points: Array = []
		for point in obstacle.points:
			points.append(_vector(obstacle.transform * point))
		convexes.append({"points": points})
	var scenery: Array = []
	for record in props.get_prop_records():
		scenery.append({"type": record.type, "position": _vector(record.position), "scale": _vector(record.scale),
				"yaw": record.yaw, "variant": record.variant})
	var zombie_spawns: Array = []
	for point in houses.get_zombie_spawn_points():
		if props.is_spawn_clear(point.x, point.z):
			zombie_spawns.append(_vector(point))
	var figs: Array = ControlledLayout012.serializable_figs(ControlledLayout012.build_figs(terrain,houses,forest,props))
	var candidates: Array = LootLayout012.build(terrain,houses,forest,props)
	for candidate in candidates:
		for key in ["position","approach"]:
			if candidate.get(key) is Vector3: candidate[key] = _vector(candidate[key])
	var file := FileAccess.open("res://server_backend/world.json", FileAccess.WRITE)
	if file == null:
		push_error("Não foi possível gravar server_backend/world.json: " + str(FileAccess.get_open_error()))
		quit(1)
		return
	file.store_string(JSON.stringify({"version": "0.1.8-r1", "coast": OmegaCoast012.serializable(), "step": CartoonTerrain.GRID_STEP,
			"samples": CartoonTerrain.GRID_SAMPLES, "half_extent": CartoonTerrain.HALF_EXTENT, "heights": heights, "trees": trees,
			"floors": floors, "obstacles": obstacles, "convexes": convexes, "props": scenery,
			"zombie_spawns": zombie_spawns, "figs": figs,
			"poi_floors": poi_floors, "poi_nav_points": poi_nav_points, "poi_footprints": poi_footprints, "loot_candidates": candidates, "weapons": WeaponCatalog.serializable()}))
	file.close()
	var chest_file := FileAccess.open("res://server_backend/chest_points_012.json", FileAccess.WRITE)
	if chest_file == null:
		push_error("Não foi possível gravar candidatos de baús.")
		quit(1)
		return
	chest_file.store_string(JSON.stringify(candidates, "\t"))
	chest_file.close()
	print("Exportados ", heights.size(), " pontos, ", trees.size(), " árvores, ", scenery.size(),
			" props, ", figs.size(), " figueiras, ", candidates.size(), " candidatos de baús e ", zombie_spawns.size(), " spawns seguros para backend 0.1.5.")
	terrain.queue_free()
	forest.queue_free()
	houses.queue_free()
	props.queue_free()
	quit()


func _vector(value: Vector3) -> Array:
	return [value.x, value.y, value.z]
