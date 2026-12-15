extends SceneTree
## Integração de controles, física, câmera e duas armas na cena real, sem sockets.
var checks := 0
var failures := 0
var game: Node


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
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await steps(8)
	var player: FlatPlayer = game.player
	var world: Node = game.online_world
	var controls: MobileControls = game.controls
	controls.move_vector = Vector2(0, -0.5)
	await steps(35)
	check(player.get_horizontal_speed() > 1.0 and player.get_horizontal_speed() < 2.2,
			"Joystick parcial mantém caminhada com velocidade física real.")
	check(world._gun._locomotion_speed > 1.0 and world._view_gun._locomotion_speed > 1.0,
			"O controlador alimenta as duas armas com a velocidade real do jogador.")
	check(world._gun._motion_weight > 0.1 and not world._view_gun.is_processing(),
			"A arma visível anima ao caminhar; a perspectiva oculta não consome callbacks.")
	controls.move_vector = Vector2(0, -1)
	await steps(35)
	check(absf(player.get_horizontal_speed() - 5.2) < 0.1,
			"Joystick completo continua oferecendo corrida normal.")
	controls.set_sprinting(true)
	await steps(40)
	check(player.is_sprinting() and absf(player.get_horizontal_speed() - 7.8) < 0.1,
			"CORRER + controla a corrida rápida na cena real.")
	check(player.get_locomotion_state() == 4 and player.mannequin._state == &"sprint",
			"Sprint físico fornece o estado de rede e a animação de terceira pessoa.")
	check(world._gun._locomotion_sprinting and world._view_gun._locomotion_sprinting,
			"Ambas as perspectivas recebem o estado de corrida rápida.")
	game.camera_rig.set_first_person(true)
	await steps(35)
	check(world._view_gun.visible and not world._gun.visible,
			"Trocar para primeira pessoa preserva o viewmodel em movimento.")
	check(world._view_gun._motion_weight > 0.1,
			"O balanço continua depois da troca de perspectiva.")
	# Este caso cobre agachamento lento. Em corrida, o botão agora inicia
	# deslizamento, verificado separadamente em movement_011_test.
	controls.set_sprinting(false)
	controls.move_vector = Vector2.ZERO
	await steps(25)
	controls.set_crouching(true)
	await steps(2)
	controls.move_vector = Vector2(0, -1)
	await steps(50)
	check(player.is_crouching() and not player.is_sprinting() and absf(player.get_horizontal_speed() - 1.35) < 0.1,
			"AGACHAR cancela sprint e reduz a velocidade.")
	check(player.get_locomotion_state() == 5 and player.mannequin._state == &"crouch_walk",
			"Caminhada agachada fornece pose e estado de rede corretos.")
	check(world._gun._locomotion_crouching and world._view_gun._locomotion_crouching,
			"O agachamento chega às duas armas.")
	check(game.camera_rig._view_height < 1.2 and player.get_stance_height() < 1.2,
			"Câmera e cápsula baixam juntas na primeira pessoa.")
	controls.move_vector = Vector2.ZERO
	await steps(25)
	check(player.get_locomotion_state() == 6 and player.mannequin._state == &"crouch_idle",
			"Parar agachado conserva a pose, sem caminhada fantasma.")
	controls.set_crouching(false)
	await steps(45)
	check(not player.is_crouching() and game.camera_rig._view_height > 1.6,
			"Levantar recupera a câmera e a cápsula em espaço livre.")
	check(world._view_gun._motion_weight < 0.01,
			"O balanço desaparece ao parar.")
	controls.reset_input()
	game.queue_free()
	await process_frame
	await create_timer(0.15).timeout
	print("Integração 0.0.6: ", checks - failures, "/", checks, " verificações aprovadas (física real; sem sockets).")
	quit(1 if failures > 0 else 0)
