extends SceneTree
## Hotfix 0.2.4: na nave a câmera obedece ao jogador e não volta sozinha para trás
## da nave ao soltar a tela; a cabine é um vidro único (sem cascos sobrepostos).

const Models = preload("res://scripts/flight_models_012.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var player: FlatPlayer = load("res://scenes/player.tscn").instantiate()
	world.add_child(player)
	player.set_physics_process(false)
	var rig: OrbitCamera = load("res://scenes/camera_rig.tscn").instantiate()
	world.add_child(rig)
	rig.player = player
	var ship := Models.ship()
	world.add_child(ship)
	ship.rotation.y = 0.3
	await process_frame
	rig.set_transport_target(ship, true)
	for tick in 240: rig._process(1.0 / 60.0)
	var auto_yaw := rig._yaw
	check(absf(angle_difference(auto_yaw, 0.3 + 0.48)) < 0.05, "Ao embarcar, a câmera começa atrás da nave.")
	# O jogador gira a câmera para o outro lado e solta a tela.
	rig.add_look(Vector2(-900, 120))
	var manual_yaw := rig._target_yaw
	var manual_pitch := rig._target_pitch
	for tick in 600: rig._process(1.0 / 60.0)
	check(absf(angle_difference(rig._yaw, manual_yaw)) < 0.02, "Depois de soltar a tela a câmera fica onde o jogador deixou (10 s).")
	check(absf(rig._pitch - manual_pitch) < 0.02, "A inclinação escolhida também fica.")
	check(absf(angle_difference(rig._yaw, auto_yaw)) > 0.5, "A câmera não volta sozinha para a posição de trás da nave.")
	# Novo embarque (outra partida) recomeça atrás da nave.
	rig.set_transport_target(null, false)
	rig.set_transport_target(ship, true)
	for tick in 240: rig._process(1.0 / 60.0)
	check(absf(angle_difference(rig._yaw, 0.3 + 0.48)) < 0.05, "Num novo embarque a câmera volta a começar atrás da nave.")
	# Cabine: um casco de vidro e arestas de titânio, sem o casco duplo antigo.
	var source := FileAccess.get_file_as_string("res://scripts/flight_models_012.gd")
	check(source.contains("static func _cockpit(") and not source.contains("Color(\"172C46\")"), "Cabine sem os dois cascos sobrepostos que piscavam.")
	world.free()
	print("ShipCamera 0.2.4: %d/%d" % [checks - failures, checks])
	quit(1 if failures else 0)
