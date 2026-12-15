extends SceneTree
## Exercita o mesmo caminho de toque do Android, sem substituir as hitboxes reais.

const HUDScript = preload("res://scripts/game_hud.gd")
const ControlsScript = preload("res://scripts/mobile_controls.gd")
const LayoutScript = preload("res://scripts/hud_layout.gd")
var _hud: GameHUD
var _controls: MobileControls
var _checks := 0
var _failures := 0
var _shots := 0
var _weapons: Array = []
var _old_config := PackedByteArray()
var _had_config := false


func _initialize() -> void:
	call_deferred("_run")


func _check(value: bool, message: String) -> void:
	_checks += 1
	if not value:
		_failures += 1
		push_error(message)


func _touch(id: int, point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = point
	event.pressed = pressed
	root.push_input(event, true)


func _drag(id: int, point: Vector2, previous: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = id
	event.position = point
	event.relative = point - previous
	root.push_input(event, true)


func _tap(id: int, point: Vector2) -> void:
	_touch(id, point, true)
	_touch(id, point, false)


func _key(keycode: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	root.push_input(event, true)
	event = InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	root.push_input(event, true)


func _resize_viewport(dimensions: Vector2i) -> void:
	root.size = dimensions
	root.content_scale_size = dimensions
	await process_frame
	await process_frame


func _run() -> void:
	_had_config = FileAccess.file_exists(LayoutScript.PATH)
	if _had_config:
		_old_config = FileAccess.get_file_as_bytes(LayoutScript.PATH)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LayoutScript.PATH))
	await _resize_viewport(Vector2i(1280, 720))
	_controls = ControlsScript.new()
	root.add_child(_controls)
	_controls.set_combat_enabled(true)
	_controls.fire_pressed.connect(func(): _shots += 1)
	_hud = HUDScript.new()
	root.add_child(_hud)
	_hud.weapon_selected.connect(func(id: String): _weapons.append(id))
	await process_frame
	await process_frame
	var registry: HudLayout = _hud.hud_layout
	var expected := ["joystick", "jump", "fire", "aim", "reload", "melee", "sprint", "crouch",
		"camera", "one_hand", "crosshair", "look_hint", "health", "room", "leave", "ammo", "zombies",
		"respawn", "hit_marker", "damage", "inventory", "hud_settings", "aim_mode",
		"slot_0", "slot_1", "slot_2", "slot_3", "slot_4", "slot_5"]
	for id in expected:
		_check(registry.has_element(id), "O editor inclui o elemento individual: %s." % id)
	_check(registry.get_option("ammo_mode") == 1 and registry.get_option("zombie_mode") == 1,
			"Arma e zumbis começam discretos, com informações completas opcionais.")

	# Abrir o editor solta ações já pressionadas e impede combate enquanto o mundo está pausado.
	_touch(10, _controls._fire_center, true)
	_check(_controls.fire_held and _shots == 1, "O botão real dispara antes de abrir o editor.")
	_hud.open_hud_editor()
	await process_frame
	_check(paused and _controls.input_blocked and not _controls.fire_held,
			"Editar pausa a partida e libera o dedo de tiro que já estava pressionado.")
	_key(KEY_TAB)
	_check(not _hud._inventory_editing and paused, "Tab não abre outro modal por baixo do editor.")
	var editor = _hud._editor
	var swap_panel: Button
	for button in editor.find_children("*", "Button", true, false):
		if button.text == "Mover painel para o outro lado":
			swap_panel = button
	_check(is_instance_valid(swap_panel), "O comando de trocar o lado do painel fica acessível no editor.")
	if is_instance_valid(swap_panel):
		swap_panel.pressed.emit()
		_check(editor._panel.position.x > _hud.size.x * 0.5,
				"Mover o painel à direita libera os controles da margem esquerda.")
		editor.select_element("joystick")
		var stick: Vector2 = registry.get_rect("joystick", _hud.size).get_center()
		_touch(30, stick, true)
		_drag(30, stick + Vector2(130, -20), stick)
		_touch(30, stick + Vector2(130, -20), false)
		_check(_controls._rest_origin.distance_to(stick + Vector2(130, -20)) < 1.0,
				"O joystick original pode ser arrastado diretamente com o painel do outro lado.")
		swap_panel.pressed.emit()
	editor.select_element("fire")
	var original: Rect2 = registry.get_rect("fire", _hud.size)
	var destination := original.get_center() + Vector2(-215, -65)
	_touch(11, original.get_center(), true)
	_drag(11, destination, original.get_center())
	_touch(11, destination, false)
	var moved: Rect2 = registry.get_rect("fire", _hud.size)
	_check(moved.get_center().distance_to(destination) < 1.0,
			"Arrastar com um toque real move o elemento escolhido.")
	_check(_controls._fire_center.distance_to(destination) < 1.0 and _shots == 1,
			"A hitbox acompanha o desenho e editar nunca dispara.")
	var handle := moved.end - Vector2(9, 9)
	_touch(12, handle, true)
	_drag(12, handle + Vector2(45, 45), handle)
	_touch(12, handle + Vector2(45, 45), false)
	_check(float(registry.get_state("fire").scale) > 1.2,
			"Arrastar o canto de redimensionamento aumenta o botão.")
	var enlarged: Rect2 = registry.get_rect("fire", _hud.size)
	_check(is_equal_approx(_controls._fire_radius * 2.0, enlarged.size.x),
			"O raio do toque real aumenta junto com o botão.")
	editor._opacity.value = 37
	_check(is_equal_approx(registry.get_opacity("fire"), 0.37)
			and is_equal_approx(_controls._element_color("fire", Color.WHITE).a, 0.37),
			"O controle individual de opacidade altera a cor realmente desenhada.")
	editor._visible_check.button_pressed = false
	_check(not registry.is_visible("fire") and not _controls._in_fire_button(_controls._fire_center),
			"Um botão oculto também perde sua hitbox de ação.")
	editor.select_element("jump")
	editor.select_element("fire")
	_check(not editor._visible_check.button_pressed, "A lista consegue selecionar novamente um botão oculto.")
	editor._visible_check.button_pressed = true
	_check(_controls._in_fire_button(_controls._fire_center), "Reexibir o elemento restaura o toque no novo local.")

	# Elementos desenhados pelo HUD e botões de combate compartilham a mesma persistência.
	editor.select_element("health")
	editor._x.value = 58
	editor._y.value = 24
	editor._scale.value = 135
	editor._opacity.value = 61
	var health: Rect2 = registry.get_rect("health", _hud.size)
	_check(_hud._health_panel.get_global_rect().is_equal_approx(health)
			and is_equal_approx(_hud._health_panel.modulate.a, 0.61),
			"Posição, tamanho e transparência dos indicadores usam a geometria do registro.")
	_hud.configure_room("TEST", 2)
	registry.update("room", {"center": Vector2(0.7, 0.12), "scale": 1.25})
	registry.update("leave", {"center": Vector2(0.85, 0.12)})
	_check(_controls._in_online_hud(registry.get_rect("room", _hud.size).get_center())
			and _controls._in_online_hud(registry.get_rect("leave", _hud.size).get_center()),
			"Informações e saída da sala reservam os novos retângulos de toque.")
	registry.update("slot_0", {"center": Vector2(0.48, 0.65), "scale": 1.3})
	registry.set_option("ammo_mode", 2)
	registry.set_option("zombie_mode", 0)
	editor.select_element("hud_settings")
	editor._visible_check.button_pressed = false
	var saved_center: Vector2 = registry.get_state("fire").center
	var saved_scale: float = registry.get_state("fire").scale
	_check(_hud.close_active_overlay() and not paused and not _controls.input_blocked,
			"Fechar pelo caminho do botão Voltar do Android salva e devolve a partida.")
	await process_frame
	_check(_hud._ammo_panel.visible and _hud._weapon_label.visible and not _hud._zombie_panel.visible,
			"Os modos completo e oculto ficam aplicados depois de fechar o editor.")
	_tap(13, _hud.get_slot_rect(0).get_center())
	_check(_weapons.size() == 1 and _weapons[0] == _hud.get_inventory_order()[0] and _shots == 1,
			"O atalho reposicionado seleciona a arma sem disparar nem mover a câmera.")
	var loaded: HudLayout = LayoutScript.new()
	loaded.register("fire", "Atirar", original, _hud.size)
	loaded.register("hud_settings", "Editor", _hud._settings_rect, _hud.size)
	_check(Vector2(loaded.get_state("fire").center).is_equal_approx(saved_center)
			and is_equal_approx(float(loaded.get_state("fire").scale), saved_scale)
			and is_equal_approx(loaded.get_opacity("fire"), 0.37),
			"Um registro novo carrega posição normalizada, tamanho e opacidade gravados.")
	_check(not loaded.is_visible("hud_settings") and loaded.get_option("ammo_mode") == 2
			and loaded.get_option("zombie_mode") == 0, "Visibilidade e densidade das informações persistem.")
	await _resize_viewport(Vector2i(1920, 1080))
	var resized: Rect2 = registry.get_rect("fire", _hud.size)
	_check((resized.get_center() / _hud.size).distance_to(saved_center) < 0.001
			and is_equal_approx(resized.size.x / enlarged.size.x, 1.5),
			"Mudar a resolução preserva a posição proporcional e escala o botão com a tela.")
	_check(_controls._fire_center.distance_to(resized.get_center()) < 1.0,
			"A hitbox acompanha a mudança de resolução.")

	# Mesmo escondendo o atalho do editor, o gesto de recuperação continua disponível.
	_touch(20, Vector2(700, 20), true)
	_touch(21, Vector2(900, 20), true)
	_touch(22, Vector2(1100, 20), true)
	_check(is_instance_valid(_hud._editor) and paused,
			"Três dedos no topo reabrem o editor mesmo com seu botão oculto.")
	await process_frame
	editor = _hud._editor
	editor.select_element("hud_settings")
	editor._visible_check.button_pressed = true
	_check(registry.is_visible("hud_settings"), "O atalho oculto pode ser recuperado pela lista.")
	editor.select_element("fire")
	_touch(23, registry.get_rect("fire", _hud.size).get_center(), true)
	editor._notification(Control.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(editor._drag_id == -99, "Perder foco cancela o arraste do editor.")
	_key(KEY_ESCAPE)
	_check(not is_instance_valid(_hud._editor) and not paused and not _controls.input_blocked,
			"Esc fecha um único editor e restaura o combate.")
	await process_frame
	paused = true
	_hud.open_hud_editor()
	_hud.close_active_overlay()
	_check(paused, "Fechar o editor preserva uma pausa que já pertencia a outro sistema.")
	paused = false
	_check(not _hud.close_active_overlay(), "Voltar sem nenhum modal não consome a navegação normal.")

	_hud.queue_free()
	_controls.queue_free()
	await process_frame
	if _had_config:
		var restore := FileAccess.open(LayoutScript.PATH, FileAccess.WRITE)
		restore.store_buffer(_old_config)
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LayoutScript.PATH))
	print("HUD 0.0.8: ", _checks - _failures, "/", _checks, " verificações aprovadas.")
	quit(1 if _failures > 0 else 0)
