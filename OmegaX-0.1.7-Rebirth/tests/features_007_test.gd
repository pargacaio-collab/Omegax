extends SceneTree
## Cena completa: casas, ondas, arma, sangue, dano e respawn, sem sockets.

var checks := 0
var failures := 0
var game: Node3D
var combat: Node3D
var zombie_world: Node3D
var session: Node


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
	session = root.get_node("Session")
	session.leave_room()
	session.set_game_mode("zombies")
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await steps(8)
	combat = game.online_world
	zombie_world = game.zombie_world
	check(not session.is_in_room() and session.game_mode == "zombies", "O modo zumbi solo inicia sem sala ou servidor externo.")
	check(game.settlements.get_building_count() == 9, "A cena completa inclui as nove casas da 0.0.8.")
	check(game.settlements.get_zombie_spawn_points().size() >= 20, "As construções fornecem pontos externos para os zumbis.")
	check(zombie_world._configured and not zombie_world._online and zombie_world._rules != null,
			"A cena liga o simulador solo ao combate e à apresentação.")
	check(zombie_world._rules.mode == "zombies" and combat._hud._zombie_panel.visible,
			"A escolha do modo chega à simulação e ao HUD de ondas.")
	check(zombie_world._presentation.get_pool_size() == 18 and zombie_world._presentation._blood.get_pool_size() == 60,
			"O mundo cria pools limitados para inimigos e sangue.")
	# Avançar o relógio público do controlador permite verificar ondas sem esperar
	# minutos reais nem substituir a lógica de geração por um transporte simulado.
	zombie_world.set_process(false)
	combat.set_process(false)
	game.player.set_physics_process(false)
	game.camera_rig.set_process(false)
	for tick in 16:
		zombie_world._process(0.25)
	check(zombie_world._rules.wave == 1 and zombie_world.get_alive_count() > 0,
			"Após o intervalo inicial, a cena gera a primeira onda real.")
	check(combat._hud._zombie_label.text.to_lower().contains("onda 1"), "O número da onda é mostrado pelo HUD do jogo.")
	await _test_fire_and_wave()
	await _test_melee()
	await _test_player_damage_and_respawn()
	game.controls.reset_input()
	game.queue_free()
	await process_frame
	await create_timer(0.2).timeout
	session.leave_room()
	session.set_game_mode("explore")
	print("Integração 0.0.7: ", checks - failures, "/", checks, " verificações aprovadas (cena real; sem sockets).")
	quit(1 if failures > 0 else 0)


func replace_enemy(distance: float, hp: int = 60) -> Dictionary:
	var rules: RefCounted = zombie_world._rules
	rules.enemies.clear()
	rules._pending_spawn = 0
	var at: Vector3 = game.player.global_position + Vector3(0, 0, -distance)
	rules._spawn(at, zombie_world._elapsed, 0)
	var id: int = int(rules.enemies.keys()[0])
	var enemy: Dictionary = rules.enemies[id]
	enemy.hp = hp
	enemy.max_hp = hp
	zombie_world._presentation.clear()
	zombie_world._publish_solo_snapshot()
	return enemy


func align_camera(height: float = 0.95) -> void:
	game.camera_rig.set_first_person(true)
	game.camera_rig.configure(game.player, game.terrain)
	game.camera_rig.camera.global_transform = Transform3D(Basis.IDENTITY,
			game.player.global_position + Vector3.UP * height)
	combat._update_viewmodels()


func _test_fire_and_wave() -> void:
	var enemy: Dictionary = replace_enemy(5.0)
	await steps(2)
	align_camera()
	var ammo_before: int = combat._ammo
	var nodes_before: int = zombie_world._presentation.get_child_count()
	check(combat._try_fire(), "O rifle dispara usando o caminho real de arma solo.")
	check(combat._ammo == ammo_before - 1 and enemy.hp == 35,
			"Um tiro consome uma bala e aplica o dano do rifle ao zumbi.")
	check(zombie_world._presentation._blood.get_active_count() == 6,
			"Um acerto confirmado produz um único efeito de sangue, sem duplicação.")
	check(combat._hud._hit_marker.visible, "O combate confirma o acerto no HUD local.")
	check(combat._try_fire() and combat._try_fire(), "O rifle continua atingindo o mesmo inimigo.")
	check(not enemy.alive and enemy.hp == 0 and combat._ammo == ammo_before - 3,
			"Três tiros matam um zumbi de 60 de vida e descontam três balas.")
	var avatar: Node3D = zombie_world._presentation._avatars[int(enemy.id)]
	check(not avatar.alive and avatar._hit_body.collision_layer == 0,
			"O zumbi morto deixa de bloquear os próximos disparos.")
	check(zombie_world._presentation.get_child_count() == nodes_before,
			"Acertos e morte reutilizam os nós existentes.")
	# A câmera antiga em 1.35m mirava a cabeça, que agora possui multiplicador.
	# Mantemos os três tiros no corpo acima e exercitamos a cabeça separadamente.
	var head_enemy: Dictionary = replace_enemy(5.0)
	await steps(2)
	align_camera(1.45)
	var head_ammo_before: int = combat._ammo
	check(combat._try_fire() and int(head_enemy.hp) < 35 and int(head_enemy.hp) > 0
			and combat._ammo == head_ammo_before - 1,
			"Mirar a cabeça causa mais dano que o corpo e consome uma única bala.")
	var golden_number := false
	var feedback: Node3D = zombie_world._presentation._feedback
	for index in feedback._labels.size():
		if feedback._label_times[index] > 0.0 and feedback._label_headshots[index] == 1:
			golden_number = true
	check(golden_number, "Um tiro confirmado na cabeça apresenta o número de dano dourado.")
	check(combat._try_fire() and not head_enemy.alive and head_enemy.hp == 0
			and combat._ammo == head_ammo_before - 2,
			"Dois tiros na cabeça eliminam o mesmo zumbi que exigia três tiros no corpo.")
	var previous_wave: int = zombie_world._rules.wave
	for tick in 36:
		zombie_world._process(0.25)
	check(zombie_world._rules.wave == previous_wave + 1 and zombie_world.get_alive_count() > 0,
			"Eliminar o último inimigo permite iniciar a próxima onda.")
	check(combat._hud._zombie_label.text.to_lower().contains("onda 2"), "O HUD acompanha a segunda onda gerada.")
	check(zombie_world.get_alive_count() <= 18, "As ondas respeitam o limite de inimigos do projeto mobile.")


