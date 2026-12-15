extends SceneTree
## Jogo completo: margem/água, sons reais dos sinais e perfil econômico.

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	call_deferred("run")


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func steps(count: int) -> void:
	for tick in count:
		await physics_frame
	await process_frame


func run() -> void:
	set_meta("graphics_quality", "economy")
	set_meta("grass_quality", 0)
	var scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	var player: FlatPlayer = scene.player
	var terrain: CartoonTerrain = scene.terrain
	var sounds: MovementAudio = scene.movement_audio
	await steps(6)
	# Desde a 0.1.5 o limite de FPS é uma preferência própria (UserSettings.fps_limit) e
	# nunca deriva da qualidade gráfica; a economia continua reduzindo o pool de grama.
	check(Engine.max_fps == int(load("res://scripts/user_settings.gd").get_value("fps_limit")) and scene.grass.get_total_instance_count() == 400,
			"Economia deve ser aplicada antes de alocar o pool de grama.")
	var reference := CartoonForest.new()
	reference.trunk_collisions = false
	root.add_child(reference)
	reference.setup(terrain)
	check(scene.forest.get_tree_positions() == reference.get_tree_positions(),
			"Economia conserva as mesmas árvores do mapa de referência, sem coberturas invisíveis online.")
	check(scene.forest.near_distance < reference.near_distance,
			"Economia reduz o alcance do LOD detalhado sem trocar as posições das árvores.")
	reference.queue_free()
	await process_frame
	var dry_trees: bool = true
	for at in scene.forest.get_tree_positions():
		dry_trees = dry_trees and not terrain.is_water(at.x, at.z)
	check(dry_trees, "Não deve haver árvores nas superfícies de água.")

	player.stop()
	player.position = Vector3(-95.0, terrain.get_height(-95.0, 75.0) + 0.06, 75.0)
	scene.camera_rig.configure(player, terrain)
	await steps(6)
	check(player.is_on_floor() and player.is_in_water(), "O lago raso deve apoiar o personagem no leito.")
	scene.controls.move_vector = Vector2.RIGHT
	await steps(40)
	var wet_speed: float = Vector2(player.velocity.x, player.velocity.z).length()
	check(absf(wet_speed - player.run_speed * player.water_speed_multiplier) < 0.18,
			"Correr dentro da água deve aplicar a redução de velocidade.")
	check(sounds.get_sound_count(&"run_water") > 0, "Correr no lago deve produzir passos de água.")
	scene.controls.reset_input()
	await steps(12)
	var step_count: int = sounds.get_sound_count(&"run_water")
	await steps(12)
	check(sounds.get_sound_count(&"run_water") == step_count, "Ficar parado não deve produzir passos.")
	player.request_jump()
	# O salto decola depois de Player.JUMP_PREPARATION (0,085 s ≈ 6 quadros de física).
	await steps(9)
	check(sounds.get_sound_count(&"jump") == 1 and sounds.get_sound_count(&"jump_water") == 1,
			"Um salto na água deve emitir pulo e saída da água uma vez.")
	await steps(75)
	check(player.is_on_floor() and sounds.get_sound_count(&"land_water") == 1,
			"Pousar no lago deve gerar o splash do pouso.")

	# Verifica o buffer CPU que também alimenta a GPU, não getters do renderer dummy.
	scene.grass._physics_process(1.0 / 60.0)
	var dry_grass: bool = true
	for slot in scene.grass._chunks.size():
		var chunk: MultiMeshInstance3D = scene.grass._chunks[slot]
		var buffer: PackedFloat32Array = scene.grass._chunk_buffers[slot]
		for instance in chunk.multimesh.instance_count:
			var first: int = instance * 16
			var magnitude: float = absf(buffer[first]) + absf(buffer[first + 1]) + absf(buffer[first + 2])
			if magnitude < 0.00001:
				continue
			var at := chunk.position + Vector3(buffer[first + 3], buffer[first + 7], buffer[first + 11])
			dry_grass = dry_grass and not terrain.is_water(at.x, at.z)
	check(dry_grass, "A grama 3D deve ser excluída da superfície molhada.")
	player.stop()
	player.position = terrain.get_spawn_position()
	scene.camera_rig.configure(player, terrain)
	await steps(6)
	scene.controls.move_vector = Vector2(0, -1)
	await steps(40)
	check(sounds.get_sound_count(&"run_grass") > 0, "Retornar à clareira deve voltar a tocar passos de grama.")
	scene.controls.reset_input()
	print("Integração água/áudio: ", checks - failures, "/", checks, " verificações aprovadas.")
	scene.queue_free()
	await process_frame
	remove_meta("graphics_quality")
	remove_meta("grass_quality")
	quit(1 if failures > 0 else 0)
