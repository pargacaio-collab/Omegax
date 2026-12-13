extends SceneTree
## Regressão Android: todos os cliques e arrastes entram como ScreenTouch/ScreenDrag.
## A emulação global de mouse permanece desligada, como na configuração do jogo.

const HUDScript = preload("res://scripts/game_hud.gd")
const ControlsScript = preload("res://scripts/mobile_controls.gd")
const LayoutScript = preload("res://scripts/hud_layout.gd")
var _hud: GameHUD
var _controls: MobileControls
var _checks := 0
var _failures := 0
var _shots := 0
var _jumps := 0
var _next_finger := 100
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
	_next_finger += 1
	_touch(_next_finger, point, true)
	_touch(_next_finger, point, false)
	await _frames()


func _swipe(start: Vector2, finish: Vector2) -> void:
	_next_finger += 1
	_touch(_next_finger, start, true)
	var previous := start
	for index in range(1, 7):
		var point := start.lerp(finish, float(index) / 6.0)
		_drag(_next_finger, point, previous)
		previous = point
	_touch(_next_finger, finish, false)
	await _frames()


func _find_button(node: Node, caption: String) -> BaseButton:
	for button in node.find_children("*", "BaseButton", true, false):
		if str(button.get("text")) == caption:
			return button
	return null


func _scroll(editor: Control) -> ScrollContainer:
	var found := editor.find_children("*", "ScrollContainer", true, false)
	return found[0] if not found.is_empty() else null


func _reveal(editor: Control, control: Control) -> bool:
	if not is_instance_valid(control):
		return false
	var scroll := _scroll(editor)
	if not is_instance_valid(scroll) or not scroll.is_ancestor_of(control):
		return Rect2(Vector2.ZERO, root.size).has_point(control.get_global_rect().get_center())
	if not editor._panel.visible:
		await _tap(editor._options_button.get_global_rect().get_center())
	for _attempt in range(12):
		var clip := scroll.get_global_rect().grow(-8)
		var rect := control.get_global_rect()
		if rect.position.y >= clip.position.y and rect.end.y <= clip.end.y:
			return true
		var down := rect.get_center().y > clip.get_center().y
		var start := Vector2(clip.get_center().x, lerpf(clip.position.y, clip.end.y, 0.78 if down else 0.22))
		var finish := Vector2(start.x, lerpf(clip.position.y, clip.end.y, 0.22 if down else 0.78))
		await _swipe(start, finish)
	return false


func _tap_control(editor: Control, control: Control) -> bool:
	if not await _reveal(editor, control):
		return false
	await _tap(control.get_global_rect().get_center())
	return true


func _choice_after_label(editor: Control, caption: String) -> Control:
	for label in editor.find_children("*", "Label", true, false):
		if label.text == caption and label.get_index() + 1 < label.get_parent().get_child_count():
			var candidate: Node = label.get_parent().get_child(label.get_index() + 1)
			if candidate is Control and candidate.has_method("select"):
				return candidate
	return null


func _choice_buttons(choice: Control) -> Array[BaseButton]:
	var buttons: Array[BaseButton] = []
	if is_instance_valid(choice):
		for child in choice.find_children("*", "BaseButton", true, false):
			buttons.append(child)
	return buttons


func _full_information(editor: Control, caption: String, key: String) -> void:
	var choice := _choice_after_label(editor, caption)
	var buttons := _choice_buttons(choice)
	_check(buttons.size() >= 2, "O seletor de %s oferece botões grandes para o toque." % key)
	if buttons.size() < 2:
		return
	for _step in range(3):
		if _hud.hud_layout.get_option(key) == 2:
			break
		await _tap_control(editor, buttons[-1])
	_check(_hud.hud_layout.get_option(key) == 2,
			"Toques no seletor permitem mostrar todas as informações de %s." % key)


