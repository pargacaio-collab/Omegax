extends SceneTree
## Movimento real, deslizamento contra parede e proteção lateral da câmera.

const Settings = preload("res://scripts/user_settings.gd")
var checks := 0
var failures := 0
var stage: Node3D
var controls: MobileControls
var player: FlatPlayer
var camera: OrbitCamera


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func ticks(count: int) -> void:
	for _tick in count:
		await physics_frame
	await process_frame


func box(at: Vector3, dimensions: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = dimensions
	collider.shape = shape
	body.add_child(collider)
	body.position = at
	stage.add_child(body)
	return body


func run() -> void:
	Settings.set_value("auto_run_enabled", true)
	Settings.set_value("slide_enabled", true)
	root.size = Vector2i(1280, 720)
	stage = Node3D.new()
	root.add_child(stage)
	current_scene = stage
	box(Vector3(0, -0.2, 0), Vector3(100, 0.4, 100))
	controls = MobileControls.new()
	stage.add_child(controls)
	player = load("res://scenes/player.tscn").instantiate()
	player.position = Vector3(0, 0.04, 2)
	stage.add_child(player)
	camera = load("res://scenes/camera_rig.tscn").instantiate()
	stage.add_child(camera)
	camera.set_process(false)
	player.configure(controls, camera)
	camera.configure(player)
	await ticks(8)
	check(player.is_on_floor(), "O personagem começa apoiado no piso físico.")
	var origin := player.global_position
	controls.set_auto_run(true)
	await ticks(45)
	check(player.global_position.z < origin.z - 2.0 and player.get_horizontal_speed() > 7.5,
			"Corrida automática move o personagem sem manter o analógico pressionado.")
	check(player.is_sprinting() and controls.move_vector == Vector2.ZERO,
			"Corrida automática usa o estado de sprint sem falsificar toques do analógico.")
	camera._yaw = 0.6
	camera._target_yaw = 0.6
	origin = player.global_position
	await ticks(24)
	check(player.global_position.x < origin.x - 0.6,
			"Girar a câmera permite conduzir a corrida automática.")
	controls.move_vector = Vector2(0, 1)
	await ticks(2)
	check(not controls.auto_run_enabled, "Puxar o analógico para trás cancela a corrida automática.")
	controls.reset_input()
	player.stop()
	controls.set_auto_run(true)
	player.set_action_blocked(true)
	await ticks(20)
	check(not controls.auto_run_enabled and player.get_horizontal_speed() < 0.01,
			"Uma ação incompatível cancela a corrida e bloqueia movimento acidental.")
	player.set_action_blocked(false)
	controls.set_auto_run(true)
	Settings.set_value("auto_run_enabled", false)
	await ticks(2)
	check(not controls.auto_run_enabled, "Desativar a preferência durante a partida encerra a corrida ativa.")
	Settings.set_value("auto_run_enabled", true)
	controls.reset_input()
	player.stop()
	player.global_position = Vector3(0, 0.03, 5)
	camera._yaw = 0
	camera._target_yaw = 0
	await ticks(5)
	controls.move_vector = Vector2(0, -1)
	controls.set_sprinting(true)
	await ticks(38)
	check(player.get_horizontal_speed() > 7.5, "O cenário de teste atinge velocidade real de corrida.")
	var wall := box(player.global_position + Vector3(0, 0.95, -1.8), Vector3(4, 2, 0.2))
	controls.set_crouching(true)
	await ticks(2)
	check(player.is_sliding() and player.get_locomotion_state() == 7,
			"Agachar correndo inicia o estado de deslizamento sincronizável.")
	check(player.get_stance_height() <= player.crouch_height + 0.01,
			"O deslizamento usa cápsula baixa real, sem deslocar a sola.")
	check(player.get_horizontal_speed() <= 11.01, "O impulso de slide respeita o limite do protocolo de movimento.")
	await ticks(50)
	check(player.global_position.z > wall.global_position.z + 0.32,
			"Deslizar contra uma parede não atravessa a colisão.")
	check(not player.is_sliding(), "A colisão interrompe o slide sem deixar a animação presa.")
	wall.queue_free()
	controls.reset_input()
	player.stop()
	player.global_position = Vector3(5, 0.03, 0)
	await ticks(8)
	controls.set_crouching(true)
	await ticks(5)
	check(player.is_crouching() and not player.is_sliding(), "Parado, o mesmo botão apenas agacha.")
	controls.reset_input()
	player.reset_stance()
	Settings.set_value("slide_enabled", false)
	controls.move_vector = Vector2(0, -1)
	controls.set_sprinting(true)
	await ticks(35)
	controls.set_crouching(true)
	await ticks(2)
	check(not player.is_sliding(), "A opção de desativar deslizamento é respeitada.")
	Settings.set_value("slide_enabled", true)
	controls.reset_input()
	player.stop()
	player.reset_stance()
	player.global_position = Vector3(10, 0.03, 0)
	camera._yaw = 0
	camera._target_yaw = 0
	camera.set_first_person(false)
	camera.set_aiming(true)
	camera.configure(player)
	var side_wall := box(Vector3(10.40, 1.2, 0), Vector3(0.2, 3, 4))
	await ticks(8)
	camera._process(0.1)
	check(camera._desired_shoulder() < 0.12,
			"A câmera de ombro reduz seu deslocamento ao encontrar uma parede lateral.")
	# 0.1.7 (camera_wall_017): encostar numa parede nunca vira primeira pessoa
	# involuntária; a câmera fica ao lado do corpo e a preferência é mantida.
	check(camera.get_first_person_blend() < 0.05 and not camera.is_first_person(),
			"Uma parede próxima aciona visão de mãos sem trocar a preferência de perspectiva.")
	side_wall.queue_free()
	await ticks(6)
	for _step in 8:
		camera._process(0.05)
	check(camera._desired_shoulder() > 0.60 and camera.get_first_person_blend() < 0.1,
			"A câmera retorna ao ombro quando a obstrução desaparece.")
	camera.set_first_person(true)
	camera.camera_sensitivity = 3
	camera.camera_sensitivity_x = 2
	camera.camera_sensitivity_y = 0.5
	camera.aim_sensitivity_x = 1.5
	camera.aim_sensitivity_y = 0.25
	camera.set_aiming(false)
	camera._target_yaw = 0
	camera._target_pitch = 0
	camera.add_look(Vector2(10, 10))
	check(is_equal_approx(camera._target_yaw, -0.064) and is_equal_approx(camera._target_pitch, -0.016),
			"Sensibilidades horizontal e vertical da câmera são independentes, sem multiplicação legada.")
	camera.set_aiming(true)
	camera._target_yaw = 0
	camera._target_pitch = 0
	camera.add_look(Vector2(10, 10))
	check(is_equal_approx(camera._target_yaw, -0.048) and is_equal_approx(camera._target_pitch, -0.008),
			"ADS possui sensibilidades próprias nos dois eixos.")
	var before := Vector2(camera._target_yaw, camera._target_pitch)
	camera.add_look(Vector2(INF, 0))
	check(Vector2(camera._target_yaw, camera._target_pitch) == before, "Entrada não finita não corrompe a direção da mira.")
	camera.add_look(Vector2(0, -100000))
	check(camera._target_pitch <= deg_to_rad(75.0), "A sensibilidade vertical preserva o limite de visão.")
	stage.queue_free()
	await process_frame
	await create_timer(0.2, true).timeout
	print("Movimento e câmera 0.1.1: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures else 0)
