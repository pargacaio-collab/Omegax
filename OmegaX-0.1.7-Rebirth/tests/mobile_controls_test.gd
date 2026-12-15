extends SceneTree
## Executar: godot --headless --path . --script res://tests/mobile_controls_test.gd
## Injeta eventos pela mesma rota usada pelos eventos de toque do sistema.

const ControlsScript = preload("res://scripts/mobile_controls.gd")
const Settings = preload("res://scripts/user_settings.gd")

var _controls
var _failures := 0
var _checks := 0
var _look_total := Vector2.ZERO
var _movement_starts := 0
var _movement_ends := 0
var _one_hand_toggles := 0
var _jump_requests := 0
var _fire_presses := 0
var _fire_releases := 0
var _aim_presses := 0
var _aim_releases := 0
var _camera_requests := 0
var _reload_requests := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _touch(id: int, point: Vector2, pressed: bool, canceled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = point
	event.pressed = pressed
	event.canceled = canceled
	root.push_input(event, true)


func _drag(id: int, point: Vector2, relative: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = id
	event.position = point
	event.relative = relative
	root.push_input(event, true)


func _mouse_button(button: MouseButton, point: Vector2, pressed: bool,
		device: int = 0) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = point
	event.pressed = pressed
	event.device = device
	root.push_input(event, true)


func _run() -> void:
	# Parte sempre dos padrões (outro teste pode ter deixado "aim_mode" em toggle na mesma pasta user://).
	var saved_aim: Variant = Settings.get_value("aim_mode", "hold")
	var saved_run: Variant = Settings.get_value("auto_run_enabled", true)
	Settings.set_value("aim_mode", "hold")
	Settings.set_value("auto_run_enabled", true)
	root.size = Vector2i(1280, 720)
	_controls = ControlsScript.new()
	root.add_child(_controls)
	await process_frame
	_controls.look_dragged.connect(func(delta: Vector2) -> void: _look_total += delta)
	_controls.movement_started.connect(func() -> void: _movement_starts += 1)
	_controls.movement_ended.connect(func() -> void: _movement_ends += 1)
	_controls.one_hand_changed.connect(func(_enabled: bool) -> void: _one_hand_toggles += 1)
	_controls.jump_requested.connect(func() -> void: _jump_requests += 1)
	_controls.fire_pressed.connect(func() -> void: _fire_presses += 1)
	_controls.fire_released.connect(func() -> void: _fire_releases += 1)
	_controls.aim_pressed.connect(func() -> void: _aim_presses += 1)
	_controls.aim_released.connect(func() -> void: _aim_releases += 1)
	_controls.perspective_toggled.connect(func() -> void: _camera_requests += 1)
	_controls.reload_requested.connect(func() -> void: _reload_requests += 1)

	# IDs não consecutivos: o controle não pode presumir dedos 0 e 1.
	_touch(371, _controls._rest_origin, true)
	_check(_controls.is_moving_touch_active(), "Joystick deve capturar um ID arbitrário.")
	_check(_controls.move_vector == Vector2.ZERO, "Joystick deve começar neutro ao tocar.")
	_drag(371, (_controls._rest_origin + Vector2(_controls._radius, 0)), Vector2(90, 0))
	_check(is_equal_approx(_controls.move_vector.length(), 1.0),
			"A borda do joystick deve atingir a intensidade máxima.")
	_touch(9605, Vector2(900, 350), true)
	_drag(9605, Vector2(200, 600), Vector2(17, -8))
	_check(_look_total != Vector2.ZERO, "Câmera deve continuar após cruzar a área do joystick.")
	_check(_controls.joystick_touch_id == 371 and _controls.look_touch_id == 9605,
			"Cruzar as áreas não pode trocar os donos dos dedos.")
	_touch(9605, Vector2(200, 600), false)
	_check(_controls.joystick_touch_id == 371 and _controls.move_vector.length() > 0.9,
			"Soltar a câmera não pode interromper o movimento.")
	_touch(371, (_controls._rest_origin + Vector2(_controls._radius, 0)), false, true)
	_check(_controls.move_vector == Vector2.ZERO and not _controls.is_moving_touch_active(),
			"Cancelar o dedo do joystick deve interromper o movimento.")

	# Ordem inversa de liberação: câmera permanece funcional sem o joystick.
	_touch(880, Vector2(110, 580), true)
	_touch(44, Vector2(950, 300), true)
	_drag(880, Vector2(180, 530), Vector2(70, -50))
	_touch(880, Vector2(180, 530), false)
	_check(_controls.move_vector == Vector2.ZERO and _controls.look_touch_id == 44,
			"Soltar o joystick deve preservar o dedo da câmera.")
	var before_look := _look_total
	_drag(44, Vector2(970, 300), Vector2(20, 0))
	_check(_look_total != before_look, "Câmera deve responder após a liberação do joystick.")
	_touch(44, Vector2(970, 300), false, true)
	before_look = _look_total
	_drag(44, Vector2(980, 300), Vector2(10, 0))
	_check(_controls.look_touch_id == -1 and _look_total == before_look,
			"Cancelar a câmera deve liberar seu ID e ignorar arrastes antigos.")

	# Dedos excedentes não devem roubar entrada nem produzir liberações falsas.
	_touch(501, _controls._rest_origin, true)
	_touch(72, Vector2(200, 600), true)
	_touch(72, Vector2(200, 600), false)
	_check(_controls.joystick_touch_id == 501, "Um dedo excedente não pode liberar o joystick.")
	_drag(501, (_controls._rest_origin + Vector2(5, 0)), Vector2(5, 0))
	_check(_controls.move_vector == Vector2.ZERO, "A zona morta deve filtrar pequenos deslocamentos.")
	_drag(501, (_controls._rest_origin + Vector2(45, 0)), Vector2(40, 0))
	_check(_controls.move_vector.length() > 0.0 and _controls.move_vector.length() < 0.9,
			"Um deslocamento parcial deve manter intensidade analógica de caminhada.")
	_drag(501, Vector2(500, 200), Vector2(355, -400))
	_check(_controls.move_vector.length() <= 1.000001,
			"Arrastar longe na diagonal não pode ultrapassar a velocidade máxima.")
	_check(_controls.move_vector.x > 0.0 and _controls.move_vector.y < 0.0,
			"A diagonal deve preservar as direções horizontal e vertical.")
	_touch(501, Vector2(500, 200), false)

	# Perda de foco e pausa precisam impedir caminhada presa ao retornar ao app.
	_touch(21, _controls._rest_origin, true)
	_drag(21, (_controls._rest_origin + Vector2(_controls._radius, 0)), Vector2(90, 0))
	_touch(889, Vector2(900, 300), true)
	_controls._notification(Control.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(_controls.move_vector == Vector2.ZERO and _controls.look_touch_id == -1
			and _controls.joystick_touch_id == -1, "Perda de foco deve limpar todos os dedos.")
	_touch(31, _controls._rest_origin, true)
	_drag(31, (_controls._rest_origin + Vector2(_controls._radius, 0)), Vector2(90, 0))
	paused = true
	_check(_controls.move_vector == Vector2.ZERO and _controls.joystick_touch_id == -1,
			"Pausar a árvore deve limpar o joystick.")
	_touch(99, _controls._rest_origin, true)
	_check(_controls.joystick_touch_id == -1, "Entrada durante pausa deve ser ignorada.")
	paused = false

	# Um resize real do Control emite resized e recalcula seu layout.
	_touch(908, _controls._rest_origin, true)
	_drag(908, (_controls._rest_origin + Vector2(_controls._radius, 0)), Vector2(90, 0))
	_touch(607, Vector2(900, 300), true)
	var previous_size: Vector2 = _controls.size
	_controls.size = Vector2(1480, 720)
	_check(_controls.size != previous_size, "O cenário de resize deve alterar o tamanho do controle.")
	_check(_controls.move_vector == Vector2.ZERO and _controls.joystick_touch_id == -1
			and _controls.look_touch_id == -1, "Redimensionar deve limpar entradas com coordenadas antigas.")
	_drag(908, Vector2(200, 600), Vector2(10, 0))
	_check(_controls.move_vector == Vector2.ZERO, "Arraste antigo após resize não pode mover o personagem.")
	_controls.size = previous_size

	# O botão só alterna em uma liberação válida e nunca captura a câmera.
	var button_center: Vector2 = _controls._button_rect.get_center()
	_touch(7001, button_center, true)
	_touch(7001, Vector2.ZERO, false)
	_check(not _controls.one_hand_enabled, "Soltar fora do botão não pode alternar o modo de uma mão.")
	_touch(7002, button_center, true)
	_touch(7002, button_center, false, true)
	_check(not _controls.one_hand_enabled and _one_hand_toggles == 0,
			"Cancelar o botão não pode alternar o modo de uma mão.")
	_touch(7003, button_center, true)
	_touch(7003, button_center, false)
	_check(_controls.one_hand_enabled and _one_hand_toggles == 1,
			"Toque válido após cancelamento deve alternar o botão uma única vez.")
	_check(_controls.look_touch_id == -1, "Toque no botão não pode se transformar em câmera.")

	# Pulo tem dono próprio: caminhar, orbitar e pular podem usar três dedos.
	var jump_center: Vector2 = _controls._jump_center
	_touch(8101, _controls._rest_origin, true)
	_drag(8101, (_controls._rest_origin + Vector2(_controls._radius, 0)), Vector2(90, 0))
	_touch(8102, Vector2(900, 300), true)
	_touch(8103, jump_center, true)
	_check(_jump_requests == 1, "Pulo deve disparar na pressão inicial, antes da liberação.")
	_check(_controls.joystick_touch_id == 8101 and _controls.look_touch_id == 8102
			and _controls.jump_touch_id == 8103, "Três dedos devem manter donos independentes.")
	before_look = _look_total
	_drag(8103, _controls._rest_origin, Vector2(-500, 0))
	_check(_look_total == before_look and _controls.move_vector.length() > 0.9,
			"Arrastar o dedo do pulo não pode alterar câmera ou joystick.")
	_touch(8103, jump_center, true)
	_check(_jump_requests == 1, "Pressões duplicadas do mesmo dedo não podem repetir o pulo.")
	_touch(8104, jump_center, true)
	_touch(8104, jump_center, false)
	_check(_jump_requests == 1 and _controls.jump_touch_id == 8103,
			"Dedo excedente no pulo não deve disparar nem liberar o dono atual.")
	_touch(8101, (_controls._rest_origin + Vector2(_controls._radius, 0)), false)
	_check(_controls.jump_touch_id == 8103 and _controls.look_touch_id == 8102,
			"Soltar o joystick não pode liberar o pulo nem a câmera.")
	_touch(8103, _controls._rest_origin, false)
	_check(_controls.jump_touch_id == -1 and _jump_requests == 1,
			"Soltar o pulo fora do botão deve liberar seu dono sem um novo disparo.")
	_drag(8102, Vector2(910, 300), Vector2(10, 0))
	_check(_look_total != before_look, "Câmera deve seguir funcionando após soltar o pulo.")
	_touch(8102, Vector2(910, 300), false)
	_touch(8105, jump_center, true)
	_check(_jump_requests == 2, "Novo toque deve permitir um novo pedido de pulo.")
	_touch(8105, jump_center, false, true)
	_check(_controls.jump_touch_id == -1 and _jump_requests == 2,
			"Cancelar um toque de pulo deve liberar o botão sem repetir o pedido.")
	_touch(8106, jump_center, true, true)
	_check(_controls.jump_touch_id == -1 and _jump_requests == 2,
			"Evento já cancelado não pode iniciar um pulo.")
	# Arrastar a câmera para dentro do círculo não equivale a pressionar pular.
	var outside_jump := jump_center - Vector2(180, 0)
	_touch(8110, outside_jump, true)
	_drag(8110, jump_center, Vector2(180, 0))
	_touch(8110, jump_center, false)
	_check(_jump_requests == 2 and _controls.jump_touch_id == -1,
			"Entrar no botão arrastando um dedo da câmera não pode pular.")
	_touch(8111, jump_center, true)
	_controls._notification(Control.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(_controls.jump_touch_id == -1, "Perder foco deve liberar o dono do pulo.")
	var before_jump_count := _jump_requests
	_touch(8111, jump_center, false)
	_check(_jump_requests == before_jump_count,
			"Liberação atrasada após perder foco não pode disparar outro pulo.")
	_touch(8112, jump_center, true)
	paused = true
	_check(_controls.jump_touch_id == -1, "Pausar deve liberar o botão de pulo.")
	before_jump_count = _jump_requests
	_touch(8113, jump_center, true)
	_check(_jump_requests == before_jump_count and _controls.jump_touch_id == -1,
			"Toque de pulo durante a pausa deve ser ignorado.")
	paused = false
	_touch(8114, jump_center, true)
	_controls.size = Vector2(1480, 720)
	_check(_controls.jump_touch_id == -1, "Resize deve liberar o botão de pulo.")
	_check(_controls._jump_center.x > jump_center.x,
			"Resize deve reposicionar o pulo junto à borda direita.")
	_controls.size = previous_size
	jump_center = _controls._jump_center
	# O círculo visual e sua área clicável devem concordar.
	var outside_circle := jump_center + Vector2(_controls._jump_radius * 0.9,
			_controls._jump_radius * 0.9)
	before_jump_count = _jump_requests
	_touch(8115, outside_circle, true)
	_touch(8115, outside_circle, false)
	_check(_jump_requests == before_jump_count,
			"Um ponto fora do círculo não deve disparar o botão de pulo.")

	# No desktop, os dois botões devem continuar independentes.
	_mouse_button(MOUSE_BUTTON_LEFT, _controls._rest_origin, true)
	_mouse_button(MOUSE_BUTTON_RIGHT, Vector2(900, 300), true)
	_mouse_button(MOUSE_BUTTON_LEFT, _controls._rest_origin, false)
	_check(_controls.joystick_touch_id == -1 and _controls.look_touch_id != -1,
			"Soltar o mouse esquerdo deve preservar a câmera do mouse direito.")
	_mouse_button(MOUSE_BUTTON_RIGHT, Vector2(900, 300), false)
	_mouse_button(MOUSE_BUTTON_LEFT, _controls._rest_origin, true, InputEvent.DEVICE_ID_EMULATION)
	_check(_controls.joystick_touch_id == -1, "Mouse emulado pelo toque deve ser ignorado.")
	_mouse_button(MOUSE_BUTTON_RIGHT, Vector2(900, 300), true)
	before_jump_count = _jump_requests
	_mouse_button(MOUSE_BUTTON_LEFT, jump_center, true)
	_check(_jump_requests == before_jump_count + 1 and _controls.jump_touch_id != -1,
			"Mouse esquerdo deve disparar o pulo ao pressionar o círculo.")
	_check(_controls.look_touch_id != -1 and _controls.joystick_touch_id == -1,
			"Clicar pular deve preservar a câmera do mouse direito.")
	_mouse_button(MOUSE_BUTTON_LEFT, jump_center, false)
	_check(_controls.jump_touch_id == -1 and _jump_requests == before_jump_count + 1,
			"Soltar mouse esquerdo deve liberar pulo sem repetir o pedido.")
	_mouse_button(MOUSE_BUTTON_RIGHT, Vector2(900, 300), false)

	# O controle de tiro só existe nas partidas online; offline preserva a câmera.
	var fire_center: Vector2 = _controls._fire_center
	_touch(9100, fire_center, true)
	_check(not _controls.combat_enabled and not _controls.fire_held and _fire_presses == 0
			and _controls.look_touch_id == 9100,
			"Offline: a futura área de tiro deve continuar disponível para a câmera.")
	_touch(9100, fire_center, false)
	_controls.set_combat_enabled(true)
	_check(_controls.combat_enabled and not _controls.fire_held,
			"Ativar combate deve disponibilizar o tiro sem iniciar um disparo.")
	_check(absf(fire_center.distance_to(jump_center) - 175.0) < 0.1,
			"Os botões de tiro e pulo devem ter espaço para dois dedos distintos.")

	# Quatro dedos: mover, mirar, pular e atirar não compartilham dono.
	_touch(9201, _controls._rest_origin, true)
	_drag(9201, (_controls._rest_origin + Vector2(_controls._radius, 0)), Vector2(90, 0))
	_touch(9202, Vector2(900, 300), true)
	_touch(9203, jump_center, true)
	_touch(9204, fire_center, true)
	_check(_controls.joystick_touch_id == 9201 and _controls.look_touch_id == 9202
			and _controls.jump_touch_id == 9203 and _controls.fire_touch_id == 9204,
			"Quatro dedos devem controlar movimento, câmera, pulo e tiro separadamente.")
	_check(_controls.fire_held and _fire_presses == 1 and _fire_releases == 0,
			"Segurar tiro deve emitir uma pressão e expor estado contínuo para a cadência.")
	_touch(9204, fire_center, true)
	_touch(9205, fire_center, true)
	_touch(9205, fire_center, false)
	_check(_fire_presses == 1 and _controls.fire_touch_id == 9204 and _controls.fire_held,
			"Pressão repetida e dedo excedente não podem repetir tiro nem liberar seu dono.")
	before_look = _look_total
	_drag(9204, _controls._rest_origin, Vector2(-100, 80))
	_check(_look_total - before_look == Vector2(-100, 80) and _controls.move_vector.length() > 0.9
			and _controls.fire_touch_id == 9204,
			"Arrastar o dedo do tiro ajusta a câmera sem trocar seu dono pelo joystick.")
	before_look = _look_total
	_drag(9202, fire_center, Vector2(10, 5))
	_check(_look_total != before_look and _controls.fire_touch_id == 9204,
			"Câmera arrastada sobre atirar deve continuar mirando sem iniciar novo tiro.")
	_touch(9203, jump_center, false, true)
	_check(_controls.jump_touch_id == -1 and _controls.fire_held
			and _controls.look_touch_id == 9202 and _controls.joystick_touch_id == 9201,
			"Cancelar pulo não deve liberar os outros três controles.")
	_touch(9204, _controls._rest_origin, false, true)
	_check(not _controls.fire_held and _controls.fire_touch_id == -1 and _fire_releases == 1
			and _controls.joystick_touch_id == 9201 and _controls.look_touch_id == 9202,
			"Cancelar tiro fora do botão deve liberar só seu dono uma vez.")
	_drag(9204, fire_center, Vector2(20, 0))
	_touch(9204, fire_center, false)
	_check(_fire_presses == 1 and _fire_releases == 1,
			"Eventos atrasados do dedo cancelado não podem disparar ou liberar novamente.")
	_touch(9201, (_controls._rest_origin + Vector2(_controls._radius, 0)), false)
	_touch(9202, fire_center, false)

	# Cancelamento, perda de foco, pausa e resize não deixam tiro preso.
	_touch(9301, fire_center, true, true)
	_check(not _controls.fire_held and _fire_presses == 1,
			"Um toque já cancelado não pode iniciar tiro.")
	_touch(9302, fire_center, true)
	_controls._notification(Control.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(not _controls.fire_held and _controls.fire_touch_id == -1 and _fire_releases == 2,
			"Perder foco deve encerrar o tiro sustentado.")
	_touch(9302, fire_center, false)
	_check(_fire_releases == 2, "Liberação após perder foco não pode repetir sinal de tiro encerrado.")
	_touch(9303, fire_center, true)
	paused = true
	_check(not _controls.fire_held and _controls.fire_touch_id == -1 and _fire_releases == 3,
			"Pausar deve liberar o tiro sustentado.")
	var before_fire_count := _fire_presses
	_touch(9304, fire_center, true)
	_check(not _controls.fire_held and _fire_presses == before_fire_count,
			"Entrada de tiro durante a pausa deve ser ignorada.")
	paused = false
	_touch(9305, fire_center, true)
	_controls.size = Vector2(1480, 720)
	_check(not _controls.fire_held and _controls.fire_touch_id == -1 and _fire_releases == 4,
			"Resize deve liberar tiro antes de recalcular o botão.")
	_check(_controls._fire_center.x > fire_center.x,
			"Resize deve manter o botão de tiro junto à borda direita.")
	_controls.size = previous_size
	fire_center = _controls._fire_center
	_touch(9306, fire_center, true)
	_controls.set_combat_enabled(false)
	_check(not _controls.fire_held and _controls.fire_touch_id == -1 and _fire_releases == 5,
			"Desativar combate ao sair da sala deve liberar tiro e esconder seu controle.")
	_controls.set_combat_enabled(true)

	# HUD online não controla câmera nem tiro; clique de desktop livre pode atirar.
	_touch(9401, Vector2(220, 100), true)
	_check(_controls.look_touch_id == -1 and not _controls.fire_held,
			"O painel online no canto superior esquerdo não pode capturar câmera ou tiro.")
	_touch(9401, Vector2(220, 100), false)
	_mouse_button(MOUSE_BUTTON_LEFT, Vector2(220, 100), true)
	_mouse_button(MOUSE_BUTTON_RIGHT, Vector2(220, 100), true)
	_check(not _controls.fire_held and _controls.look_touch_id == -1,
			"Cliques nos botões do HUD não podem atirar nem iniciar órbita.")
	_mouse_button(MOUSE_BUTTON_LEFT, Vector2(220, 100), false)
	_mouse_button(MOUSE_BUTTON_RIGHT, Vector2(220, 100), false)
	_mouse_button(MOUSE_BUTTON_RIGHT, Vector2(900, 300), true)
	_mouse_button(MOUSE_BUTTON_LEFT, Vector2(900, 300), true)
	_check(_controls.fire_held and _controls.fire_touch_id == ControlsScript.MOUSE_FIRE
			and _controls.look_touch_id == ControlsScript.MOUSE_LOOK,
			"Mouse esquerdo deve atirar na área livre enquanto o direito mantém câmera própria.")
	before_fire_count = _fire_presses
	_mouse_button(MOUSE_BUTTON_LEFT, Vector2(900, 300), true)
	_check(_fire_presses == before_fire_count,
			"Pressão duplicada do mouse esquerdo não pode repetir o sinal de início do tiro.")
	_mouse_button(MOUSE_BUTTON_LEFT, Vector2(100, 100), false)
	_check(not _controls.fire_held and _controls.look_touch_id == ControlsScript.MOUSE_LOOK,
			"Soltar tiro fora da área original deve preservar câmera do mouse direito.")
	_mouse_button(MOUSE_BUTTON_RIGHT, Vector2(900, 300), false)
	_mouse_button(MOUSE_BUTTON_LEFT, fire_center, true)
	_check(_controls.fire_held and _controls.joystick_touch_id == -1,
			"Clicar no círculo de tiro deve disparar sem capturar joystick.")
	_mouse_button(MOUSE_BUTTON_LEFT, fire_center, false)
	before_fire_count = _fire_presses
	_mouse_button(MOUSE_BUTTON_LEFT, _controls._rest_origin, true)
	_mouse_button(MOUSE_BUTTON_LEFT, fire_center, true)
	_check(_controls.joystick_touch_id == ControlsScript.MOUSE_TOUCH
			and not _controls.fire_held and _fire_presses == before_fire_count,
			"Mouse já capturado pelo joystick não pode virar tiro ao cruzar sua área.")
	_mouse_button(MOUSE_BUTTON_LEFT, fire_center, false)
	_mouse_button(MOUSE_BUTTON_LEFT, button_center, true)
	_check(not _controls.fire_held, "Alternar uma mão com mouse não pode iniciar tiro.")
	_mouse_button(MOUSE_BUTTON_LEFT, button_center, false)
	_mouse_button(MOUSE_BUTTON_LEFT, jump_center, true)
	_check(not _controls.fire_held and _controls.jump_touch_id == ControlsScript.MOUSE_TOUCH,
			"Pulo com mouse deve continuar separado do tiro.")
	_mouse_button(MOUSE_BUTTON_LEFT, jump_center, false)
	_mouse_button(MOUSE_BUTTON_LEFT, fire_center, true, InputEvent.DEVICE_ID_EMULATION)
	_check(not _controls.fire_held, "Mouse emulado pelo toque não pode gerar tiro duplicado.")

	# 0.0.4: cinco dedos independentes permitem caminhar, olhar, mirar, atirar e pular.
	var aim_center: Vector2 = _controls._aim_center
	var reload_center: Vector2 = _controls._reload_center
	var camera_center: Vector2 = _controls._camera_rect.get_center()
	_check(not _controls._camera_rect.intersects(ControlsScript.ONLINE_HUD_RECT)
			and not _controls._camera_rect.intersects(_controls._button_rect),
			"Troca de visão não pode cobrir vida, sala ou botão de uma mão.")
	_check(aim_center.distance_to(fire_center) > _controls._aim_radius + _controls._fire_radius
			and reload_center.distance_to(jump_center) > _controls._reload_radius + _controls._jump_radius,
			"Mira/tiro e recarga/pulo precisam de áreas de toque separadas.")
	var before_aim_count := _aim_presses
	var before_aim_release := _aim_releases
	_touch(9501, _controls._rest_origin, true)
	_drag(9501, (_controls._rest_origin + Vector2(_controls._radius, 0)), Vector2(90, 0))
	_touch(9502, Vector2(900, 300), true)
	_touch(9503, aim_center, true)
	_touch(9504, fire_center, true)
	_touch(9505, jump_center, true)
	_check(_controls.joystick_touch_id == 9501 and _controls.look_touch_id == 9502
			and _controls.aim_touch_id == 9503 and _controls.fire_touch_id == 9504
			and _controls.jump_touch_id == 9505 and _controls.aim_held and _controls.fire_held,
			"Cinco dedos devem manter donos distintos para movimento, câmera, mira, tiro e pulo.")
	_touch(9503, aim_center, true)
	_touch(9506, aim_center, true)
	_touch(9506, aim_center, false)
	_check(_aim_presses == before_aim_count + 1 and _controls.aim_touch_id == 9503,
			"Duplicatas e dedo excedente sobre Mira não podem repetir a pressão ou roubar a mira.")
	before_look = _look_total
	_drag(9503, fire_center, Vector2(135, 0))
	_check(_look_total - before_look == Vector2(135, 0) and _controls.aim_touch_id == 9503 and _controls.fire_touch_id == 9504,
			"Arrastar a mira sobre tiro gira a câmera sem alterar os donos dos dedos.")
	before_look = _look_total
	_drag(9502, aim_center, Vector2(9, 5))
	_check(_look_total != before_look and _aim_presses == before_aim_count + 1,
			"Dedo da câmera pode cruzar a Mira sem ativá-la novamente.")
	_touch(9503, fire_center, false, true)
	_check(not _controls.aim_held and _controls.aim_touch_id == -1
			and _aim_releases == before_aim_release + 1 and _controls.fire_held
			and _controls.look_touch_id == 9502 and _controls.joystick_touch_id == 9501,
			"Cancelar Mira fora do botão deve liberar uma vez e preservar os outros quatro dedos.")
	_touch(9503, aim_center, false)
	_drag(9503, aim_center, Vector2.ONE)
	_check(_aim_releases == before_aim_release + 1,
			"Eventos atrasados de Mira cancelada não podem repetir a liberação.")
	_touch(9501, (_controls._rest_origin + Vector2(_controls._radius, 0)), false)
	_touch(9502, aim_center, false)
	_touch(9504, fire_center, false)
	_touch(9505, jump_center, false)

	# Ações de pressão única não viram câmera nem outra ação ao arrastar.
	_touch(9601, camera_center, true)
	_touch(9601, camera_center, true)
	_touch(9602, camera_center, true)
	_check(_camera_requests == 1 and not _controls.fire_held and _controls.look_touch_id == -1,
			"Botão de visão deve emitir uma única ação na pressão, mesmo com eventos repetidos.")
	before_look = _look_total
	_drag(9601, aim_center, Vector2(20, 15))
	_touch(9602, camera_center, false)
	_touch(9601, aim_center, false, true)
	_check(_camera_requests == 1 and _look_total == before_look and not _controls.aim_held,
			"Arrastar/cancelar visão não pode iniciar mira nem órbita.")
	_controls.set_first_person_display(true)
	_check(_controls.first_person_display and _camera_requests == 1,
			"Atualizar o rótulo da visão não pode solicitar outra troca de câmera.")
	_controls.set_first_person_display(false)
	_touch(9603, reload_center, true)
	_touch(9603, reload_center, true)
	_touch(9604, reload_center, true)
	_check(_reload_requests == 1 and not _controls.fire_held and _controls.look_touch_id == -1,
			"Recarga deve emitir uma vez ao pressionar, sem atirar ou capturar câmera.")
	_drag(9603, fire_center, Vector2(135, -175))
	_touch(9604, reload_center, false)
	_touch(9603, fire_center, false)
	_check(_reload_requests == 1 and not _controls.fire_held,
			"Recarga não deve transferir seu dedo para tiro ao cruzar o botão.")
	_touch(9605, Vector2(900, 300), true)
	_drag(9605, reload_center, Vector2(20, 10))
	_touch(9605, reload_center, false)
	_check(_reload_requests == 1, "Entrar na área de recarga com outro dono não pode recarregar.")

	# Mira não pode ficar presa em nenhuma forma de interrupção de gameplay.
	for notification in [Control.NOTIFICATION_APPLICATION_FOCUS_OUT,
			Control.NOTIFICATION_WM_WINDOW_FOCUS_OUT, Control.NOTIFICATION_APPLICATION_PAUSED]:
		before_aim_release = _aim_releases
		_touch(9700, aim_center, true)
		_controls._notification(notification)
		_touch(9700, aim_center, false)
		_check(not _controls.aim_held and _controls.aim_touch_id == -1
				and _aim_releases == before_aim_release + 1,
				"Perder foco ou suspender o aplicativo deve encerrar Mira exatamente uma vez.")
	_touch(9701, aim_center, true)
	paused = true
	_check(not _controls.aim_held and _controls.aim_touch_id == -1,
			"Pausa deve liberar o dono da Mira.")
	paused = false
	_touch(9702, aim_center, true)
	_controls.reset_input()
	_check(not _controls.aim_held and _controls.aim_touch_id == -1,
			"Reset após morte ou saída da partida deve encerrar a Mira.")
	_touch(9703, aim_center, true)
	_controls.size = Vector2(1480, 720)
	_check(not _controls.aim_held and _controls.aim_touch_id == -1,
			"Redimensionar deve liberar Mira antes de reposicionar seus botões.")
	_controls.size = previous_size
	aim_center = _controls._aim_center
	_touch(9704, aim_center, true)
	_controls.set_combat_enabled(false)
	_check(not _controls.aim_held and _controls.aim_touch_id == -1,
			"Desativar combate deve liberar a Mira.")
	before_aim_count = _aim_presses
	for point in [aim_center, reload_center, camera_center]:
		_touch(9705, point, true)
		_check(_controls.look_touch_id == 9705 and not _controls.aim_held
				and _aim_presses == before_aim_count and _reload_requests == 1 and _camera_requests == 1,
				"Sem combate as áreas ocultas de Mira, recarga e visão devem voltar a controlar a câmera.")
		_touch(9705, point, false)
	_controls.set_combat_enabled(true)

	# Mouse: direito segura ADS e arrasta visão, esquerdo usa botões sem disparar.
	before_aim_count = _aim_presses
	_mouse_button(MOUSE_BUTTON_RIGHT, Vector2(900, 300), true)
	_mouse_button(MOUSE_BUTTON_RIGHT, Vector2(900, 300), true)
	_check(_controls.aim_held and _controls.aim_touch_id == ControlsScript.MOUSE_LOOK
			and _controls.look_touch_id == ControlsScript.MOUSE_LOOK and _aim_presses == before_aim_count + 1,
			"Mouse direito deve segurar Mira e câmera com uma única pressão.")
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(920, 310)
	motion.relative = Vector2(20, 10)
	motion.button_mask = MOUSE_BUTTON_MASK_RIGHT
	before_look = _look_total
	root.push_input(motion, true)
	_check(_look_total != before_look and _controls.aim_held,
			"Arrastar mouse direito deve orbitar durante a Mira.")
	_mouse_button(MOUSE_BUTTON_RIGHT, Vector2(10, 10), false)
	_check(not _controls.aim_held and _controls.look_touch_id == -1,
			"Soltar mouse direito fora da área inicial deve encerrar Mira e órbita.")
	_mouse_button(MOUSE_BUTTON_LEFT, aim_center, true)
	_check(_controls.aim_held and not _controls.fire_held,
			"Clicar no botão Mira deve mirar sem disparar.")
	_mouse_button(MOUSE_BUTTON_LEFT, fire_center, false)
	_mouse_button(MOUSE_BUTTON_LEFT, reload_center, true)
	_mouse_button(MOUSE_BUTTON_LEFT, reload_center, false)
	_mouse_button(MOUSE_BUTTON_LEFT, camera_center, true)
	_mouse_button(MOUSE_BUTTON_LEFT, camera_center, false)
	_check(_reload_requests == 2 and _camera_requests == 2 and not _controls.fire_held,
			"Botões Recarga e Visão precisam funcionar com mouse sem tiro incidental.")
	for point in [aim_center, reload_center, camera_center, Vector2(200, 100), button_center, jump_center]:
		_mouse_button(MOUSE_BUTTON_RIGHT, point, true)
		_check(not _controls.aim_held and _controls.look_touch_id == -1,
				"Mouse direito sobre controles ou HUD não pode iniciar Mira ou órbita.")
		_mouse_button(MOUSE_BUTTON_RIGHT, point, false)
	_mouse_button(MOUSE_BUTTON_RIGHT, Vector2(900, 300), true, InputEvent.DEVICE_ID_EMULATION)
	_check(not _controls.aim_held, "Mouse emulado por toque não pode duplicar Mira.")
	_check(_aim_presses == _aim_releases,
			"Toda pressão de Mira precisa ter exatamente uma liberação, incluindo interrupções.")
	_check(_fire_presses == _fire_releases,
			"Toda pressão de tiro deve ter uma única liberação, inclusive cancelamentos e resets.")
	_check(_movement_starts == _movement_ends,
			"Cada captura do joystick deve emitir uma única liberação, inclusive nos resets.")

	_controls.queue_free()
	await process_frame
	Settings.set_value("aim_mode", saved_aim)
	Settings.set_value("auto_run_enabled", saved_run)
	if _failures == 0:
		print("Controles móveis: ", _checks, " verificações aprovadas.")
	else:
		push_error("Controles móveis: %d falhas em %d verificações." % [_failures, _checks])
	quit(0 if _failures == 0 else 1)