func _run() -> void:
	_had_config = FileAccess.file_exists(LayoutScript.PATH)
	if _had_config:
		_old_config = FileAccess.get_file_as_bytes(LayoutScript.PATH)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LayoutScript.PATH))
	Input.emulate_mouse_from_touch = false
	Input.emulate_touch_from_mouse = false
	_check(not Input.emulate_mouse_from_touch and not Input.emulate_touch_from_mouse,
			"O teste usa toque nativo, sem gerar cliques de mouse.")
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

	await _tap(_hud._settings_rect.get_center())
	_check(is_instance_valid(_hud._editor), "Um toque em EDITAR HUD abre o editor sem usar mouse.")
	if not is_instance_valid(_hud._editor):
		_hud.open_hud_editor() # Continua investigando os controles, mesmo se o atalho falhar.
		await _frames()
	var editor = _hud._editor
	_check(paused and _controls.input_blocked, "O editor bloqueia combate e pausa a partida.")
	var swap := _find_button(editor, "Mover painel para o outro lado")
	_check(is_instance_valid(swap), "O botão para mover o painel continua disponível.")
	if is_instance_valid(swap):
		await _tap_control(editor, swap)
		_check(editor._panel.position.x > _hud.size.x * 0.5,
				"ScreenTouch aciona o botão do painel, mesmo durante a pausa.")
		await _tap_control(editor, swap)

	# A visibilidade é alterada por um toque, sem atribuir button_pressed no teste.
	editor.select_element("fire")
	var initially_visible := _hud.hud_layout.is_visible("fire")
	await _tap_control(editor, editor._visible_check)
	_check(_hud.hud_layout.is_visible("fire") != initially_visible,
			"ScreenTouch alterna a caixa de visibilidade do elemento.")
	await _tap_control(editor, editor._visible_check)
	_check(_hud.hud_layout.is_visible("fire") == initially_visible,
			"Um segundo toque restaura a visibilidade e a hitbox do elemento.")
	_next_finger += 1
	var visibility_point: Vector2 = editor._visible_check.get_global_rect().get_center()
	_touch(_next_finger, visibility_point, true)
	_touch(_next_finger, visibility_point, false, true)
	await _frames()
	_check(_hud.hud_layout.is_visible("fire") == initially_visible,
			"Um toque cancelado pelo Android não altera a caixa de visibilidade.")
	_next_finger += 2
	_touch(_next_finger, visibility_point, true)
	_touch(_next_finger + 1, visibility_point, true)
	_touch(_next_finger + 1, visibility_point, false)
	_touch(_next_finger, visibility_point, false)
	await _frames()
	_check(_hud.hud_layout.is_visible("fire") != initially_visible,
			"Dois dedos no mesmo botão produzem apenas a ativação do dedo que o capturou.")
	await _tap_control(editor, editor._visible_check)

	await _reveal(editor, editor._x)
	var old_center: Vector2 = _hud.hud_layout.get_state("fire").center
	var slider_rect: Rect2 = editor._x.get_global_rect()
	await _swipe(slider_rect.position + Vector2(slider_rect.size.x * 0.25, slider_rect.size.y * 0.5),
			slider_rect.position + Vector2(slider_rect.size.x * 0.65, slider_rect.size.y * 0.5))
	_check(absf(_hud.hud_layout.get_state("fire").center.x - old_center.x) > 0.1,
			"Um arraste horizontal no slider altera a posição real do HUD.")



	# Um gesto vertical sobre o slider deve continuar sendo uma rolagem do menu.
	var slider_scroll := _scroll(editor)
	var scroll_before_slider := slider_scroll.scroll_vertical
	var value_before_slider: float = editor._x.value
	slider_rect = editor._x.get_global_rect()
	var slider_handle := slider_rect.position + Vector2(slider_rect.size.x * value_before_slider / 100.0,
			slider_rect.size.y * 0.5)
	await _swipe(slider_handle, slider_handle + Vector2(0, -105))
	_check(slider_scroll.scroll_vertical > scroll_before_slider,
			"Um arraste vertical iniciado no slider rola a lista em vez de prender o painel.")
	_check(is_equal_approx(float(editor._x.value), value_before_slider),
			"Rolar verticalmente sobre o slider preserva o ajuste horizontal do elemento.")

	# O seletor de elementos também precisa funcionar sem popup dependente de mouse.
	var selector_buttons := _choice_buttons(editor._selector)
	_check(selector_buttons.size() >= 2, "A escolha de elementos possui navegação por toque.")
	if selector_buttons.size() >= 2:
		var selected_before: String = editor.selected
		await _tap_control(editor, selector_buttons[-1])
		_check(editor.selected != selected_before, "Um toque em próximo escolhe outro elemento do HUD.")
		await _tap_control(editor, selector_buttons[0])
		_check(editor.selected == selected_before, "Um toque em anterior recupera o elemento original.")

	# O painel recebe o arraste mesmo quando o dedo começa sobre um botão.
	var scroll := _scroll(editor)
	_check(is_instance_valid(scroll), "O editor possui uma área rolável real.")
	if is_instance_valid(scroll) and is_instance_valid(swap):
		await _reveal(editor, swap)
		var before_scroll := scroll.scroll_vertical
		var before_side: bool = editor._right_side
		var start := swap.get_global_rect().get_center()
		await _swipe(start, start + Vector2(0, -105))
		_check(scroll.scroll_vertical > before_scroll,
				"Arrastar para cima sobre um botão desce a lista de configurações.")
		_check(editor._right_side == before_side,
				"Rolar cancela o clique do botão em que o gesto começou.")
	_check(_shots == 0 and not _controls.fire_held and _jumps == 0,
			"Os toques e arrastes do menu não acionam tiro ou pulo.")


	# Um elemento do canvas continua com o mesmo dedo ao passar por cima do painel.
	editor.select_element("jump")
	var canvas_start: Vector2 = _hud.hud_layout.get_rect("jump", _hud.size).get_center()
	var canvas_finish: Vector2 = editor._panel.get_global_rect().get_center()
	await _swipe(canvas_start, canvas_finish)
	_check(_hud.hud_layout.get_rect("jump", _hud.size).get_center().distance_to(canvas_finish) < 1.0
			and editor._drag_id == -99,
			"O arraste do canvas atravessa o painel e solta a captura ao retirar o dedo.")

	var save := _find_button(editor, "SALVAR E VOLTAR")
	var reached_save := is_instance_valid(save) and await _tap_control(editor, save)
	_check(reached_save, "É possível chegar a SALVAR E VOLTAR arrastando a lista.")
	_check(not is_instance_valid(_hud._editor) and not paused and not _controls.input_blocked,
			"Tocar SALVAR E VOLTAR fecha o editor e retoma os controles.")
	if is_instance_valid(_hud._editor):
		_hud.close_active_overlay()
		await _frames()

	# Recupera informações antes ocultas por visibilidade ou por contexto/modo.
	for id in ["health", "ammo", "zombies", "room"]:
		_hud.hud_layout.update(id, {"visible": false})
	_hud.hud_layout.set_option("ammo_mode", 0)
	_hud.hud_layout.set_option("zombie_mode", 0)
	await _tap(_hud._settings_rect.get_center())
	_check(is_instance_valid(_hud._editor), "O atalho continua abrindo o editor após salvar uma edição.")
	if is_instance_valid(_hud._editor):
		editor = _hud._editor
		var information: Variant = editor.get("_info_checks")
		_check(information is Dictionary, "O editor oferece uma seção explícita de informações da tela.")
		if information is Dictionary:
			for id in ["health", "ammo", "zombies", "room"]:
				var check: Variant = information.get(id)
				_check(check is CheckBox, "A informação %s tem sua própria opção de visibilidade." % id)
				if check is CheckBox:
					await _tap_control(editor, check)
					_check(_hud.hud_layout.is_visible(id), "Um toque recupera a informação oculta: %s." % id)
			await _full_information(editor, "Informações de arma e munição", "ammo_mode")
			await _full_information(editor, "Informações dos zumbis", "zombie_mode")
			save = _find_button(editor, "SALVAR E VOLTAR")
			await _tap_control(editor, save)
			_check(not is_instance_valid(_hud._editor) and not paused,
					"As informações podem ser salvas e o jogo volta a responder ao toque.")
			_check(_hud._health_panel.visible and _hud._ammo_panel.visible
					and _hud._weapon_label.visible and _hud._zombie_panel.visible and not _hud._room_panel.visible,
					"Vida, arma completa e zumbis podem ficar visíveis; informações de jogadores continuam ocultas no solo.")
			var loaded := LayoutScript.new()
			_check(loaded.get_option("ammo_mode") == 2 and loaded.get_option("zombie_mode") == 2
					and loaded.get_option("room_mode") == 2 and loaded.get_option("show_empty_zombies") == 1,
					"Os modos que recuperam informações antes ocultas persistem ao salvar.")
	if is_instance_valid(_hud._editor):
		_hud.close_active_overlay()
		await _frames()

	# Tela curta em paisagem: o retorno deve continuar alcançável no Android.
	root.size = Vector2i(960, 540)
	root.content_scale_size = root.size
	await _frames()
	await _tap(_hud._settings_rect.get_center())
	_check(is_instance_valid(_hud._editor), "EDITAR HUD também responde ao toque em 960 x 540.")
	if is_instance_valid(_hud._editor):
		editor = _hud._editor
		save = _find_button(editor, "SALVAR E VOLTAR")
		var visible_save := is_instance_valid(save) and await _tap_control(editor, save)
		_check(visible_save and not is_instance_valid(_hud._editor) and not paused,
				"A lista continua rolável e salvar/voltar funciona na tela menor.")
	if is_instance_valid(_hud._editor):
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
	print("HUD touch hotfix: ", _checks - _failures, "/", _checks, " verificações aprovadas.")
	quit(1 if _failures > 0 else 0)
