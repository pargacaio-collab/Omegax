class_name OmegaPauseMenu
extends Control
## O gesto Voltar e a volta de uma suspensão abrem este menu, sem encerrar a sessão.

signal resume_requested
signal lobby_requested
signal hud_requested

const Settings = preload("res://scripts/user_settings.gd")
const TouchChoice = preload("res://scripts/pvp_touch_choice_013.gd")
const TimeRules = preload("res://scripts/time_rules_011.gd")
const ProjectXAbout = preload("res://scripts/project_x_about_013.gd")
var _scroll: ScrollContainer
var _panel: PanelContainer
var _controls: Array[Control] = []
var _finger := -99
var _origin := Vector2.ZERO
var _control: Control
var _scroll_origin := 0
var _scrolling := false
var _sliding := false
var _about_panel: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0.008, 0.005, 0.025, 0.82)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.018, 0.095, 0.98)
	style.border_color = Color(0.58, 0.33, 0.98)
	style.set_border_width_all(2)
	style.set_content_margin_all(20)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(_scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 12)
	_scroll.add_child(column)
	var title := Label.new()
	title.text = _t("MENU DA PARTIDA", "GAME MENU")
	title.add_theme_font_size_override("font_size", 25)
	column.add_child(title)
	var note := Label.new()
	note.text = _t("No multiplayer, a sala continua em andamento.", "In multiplayer, the match continues online.")
	note.add_theme_font_size_override("font_size", 13)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(note)
	_button(column, _t("CONTINUAR", "RESUME"), func(): resume_requested.emit())
	_button(column, _t("Personalizar HUD", "Customize HUD"), func(): hud_requested.emit())
	_slider(column, _t("Câmera · horizontal", "Camera · horizontal"), "camera_sensitivity_x", 0.1, 3.0, 1.0)
	_slider(column, _t("Câmera · vertical", "Camera · vertical"), "camera_sensitivity_y", 0.1, 3.0, 1.0)
	_slider(column, _t("Mira · horizontal", "Aim · horizontal"), "aim_sensitivity_x", 0.1, 3.0, 0.65)
	_slider(column, _t("Mira · vertical", "Aim · vertical"), "aim_sensitivity_y", 0.1, 3.0, 0.65)
	_slider(column, _t("Assistência de mira", "Aim assist"), "aim_assist", 0.0, 1.0, 0.5)
	var aim_toggle := CheckBox.new()
	aim_toggle.text = _t("Tocar para mirar (desmarcado: segurar)", "Tap to aim (unchecked: hold)")
	aim_toggle.custom_minimum_size.y = 44
	aim_toggle.button_pressed = str(Settings.get_value("aim_mode", "hold")) == "toggle"
	aim_toggle.toggled.connect(func(value: bool): Settings.set_value("aim_mode", "toggle" if value else "hold"))
	column.add_child(aim_toggle)
	_controls.append(aim_toggle)
	_slider(column, _t("Música", "Music"), "music_volume", 0.0, 1.0, 0.55)
	_slider(column, _t("Efeitos sonoros", "Sound effects"), "sfx_volume", 0.0, 1.0, 0.8)
	_slider(column, _t("Interface", "Interface"), "ui_volume", 0.0, 1.0, 0.8)
	_slider(column, _t("Ambiente", "Ambience"), "ambient_volume", 0.0, 1.0, 0.75)
	var fps := CheckBox.new()
	fps.text = _t("Mostrar FPS", "Show FPS")
	fps.custom_minimum_size.y = 44
	fps.button_pressed = bool(Settings.get_value("show_fps", false))
	fps.toggled.connect(func(value: bool): Settings.set_value("show_fps", value))
	column.add_child(fps)
	_controls.append(fps)
	_build_display_controls(column)
	_build_time_controls(column)
	_button(column, _t("SOBRE A PROJECT X", "ABOUT PROJECT X"), func():
		_about_panel.visible = not _about_panel.visible
		if _about_panel.visible: _scroll.ensure_control_visible.call_deferred(_about_panel))
	_about_panel = ProjectXAbout.new()
	column.add_child(_about_panel)
	_about_panel.hide()
	_button(column, _t("VOLTAR AO LOBBY", "RETURN TO LOBBY"), func(): lobby_requested.emit())
	var copyright_label := Label.new()
	copyright_label.text = "© 2026 Project X. " + _t("Todos os direitos reservados.", "All rights reserved.")
	copyright_label.add_theme_font_size_override("font_size", 11)
	copyright_label.modulate.a = 0.55
	column.add_child(copyright_label)
	resized.connect(_place)
	_place()


