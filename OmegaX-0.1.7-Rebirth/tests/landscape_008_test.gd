extends SceneTree
## Regressões 0.0.8: física idêntica entre perfis, clareiras e orçamentos de vegetação.

const Layout = preload("res://scripts/world_layout.gd")
const PROFILES := ["economy", "balanced", "high", "ultra"]
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func settle(field: GrassField) -> void:
	while field.get_pending_chunk_count() > 0:
		field._physics_process(1.0 / 60.0)


func run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var terrain := CartoonTerrain.new()
	holder.add_child(terrain)
	var player := Node3D.new()
	holder.add_child(player)
	var reference := PackedVector3Array()
	var clearings := Layout.get_building_clearings()
	for profile in PROFILES:
		var forest := CartoonForest.new()
		forest.configure_quality(profile)
		forest._terrain = terrain
		forest._create_distribution()
		var positions: PackedVector3Array = forest.get_tree_positions()
		if reference.is_empty():
			reference = positions.duplicate()
		check(positions == reference, "A posição e a ordem física das árvores devem ser idênticas em todos os perfis/rede.")
		check(positions.size() >= 600 and positions.size() <= 1000, "O bosque ampliado precisa manter densidade e limite conhecido.")
		var grounded: bool = true
		var clear: bool = true
		for at in positions:
			grounded = grounded and absf(at.y - terrain.get_height(at.x, at.z)) < 0.01
			for clearing in clearings:
				clear = clear and not clearing.has_point(Vector2(at.x, at.z))
		check(grounded and clear, "Árvores devem nascer no chão e fora de todas as clareiras das casas.")
		forest.free()

	var dense_forest := CartoonForest.new()
	dense_forest.configure_quality("ultra")
	holder.add_child(dense_forest)
	dense_forest.setup(terrain)
	dense_forest.configure(player)
	# O teto continua 780; desde a costa da ilha (0.1.2) cabem 750 posições válidas, sempre as mesmas.
	check(dense_forest.get_tree_count() >= 700 and dense_forest.get_tree_count() <= dense_forest.max_trees, "A configuração padrão deve gerar os 780 troncos determinísticos.")
	check(dense_forest._trunk_bodies.size() == 32, "A floresta inteira deve reutilizar somente 32 colisores próximos.")
	check(dense_forest.get_batch_count() <= 240, "Três variedades e dois LODs devem manter limite de lotes.")
	var valid_bounds: bool = true
	for batch in dense_forest._batches:
		valid_bounds = valid_bounds and batch.multimesh.custom_aabb.size.y > 0.0
		valid_bounds = valid_bounds and batch.multimesh.mesh.get_surface_count() == 1
	check(valid_bounds, "Cada lote precisa de bounds reais e uma única superfície.")
	check(dense_forest._material.get_shader_parameter("bark_normal") is Texture2D, "O perfil alto deve vincular os relevos de casca.")
	check(dense_forest._material.get_shader_parameter("foliage_texture") is Texture2D, "As copas precisam de textura real em todos os perfis.")

	for profile in PROFILES:
		for distance in 6:
			var field := GrassField.new()
			field.configure_quality(profile)
			field.distance_quality = distance
			# Uma casa artificial em cada lado da origem não pode receber grama.
			field.set_exclusion_regions([AABB(Vector3(-2, -50, -2), Vector3(8, 100, 8))])
			holder.add_child(field)
			field.configure(player)
			field.set_physics_process(false)
			settle(field)
			check(field.get_child_count() <= 289, "Até 128m devem usar no máximo 289 nós de grama.")
			check(field.get_total_instance_count() <= 12000, "O LOD deve conter a geometria mesmo em ultra a 128m.")
			var center_slot: int = field._slot_for(field._last_cell)
			check(field._chunk_density_sides[center_slot] == field.blades_per_side * roundi(field.get_chunk_size() / 8.0), "O tamanho de célula não deve diminuir a densidade próxima por metro.")
			var outside_house: bool = true
			for slot in field._chunks.size():
				var chunk: MultiMeshInstance3D = field._chunks[slot]
				var data: PackedFloat32Array = field._chunk_buffers[slot]
				for index in chunk.multimesh.instance_count:
					var first: int = index * 16
					if absf(data[first]) + absf(data[first + 4]) + absf(data[first + 8]) < 0.00001:
						continue
					var at := chunk.position + Vector3(data[first + 3], data[first + 7], data[first + 11])
					outside_house = outside_house and not (at.x >= -2.4 and at.x <= 6.4 and at.z >= -2.4 and at.z <= 6.4)
			check(outside_house, "Não pode haver lâminas atravessando o interior ou paredes das casas.")
			var ids: Array[int] = []
			for chunk in field._chunks:
				ids.append(chunk.get_instance_id())
			player.position = Vector3(113.5, 0, -61.5)
			field._physics_process(1.0 / 60.0)
			settle(field)
			var stable: bool = true
			for index in field._chunks.size():
				stable = stable and field._chunks[index].get_instance_id() == ids[index]
			check(stable and field.get_total_instance_count() <= 12000, "Mover o centro deve reciclar o pool e manter o orçamento.")
			check(field._material.get_shader_parameter("blade_detail") is Texture2D, "Todos os perfis precisam da textura detalhada das lâminas.")
			field.queue_free()
			player.position = Vector3.ZERO
			await process_frame
	holder.queue_free()
	await process_frame
	print("Paisagem 0.0.8: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures else 0)