func _test_melee() -> void:
	var enemy: Dictionary = replace_enemy(1.2)
	await steps(2)
	align_camera()
	combat._fire_clock = 0.0
	# 0.1.7: o corte é previsto já, mas o dano sai no quadro de contato
	# (KnifeMotion.IMPACT, 0,13 s) — _tick_knife_contact simula esse quadro.
	game.controls.melee_requested.emit()
	combat._tick_knife_contact(0.2)
	check(combat._weapon_id == "melee" and enemy.hp == 20,
			"O botão melee equipa a faca e causa seu dano ao zumbi.")
	game.controls.melee_requested.emit()
	combat._tick_knife_contact(0.2)
	check(enemy.hp == 20, "Pressionar melee novamente durante o intervalo não duplica dano.")
	combat._process(0.75)
	game.controls.melee_requested.emit()
	combat._tick_knife_contact(0.2)
	check(not enemy.alive and enemy.hp == 0, "Outro golpe após o intervalo elimina o inimigo.")
	check(zombie_world._presentation._blood.get_active_count() > 6,
			"Os golpes confirmados e a morte também produzem sangue.")


func _test_player_damage_and_respawn() -> void:
	combat.select_weapon("rifle")
	var enemy: Dictionary = replace_enemy(1.0)
	enemy.next_attack = -1.0
	combat._tick_solo_health(2.0)
	var before: int = combat._solo_health
	zombie_world._process(0.2)
	check(combat._solo_health == before - int(enemy.damage),
			"Um ataque do simulador real reduz a vida do personagem local.")
	# O dano da primeira onda foi rebalanceado (4 por golpe): espera a morte
	# real com um teto de 120 s simulados, em vez de um número fixo de golpes.
	for tick in 600:
		zombie_world._process(0.2)
		if not combat.is_local_alive(): break
	check(not combat.is_local_alive() and combat._solo_health == 0,
			"Ataques repetidos de zumbi causam morte no modo solo.")
	check(not game.player.is_physics_processing() and not combat._view_gun.visible,
			"Morrer interrompe o movimento e oculta a arma da primeira pessoa.")
	check(game.match_ui._death_panel.visible and not combat._try_fire(),
			"A morte mostra o aviso e impede tiros.")
	combat._process(3.1)
	check(not combat.is_local_alive() and combat._solo_health == 0 and combat._ammo == 0,
			"Passar o tempo de espera não renasce o personagem automaticamente.")
	await process_frame
	await process_frame
	var button: Button = game.match_ui._respawn_button
	check(button.is_visible_in_tree() and not button.disabled,
			"Depois da espera o botão real de renascer fica disponível.")
	var touch := InputEventScreenTouch.new()
	touch.index = 907
	touch.position = button.get_global_rect().get_center()
	touch.pressed = true
	root.push_input(touch, true)
	touch = InputEventScreenTouch.new()
	touch.index = 907
	touch.position = button.get_global_rect().get_center()
	touch.pressed = false
	root.push_input(touch, true)
	check(combat.is_local_alive() and combat._solo_health == 100 and combat._ammo == 30,
			"Tocar em renascer restaura a vida e o carregador após a espera.")
	check(game.player.is_physics_processing() and combat._view_gun.visible,
			"O respawn reativa o personagem e preserva sua perspectiva.")
	check(game.player.global_position.distance_to(game.terrain.get_spawn_position()) < 0.02,
			"O personagem retorna ao ponto seguro do mapa.")
	combat.apply_enemy_damage(20)
	check(combat._solo_health == 100, "A nova vida recebe proteção temporária contra zumbis.")
