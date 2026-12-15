extends SceneTree
## Eventos reais de quatro dedos: movimento, ADS, tiro e câmera independentes.

const Settings = preload("res://scripts/user_settings.gd")
var controls: MobileControls
var checks := 0
var failures := 0
var look := Vector2.ZERO
var shots := 0
var releases := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func touch(id: int, at: Vector2, down: bool, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = at
	event.pressed = down
	event.canceled = canceled
	root.push_input(event, true)


func drag(id: int, at: Vector2, movement: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = id
	event.position = at
	event.relative = movement
	root.push_input(event, true)


func tap(id: int, at: Vector2) -> void:
	touch(id, at, true)
	touch(id, at, false)


func run() -> void:
	root.size = Vector2i(1280, 720)
	Settings.set_value("auto_run_enabled", true)
	Settings.set_value("aim_mode", "hold")
	controls = MobileControls.new()
	root.add_child(controls)
	controls.configure_hud_layout(HudLayout.new())
	controls.set_reserved_rects([])
	controls.set_combat_enabled(true)
	controls.look_dragged.connect(func(delta: Vector2): look += delta)
	controls.fire_pressed.connect(func(): shots += 1)
	controls.fire_released.connect(func(): releases += 1)
	await process_frame
	var joy := controls._rest_origin
	var aim := controls._aim_center
	var fire := controls._fire_center
	var camera := Vector2(620, 290)
	touch(71, joy, true)
	drag(71, joy + Vector2(0, -controls._radius), Vector2(0, -controls._radius))
	touch(903, aim, true)
	touch(10019, fire, true)
	touch(42, camera, true)
	check(controls.joystick_touch_id == 71 and controls.aim_touch_id == 903 \
			and controls.fire_touch_id == 10019 and controls.look_touch_id == 42,
			"Quatro IDs arbitrários mantêm movimento, mira, tiro e câmera simultâneos.")
	check(controls.move_vector.y < -0.99 and controls.aim_held and controls.fire_held,
			"ADS e disparo não interrompem o analógico esquerdo.")
	var before := look
	drag(903, joy, Vector2(38, -17))
	check(look - before == Vector2(38, -17) and controls.aim_held,
			"Arrastar o próprio dedo da mira gira a câmera nos dois eixos sem soltar ADS.")
	before = look
	drag(10019, aim, Vector2(-21, 13))
	check(look - before == Vector2(-21, 13) and controls.fire_held and shots == 1,
			"O dedo de tiro também ajusta a câmera mantendo uma única pressão de disparo.")
	check(controls.joystick_touch_id == 71 and controls.aim_touch_id == 903 and controls.fire_touch_id == 10019,
			"Cruzar áreas de outros controles não transfere o dono de nenhum dedo.")
	before = look
	drag(42, fire, Vector2(11, -7))
	check(look - before == Vector2(11, -7), "Um quarto dedo continua livre para corrigir a câmera.")
	touch(903, joy, false)
	check(not controls.aim_held and controls.fire_held and controls.move_vector.y < -0.99,
			"Soltar ADS não solta tiro nem movimento.")
	touch(10019, aim, false)
	check(not controls.fire_held and releases == 1 and controls.look_touch_id == 42,
			"Soltar tiro não interrompe a câmera independente.")
	touch(71, joy, false)
	check(controls.move_vector == Vector2.ZERO and controls.look_touch_id == 42,
			"Soltar movimento não interrompe a câmera.")
	touch(42, fire, false)
	before = look
	drag(903, joy, Vector2(20, 20))
	check(look == before, "Arrastes atrasados de dedos já liberados são ignorados.")

	controls.set_aim_toggle_enabled(true)
	check(Settings.get_value("aim_mode") == "toggle", "A preferência de tocar para mirar é persistida.")
	tap(110, aim)
	check(controls.aim_held and controls.aim_touch_id == -1,
			"Um toque liga ADS sem exigir que o dedo permaneça pressionado.")
	touch(111, fire, true)
	drag(111, fire + Vector2(23, 9), Vector2(23, 9))
	check(controls.aim_held and controls.fire_held, "Tiro e arraste continuam disponíveis com ADS alternável.")
	tap(112, aim)
	check(not controls.aim_held and controls.fire_held, "Um segundo toque sai de ADS sem encerrar o tiro.")
	touch(111, fire, false)
	controls.set_aim_toggle_enabled(false)
	tap(113, aim)
	check(not controls.aim_held and Settings.get_value("aim_mode") == "hold",
			"No modo segurar, soltar o botão encerra ADS e salva a escolha.")

	var auto := controls._auto_run_center
	touch(200, auto, true)
	touch(200, auto, false, true)
	check(not controls.auto_run_enabled, "Um toque cancelado não ativa a corrida automática.")
	tap(201, auto)
	check(controls.auto_run_enabled and controls.sprint_held, "Um toque válido ativa a corrida automática.")
	tap(202, auto)
	check(not controls.auto_run_enabled and not controls.sprint_held, "Um segundo toque cancela a corrida automática e seu pedido de sprint.")
	controls.set_auto_run(true)
	controls.set_input_blocked(true)
	check(not controls.auto_run_enabled and not controls.sprint_held,
			"Abrir uma interface bloqueada cancela a corrida sem deixar movimento preso.")
	controls.set_input_blocked(false)
	Settings.set_value("auto_run_enabled", false)
	controls.toggle_auto_run()
	check(not controls.auto_run_enabled, "A preferência de acessibilidade pode desativar a corrida automática.")
	Settings.set_value("auto_run_enabled", true)
	controls.set_auto_run(true)
	touch(203, aim, true)
	check(not controls.auto_run_enabled, "Mirar cancela a corrida automática incompatível.")
	touch(203, aim, false)
	controls.set_auto_run(true)
	controls.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not controls.auto_run_enabled and controls.look_touch_id == -1,
			"Perder foco limpa corrida e dedos ativos.")

	var fixed_origin := controls._rest_origin
	touch(301, fixed_origin + Vector2(controls._radius * 0.5, 0), true)
	check(controls._joystick_origin == fixed_origin and controls.move_vector.x > 0.0,
			"O analógico permanece fixo e mede intensidade em relação ao centro.")
	touch(301, fixed_origin, false)
	controls.set_reserved_rects([Rect2(Vector2(500, 100), Vector2(200, 100))])
	touch(302, Vector2(550, 150), true)
	check(controls.look_touch_id == -1, "Uma área reservada da HUD não inicia arraste de câmera.")
	touch(302, Vector2(550, 150), false)
	controls.set_crosshair_hostile(true)
	check(controls._hostile_under_aim, "O retículo aceita a confirmação de alvo hostil validada pelo combate.")
	controls.set_crosshair_hostile(false)
	check(not controls._hostile_under_aim, "Sair do alvo restaura o estado normal do retículo.")
	controls.queue_free()
	await process_frame
	print("Controles 0.1.1: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures else 0)
