extends SceneTree
## Regressão do conflito entre canvas, painel de opções e itens ocultos do HUD.
## Os gestos entram no viewport, com a mesma emulação desativada do Android.

const HUDScript = preload("res://scripts/game_hud.gd")
const ControlsScript = preload("res://scripts/mobile_controls.gd")
const LayoutScript = preload("res://scripts/hud_layout.gd")
var _hud: GameHUD
var _controls: MobileControls
var _checks := 0
var _failures := 0
var _shots := 0
var _jumps := 0
var _finger := 400
var _old_config := PackedByteArray()
var _had_config := false


func _initialize() -> void:
	call_deferred("_run")


func _check(value: bool, message: String) -> void:
	_checks += 1
	if not value:
		_failures += 1
		push_error(message)


func _frames() -> void:
	await process_frame
	await process_frame


func _touch(id: int, point: Vector2, pressed: bool, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = point
	event.pressed = pressed
	event.canceled = canceled
	root.push_input(event, true)


func _drag(id: int, point: Vector2, previous: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = id
	event.position = point
	event.relative = point - previous
	root.push_input(event, true)


func _tap(point: Vector2) -> void:
	_finger += 1
	_touch(_finger, point, true)
	_touch(_finger, point, false)
	await _frames()


func _swipe(start: Vector2, finish: Vector2) -> void:
	_finger += 1
	_touch(_finger, start, true)
	var previous := start
	for index in range(1, 7):
		var point := start.lerp(finish, float(index) / 6.0)
		_drag(_finger, point, previous)
		previous = point
	_touch(_finger, finish, false)
	await _frames()


func _mouse_button(point: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.position = point
	event.global_position = point
	event.pressed = pressed
	root.push_input(event, true)


func _mouse_motion(point: Vector2, previous: Vector2, held := true) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.relative = point - previous
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(event, true)


func _mouse_click(point: Vector2) -> void:
	_mouse_motion(point, point, false)
	_mouse_button(point, true)
	_mouse_button(point, false)
	await _frames()


func _mouse_swipe(start: Vector2, finish: Vector2) -> void:
	_mouse_motion(start, start, false)
	_mouse_button(start, true)
	var previous := start
	for index in range(1, 7):
		var point := start.lerp(finish, float(index) / 6.0)
		_mouse_motion(point, previous)
		previous = point
	_mouse_button(finish, false)
	await _frames()


func _button(node: Node, fragment: String) -> BaseButton:
	for candidate in node.find_children("*", "BaseButton", true, false):
		if fragment.to_lower() in str(candidate.get("text")).to_lower() and candidate.is_visible_in_tree():
			return candidate
	return null


func _snapshot() -> Dictionary:
	var states := {}
	for id in _hud.hud_layout.get_ids():
		states[id] = _hud.hud_layout.get_state(id).duplicate(true)
	return states


func _others_unchanged(before: Dictionary, moved: String) -> bool:
	for id in before:
		if id != moved and before[id] != _hud.hud_layout.get_state(id):
			return false
	return true


func _quick_visible(editor: Control) -> CheckBox:
	var button := _button(editor, "Mostrar item")
	return button as CheckBox


func _toggle_quick(editor: Control, mouse := false) -> bool:
	var checkbox := _quick_visible(editor)
	if not is_instance_valid(checkbox):
		_check(false, "O item selecionado tem uma opção de mostrar imediatamente, fora da lista.")
		return false
	if mouse:
		await _mouse_click(checkbox.get_global_rect().get_center())
	else:
		await _tap(checkbox.get_global_rect().get_center())
	return true


func _run() -> void:
	_had_config = FileAccess.file_exists(LayoutScript.PATH)
	if _had_config:
		_old_config = FileAccess.get_file_as_bytes(LayoutScript.PATH)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LayoutScript.PATH))
	Input.emulate_mouse_from_touch = false
	Input.emulate_touch_from_mouse = false
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	await _frames()
	_controls = ControlsScript.new()
	root.add_child(_controls)
	_controls.set_combat_enabled(true)
	_controls.fire_pressed.connect(func(): _shots += 1)
	_controls.jump_requested.connect(func(): _jumps += 1)
	_hud = HUDScript.new()
	root.add_child(_hud)
	await _frames()
	var registry: HudLayout = _hud.hud_layout
	await _tap(_hud._settings_rect.get_center())
	_check(is_instance_valid(_hud._editor), "Um toque no atalho abre o editor sem emulação de mouse.")
	if not is_instance_valid(_hud._editor):
		_hud.open_hud_editor()
		await _frames()
	var editor: Control = _hud._editor
	_check(paused and _controls.input_blocked, "Editar bloqueia as ações da partida.")
	_check(not editor._panel.visible, "O editor abre com o painel fechado para liberar o arraste dos botões.")
	_check(is_instance_valid(_quick_visible(editor)), "Mostrar o item selecionado fica acessível sem abrir o painel.")

	# O joystick padrão ficava debaixo do painel e o gesto era desviado para opções.
	# Selecionar dano antes reproduz também a captura indevida pela caixa de tela cheia.
	editor.select_element("damage")
	var start: Vector2 = registry.get_rect("joystick", _hud.size).get_center()
	var finish := start + Vector2(93, -36)
	var before := _snapshot()
	await _swipe(start, finish)
	_check(editor.selected == "joystick", "Tocar o joystick seleciona-o mesmo após selecionar o efeito de dano.")
	_check(registry.get_rect("joystick", _hud.size).get_center().distance_to(finish) < 1,
			"O joystick pode ser arrastado em sua posição original sem mexer no painel.")
	_check(_controls._rest_origin.distance_to(finish) < 1, "A hitbox real acompanha o joystick arrastado.")
	_check(_others_unchanged(before, "joystick"), "Arrastar um botão preserva todos os outros ajustes do HUD.")
	_check(editor._drag_id == -99, "Soltar o dedo libera a captura do canvas.")

	# Entre caixas sobrepostas vence o menor alvo, em vez do item gigante selecionado.
	editor.select_element("damage")
	await _tap(registry.get_rect("crosshair", _hud.size).get_center())
	_check(editor.selected == "crosshair", "O retículo pequeno continua selecionável dentro de dano e confirmação de acerto.")

	# Paridade com mouse: usa eventos reais do viewport, sem chamar métodos de arraste.
	editor.select_element("damage")
	start = registry.get_rect("fire", _hud.size).get_center()
	finish = start + Vector2(-64, -26)
	before = _snapshot()
	await _mouse_swipe(start, finish)
	_check(editor.selected == "fire", "O mouse também seleciona o menor botão sob o cursor.")
	_check(registry.get_rect("fire", _hud.size).get_center().distance_to(finish) < 1,
			"O mouse move o botão pelo mesmo canvas do toque.")
	_check(_others_unchanged(before, "fire"), "O arraste com mouse preserva as outras opções.")

	# A barra de edição não deve roubar um dedo cujo arraste começou no canvas.
	var previous_joystick: Vector2 = registry.get_state("joystick").center
	start = registry.get_rect("joystick", _hud.size).get_center()
	finish = editor._toolbar.get_global_rect().get_center()
	await _swipe(start, finish)
	_check(editor.selected == "joystick" and registry.get_rect("joystick", _hud.size).get_center().distance_to(finish) < 1,
			"Um arraste iniciado no canvas atravessa a barra sem acionar os seus controles.")
	_check(not editor._panel.visible and editor._drag_id == -99,
			"Cruzar a barra não abre opções e libera a captura ao soltar.")
	registry.update("joystick", {"center": previous_joystick})
	var move_bar := _button(editor, "mover barra")
	_check(is_instance_valid(move_bar), "A barra possui uma ação para liberar elementos posicionados atrás dela.")
	if is_instance_valid(move_bar):
		var previous_bar_position: Vector2 = editor._toolbar.position
		before = _snapshot()
		await _tap(move_bar.get_global_rect().get_center())
		_check(editor._toolbar.position.distance_to(previous_bar_position) > 50,
				"Mover barra desloca a própria barra com um toque real.")
		_check(_others_unchanged(before, ""), "Mover a barra preserva as posições de todos os elementos do jogo.")
		await _tap(move_bar.get_global_rect().get_center())

	# Outro dedo não pode trocar o item nem abrir opções durante um arraste ativo.
	_finger += 3
	var owner := _finger
	start = registry.get_rect("joystick", _hud.size).get_center()
	finish = start + Vector2(34, -16)
	before = _snapshot()
	_touch(owner, start, true)
	var other_point: Vector2 = registry.get_rect("fire", _hud.size).get_center()
	_touch(owner + 1, other_point, true)
	_touch(owner + 1, other_point, false)
	var options_point: Vector2 = editor._options_button.get_global_rect().get_center()
	_touch(owner + 2, options_point, true)
	_touch(owner + 2, options_point, false)
	_check(editor.selected == "joystick" and editor._drag_id == owner and not editor._panel.visible,
			"Um segundo dedo não troca o item nem aciona opções durante o arraste.")
	_drag(owner, finish, start)
	_touch(owner, finish, false)
	await _frames()
	_check(registry.get_rect("joystick", _hud.size).get_center().distance_to(finish) < 1
			and _others_unchanged(before, "joystick"),
			"O dedo original termina o mesmo arraste sem alterar outro item.")

	# O fantasma vermelho deve aceitar toque e expor a ação de mostrar imediatamente.
	registry.update("look_hint", {"visible": false, "opacity": 0.0})
	editor.select_element("damage")
	await _tap(registry.get_rect("look_hint", _hud.size).get_center())
	_check(editor.selected == "look_hint", "Um item oculto em vermelho pode ser selecionado diretamente no canvas.")
	if editor.selected == "look_hint" and await _toggle_quick(editor):
		_check(registry.is_visible("look_hint") and registry.get_opacity("look_hint") > 0.01,
				"Mostrar o fantasma restaura também a opacidade necessária para ele aparecer.")
		_check(_controls._element_visible("look_hint"), "A dica de câmera passa a ser desenhada no HUD real.")
	_check(not editor._panel.visible, "Mostrar um item não abre o painel sobre os botões.")

	# Elementos no topo podem ser selecionados pela lista; a ação rápida segue acessível.
	registry.update("one_hand", {"visible": false, "opacity": 0.0})
	editor.select_element("one_hand")
	if await _toggle_quick(editor, true):
		_check(registry.is_visible("one_hand") and registry.get_opacity("one_hand") > 0.01,
				"A opção rápida com mouse também recupera o botão oculto de uma mão.")
		_check(_controls._element_visible("one_hand"), "O botão de uma mão pode ficar visível durante a partida.")

	# Informações antes invisíveis por modo ou transparência são recuperadas pela mesma ação.
	for id in ["health", "ammo", "zombies", "room"]:
		registry.update(id, {"visible": false, "opacity": 0.0})
	registry.set_option("ammo_mode", 0)
	registry.set_option("zombie_mode", 0)
	registry.set_option("room_mode", 0)
	registry.set_option("show_empty_zombies", 0)
	for id in ["health", "ammo", "zombies", "room"]:
		editor.select_element(id)
		if await _toggle_quick(editor):
			_check(registry.is_visible(id) and registry.get_opacity(id) > 0.01,
					"Mostrar item selecionado recupera visibilidade e opacidade de %s." % id)
	_check(_hud._health_panel.visible and _hud._ammo_panel.visible
			and _hud._zombie_panel.visible and not _hud._room_panel.visible,
			"Vida, munição e zumbis podem ser recuperados; a contagem de jogadores continua oculta no solo.")
	_check(registry.get_option("ammo_mode") > 0 and registry.get_option("zombie_mode") > 0
			and registry.get_option("room_mode") == 2 and registry.get_option("show_empty_zombies") == 1,
			"Mostrar informações também ativa seus modos antes ocultos.")

	# Visibilidade de avisos contextuais permite eventos reais; não inventa morte ou acerto.
	for id in ["respawn", "hit_marker"]:
		registry.update(id, {"visible": false, "opacity": 0.0})
		editor.select_element(id)
		if await _toggle_quick(editor):
			_check(registry.is_visible(id), "O aviso contextual %s pode ser habilitado." % id)
	_check(not _hud._respawn_label.visible and not _hud._hit_marker.visible,
			"Habilitar avisos não cria morte ou acerto falsos na partida.")

	# Opções só bloqueiam aquela área depois de o jogador abri-las explicitamente.
	var options := _button(editor, "opções")
	_check(is_instance_valid(options), "Há um botão explícito para abrir as opções avançadas.")
	if is_instance_valid(options):
		await _tap(options.get_global_rect().get_center())
		_check(editor._panel.visible, "Um toque em Opções abre o painel de ajustes.")
		var scroll: ScrollContainer = editor._scroll
		var scroll_before := scroll.scroll_vertical
		var clip := scroll.get_global_rect().grow(-12)
		start = Vector2(clip.get_center().x, lerpf(clip.position.y, clip.end.y, 0.78))
		finish = Vector2(start.x, lerpf(clip.position.y, clip.end.y, 0.22))
		before = _snapshot()
		await _swipe(start, finish)
		_check(scroll.scroll_vertical > scroll_before, "Arrastar para cima desce a lista das opções abertas.")
		_check(_others_unchanged(before, ""), "Rolar opções preserva os ajustes de todos os elementos.")
		var move: BaseButton = editor._options_button
		_check(is_instance_valid(move) and move.is_visible_in_tree(), "Voltar ao canvas fica acessível fora da lista rolável.")
		if is_instance_valid(move):
			await _tap(move.get_global_rect().get_center())
			_check(not editor._panel.visible, "Mover botões recolhe as opções e libera a tela.")
	_check(_shots == 0 and _jumps == 0 and not _controls.fire_held,
			"Editar, rolar e mostrar informações não acionam tiro nem pulo.")

	var save := _button(editor, "salvar")
	_check(is_instance_valid(save), "Salvar fica disponível sem precisar alcançar o final da lista.")
	if is_instance_valid(save):
		await _tap(save.get_global_rect().get_center())
	_check(not is_instance_valid(_hud._editor) and not paused and not _controls.input_blocked,
			"Salvar fecha o editor e devolve o controle da partida.")
	if is_instance_valid(_hud._editor):
		_hud.close_active_overlay()
		await _frames()
	var loaded := LayoutScript.new()
	_check(loaded.is_customized("look_hint") and loaded.is_customized("one_hand")
			and loaded.is_visible("look_hint") and loaded.is_visible("one_hand")
			and loaded.get_opacity("look_hint") > 0.01 and loaded.get_opacity("one_hand") > 0.01,
			"Os itens antes vermelhos continuam habilitados depois de salvar.")
	_hud.set_health(0, false, 3)
	_check(_hud._respawn_label.visible, "O aviso de renascimento habilitado aparece quando há uma morte real.")
	_hud.set_health(100, true)
	_hud.set_hit_feedback()
	_check(_hud._hit_marker.visible, "O indicador habilitado aparece quando há um acerto real.")

	# Tela curta em paisagem: o painel continua fechado ao abrir o editor novamente.
	root.size = Vector2i(960, 540)
	root.content_scale_size = root.size
	await _frames()
	_hud.open_hud_editor()
	await _frames()
	editor = _hud._editor
	_check(not editor._panel.visible and is_instance_valid(_quick_visible(editor)),
			"Na tela menor o canvas abre livre e Mostrar item selecionado segue acessível.")
	editor.select_element("damage")
	# Os gestos anteriores personalizaram o joystick sobre o sprint do novo
	# layout. Toque numa parte exposta; o seletor continua priorizando alvos
	# menores na sobreposição, e o arraste preserva o deslocamento do dedo.
	var small_stick: Rect2 = registry.get_rect("joystick", _hud.size)
	start = small_stick.position + small_stick.size * Vector2(0.2, 0.5)
	if editor._toolbar.get_global_rect().has_point(start):
		await _tap(_button(editor, "mover barra").get_global_rect().get_center())
	_check(not editor._toolbar.get_global_rect().has_point(start), "Mover barra libera o trecho exposto do joystick também na tela menor.")
	finish = start + Vector2(45, -24)
	await _swipe(start, finish)
	_check(editor.selected == "joystick" and registry.get_rect("joystick", _hud.size).get_center().distance_to(small_stick.get_center() + Vector2(45, -24)) < 1,
			"O arraste direto também funciona com as coordenadas reais do viewport menor.")
	_hud.close_active_overlay()
	await _frames()
	_hud.queue_free()
	_controls.queue_free()
	await _frames()
	if _had_config:
		var restore := FileAccess.open(LayoutScript.PATH, FileAccess.WRITE)
		restore.store_buffer(_old_config)
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LayoutScript.PATH))
	print("HUD drag and visibility: ", _checks - _failures, "/", _checks, " verificações aprovadas.")
	quit(1 if _failures > 0 else 0)
