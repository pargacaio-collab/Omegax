extends SceneTree
## Integração física: botão/teclado -> salto, pouso, sombra e suspensão.

var failures: int = 0
var checks: int = 0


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


func touch(id: int, point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = point
	event.pressed = pressed
	root.push_input(event, true)


func run() -> void:
	var scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	var player: FlatPlayer = scene.player
	var controls: MobileControls = scene.controls
	var terrain: CartoonTerrain = scene.terrain
	await steps(6)
	check(player.is_on_floor(), "O personagem deve começar apoiado no chão.")
	check(is_equal_approx(player.analog_speed(1.0), player.run_speed), "Joystick completo deve correr.")
	Input.action_press("jump")
	await steps(3)
	Input.action_release("jump")
	check(player.position.y > 0.08 and player.velocity.y > 0.0, "Espaço deve iniciar o salto.")
	check(player.mannequin.animation_player.current_animation == "jump", "Deve usar pose de salto no ar.")
	var surface := Vector3(player.position.x, terrain.get_height(player.position.x, player.position.z), player.position.z)
	check(player.contact_shadow.global_position.distance_to(surface + terrain.get_normal(surface.x, surface.z) * 0.006) < 0.01,
			"A sombra deve ficar na superfície do terreno.")
	var before: float = player.velocity.y
	controls.jump_requested.emit()
	await steps(2)
	check(player.velocity.y < before, "Não deve haver pulo duplo no ar.")
	await steps(75)
	check(player.is_on_floor() and player.position.y - terrain.get_height(player.position.x, player.position.z) < 0.10,
			"O salto deve terminar em pouso estável.")
	check(player.mannequin.animation_player.current_animation == "idle", "O pouso parado deve voltar a idle.")

	# Pressionar o botão real sem soltá-lo não pode gerar novos saltos no pouso.
	touch(81, controls._jump_center, true)
	# O salto decola depois da preparação Player.JUMP_PREPARATION (0,085 s ≈ 6 quadros).
	await steps(9)
	check(player.velocity.y > 0.0 and controls.jump_touch_id == 81, "O botão deve disparar a física na pressão.")
	await steps(80)
	check(player.is_on_floor(), "Segurar PULAR não deve repetir saltos.")
	touch(81, controls._jump_center, false)

	# Correr e saltar preserva a velocidade horizontal.
	controls.move_vector = Vector2(0, -1)
	await steps(25)
	controls.jump_requested.emit()
	await steps(9)
	check(player.velocity.y > 0.0 and absf(player.velocity.z) > 4.0, "Deve permitir correr e pular juntos.")
	surface = Vector3(player.position.x, terrain.get_height(player.position.x, player.position.z), player.position.z)
	check(player.contact_shadow.global_position.distance_to(surface + terrain.get_normal(surface.x, surface.z) * 0.006) < 0.01,
			"A sombra deve acompanhar X/Z durante o salto.")
	controls.reset_input()
	await steps(75)

	# Um pedido pouco antes do pouso deve ser consumido uma única vez.
	player.request_jump()
	await steps(10)
	var ticks: int = 0
	while (player.velocity.y >= 0.0 or player.position.y - terrain.get_height(player.position.x, player.position.z) > 0.10) and ticks < 100:
		await steps(1)
		ticks += 1
	player.request_jump()
	await steps(9)
	check(player.velocity.y > 0.0, "O buffer deve aceitar um toque imediatamente antes do pouso.")
	await steps(80)
	check(player.is_on_floor(), "O buffer deve ser consumido sem saltar indefinidamente.")

	player.request_jump()
	scene.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	scene.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(paused and is_zero_approx(player._jump_buffer_left), "Suspender deve limpar o pulo pendente.")
	scene.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	scene.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	check(paused and is_instance_valid(scene._pause_menu) and controls.input_blocked,
			"Retomar após notificações combinadas mantém o menu aberto e aguarda CONTINUAR.")
	await process_frame
	await process_frame
	var continue_button: BaseButton
	for button in scene._pause_menu.find_children("*", "BaseButton", true, false):
		if button.text in ["CONTINUAR", "RESUME"]:
			continue_button = button
	check(is_instance_valid(continue_button) and continue_button.is_visible_in_tree(), "O menu oferece um botão CONTINUAR visível.")
	if is_instance_valid(continue_button):
		var point := continue_button.get_global_rect().get_center()
		touch(82, point, true)
		touch(82, point, false)
	check(not paused and not is_instance_valid(scene._pause_menu) and not controls.input_blocked,
			"Tocar CONTINUAR fecha o menu, despausa e devolve o controle ao personagem.")
	await steps(5)
	check(player.is_on_floor(), "Retomar não deve gerar um salto antigo.")

	player.stop()
	var half_extent: float = terrain.get_map_half_extent()
	var boundary_start: float = half_extent - 6.0
	player.global_position = Vector3(boundary_start, terrain.get_height(boundary_start, 0.0) + 0.05, 0.0)
	controls.move_vector = Vector2.RIGHT
	await steps(80)
	# Desde a 0.1.2 o mapa é uma ilha: além da costa o oceano é fatal (FatalOcean em
	# world_environment_012); aqui só o terreno existe, então o personagem precisa ficar no
	# terreno e, se passar da costa, estar de fato no oceano que elimina.
	check(player.position.x > boundary_start + 0.5 and player.position.x < half_extent \
			and (terrain.is_inside_map(player.position.x, player.position.z) or load("res://scripts/coastline_012.gd").is_ocean(player.global_position)),
			"O limite físico deve impedir sair do mapa.")
	controls.reset_input()
	# A rede de segurança de queda de debug (y < -24 volta à clareira) fica no mundo desde a
	# 0.1.2: scripts/main.gd::_physics_process, junto da regra do oceano fatal. Este teste
	# isola o personagem, sem o mundo, então a verificação não pertence mais a ele.
	print("Física do personagem: ", checks - failures, "/", checks, " verificações aprovadas.")
	scene.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)
