extends SceneTree
## 0.1.9: escalada de obstáculos pequenos (física real com caixas de colisão).

var checks := 0
var failures := 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL: ", message)


func _initialize() -> void:
	call_deferred("_run")


func _box(parent: Node, size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)
	body.global_position = at
	return body


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	_box(world, Vector3(40, 1, 40), Vector3(0, -0.5, 0))  # chão
	var player: CharacterBody3D = load("res://scenes/player.tscn").instantiate()
	world.add_child(player)
	player.set_physics_process(false)
	player.global_position = Vector3(0, 0.01, 0)
	var forward := Vector3(0, 0, -1)
	await physics_frame
	await physics_frame
	check(not player.find_mantle_target(forward).is_finite(), "nada à frente: sem escalada")
	var crate := _box(world, Vector3(2, 1.4, 1.2), Vector3(0, 0.7, -1.0))
	await physics_frame
	await physics_frame
	var target: Vector3 = player.find_mantle_target(forward)
	check(target.is_finite(), "caixa de 1,4 m: pode escalar")
	if target.is_finite():
		check(absf(target.y - 1.44) < 0.06, "fica em cima da caixa (%.2f)" % target.y)
		check(target.z < -0.45 and target.z > -1.6, "avança sobre o topo")
	check(not player.find_mantle_target(Vector3.ZERO).is_finite(), "parado não escala")
	check(not player.find_mantle_target(Vector3(0, 0, 1)).is_finite(), "de costas não escala")
	crate.queue_free()
	var low := _box(world, Vector3(2, 0.5, 1.2), Vector3(0, 0.25, -1.0))
	await physics_frame
	await physics_frame
	check(not player.find_mantle_target(forward).is_finite(), "obstáculo baixo: o pulo normal resolve")
	low.queue_free()
	var wall := _box(world, Vector3(2, 3.0, 1.2), Vector3(0, 1.5, -1.0))
	await physics_frame
	await physics_frame
	check(not player.find_mantle_target(forward).is_finite(), "muro de 3 m: alto demais")
	wall.queue_free()
	_box(world, Vector3(2, 1.4, 1.2), Vector3(0, 0.7, -1.0))
	var ceiling := _box(world, Vector3(2, 0.2, 1.2), Vector3(0, 2.4, -1.0))
	await physics_frame
	await physics_frame
	check(not player.find_mantle_target(forward).is_finite(), "sem espaço em cima: não escala")
	ceiling.queue_free()
	await physics_frame
	await physics_frame
	check(player._try_begin_mantle(forward), "inicia a escalada")
	check(player.is_mantling(), "estado de escalada ativo")
	var heights := []
	for i in 40:
		player._physics_mantle(1.0 / 60.0)
		heights.append(player.global_position.y)
		if not player.is_mantling(): break
	check(not player.is_mantling(), "termina em menos de 1 s")
	check(absf(player.global_position.y - 1.44) < 0.06, "termina em cima")
	var monotonic := true
	for i in range(1, heights.size()):
		if heights[i] + 0.0001 < heights[i - 1]: monotonic = false
	check(monotonic, "sobe sem tremer")
	# Janela: peitoril de 1,0 m, parede de 0,2 m, vão até 2,38 m e chão do outro lado.
	for child in world.get_children():
		if child != player: child.queue_free()
	await physics_frame
	_box(world, Vector3(40, 1, 40), Vector3(0, -0.5, 0))
	_box(world, Vector3(1.8, 1.0, 0.2), Vector3(0, 0.5, -1.0))       # peitoril
	_box(world, Vector3(1.8, 0.6, 0.2), Vector3(0, 2.68, -1.0))      # verga
	_box(world, Vector3(1.0, 3.0, 0.2), Vector3(-1.4, 1.5, -1.0))    # pilares
	_box(world, Vector3(1.0, 3.0, 0.2), Vector3(1.4, 1.5, -1.0))
	player.global_position = Vector3(0, 0.01, 0)
	await physics_frame
	await physics_frame
	check(not player.find_mantle_target(forward).is_finite(), "janela não é tratada como degrau (não cabe em pé em cima)")
	var vault: Dictionary = player.find_window_vault(forward)
	check(not vault.is_empty(), "janela: pode pular por ela")
	if not vault.is_empty():
		check(Vector3(vault.target).z < -1.3 and absf(Vector3(vault.target).y) < 0.1, "cai do outro lado, no chão")
		check(float(vault.apex) > 1.0 and float(vault.apex) < 1.3, "passa logo acima do peitoril")
	check(player._try_begin_mantle(forward), "inicia o salto pela janela")
	var top := 0.0
	for i in 60:
		player._physics_mantle(1.0 / 60.0)
		top = maxf(top, player.global_position.y)
		if not player.is_mantling(): break
	check(not player.is_mantling() and player.global_position.z < -1.3 and player.global_position.y < 0.1, "termina dentro, no chão")
	check(top > 1.0 and top < 1.35, "a trajetória passa pelo vão (altura máx. %.2f)" % top)
	# Janela com vidro (vão bloqueado) não deixa passar.
	player.global_position = Vector3(0, 0.01, 0)
	var pane := _box(world, Vector3(1.8, 1.38, 0.03), Vector3(0, 1.69, -1.0))
	await physics_frame
	await physics_frame
	check(player.find_window_vault(forward).is_empty(), "vão bloqueado: não atravessa")
	pane.queue_free()
	print("mantle_019: %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
