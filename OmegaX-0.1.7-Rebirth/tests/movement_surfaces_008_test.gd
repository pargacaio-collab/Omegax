extends SceneTree
## Material real do apoio: madeira, água e retorno ao chão; sem depender do renderer.

class TestTerrain:
	extends CartoonTerrain
	var wet := false
	func get_height(_x: float, _z: float) -> float:
		return 0.0
	func get_normal(_x: float, _z: float) -> Vector3:
		return Vector3.UP
	func is_water(_x: float, _z: float) -> bool:
		return wet
	func get_water_level(_x: float, _z: float) -> float:
		return 0.8 if wet else -INF
	func get_water_depth(_x: float, _z: float) -> float:
		return 0.8 if wet else 0.0

var failures := 0
var checks := 0


func _initialize() -> void:
	call_deferred(&"run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func steps(count: int) -> void:
	for tick in count:
		await physics_frame
	await process_frame


func box(parent: Node3D, size: Vector3, at: Vector3, wood: bool) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	body.collision_layer = 1
	body.collision_mask = 0
	if wood:
		body.set_meta(&"surface_type", &"wood")
		body.add_to_group(&"wood_floor")
	parent.add_child(body)
	var shape := CollisionShape3D.new()
	var mesh := BoxShape3D.new()
	mesh.size = size
	shape.shape = mesh
	body.add_child(shape)
	return body


func run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	box(stage, Vector3(60, 0.4, 60), Vector3(0, -0.2, 0), false)
	box(stage, Vector3(16, 0.4, 16), Vector3(0, 0.2, 0), true)
	# Uma parede de madeira ao lado do chão de terra não muda o som do apoio.
	box(stage, Vector3(0.2, 3, 8), Vector3(12.7, 1.5, 0), true)
	var terrain := TestTerrain.new()
	stage.add_child(terrain)
	var player: FlatPlayer = load("res://scenes/player.tscn").instantiate()
	player.position.y = 0.5
	stage.add_child(player)
	var controls := MobileControls.new()
	root.add_child(controls)
	var camera: OrbitCamera = load("res://scenes/camera_rig.tscn").instantiate()
	stage.add_child(camera)
	player.configure(controls, camera, terrain)
	camera.configure(player, terrain)
	var audio := MovementAudio.new()
	stage.add_child(audio)
	audio.configure(player, terrain)
	await steps(12)
	check(player.is_on_floor() and audio._floor_surface() == &"wood", "O apoio real deve identificar o piso de madeira.")
	controls.move_vector = Vector2(0, -0.72)
	await steps(85)
	check(audio.get_sound_count(&"walk_wood") >= 2 and audio.get_sound_count(&"walk_grass") == 0,
			"Andar no piso deve tocar madeira, sem passos de grama sobrepostos.")
	controls.move_vector = Vector2(0, -1)
	await steps(30)
	check(audio.get_sound_count(&"run_wood") > 0, "Correr no piso deve manter a superfície de madeira.")
	controls.reset_input()
	await steps(10)
	player.request_jump()
	await steps(85)
	check(audio.get_sound_count(&"land_wood") == 1, "Pousar no piso de madeira deve tocar impacto de madeira.")
	terrain.wet = true
	audio._play_step(false)
	check(audio.get_last_sound() == &"walk_water", "Água cobrindo o apoio deve ter prioridade de splash.")
	terrain.wet = false
	audio._play_step(false)
	check(audio.get_last_sound() == &"walk_wood", "Ao secar, o apoio deve voltar à madeira.")
	# Teleporte fora da plataforma: deve detectar terra e ignorar a parede próxima.
	player.stop()
	player.position = Vector3(11.6, 0.08, 0)
	await steps(12)
	controls.move_vector = Vector2.RIGHT * 0.72
	await steps(40)
	check(player.is_on_floor() and audio._floor_surface() == &"grass", "Parede de madeira não pode ser confundida com piso.")
	audio._play_step(false)
	check(audio.get_last_sound() == &"walk_grass", "Sair da casa deve voltar aos passos de chão.")
	var last: AudioStream
	var changed := true
	var variants: Dictionary = {}
	for index in 24:
		var sample: AudioStream = audio._choose_step(&"water")
		changed = changed and sample != last
		variants[sample.get_instance_id()] = true
		last = sample
	check(changed and variants.size() == 4, "A água deve usar quatro gravações sem repetição imediata.")
	check(audio.get_voice_count() == 3, "Novos materiais devem reutilizar as três vozes fixas.")
	# O mixer libera playbacks interrompidos em outra thread antes de encerrar.
	await create_timer(0.30).timeout
	print("Superfícies de movimento 0.0.8: ", checks - failures, "/", checks, " verificações aprovadas.")
	# Solta os playbacks no servidor de áudio antes de destruir o pool e sair.
	controls.reset_input()
	audio.enabled = false
	await steps(3)
	controls.queue_free()
	stage.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)
