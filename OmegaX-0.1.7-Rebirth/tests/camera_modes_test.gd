extends SceneTree
## Contrato da lente local: modos, ADS, colisão e transições sem depender de FPS.

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func advance(rig: OrbitCamera, seconds: float = 1.0, fps: int = 60) -> void:
	for tick in range(int(round(seconds * fps))):
		rig._process(1.0 / float(fps))


func physical_steps(count: int = 4) -> void:
	for tick in range(count):
		await physics_frame
	await process_frame


func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var player: FlatPlayer = load("res://scenes/player.tscn").instantiate()
	world.add_child(player)
	player.set_physics_process(false)
	# Faz o próprio corpo participar da máscara de teste da câmera.
	player.collision_layer = 1
	var rig: OrbitCamera = load("res://scenes/camera_rig.tscn").instantiate()
	world.add_child(rig)
	rig.set_process(false)
	rig.configure(player)
	var events := {"view": 0, "aim": 0}
	rig.perspective_changed.connect(func(_first: bool): events["view"] += 1)
	rig.aim_changed.connect(func(_enabled: bool): events["aim"] += 1)
	rig.camera.far = 220.0
	check(not rig.is_first_person() and not rig.is_aiming(), "Inicia em terceira pessoa sem mirar.")
	check(is_equal_approx(rig.camera.fov, 64.0) and is_equal_approx(rig.spring_arm.spring_length, 4.8), "Terceira pessoa preserva FOV e distância padrão.")
	check(is_equal_approx(rig.camera.near, 0.04), "Plano próximo permite exibir a arma na primeira pessoa.")
	check(rig.spring_arm.shape is SphereShape3D and is_equal_approx(rig.spring_arm.shape.radius, 0.22), "SpringArm mantém esfera leve de proteção de 22 cm.")
	check(rig.spring_arm.collision_mask == 1 and is_equal_approx(rig.spring_arm.margin, 0.15), "Máscara de cenário e margem da câmera são preservadas.")

	rig.set_aiming(true)
	check(is_equal_approx(rig.camera.fov, 64.0), "ADS inicia sem salto instantâneo de FOV.")
	advance(rig, 1.0 / 60.0)
	check(rig.camera.fov < 64.0 and rig.camera.fov > 50.0, "ADS interpola o campo de visão.")
	check(rig.spring_arm.spring_length > 2.4 and rig.spring_arm.spring_length < 4.8, "ADS interpola a distância.")
	check(rig.spring_arm.position.x > 0.0 and rig.spring_arm.position.x < OrbitCamera.SHOULDER_OFFSET, "ADS se desloca suavemente para o ombro direito.")
	advance(rig)
	check(absf(rig.camera.fov - 50.0) < 0.01 and absf(rig.spring_arm.spring_length - 2.4) < 0.01, "ADS de terceira pessoa converge para FOV 50 e distância 2,4 m.")
	check(absf(rig.global_position.y - 1.45) < 0.01 and absf(rig.spring_arm.position.x - OrbitCamera.SHOULDER_OFFSET) < 0.01, "ADS converge para o ombro direito na altura correta.")
	rig.set_aiming(false)
	advance(rig)
	check(absf(rig.camera.fov - 64.0) < 0.01 and absf(rig.spring_arm.spring_length - 4.8) < 0.01, "Soltar ADS recupera a terceira pessoa.")
	check(absf(rig.spring_arm.position.x - OrbitCamera.HIP_SHOULDER_OFFSET) < 0.01, "Soltar ADS restaura o ombro de tiro livre sem recolocar o corpo no retículo.")
	var body_screen := rig.camera.unproject_position(player.global_position + Vector3.UP * rig.follow_height)
	check(body_screen.x < rig.camera.get_viewport().get_visible_rect().size.x * 0.5 - 30.0, "Em tiro livre, o torso do jogador fica à esquerda do retículo central.")

	rig.toggle_perspective()
	check(rig.is_first_person() and rig.get_first_person_blend() < 0.01, "Alternar seleciona a primeira pessoa antes da transição visual.")
	advance(rig, 1.0 / 60.0)
	check(rig.get_first_person_blend() > 0.0 and rig.get_first_person_blend() < 1.0, "A troca fornece blend intermediário para corpo e arma.")
	check(rig.global_position.y > 1.12 and rig.global_position.y < 1.67, "A lente sobe gradualmente até os olhos.")
	check(rig.camera.fov > 64.0 and rig.camera.fov < 74.0, "A troca de perspectiva interpola FOV.")
	advance(rig)
	check(absf(rig.spring_arm.spring_length - 0.035) < 0.001 and absf(rig.camera.fov - 74.0) < 0.01, "Primeira pessoa converge para os olhos com FOV 74.")
	check(absf(rig.global_position.y - 1.67) < 0.01 and rig.get_first_person_blend() > 0.999, "Altura dos olhos e blend completam a transição.")
	await physical_steps()
	check(rig.spring_arm.get_hit_length() > 0.025, "A esfera dentro da cabeça exclui o RID do próprio jogador.")

	rig.set_aiming(true)
	advance(rig)
	check(absf(rig.camera.fov - 45.0) < 0.01 and absf(rig.spring_arm.position.x) < 0.001, "ADS em primeira pessoa amplia a mira sem deslocamento de ombro.")
	rig.set_aiming(false)
	advance(rig)
	check(absf(rig.camera.fov - 74.0) < 0.01, "Soltar ADS recupera FOV da primeira pessoa.")
	rig.add_look(Vector2(0.0, -100000.0))
	check(is_equal_approx(rig._target_pitch, deg_to_rad(75.0)), "Primeira pessoa limita a visão superior a 75 graus.")
	rig.add_look(Vector2(0.0, 100000.0))
	check(is_equal_approx(rig._target_pitch, deg_to_rad(-80.0)), "Primeira pessoa limita a visão inferior a -80 graus.")
	rig.set_first_person(false)
	check(is_equal_approx(rig._target_pitch, deg_to_rad(-65.0)), "Retornar à terceira pessoa restaura o limite inferior.")
	rig.add_look(Vector2(0.0, -100000.0))
	check(is_equal_approx(rig._target_pitch, deg_to_rad(8.0)), "Terceira pessoa limita visão superior a 8 graus.")

	# A assistência de uma mão só não gira a mira quando o corpo aponta em outro rumo.
	rig.set_one_hand(true)
	player.velocity = Vector3(2.0, 0.0, 0.0)
	player.mannequin.rotation.y = 1.0
	rig._yaw = 0.0
	rig._target_yaw = 0.0
	rig._manual_cooldown = 0.0
	rig.set_first_person(true)
	advance(rig, 2.0)
	check(absf(rig.get_movement_yaw()) < 0.001, "Assistência não altera yaw em primeira pessoa.")
	rig.set_first_person(false)
	rig.set_aiming(true)
	advance(rig, 2.0)
	check(absf(rig.get_movement_yaw()) < 0.001, "Assistência não altera yaw durante ADS de terceira pessoa.")
	rig.set_aiming(false)
	advance(rig, 2.0)
	check(rig.get_movement_yaw() > 0.5, "Assistência permanece disponível na terceira pessoa comum.")
	player.velocity = Vector3.ZERO
	rig.set_one_hand(false)

	# Mesma duração a 30 e 60 FPS deve produzir a mesma transição.
	rig.set_first_person(false)
	rig.configure(player)
	var slower: OrbitCamera = load("res://scenes/camera_rig.tscn").instantiate()
	world.add_child(slower)
	slower.set_process(false)
	slower.configure(player)
	rig.set_first_person(true)
	slower.set_first_person(true)
	advance(rig, 0.2, 60)
	advance(slower, 0.2, 30)
	check(absf(rig.spring_arm.spring_length - slower.spring_arm.spring_length) < 0.001, "Comprimento usa interpolação independente de FPS.")
	check(absf(rig.camera.fov - slower.camera.fov) < 0.001 and absf(rig.get_first_person_blend() - slower.get_first_person_blend()) < 0.001, "FOV e blend têm a mesma evolução a 30 e 60 FPS.")
	slower.queue_free()

	rig.set_aiming(true)
	player.global_position = Vector3(20.0, 3.0, -10.0)
	rig.configure(player)
	check(rig.is_first_person() and rig.is_aiming(), "Reconfigurar após respawn preserva os modos selecionados.")
	check(absf(rig.global_position.y - 4.67) < 0.001 and absf(rig.camera.fov - 45.0) < 0.001, "Respawn reposiciona a lente nos olhos sem atravessar o mapa.")
	# 0.1.5: plano de corte fixo (OrbitCamera.WORLD_CLIP_FAR) para nuvens/tempestade não serem cortadas;
	# a distância do menu controla só o orçamento de LOD. O contrato é o plano ficar estável.
	check(is_equal_approx(rig.camera.far, OrbitCamera.WORLD_CLIP_FAR), "Troca de câmera, ADS e respawn preservam a distância de renderização do menu.")
	check(events["view"] >= 5 and events["aim"] >= 5, "Mudanças reais notificam interface e modelo pelos sinais.")
	var before: int = events["view"]
	rig.set_first_person(true)
	check(events["view"] == before, "Selecionar novamente a mesma perspectiva não duplica eventos.")
	print("Câmeras 0.0.4: ", checks - failures, "/", checks, " verificações aprovadas.")
	world.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)
