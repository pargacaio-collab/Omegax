extends SceneTree
## Física real de locomoção/colisão e poses; nenhum socket é aberto.

var checks := 0
var failures := 0
var stage: Node3D
var player: FlatPlayer
var controls: MobileControls
var camera_rig: OrbitCamera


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
	root.size = Vector2i(1280, 720)
	stage = Node3D.new()
	root.add_child(stage)
	current_scene = stage
	var ground := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(100, 0.4, 100)
	floor_shape.shape = floor_box
	ground.add_child(floor_shape)
	ground.position.y = -0.2
	stage.add_child(ground)
	controls = MobileControls.new()
	stage.add_child(controls)
	player = load("res://scenes/player.tscn").instantiate()
	player.position = Vector3(0, 0.05, 0)
	stage.add_child(player)
	camera_rig = load("res://scenes/camera_rig.tscn").instantiate()
	stage.add_child(camera_rig)
	player.configure(controls, camera_rig)
	camera_rig.configure(player)
	await steps(6)
	check(player.is_on_floor(), "A cápsula começa apoiada no piso de teste.")
	check(is_equal_approx(player.analog_speed(1.0), 5.2), "Joystick completo mantém a corrida normal separada da rápida.")
	await _test_three_speeds()
	await _test_stance()
	await _test_ceiling()
	await _test_jump_and_reset()
	Input.action_release("sprint")
	Input.action_release("move_forward")
	controls.reset_input()
	stage.queue_free()
	await process_frame
	print("Locomoção 0.0.6: ", checks - failures, "/", checks, " verificações aprovadas (física real; sem sockets).")
	quit(1 if failures > 0 else 0)


func _test_three_speeds() -> void:
	controls.move_vector = Vector2(0, -0.72)
	await steps(24)
	check(absf(player.get_horizontal_speed() - 2.2) < 0.10, "Andar usa a intensidade parcial do joystick.")
	check(player.mannequin.animation_player.current_animation == "walk", "Andar seleciona ciclo de caminhada.")
	controls.move_vector = Vector2(0, -1)
	await steps(24)
	check(absf(player.get_horizontal_speed() - 5.2) < 0.10 and not player.is_sprinting(), "Corrida normal alcança5.2 sem acionar corrida rápida.")
	check(player.mannequin.animation_player.current_animation == "run", "Corrida normal tem ciclo próprio.")
	controls.set_sprinting(true)
	await steps(24)
	check(absf(player.get_horizontal_speed() - 7.8) < 0.10 and player.is_sprinting(), "Botão de corrida rápida alcança7.8m/s.")
	check(player.get_locomotion_state() == 4 and player.mannequin.animation_player.current_animation == "sprint", "Sprint usa estado e ciclo próprios para a sincronização.")
	camera_rig.set_aiming(true)
	await steps(18)
	check(not player.is_sprinting() and player.get_horizontal_speed() <= 5.3, "Mirar suspende corrida rápida sem alterar o FOV de ADS.")
	camera_rig.set_aiming(false)
	controls.reset_input()
	player.stop()
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await steps(40)
	check(player.is_sprinting() and absf(player.get_horizontal_speed() - 7.8) < 0.10, "Shift também controla a corrida rápida no teclado.")
	Input.action_release("sprint")
	Input.action_release("move_forward")
	controls.reset_input()
	await steps(30)
	check(player.get_horizontal_speed() < 0.05 and not player.is_sprinting(), "Soltar movimento devolve o estado parado.")


