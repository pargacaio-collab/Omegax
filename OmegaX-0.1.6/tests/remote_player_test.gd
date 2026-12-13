extends SceneTree
## Contrato visual, interpolação e colisão do avatar remoto, sem rede/GPU.

class FlatTestTerrain:
	extends CartoonTerrain
	func get_height(_x: float, _z: float) -> float:
		return 2.0
	func get_normal(_x: float, _z: float) -> Vector3:
		return Vector3.UP

var failures: int = 0
var checks: int = 0
var remote_sound_count: int = 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func ray_hits_player(avatar: RemotePlayer) -> Dictionary:
	var center := avatar.global_position + Vector3(0.0, 0.9, 0.0)
	var query := PhysicsRayQueryParameters3D.create(center + Vector3(0.0, 0.0, -3.0),
			center + Vector3(0.0, 0.0, 3.0), RemotePlayer.HIT_LAYER)
	return avatar.get_world_3d().direct_space_state.intersect_ray(query)


func run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var terrain := FlatTestTerrain.new()
	stage.add_child(terrain)
	var avatar: RemotePlayer = load("res://scenes/remote_player.tscn").instantiate()
	avatar.peer_id = 42
	stage.add_child(avatar)
	avatar.set_terrain(terrain)
	avatar.gun.weapon_sound.connect(func(_kind: StringName) -> void: remote_sound_count += 1)
	check(avatar.find_children("*", "Camera3D").is_empty(), "Remotos não devem ter câmera própria.")
	check(not avatar.is_physics_processing() and not avatar.is_processing_input(),
			"O avatar remoto não deve ler entrada nem simular CharacterBody.")
	check(not avatar.mannequin.visible and avatar.get_node("HitBody").collision_layer == 0,
			"Um remoto sem snapshot não deve aparecer ou receber tiros na origem.")

	var first_position := Vector3(10.0, 2.0, -7.0)
	avatar.set_snapshot(first_position, 0.6, 1, 100, true, 0)
	check(avatar.global_position.is_equal_approx(first_position) and is_equal_approx(avatar.rotation.y, 0.6),
			"A primeira posição e direção devem aparecer imediatamente.")
	check(avatar.mannequin.animation_player.current_animation == "walk", "Snapshot de caminhada deve animar o manequim.")
	check(avatar.get_node("ContactShadow").global_position.y < avatar.global_position.y + 0.01,
			"A sombra deve usar a altura do terreno, sem acompanhar a altura do salto.")
	await physics_frame
	await physics_frame
	var hit := ray_hits_player(avatar)
	check(not hit.is_empty() and hit["collider"].get_meta("peer_id") == 42,
			"O alvo remoto deve ser detectável por raio na camada 4 com peer_id.")
	avatar.peer_id = 99
	check(avatar.get_node("HitBody").get_meta("peer_id") == 99, "Trocar peer_id após ready deve atualizar o alvo do raio.")

	var next_position := first_position + Vector3(4.0, 0.0, 0.0)
	avatar.set_snapshot(next_position, 1.2, 2, 70, true, 0)
	check(avatar.global_position.is_equal_approx(first_position), "Um snapshot próximo deve preservar interpolação.")
	avatar._process(1.0 / 60.0)
	check(avatar.global_position.x > first_position.x and avatar.global_position.x < next_position.x,
			"A interpolação deve aproximar sem teletransportar ou ultrapassar o alvo.")
	check(avatar.health == 70 and avatar.mannequin.animation_player.current_animation == "run",
			"Corrida e vida devem refletir o snapshot.")
	for frame in range(90):
		avatar._process(1.0 / 60.0)
	check(avatar.global_position.distance_to(next_position) < 0.001,
			"A interpolação deve convergir para o alvo recebido.")

	avatar.set_snapshot(next_position, deg_to_rad(179.0), 0, 70, true, 1)
	avatar.set_snapshot(next_position, deg_to_rad(-179.0), 0, 70, true, 1)
	avatar._process(1.0 / 60.0)
	check(absf(avatar.rotation.y) > deg_to_rad(170.0), "A rotação deve cruzar ±PI pelo caminho curto.")
	var respawn_position := Vector3(11.0, 5.0, -5.0)
	avatar.set_snapshot(respawn_position, 0.0, 3, 100, true, 2)
	check(avatar.global_position.is_equal_approx(respawn_position), "Uma nova geração deve posicionar o respawn imediatamente.")
	check(avatar.mannequin.animation_player.current_animation == "jump", "O salto remoto deve usar a pose de salto.")
	check(is_equal_approx(avatar.get_node("ContactShadow").global_position.y, 2.006),
			"A sombra do personagem no ar deve continuar no chão.")
	var teleported := respawn_position + Vector3(20.0, 0.0, 0.0)
	avatar.set_snapshot(teleported, 0.0, 0, 100, true, 2)
	check(avatar.global_position.is_equal_approx(teleported), "Correções maiores que oito metros devem ser instantâneas.")
	avatar.set_snapshot(Vector3(NAN, 0.0, 0.0), 0.0, 0, 0, false, 3)
	check(avatar.global_position.is_equal_approx(teleported) and avatar.alive,
			"Snapshots inválidos não devem corromper transformações nem matar o avatar.")

	avatar.play_shot()
	check(avatar.gun.get_node("Model/MuzzleFlash").visible, "Atirar deve exibir um flash curto na boca da arma.")
	check(not avatar.gun.audio_enabled and remote_sound_count == 0,
			"O disparo de outro jogador deve ser visível, mas nunca tocar som local.")
	await create_timer(0.10).timeout
	check(not avatar.gun.get_node("Model/MuzzleFlash").visible and avatar.gun._flash_left <= 0.0,
			"O flash deve terminar sozinho enquanto a empunhadura acompanha o torso.")
	avatar.set_snapshot(teleported, 0.0, 0, 0, false, 2)
	check(avatar.mannequin.visible and avatar._life_active and not avatar.gun.visible
			and not avatar.get_node("ContactShadow").visible,
			"Morrer oculta imediatamente arma e sombra e inicia a animação do corpo.")
	await create_timer(0.25).timeout
	check(avatar.mannequin.visible and avatar.mannequin.scale.x < 1.0 and avatar.mannequin.position.y > 0.0,
			"O corpo remoto se recolhe e sobe durante a eliminação.")
	await create_timer(0.70).timeout
	check(not avatar.mannequin.visible and not avatar._life_active,
			"O corpo remoto fica oculto após concluir a animação de morte.")
	await physics_frame
	await physics_frame
	check(ray_hits_player(avatar).is_empty(), "Um personagem morto deve deixar de bloquear tiros.")
	avatar.play_shot()
	check(not avatar.gun.get_node("Model/MuzzleFlash").visible, "Personagem morto não pode mostrar disparos.")
	avatar.set_snapshot(first_position, 0.0, 0, 100, true, 3)
	check(avatar.mannequin.visible and avatar._life_active and avatar.mannequin.scale.x < 1.0,
			"O respawn inicia a materialização do avatar remoto.")
	await physics_frame
	await physics_frame
	check(avatar.mannequin.visible and not ray_hits_player(avatar).is_empty(),
			"O respawn deve restaurar a aparência e a colisão dos tiros.")
	await create_timer(0.75).timeout
	check(not avatar._life_active and avatar.mannequin.scale.is_equal_approx(Vector3.ONE),
			"A materialização termina na escala original do personagem.")

	var another_gun := SimpleGun.new()
	stage.add_child(another_gun)
	check(avatar.gun.get_node("Model/Receiver").mesh == another_gun.get_node("Model/Receiver").mesh \
			and avatar.gun.get_node("Model/Receiver").material_override == another_gun.get_node("Model/Receiver").material_override,
			"As armas devem compartilhar malhas e materiais para reduzir memória.")
	check(another_gun.find_children("*", "Light3D").is_empty() \
			and another_gun.find_children("*", "GPUParticles3D").is_empty(),
			"Armas não devem criar luzes ou partículas caras por jogador.")
	var shot: AudioStreamWAV = load("res://audio/shot.wav")
	check(shot.mix_rate == 22050 and not shot.stereo and shot.get_length() < 0.2 \
			and another_gun.shot_volume_db >= -12.0, "O disparo deve usar WAV mono e o volume de maior impacto.")
	avatar.set_equipment("sniper", 0.45, true)
	check(avatar.gun.weapon_id == "sniper" and avatar.aiming and avatar._target_pitch == 0.45,
			"Equipamento remoto deve mostrar arma, mira e inclinação recebidas.")
	for frame in range(75):
		avatar._process(1.0 / 60.0)
	check(absf(avatar.gun._aim_pitch - 0.45) < 0.001, "Inclinação remota deve convergir suavemente.")
	avatar.set_equipment("melee", 0.0, false)
	avatar.play_melee()
	check(avatar.gun._melee_left > 0 and remote_sound_count == 0, "Melee remoto deve animar silenciosamente.")
	avatar.set_equipment("invalid", NAN, true)
	check(avatar.gun.weapon_id == "melee", "Equipamento inválido deve ser ignorado.")
	print("Avatar remoto e arma: ", checks - failures, "/", checks, " verificações aprovadas.")
	stage.queue_free()
	await process_frame
	await create_timer(0.12).timeout
	quit(1 if failures > 0 else 0)
