extends SceneTree
## Superfície, oclusão, duas perspectivas, eventos remotos e orçamento fixo.

const Effects = preload("res://scripts/weapon_effects.gd")
var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	call_deferred("run")


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	await physics_frame
	await physics_frame
	game.online_world.set_process(false)
	# Este teste valida o caminho visual do disparo. O mixer de áudio roda
	# em outra thread e pode ainda reter playback no encerramento headless.
	game.online_world._gun.audio_enabled = false
	game.online_world._view_gun.audio_enabled = false
	game.player.set_physics_process(false)
	game.camera_rig.set_process(false)
	var terrain: CartoonTerrain = game.terrain
	var effects: WeaponEffects = game.online_world._effects
	var surface := Vector3(-95.0, CartoonTerrain.WATER_LEVEL + 0.004, 75.0)
	var above: Vector3 = surface + Vector3.UP * 4.0
	var bottom: Vector3 = surface - Vector3.UP * 0.5
	var intersection: Vector3 = Effects.find_water_intersection(above, bottom, terrain)
	check(intersection.is_finite() and intersection.distance_to(surface) < 0.001,
			"O hit deve ficar na superfície da água, em vez do fundo sólido.")
	check(not Effects.find_water_intersection(above, surface + Vector3.UP, terrain).is_finite(),
			"Um alvo ou parede antes da superfície não pode produzir splash.")
	check(not Effects.find_water_intersection(above, above + Vector3.RIGHT * 10.0, terrain).is_finite(),
			"Tiros paralelos acima da água não devem produzir splash.")
	check(not Effects.find_water_intersection(Vector3(0, 10, 0), Vector3.ZERO, terrain).is_finite(),
			"Cruzar a altura da água em terra seca não deve produzir splash.")
	check(not Effects.find_water_intersection(Vector3(NAN, 0, 0), bottom, terrain).is_finite(),
			"Entradas inválidas não podem contaminar os transforms do pool.")
	var solid_cursor: int = effects._impact_cursor
	var before: int = effects.get_water_impact_count()
	effects.play_shot(above, bottom, "rifle", true)
	check(effects.get_water_impact_count() == before + 1 and effects._impact_cursor == solid_cursor,
			"Água deve produzir gotas e ondas sem faísca metálica no fundo.")
	check(effects._water_drops.visible and effects._water_rings.any(func(ring): return ring.visible),
			"Um splash deve mostrar gotas e pelo menos uma ondulação.")
	check(effects._water_drops.multimesh.instance_count == 48,
			"Todas as gotas devem compartilhar o MultiMesh fixo de 48 instâncias.")
	# Simula o pacote de um servidor antigo que não envia a primeira parede.
	var blocker := StaticBody3D.new()
	blocker.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 0.3, 2.0)
	shape.shape = box
	blocker.add_child(shape)
	game.add_child(blocker)
	blocker.global_position = surface + Vector3.UP * 2.0
	await physics_frame
	await physics_frame
	before = effects.get_water_impact_count()
	effects.play_shot(above, bottom, "rifle", true)
	check(effects.get_water_impact_count() == before,
			"Uma colisão física antes da água deve bloquear o splash de um evento remoto.")
	blocker.queue_free()
	await physics_frame
	await physics_frame
	# O leito do rio mudou desde a 0.0.8: procura a margem seca mais próxima ao sul da água,
	# para a boca da arma em 3ª pessoa não começar submersa.
	var bank_z := 75.0
	for offset in range(4, 160):
		var found := false
		for side in [1.0, -1.0]:
			var z: float = 75.0 + side * offset * 0.5
			if not terrain.is_water(-95.0, z) and terrain.get_height(-95.0, z) > CartoonTerrain.WATER_LEVEL - 0.3:
				bank_z = z
				found = true
				break
		if found: break
	game.player.global_position = Vector3(-95.0, terrain.get_height(-95.0, bank_z) + 0.05, bank_z)
	for first_person in [false, true]:
		game.camera_rig.set_first_person(first_person)
		for frame in 80:
			game.camera_rig._process(1.0 / 60.0)
		game.camera_rig.camera.global_position = game.player.global_position + Vector3(0, 3.0, 4.0)
		game.camera_rig.camera.look_at(surface)
		before = effects.get_water_impact_count()
		game.online_world._ammo = 20
		game.online_world._reloading = false
		check(game.online_world._try_fire(), "O disparo local deve funcionar na perspectiva selecionada.")
		check(effects.get_water_impact_count() == before + 1,
				"O mesmo sistema deve produzir splash em 1ª e 3ª pessoa.")
		check(absf(effects.get_last_water_impact().y - surface.y) < 0.001,
				"O splash de cada câmera deve ficar no nível visual da água.")
	before = effects.get_water_impact_count()
	game.online_world._on_shot({"shooter": -999, "origin": above, "end": bottom,
			"weapon_id": "rifle", "hit": true})
	check(effects.get_water_impact_count() == before + 1,
			"Disparos de outros jogadores também devem criar splash.")
	# Confirmação local repete apenas o marcador de dano, sem duplicar splash.
	before = effects.get_water_impact_count()
	var session: Node = root.get_node("Session")
	# Fora de sala o ator local é 1 (OnlineWorld.local_actor_id), não Session.peer_id (0).
	game.online_world._on_shot({"shooter": game.online_world.local_actor_id(), "origin": above, "end": bottom,
			"weapon_id": "rifle", "hit": true, "damage": 0})
	check(effects.get_water_impact_count() == before,
			"A confirmação online do próprio tiro não pode duplicar o efeito previsto.")
	var ids: Array[int] = []
	for child in effects.get_children():
		ids.append(child.get_instance_id())
	for shot in 300:
		effects.play_shot(above, bottom, "heavy", true)
		effects._process(0.005)
	var stable: bool = effects.get_child_count() == ids.size()
	for index in ids.size():
		stable = stable and ids[index] == effects.get_child(index).get_instance_id()
	check(stable, "Rajadas na água devem reciclar todos os nós, sem aumentar memória.")
	for frame in 100:
		effects._process(0.02)
	check(not effects.is_processing() and not effects._water_drops.visible,
			"O sistema deve suspender _process após a última onda e gota.")
	effects.play_shot(above, bottom, "rifle", true)
	effects.clear()
	check(not effects.is_processing() and effects._water_drop_time.count(0.0) == effects.WATER_DROP_COUNT,
			"Morrer/sair deve limpar todos os tempos e gotas pendentes.")
	print("Impactos na água 0.0.8: ", checks - failures, "/", checks, " verificações aprovadas.")
	game.online_world._leaving = true
	game.queue_free()
	await process_frame
	await create_timer(0.3, true).timeout
	quit(1 if failures else 0)