func _test_stance() -> void:
	var second: FlatPlayer = load("res://scenes/player.tscn").instantiate()
	second.position = Vector3(4, 0.05, 0)
	stage.add_child(second)
	var original_bottom: float = player.collision_shape.position.y - player._capsule.height * 0.5
	controls.set_crouching(true)
	await steps(24)
	check(player.is_crouching() and absf(player.get_stance_height() - 1.15) < 0.001, "Agachar reduz a cápsula física a1.15m.")
	check(player._capsule != second._capsule and is_equal_approx(second.get_stance_height(), 1.78), "Cápsulas são independentes: agachar não altera outro personagem.")
	check(is_equal_approx(player.collision_shape.position.y - player._capsule.height * 0.5, original_bottom), "A cápsula baixa conservando a sola na mesma altura local.")
	check(player.get_locomotion_state() == 6 and player.mannequin.animation_player.current_animation == "crouch_idle", "Parado agachado tem estado e pose próprios.")
	var head := player.mannequin.get_node("Body/Head") as Node3D
	var foot := player.mannequin.get_node("Body/LeftHip/Knee/Foot") as Node3D
	check(head.global_position.y + 0.1275 <= player.global_position.y + 1.19, "A pose visual baixa a cabeça para dentro da altura agachada.")
	check(absf(foot.global_position.y - player.global_position.y - 0.045) < 0.065, "A pose agachada conserva os pés próximos ao solo.")
	controls.move_vector = Vector2(0, -1)
	await steps(24)
	check(absf(player.get_horizontal_speed() - 1.35) < 0.10, "Caminhar agachado tem velocidade baixa própria.")
	check(player.get_locomotion_state() == 5 and player.mannequin.animation_player.current_animation == "crouch_walk", "Caminhar agachado mantém seu ciclo de pernas e estado.")
	camera_rig.set_first_person(true)
	await steps(30)
	check(absf(camera_rig._desired_height() - 1.12) < 0.01 and absf(camera_rig.global_position.y - player.global_position.y - 1.12) < 0.04,
			"Primeira pessoa abaixa a lente suavemente até a altura agachada.")
	camera_rig.set_first_person(false)
	camera_rig.set_aiming(true)
	await steps(30)
	check(absf(camera_rig._desired_height() - 0.90) < 0.01, "Mira de ombro também acompanha a altura agachada.")
	camera_rig.set_aiming(false)
	controls.reset_input()
	await steps(25)
	check(not player.is_crouching() and is_equal_approx(player.get_stance_height(), 1.78), "Levantar restaura a cápsula original.")
	check(head.position.y > 1.70 and player.mannequin.get_node("Body").position.y > -0.02, "Levantar restaura cabeça e torso sem deixar a pose comprimida.")
	second.queue_free()


func _test_ceiling() -> void:
	controls.set_crouching(true)
	await steps(24)
	var roof := StaticBody3D.new()
	var shape_node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(3, 0.20, 3)
	shape_node.shape = shape
	roof.add_child(shape_node)
	roof.position = player.position + Vector3(0, 1.40, 0)
	stage.add_child(roof)
	await steps(3)
	check(not player.can_stand(), "Um teto baixo é detectado pela forma em pé completa.")
	controls.set_sprinting(true)
	await steps(15)
	check(player.is_crouching() and not player.is_sprinting() and controls.crouch_held and not controls.sprint_held,
			"Tentar sprint sob teto conserva a cápsula baixa e sincroniza o botão agachar.")
	check(player.get_stance_height() <= 1.151 and player.is_on_floor(), "Não atravessa o teto nem desloca os pés para levantar.")
	player.request_jump()
	await steps(4)
	check(player.is_on_floor() and player.velocity.y <= 0.01, "Pular agachado sob um teto não expande a cápsula dentro dele.")
	roof.queue_free()
	await steps(3)
	controls.set_crouching(false)
	await steps(20)
	check(player.can_stand() and not player.is_crouching(), "Remover o teto permite levantar normalmente.")


func _test_jump_and_reset() -> void:
	controls.set_crouching(true)
	await steps(20)
	player.request_jump()
	# O salto decola depois de Player.JUMP_PREPARATION (0,085 s ≈ 6 quadros de física).
	await steps(9)
	check(not player.is_crouching() and not controls.crouch_held and player.velocity.y > 0.0, "Pular com espaço livre levanta antes do salto.")
	check(player.get_locomotion_state() == 3 and player.mannequin.animation_player.current_animation == "jump", "Salto conserva o estado de rede e a pose existentes.")
	await steps(80)
	controls.set_sprinting(true)
	controls.move_vector = Vector2(0, -1)
	await steps(25)
	player.stop()
	check(player.velocity == Vector3.ZERO and not player.is_sprinting(), "Parar para morte/suspensão limpa velocidade e sprint.")
	controls.reset_input()
	await steps(3)
	check(not player.is_sprinting(), "Retomar parado não reativa corrida rápida antiga.")