func _build_display_controls(column: VBoxContainer) -> void:
	var label := Label.new()
	label.text = _t("LIMITE DE FPS", "FRAME RATE LIMIT")
	column.add_child(label)
	var choice := TouchChoice.new()
	choice.name = "FrameRateLimit016"
	for caption in ["30 FPS", "60 FPS", "90 FPS", "120 FPS", _t("ILIMITADO", "UNLIMITED")]:
		choice.add_item(caption)
	choice.select(Settings.FPS_LIMITS.find(int(Settings.get_value("fps_limit", 60))))
	choice.item_selected.connect(func(index: int): Settings.set_value("fps_limit", Settings.FPS_LIMITS[index]))
	column.add_child(choice)
	_controls.append_array(choice.get_controls())
	var vsync := CheckBox.new()
	vsync.name = "VSync016"
	vsync.text = _t("VSync (quando suportado)", "VSync (when supported)")
	vsync.custom_minimum_size.y = 44
	vsync.button_pressed = bool(Settings.get_value("vsync", false))
	vsync.toggled.connect(func(enabled: bool): Settings.set_value("vsync", enabled))
	column.add_child(vsync)
	_controls.append(vsync)


func _build_time_controls(column: VBoxContainer) -> void:
	var session := get_node_or_null("/root/Session")
	var mode := str(session.game_mode) if session != null else "explore"
	var time_settings := preload("res://scripts/time_settings_016.gd").new()
	time_settings.configure(session, mode, get_tree().current_scene)
	column.add_child(time_settings)
	_controls.append_array(time_settings.get_controls())


func _t(pt: String, en: String) -> String:
	return en if str(Settings.get_value("language", "pt")) == "en" else pt


func _place() -> void:
	if not is_instance_valid(_panel):
		return
	_panel.size = Vector2(minf(510, size.x - 28), minf(650, size.y - 28))
	_panel.position = (size - _panel.size) * 0.5


func _button(column: VBoxContainer, caption: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 46
	button.pressed.connect(callback)
	column.add_child(button)
	_controls.append(button)


func _slider(column: VBoxContainer, caption: String, key: String, low: float, high: float, fallback: float) -> void:
	var label := Label.new()
	column.add_child(label)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = 0.01
	slider.value = float(Settings.get_value(key, fallback))
	slider.custom_minimum_size.y = 36
	label.text = "%s · %.2f" % [caption, slider.value]
	slider.value_changed.connect(func(value: float):
		label.text = "%s · %.2f" % [caption, value]
		Settings.set_value(key, value)
		Settings.apply_audio())
	column.add_child(slider)
	_controls.append(slider)


func _control_at(point: Vector2) -> Control:
	if not _scroll.get_global_rect().has_point(point):
		return null
	for control in _controls:
		if control.is_visible_in_tree() and control.get_global_rect().has_point(point):
			return control
	return null


func _set_slider(slider: HSlider, point: Vector2) -> void:
	var rect := slider.get_global_rect()
	var fraction := clampf((point.x - rect.position.x) / maxf(1, rect.size.x), 0, 1)
	slider.value = lerpf(slider.min_value, slider.max_value, fraction)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		resume_requested.emit()
		return
	if event is InputEventScreenTouch:
		# Voltar ao lobby pode retirar esta cena imediatamente.
		# Consuma o evento antes da ação para não consultar um viewport já removido.
		get_viewport().set_input_as_handled()
		if event.pressed and not event.canceled:
			if _finger == -99:
				_finger = event.index
				_origin = event.position
				_control = _control_at(event.position)
				_scroll_origin = _scroll.scroll_vertical
				_scrolling = false
				_sliding = false
		elif event.index == _finger:
			var chosen := _control
			var activate: bool = not event.canceled and not _scrolling and is_instance_valid(chosen) \
					and _origin.distance_to(event.position) < 18 and chosen == _control_at(event.position)
			_finger = -99
			_control = null
			if activate and chosen is HSlider:
				_set_slider(chosen, event.position)
			elif activate and chosen is BaseButton and not chosen.disabled:
				if chosen.toggle_mode:
					chosen.button_pressed = not chosen.button_pressed
				chosen.pressed.emit()
	elif event is InputEventScreenDrag:
		if event.index == _finger:
			var movement: Vector2 = event.position - _origin
			if not _sliding and absf(movement.y) > 12 and absf(movement.y) > absf(movement.x):
				_scrolling = true
			if not _scrolling and _control is HSlider and absf(movement.x) > 12 and absf(movement.x) > absf(movement.y):
				_sliding = true
			if _scrolling:
				_scroll.scroll_vertical = _scroll_origin + roundi(_origin.y - event.position.y)
			elif _sliding:
				_set_slider(_control, event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton or event is InputEventMouseMotion:
		# O GUI do Godot trata mouse; impede o evento de chegar aos controles do jogo.
		if not _panel.get_global_rect().has_point(event.position):
			get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_finger = -99
		_control = null
