extends SceneTree
## 0.1.9: indicador de direção de dano e de sons de tiro (só apresentação).

var checks := 0
var failures := 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL: ", message)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var camera := Camera3D.new()
	holder.add_child(camera)
	camera.global_position = Vector3(0, 2, 0)
	camera.look_at(Vector3(0, 2, -10))  # olhando para -Z
	var anchor := Node3D.new()
	holder.add_child(anchor)
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var indicator := DirectionIndicator019.new()
	layer.add_child(indicator)
	indicator.bind(camera, anchor)
	await process_frame
	check(absf(indicator.angle_to(Vector3(0, 0, -20))) < 0.01, "frente = ângulo 0")
	check(absf(indicator.angle_to(Vector3(20, 0, 0)) - PI * 0.5) < 0.01, "direita = +90°")
	check(absf(indicator.angle_to(Vector3(-20, 0, 0)) + PI * 0.5) < 0.01, "esquerda = -90°")
	check(absf(absf(indicator.angle_to(Vector3(0, 0, 20))) - PI) < 0.01, "atrás = 180°")
	indicator.push_damage(Vector3(10, 0, 0))
	check(indicator.get_active_marks().size() == 1 and indicator.get_active_marks()[0].kind == "damage", "dano cria marca")
	indicator.push_sound(Vector3(0, 0, 40))
	indicator.push_sound(Vector3(1, 0, 41))
	check(indicator.get_active_marks().size() == 2, "som próximo só atualiza a marca existente")
	indicator.push_sound(Vector3(0, 0, 500))
	check(indicator.get_active_marks().size() == 2, "tiro muito longe é ignorado")
	indicator.push_damage(Vector3.INF)
	check(indicator.get_active_marks().size() == 2, "posição inválida é ignorada")
	check(indicator.mouse_filter == Control.MOUSE_FILTER_IGNORE, "não bloqueia toques")
	for i in 120: await process_frame
	await create_timer(1.8).timeout
	check(indicator.get_active_marks().is_empty(), "marcas somem sozinhas")
	print("direction_indicator_019: %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
