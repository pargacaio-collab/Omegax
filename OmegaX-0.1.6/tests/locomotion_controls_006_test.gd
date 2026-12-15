extends SceneTree
## Mobile toggles use the real input route and independent pointer ownership.
const Controls = preload("res://scripts/mobile_controls.gd")
var controls: MobileControls
var checks := 0
var failures := 0
var sprint_events: Array = []
var crouch_events: Array = []
var look_total := Vector2.ZERO
var created_crouch_action := false


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func touch(id: int, at: Vector2, down: bool, canceled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = at
	event.pressed = down
	event.canceled = canceled
	root.push_input(event, true)


func tap(id: int, at: Vector2) -> void:
	touch(id, at, true)
	touch(id, at, false)


func drag(id: int, at: Vector2, relative: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = id
	event.position = at
	event.relative = relative
	root.push_input(event, true)


func crouch_key(down: bool, echo: bool = false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_CTRL
	event.pressed = down
	event.echo = echo
	root.push_input(event, true)


func run() -> void:
	root.size = Vector2i(1280, 720)
	if not InputMap.has_action("crouch"):
		created_crouch_action = true
		InputMap.add_action("crouch")
		var mapping := InputEventKey.new()
		mapping.physical_keycode = KEY_CTRL
		InputMap.action_add_event("crouch", mapping)
	controls = Controls.new()
	root.add_child(controls)
	controls.set_combat_enabled(true)
	controls.sprint_changed.connect(func(enabled: bool): sprint_events.append(enabled))
	controls.crouch_changed.connect(func(enabled: bool): crouch_events.append(enabled))
	controls.look_dragged.connect(func(delta: Vector2): look_total += delta)
	await process_frame
	for viewport_size in [Vector2(1280, 720), Vector2(960, 540)]:
		controls.size = viewport_size
		controls._on_resized()
		_test_layout()
		_test_tap_and_ownership()
	_test_mouse_and_keyboard()
	_test_reset_and_exclusion()
	controls.queue_free()
	await process_frame
	if created_crouch_action:
		InputMap.erase_action("crouch")
	print("Controles de locomoção 0.0.6: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures > 0 else 0)


func _test_layout() -> void:
	var radius: float = controls._locomotion_radius
	var sprint: Vector2 = controls._sprint_center
	var crouch: Vector2 = controls._crouch_center
	check(sprint.distance_to(crouch) > radius * 2.0, "Correr rápido e agachar têm áreas distintas.")
	for center in [sprint, crouch]:
		var bounds := Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
		check(controls._safe_rect.encloses(bounds), "Botão fica dentro da área segura da tela.")
		check(not bounds.intersects(Controls.ONLINE_HUD_RECT) and not bounds.intersects(controls._aim_option_rect),
				"Botão não cobre vida/sala nem a opção de mira fixa.")
		check(not bounds.intersects(controls._inventory_rect), "Botão não cobre o inventário e sua reordenação.")
		check(center.distance_to(controls._rest_origin) > radius + controls._radius,
				"Botão não cobre o joystick em repouso.")
		for other in [[controls._jump_center, controls._jump_radius], [controls._fire_center, controls._fire_radius],
				[controls._aim_center, controls._aim_radius], [controls._reload_center, controls._reload_radius],
				[controls._melee_center, controls._melee_radius]]:
			check(center.distance_to(other[0]) > radius + float(other[1]), "Botão não cobre uma ação de combate.")


func _test_tap_and_ownership() -> void:
	controls.reset_input()
	var sprint: Vector2 = controls._sprint_center
	var crouch: Vector2 = controls._crouch_center
	var stick: Vector2 = controls._rest_origin
	var look: Vector2 = controls.size * Vector2(.70, .35)
	touch(20, stick, true)
	drag(20, stick + Vector2(controls._radius, 0), Vector2(controls._radius, 0))
	touch(21, look, true)
	touch(22, sprint, true)
	check(not controls.sprint_held and controls._sprint_touch_id == 22,
			"O botão captura o próprio dedo e só alterna ao concluir o toque.")
	touch(23, sprint, false)
	check(not controls.sprint_held and controls._sprint_touch_id == 22, "Outro dedo não conclui o toque de correr.")
	touch(22, sprint, false)
	check(controls.sprint_held and not controls.crouch_held, "Um toque liga corrida rápida sem precisar segurar o botão.")
	check(controls.joystick_touch_id == 20 and controls.look_touch_id == 21 and controls.move_vector.length() > .99,
			"Alternar corrida não interrompe joystick ou câmera.")
	check(not controls.fire_held, "Tocar na corrida não dispara a arma.")
	var before: Vector2 = look_total
	drag(21, look + Vector2(12, -6), Vector2(12, -6))
	check(look_total != before, "Câmera continua respondendo durante corrida rápida.")
	tap(24, crouch)
	check(controls.crouch_held and not controls.sprint_held, "Agachar cancela corrida rápida de maneira exclusiva.")
	tap(25, sprint)
	check(controls.sprint_held and not controls.crouch_held, "Pedir corrida cancela o pedido de agachar.")
	tap(26, sprint)
	check(not controls.sprint_held, "Um segundo toque desliga corrida rápida.")
	touch(27, crouch, true)
	touch(27, crouch, false, true)
	check(not controls.crouch_held and controls._crouch_touch_id == -1, "Cancelar toque não muda a postura.")
	touch(28, sprint, true)
	drag(28, crouch, crouch - sprint)
	touch(28, crouch, false)
	check(not controls.sprint_held and not controls.crouch_held,
			"Arrastar de correr até agachar não muda o dono nem ativa o outro botão.")
	check(controls.joystick_touch_id == 20 and controls.look_touch_id == 21,
			"Cancelar ações mantém os outros dedos ativos.")
	controls.reset_input()


func _test_mouse_and_keyboard() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = controls._sprint_center
	event.pressed = true
	root.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)
	check(controls.sprint_held and not controls.fire_held, "Clique no botão corre sem atirar na área livre.")
	crouch_key(true)
	check(controls.crouch_held and not controls.sprint_held, "Ctrl alterna agachar e desliga corrida.")
	crouch_key(true, true)
	crouch_key(false)
	check(controls.crouch_held, "Repetição automática e liberação de Ctrl não alternam novamente.")
	crouch_key(true)
	crouch_key(false)
	check(not controls.crouch_held, "Ctrl pressionado novamente volta ao pedido de ficar em pé.")
	controls.set_aim_toggle_enabled(true)
	crouch_key(true)
	crouch_key(false)
	check(controls.crouch_held, "Ctrl continua funcionando com a mira alternável ligada.")
	controls.set_aim_toggle_enabled(false)
	controls.reset_input()


func _test_reset_and_exclusion() -> void:
	controls.set_sprinting(true)
	var before: int = sprint_events.size()
	controls.set_sprinting(true)
	check(sprint_events.size() == before, "Aplicar o mesmo pedido não repete sinal por quadro.")
	controls.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not controls.sprint_held and not controls.crouch_held, "Perder foco limpa os pedidos de locomoção.")
	controls.set_crouching(true)
	controls.reset_input()
	check(not controls.sprint_held and not controls.crouch_held,
			"Morte/respawn ou reset deixam os novos controles sem postura presa.")
	controls.set_sprinting(true)
	controls.set_combat_enabled(false)
	check(not controls.sprint_held and not controls.crouch_held, "Desativar o controlador de combate limpa os pedidos.")
	check(sprint_events.has(true) and sprint_events.has(false) and crouch_events.has(true) and crouch_events.has(false),
			"Os dois controles notificam suas mudanças reais de estado.")
