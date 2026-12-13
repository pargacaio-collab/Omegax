extends SceneTree
## Digitar no chat/modal não vira movimento; a física continua funcionando.
class RockyTerrain extends CartoonTerrain:
	func is_rocky_surface(_x: float, _z: float) -> bool:
		return true
	func is_water(_x: float, _z: float) -> bool:
		return false
	func get_height(_x: float, _z: float) -> float:
		return 0.0
	func get_normal(_x: float, _z: float) -> Vector3:
		return Vector3(-sin(deg_to_rad(38.0)), cos(deg_to_rad(38.0)), 0)

var checks := 0
var failures := 0
var jump_count := 0
var stage: Node3D
var player: FlatPlayer
var controls: MobileControls
var camera: OrbitCamera
var ground: StaticBody3D
var chat: LineEdit


func _initialize() -> void:
	call_deferred("run")


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func frames(count: int) -> void:
	for _frame in count:
		await physics_frame
		await process_frame


func key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.unicode = int(code) if code < 128 else 0
	event.pressed = pressed
	Input.parse_input_event(event)


func release_keys() -> void:
	for code in [KEY_W, KEY_D, KEY_SHIFT, KEY_SPACE]:
		key(code, false)
	for action in ["move_forward", "move_right", "sprint", "jump"]:
		Input.action_release(action)


func run() -> void:
	root.size = Vector2i(1280, 720)
	Engine.max_fps = 120
	stage = Node3D.new()
	root.add_child(stage)
	current_scene = stage
	ground = StaticBody3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(100, 0.4, 100)
	var shape := CollisionShape3D.new()
	shape.shape = box
	ground.add_child(shape)
	ground.position.y = -0.2
	stage.add_child(ground)
	controls = MobileControls.new()
	stage.add_child(controls)
	player = load("res://scenes/player.tscn").instantiate() as FlatPlayer
	player.position = Vector3(0, 0.05, 0)
	stage.add_child(player)
	camera = load("res://scenes/camera_rig.tscn").instantiate() as OrbitCamera
	stage.add_child(camera)
	player.configure(controls, camera)
	camera.configure(player)
	player.jumped.connect(func(): jump_count += 1)
	chat = LineEdit.new()
	chat.size = Vector2(300, 48)
	stage.add_child(chat)
	await frames(8)
	check(player.is_on_floor(), "O jogador inicia apoiado no piso real.")
	player.request_jump()
	check(player._jump_buffer_left > 0.0, "O teste prepara um salto anterior à abertura do modal.")
	controls.set_input_blocked(true)
	chat.grab_focus()
	key(KEY_W, true)
	key(KEY_D, true)
	key(KEY_SHIFT, true)
	key(KEY_SPACE, true)
	await process_frame
	check(Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.9
			and Input.is_action_pressed("sprint"), "As teclas de digitação realmente chegam ao estado global do Input.")
	var origin := player.global_position
	await frames(20)
	check(chat.has_focus() and controls.input_blocked, "O campo do chat permanece focado e bloqueia o controle de jogo.")
	check(Vector2(player.global_position.x - origin.x, player.global_position.z - origin.z).length() < 0.02,
			"W e D digitados no chat não movem a cápsula.")
	check(jump_count == 0 and is_zero_approx(player._jump_buffer_left), "Espaço e o salto pendente não deixam um salto armado para depois do chat.")
	check(not player.is_sprinting() and not player.is_crouching(), "Shift e digitação não mudam a postura durante o bloqueio.")
	# Um estado de toque que sobreviva à abertura de outro modal também é ignorado.
	controls.move_vector = Vector2(1, -1)
	controls.sprint_held = true
	controls.crouch_held = true
	player.request_jump()
	await frames(12)
	check(player.get_horizontal_speed() < 0.01 and not player.is_sprinting() and not player.is_crouching(),
			"Movimento, corrida e postura antigos do touch também não atravessam o modal.")
	check(jump_count == 0, "O pedido direto de salto é descartado durante o bloqueio.")
	player.velocity = Vector3(4.0, 0, 0)
	await frames(2)
	check(player.get_horizontal_speed() > 0.1 and player.get_horizontal_speed() < 4.0,
			"Abrir o chat freia a velocidade existente de maneira física.")
	await frames(25)
	check(player.get_horizontal_speed() < 0.01, "A frenagem termina sem voltar a acelerar pelas teclas do chat.")
	player.global_position = Vector3(0, 4.0, 0)
	player.velocity = Vector3.ZERO
	await frames(8)
	check(player.global_position.y < 3.9 and player.velocity.y < 0.0, "O bloqueio da entrada continua aplicando gravidade durante a queda.")
	await frames(65)
	check(player.is_on_floor() and player.global_position.y < 0.1 and jump_count == 0,
			"A cápsula pousa normalmente sem converter espaço digitado em salto.")
	release_keys()
	chat.release_focus()
	controls.reset_input()
	controls.set_input_blocked(false)
	await frames(5)
	check(player.get_horizontal_speed() < 0.01 and jump_count == 0,
			"Fechar o chat não reproduz comandos nem saltos antigos.")
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	await frames(35)
	check(player.get_horizontal_speed() > 6.0 and player.is_sprinting(), "Teclado e corrida voltam a responder depois de fechar o modal.")
	release_keys()
	controls.reset_input()
	player.stop()
	await frames(8)
	player.request_jump()
	# O salto decola depois de Player.JUMP_PREPARATION (0,085 s ≈ 6 quadros de física).
	await frames(9)
	check(jump_count == 1 and player.velocity.y > 0.0, "Um salto novo funciona depois de liberar a entrada.")
	# A rocha inclinada continua deslizando mesmo com a entrada bloqueada.
	var rocky := RockyTerrain.new()
	stage.add_child(rocky)
	player.terrain = rocky
	ground.rotation.z = deg_to_rad(38.0)
	controls.set_input_blocked(true)
	player.stop()
	player.global_position = Vector3(0, 0.8, 0)
	await frames(70)
	check(player.is_rock_sliding() and player.global_position.x < -0.5,
			"Abrir um modal não congela o deslizamento físico na rocha inclinada.")
	release_keys()
	stage.queue_free()
	await process_frame
	await create_timer(0.08).timeout
	print("Entrada e física 0.0.9: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures > 0 else 0)
