extends SceneTree
## Integração do mapa: regiões, obstáculos, relevo e recuperação da câmera.

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func steps(count: int) -> void:
	for tick in range(count):
		await physics_frame
	await process_frame


func run() -> void:
	var scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	var terrain: CartoonTerrain = scene.terrain
	var forest: CartoonForest = scene.forest
	var player: FlatPlayer = scene.player
	var camera_rig: OrbitCamera = scene.camera_rig
	await steps(8)
	check(player.is_on_floor(), "O mundo deve iniciar com o personagem apoiado na clareira.")
	var positions: PackedVector3Array = forest.get_tree_positions()
	check(positions.size() >= 600 and positions.size() <= 1000, "Os bosques ampliados devem ter entre 600 e 1000 árvores com LOD.")
	var center_free := true
	var grounded_trees := true
	var meadow_free := true
	var hilly_trees: int = 0
	var regional_counts := [0, 0, 0]
	var regions := [Vector2(-100, -95), Vector2(115, 35), Vector2(-115, 110)]
	for tree in positions:
		var point := Vector2(tree.x, tree.z)
		center_free = center_free and point.length() >= 38.0
		meadow_free = meadow_free and point.distance_to(Vector2(-180, -10)) >= 30.0
		grounded_trees = grounded_trees and absf(tree.y - terrain.get_height(tree.x, tree.z)) < 0.10
		if tree.y > 3.0:
			hilly_trees += 1
		for region in regions.size():
			if point.distance_to(regions[region]) < 78.0:
				regional_counts[region] += 1
	check(center_free, "A clareira inicial deve permanecer sem árvores.")
	check(meadow_free, "Deve existir uma região aberta além da clareira inicial.")
	check(regional_counts[0] > 10 and regional_counts[1] > 10 and regional_counts[2] > 10,
			"Os três bosques devem ter presença de árvores, sem distribuição uniforme no mapa inteiro.")
	check(grounded_trees and hilly_trees > 10, "Árvores devem acompanhar o relevo, inclusive em colinas.")
	check(forest.get_active_trunk_count() <= 32, "O pool de colisão de troncos deve ser limitado.")

	# Uma caminhada real sobre a transição suave entre clareira e colinas.
	player.stop()
	player.global_position = Vector3(30, terrain.get_height(30, 0) + 0.05, 0)
	camera_rig.configure(player, terrain)
	scene.controls.move_vector = Vector2.RIGHT
	await steps(90)
	scene.controls.reset_input()
	await steps(8)
	check(player.position.x > 35.0 and player.is_on_floor(), "O personagem deve subir uma colina caminhável sem perder o chão.")
	check(player.position.y >= terrain.get_height(player.position.x, player.position.z) - 0.03,
			"A locomoção não deve atravessar a malha do terreno.")
	var expected_shadow := Vector3(player.position.x, terrain.get_height(player.position.x, player.position.z), player.position.z)
	expected_shadow += terrain.get_normal(player.position.x, player.position.z) * 0.006
	check(player.contact_shadow.global_position.distance_to(expected_shadow) < 0.02,
			"A sombra deve se apoiar e se orientar sobre a encosta.")
	check(player.contact_shadow.global_basis.y.normalized().dot(terrain.get_normal(player.position.x, player.position.z)) > 0.99,
			"A sombra deve acompanhar a normal do relevo.")

	# O pool de troncos é atualizado por proximidade, sem precisar colisão para toda a floresta.
	player.set_physics_process(false)
	if not positions.is_empty():
		var tree: Vector3 = positions[0]
		player.global_position = tree + Vector3(1.5, 0.05, 0)
		await steps(30)
		check(forest.get_active_trunk_count() > 0 and forest.get_active_trunk_count() <= 32,
				"Aproximar-se do bosque deve ativar somente o pool limitado de troncos.")
		var ray := PhysicsRayQueryParameters3D.create(tree + Vector3(-1.5, 1.5, 0), tree + Vector3(1.5, 1.5, 0), 1)
		var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(ray)
		check(not hit.is_empty() and not String(hit.collider.name).begins_with("TerrainChunk"),
				"Um raio horizontal deve encontrar a colisão do tronco.")

	# SpringArm deve retrair por uma parede e voltar ao comprimento livre sem acumular offsets.
	player.global_position = terrain.get_spawn_position()
	# Teleporte de teste com a física do jogador parada: o jogo real chama isso
	# em todo reposicionamento (player.gd), e a câmera segue a pose interpolada.
	player.reset_physics_interpolation()
	camera_rig._yaw = 0.0
	camera_rig._target_yaw = 0.0
	camera_rig._pitch = -0.22
	camera_rig._target_pitch = -0.22
	camera_rig.configure(player, terrain)
	var wall := StaticBody3D.new()
	wall.name = "CameraTestWall"
	wall.collision_layer = 1
	wall.collision_mask = 0
	# O ponto de nascimento da ilha 0.1.7 não fica na origem: a parede segue o jogador.
	wall.position = player.global_position + Vector3(0, 2.0, 2.8)
	var wall_shape := BoxShape3D.new()
	wall_shape.size = Vector3(6, 6, 0.4)
	var collision := CollisionShape3D.new()
	collision.shape = wall_shape
	wall.add_child(collision)
	scene.add_child(wall)
	await steps(8)
	check(camera_rig.spring_arm.get_hit_length() < 3.2,
			"A câmera deve retrair antes de atravessar um obstáculo.")
	wall.queue_free()
	await steps(10)
	check(camera_rig.spring_arm.get_hit_length() > 4.6,
			"A câmera deve voltar à distância livre após remover o obstáculo.")

	# Na encosta, o complemento de altura não pode deixar a lente enterrada.
	player.global_position = Vector3(140, terrain.get_height(140, 0) + 0.05, 0)
	camera_rig._yaw = PI * 0.5
	camera_rig._target_yaw = PI * 0.5
	camera_rig._pitch = deg_to_rad(8.0)
	camera_rig._target_pitch = deg_to_rad(8.0)
	camera_rig.configure(player, terrain)
	await steps(12)
	var lens: Vector3 = camera_rig.camera.global_position
	check(lens.y >= terrain.get_height(lens.x, lens.z) + 0.24,
			"A proteção da câmera deve manter a lente acima da encosta.")
	player.global_position = terrain.get_spawn_position()
	camera_rig._pitch = -0.22
	camera_rig._target_pitch = -0.22
	await steps(45)
	check(absf(camera_rig.camera.position.y) < 0.03 and absf(camera_rig.camera.position.x) < 0.03,
			"A correção da encosta não deve acumular deslocamento local ao retornar ao campo plano.")
	check(camera_rig.camera.rotation.length() < 0.01 and camera_rig.spring_arm.get_hit_length() > 4.6,
			"A câmera deve recuperar sua rotação e extensão normais no campo aberto.")

	print("Integração do mapa: ", checks - failures, "/", checks, " verificações aprovadas.")
	scene.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)
