extends Control
## O editor usa o mesmo registro que controla os botões reais.

signal close_requested

# Escolhas na própria tela evitam janelas de popup e funcionam sem emular mouse.
class TouchChoice extends HBoxContainer:
	signal item_selected(index: int)
	var selected := 0
	var items: Array[String] = []
	var buttons: Array[BaseButton] = []
	var _caption: Button
	func _init() -> void:
		add_theme_constant_override("separation", 4)
		var previous := Button.new()
		previous.text = "‹"
		previous.custom_minimum_size = Vector2(44, 44)
		previous.pressed.connect(func(): _step(-1))
		add_child(previous)
		_caption = Button.new()
		_caption.clip_text = true
		_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_caption.custom_minimum_size.y = 44
		_caption.add_theme_font_size_override("font_size", 14)
		_caption.pressed.connect(func(): _step(1))
		add_child(_caption)
		var next := Button.new()
		next.text = "›"
		next.custom_minimum_size = Vector2(44, 44)
		next.pressed.connect(func(): _step(1))
		add_child(next)
		buttons.assign([previous, _caption, next])

	func add_item(caption: String) -> void:
		items.append(caption)
		select(selected)

	func select(index: int) -> void:
		selected = clampi(index, 0, maxi(0, items.size() - 1))
		_caption.text = items[selected] if not items.is_empty() else ""

	func get_item_count() -> int:
		return items.size()

	func _step(direction: int) -> void:
		if items.is_empty():
			return
		select(posmod(selected + direction, items.size()))
		item_selected.emit(selected)

var layout: HudLayout
var selected := ""
var _panel: PanelContainer
var _selector: TouchChoice
var _visible_check: CheckBox
var _x: HSlider
var _y: HSlider
var _scale: HSlider
var _opacity: HSlider
var _status: Label
var _syncing := false
var _drag_id := -99
var _drag_offset := Vector2.ZERO
var _resizing := false
var _resize_anchor := Vector2.ZERO
var _right_side := false
var _scroll: ScrollContainer
var _panel_controls: Array[Control] = []
var _info_checks: Dictionary = {}
var _mode_choices: Dictionary = {}
var _panel_touch := -99
var _panel_origin := Vector2.ZERO
var _panel_last := Vector2.ZERO
var _panel_scrolling := false
var _panel_slider_drag := false
var _panel_control: Control
var _scroll_origin := 0
var _toolbar: PanelContainer
var _options_button: Button
var _selected_visible: CheckBox
var _selection_label: Label
var _toolbar_controls: Array[Control] = []
var _toolbar_above := false
var _panel_in_scroll := false


func configure(registry: HudLayout) -> void:
	layout = registry


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.065, 0.14, 0.98)
	style.set_border_width_all(2)
	style.border_color = Color(0.25, 0.65, 1.0)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 14
	style.content_margin_bottom = 14
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	var scroll := ScrollContainer.new()
	_scroll = scroll
	scroll.name = "HudEditorScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_panel.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	scroll.add_child(column)
	var title := Label.new()
	title.text = "PERSONALIZAR HUD"
	title.add_theme_font_size_override("font_size", 22)
	column.add_child(title)
	var help := Label.new()
	help.text = "Feche as opções para arrastar livremente. Vermelho = oculto: selecione o item e marque Mostrar item. A lista também encontra itens sobrepostos."
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size.x = 270
	help.add_theme_font_size_override("font_size", 14)
	column.add_child(help)
	_information_controls(column)
	_button(column, "Mover painel para o outro lado", func(): _right_side = not _right_side; _place_panel())
	_selector = TouchChoice.new()
	_selector.custom_minimum_size.y = 44
	for id in layout.get_ids():
		_selector.add_item(layout.get_label(str(id)))
	_selector.item_selected.connect(func(index: int): select_element(str(layout.get_ids()[index])))
	column.add_child(_selector)
	_panel_controls.append_array(_selector.buttons)
	_visible_check = CheckBox.new()
	_visible_check.text = "Elemento visível durante o jogo"
	_visible_check.custom_minimum_size.y = 40
	_visible_check.toggled.connect(func(value: bool): _change({"visible": value}))
	column.add_child(_visible_check)
	_panel_controls.append(_visible_check)
	_x = _slider(column, "Posição horizontal", 0, 100, 0.1)
	_y = _slider(column, "Posição vertical", 0, 100, 0.1)
	_scale = _slider(column, "Tamanho · 45% a 240%", 45, 240, 1)
	_opacity = _slider(column, "Opacidade", 0, 100, 1)
	_x.value_changed.connect(func(value: float): _change_center(value / 100.0, true))
	_y.value_changed.connect(func(value: float): _change_center(value / 100.0, false))
	_scale.value_changed.connect(func(value: float): _change({"scale": value / 100.0}))
	_opacity.value_changed.connect(func(value: float): _change({"opacity": value / 100.0}))
	_option(column, "Informações de arma e munição", "ammo_mode")
	_option(column, "Informações dos zumbis", "zombie_mode")
	_button(column, "Restaurar este elemento", func(): layout.reset_element(selected); _sync())
	_button(column, "Restaurar todo o HUD", func(): layout.reset_all(); _sync())
	_button(column, "SALVAR E VOLTAR", _close)
	_status = Label.new()
	_status.text = "H / Esc fecha · três dedos no topo reabrem\nAs alterações são salvas ao voltar."
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 13)
	column.add_child(_status)
	_build_toolbar()
	resized.connect(_place_panel)
	layout.changed.connect(func(_id: String): queue_redraw())
	layout.changed.connect(func(_id: String): _sync_information())
	_sync_information()
	_place_panel()
	if not layout.get_ids().is_empty():
		select_element(str(layout.get_ids()[0]))
	set_options_open(false)


func _build_toolbar() -> void:
	_toolbar = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.065, 0.14, 0.98)
	style.set_border_width_all(1)
	style.border_color = Color(0.25, 0.65, 1.0)
	style.set_content_margin_all(8)
	_toolbar.add_theme_stylebox_override("panel", style)
	add_child(_toolbar)
	var column := VBoxContainer.new()
	_toolbar.add_child(column)
	_selection_label = Label.new()
	_selection_label.add_theme_font_size_override("font_size", 13)
	_selection_label.clip_text = true
	column.add_child(_selection_label)
	var row := HBoxContainer.new()
	column.add_child(row)
	_options_button = Button.new()
	_options_button.text = "Opções"
	_options_button.custom_minimum_size = Vector2(122, 44)
	_options_button.pressed.connect(func(): set_options_open(not _panel.visible))
	row.add_child(_options_button)
	_selected_visible = CheckBox.new()
	_selected_visible.text = "Mostrar item"
	_selected_visible.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_selected_visible.toggled.connect(func(value: bool):
		if not _syncing:
			_set_information(selected, value))
	row.add_child(_selected_visible)
	var move := Button.new()
	move.text = "Mover barra"
	move.pressed.connect(func(): _toolbar_above = not _toolbar_above; _place_panel())
	row.add_child(move)
	var save := Button.new()
	save.text = "Salvar e sair"
	save.pressed.connect(_close)
	row.add_child(save)
	_toolbar_controls.assign([_options_button, _selected_visible, move, save])


func set_options_open(opened: bool) -> void:
	# Cada gesto mantém um único dono; trocar de modo cancela a captura anterior.
	_drag_id = -99
	_resizing = false
	_cancel_panel_touch()
	_panel.visible = opened
	_options_button.text = "Arrastar botões" if opened else "Opções"
	_place_panel()


func _slider(column: VBoxContainer, caption: String, low: float, high: float, step: float) -> HSlider:
	var label := Label.new()
	label.text = caption
	column.add_child(label)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.custom_minimum_size.y = 36
	column.add_child(slider)
	_panel_controls.append(slider)
	return slider


func _option(column: VBoxContainer, caption: String, key: String) -> void:
	var label := Label.new()
	label.text = caption
	column.add_child(label)
	var choice := TouchChoice.new()
	choice.add_item("Ocultas")
	choice.add_item("Discretas")
	choice.add_item("Completas")
	choice.select(layout.get_option(key))
	choice.custom_minimum_size.y = 40
	choice.item_selected.connect(func(index: int):
		layout.set_option(key, index)
		_set_information("ammo" if key == "ammo_mode" else "zombies", index > 0))
	column.add_child(choice)
	_mode_choices[key] = choice
	_panel_controls.append_array(choice.buttons)


func _button(column: VBoxContainer, caption: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 44
	button.pressed.connect(callback)
	column.add_child(button)
	_panel_controls.append(button)


func _information_controls(column: VBoxContainer) -> void:
	var heading := Label.new()
	heading.text = "INFORMAÇÕES NA TELA"
	column.add_child(heading)
	for pair in [["health", "Vida"], ["shield", "Escudo roxo"], ["ammo", "Arma e munição"], ["zombies", "Zumbis e ondas"], ["room", "Sala e jogadores (em partidas online)"]]:
		var checkbox := CheckBox.new()
		var id: String = pair[0]
		checkbox.text = pair[1]
		checkbox.add_theme_font_size_override("font_size", 14)
		checkbox.custom_minimum_size.y = 44
		checkbox.toggled.connect(func(value: bool): _set_information(id, value))
		column.add_child(checkbox)
		_info_checks[id] = checkbox
		_panel_controls.append(checkbox)


func _set_information(id: String, value: bool) -> void:
	if not layout.has_element(id):
		return
	if id == "ammo" or id == "zombies":
		var option := "ammo_mode" if id == "ammo" else "zombie_mode"
		layout.set_option(option, maxi(1, layout.get_option(option)) if value else 0)
	if id == "zombies" and value:
		layout.set_option("show_empty_zombies", 1)
	if id == "room":
		layout.set_option("room_mode", 2 if value else 0)
	var update := {"visible": value}
	if value and layout.get_opacity(id) < 0.01:
		update.opacity = 1.0
	layout.update(id, update)
	_sync()


func _sync_information() -> void:
	for id in _info_checks:
		_info_checks[id].set_pressed_no_signal(_element_enabled(id))
	for key in _mode_choices:
		_mode_choices[key].select(layout.get_option(key))
	if is_instance_valid(_selected_visible) and not selected.is_empty():
		_selected_visible.set_pressed_no_signal(_element_enabled(selected))
		_visible_check.set_pressed_no_signal(_element_enabled(selected))
		_sync_selection_status()


func _element_enabled(id: String) -> bool:
	if not layout.is_visible(id) or layout.get_opacity(id) < 0.01:
		return false
	if id == "ammo" or id == "zombies":
		return layout.get_option("ammo_mode" if id == "ammo" else "zombie_mode") > 0
	if id == "room":
		return layout.get_option("room_mode") == 2
	return true


func _place_panel() -> void:
	if not is_instance_valid(_panel):
		return
	var width := minf(342, maxf(278, size.x * 0.34))
	_panel.position = Vector2(size.x - width - 10.0 if _right_side else 10.0, 10.0)
	_panel.size = Vector2(width, maxf(180, size.y - 20))
	if is_instance_valid(_toolbar):
		var left := 12.0
		var right := size.x - 12.0
		if _panel.visible:
			if _right_side:
				right = _panel.position.x - 12
			else:
				left = _panel.position.x + width + 12
		var toolbar_width := minf(690, right - left)
		_toolbar.size = Vector2(toolbar_width, 84)
		_toolbar.position = Vector2(left + (right - left - toolbar_width) * 0.5,
				minf(size.y - _toolbar.size.y - 10, size.y * (0.25 if _toolbar_above else 0.58)))
	queue_redraw()


func select_element(id: String) -> void:
	if not layout.has_element(id):
		return
	selected = id
	_selector.select(layout.get_ids().find(id))
	_sync()


func _sync() -> void:
	if selected.is_empty():
		return
	_syncing = true
	var state := layout.get_state(selected)
	_visible_check.set_pressed_no_signal(_element_enabled(selected))
	_selected_visible.set_pressed_no_signal(_element_enabled(selected))
	_sync_selection_status()
	_x.value = state.center.x * 100.0
	_y.value = state.center.y * 100.0
	_scale.value = float(state.scale) * 100.0
	_opacity.value = float(state.opacity) * 100.0
	_syncing = false
	queue_redraw()


func _sync_selection_status() -> void:
	var context := ""
	if selected in ["respawn", "hit_marker", "leave", "damage"]:
		context = " · aparece durante " + {"respawn": "a morte", "hit_marker": "um acerto", "leave": "uma sala online", "damage": "o dano"}[selected]
	_selection_label.text = "Arraste para mover · " + layout.get_label(selected) + (" · visível" if _element_enabled(selected) else " · oculto (marque Mostrar item)") + context


func _change(values: Dictionary) -> void:
	if not _syncing and not selected.is_empty():
		if values.has("visible"):
			_set_information(selected, bool(values.visible))
		else:
			layout.update(selected, values)


func _change_center(value: float, horizontal: bool) -> void:
	if _syncing or selected.is_empty():
		return
	var point: Vector2 = layout.get_state(selected).center
	if horizontal:
		point.x = value
	else:
		point.y = value
	_change({"center": point})


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		if _panel_touch_input(event):
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE, KEY_H]:
		_close()
		get_viewport().set_input_as_handled()
		return
	var id := -99
	var point := Vector2.ZERO
	var pressed := false
	var released := false
	var dragged := false
	if event is InputEventScreenTouch:
		id = event.index
		point = event.position
		pressed = event.pressed and not event.canceled
		released = not pressed
	elif event is InputEventScreenDrag:
		id = event.index
		point = event.position
		dragged = true
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		id = -2
		point = event.position
		pressed = event.pressed
		released = not pressed
	elif event is InputEventMouseMotion:
		id = -2
		point = event.position
		dragged = true
	else:
		return
	if _drag_id == id:
		if dragged:
			if _resizing:
				layout.resize_pixels(selected, (point - _resize_anchor).max(Vector2(16, 16)), size)
				layout.move_pixels(selected, _resize_anchor + layout.get_rect(selected, size).size * 0.5, size)
			else:
				layout.move_pixels(selected, point - _drag_offset, size)
			_sync()
		if released:
			_drag_id = -99
		get_viewport().set_input_as_handled()
		return
	if _ui_contains(point):
		return
	if pressed:
		if _drag_id != -99:
			get_viewport().set_input_as_handled()
			return
		var current := layout.get_rect(selected, size)
		var candidate := ""
		var smallest := INF
		for element in layout.get_ids():
			var candidate_rect := layout.get_rect(str(element), size)
			if candidate_rect.has_point(point) and (candidate_rect.get_area() < smallest \
					or (is_equal_approx(candidate_rect.get_area(), smallest) and str(element) == selected)):
				candidate = str(element)
				smallest = candidate_rect.get_area()
		# O contorno de tela inteira do efeito de dano não bloqueia botões menores.
		if Rect2(current.end - Vector2(22, 22), Vector2(32, 32)).has_point(point) \
				and (selected != "damage" or candidate.is_empty() or candidate == selected):
			_resizing = true
			_resize_anchor = current.position
			_drag_id = id
		else:
			if not candidate.is_empty():
				select_element(candidate)
				_drag_id = id
				_resizing = false
				_drag_offset = point - layout.get_rect(selected, size).get_center()
	get_viewport().set_input_as_handled()


func _panel_touch_input(event: InputEvent) -> bool:
	var id: int = event.index
	var point: Vector2 = event.position
	# O dono de um arraste no canvas continua recebendo o dedo sobre o painel.
	if _drag_id == id:
		return false
	if _drag_id != -99 or (_panel_touch != -99 and _panel_touch != id):
		return true
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		if not _ui_contains(point):
			return false
		if _panel_touch != -99:
			return true
		_panel_touch = id
		_panel_origin = point
		_panel_last = point
		_panel_scrolling = false
		_panel_slider_drag = false
		_panel_in_scroll = _panel.visible and _scroll.get_global_rect().has_point(point) \
				and not _toolbar.get_global_rect().has_point(point)
		_scroll_origin = _scroll.scroll_vertical
		_panel_control = _panel_control_at(point)
		return true
	if _panel_touch != id:
		return _ui_contains(point)
	if event is InputEventScreenDrag:
		var movement: Vector2 = point - _panel_origin
		if _panel_in_scroll and not _panel_slider_drag and absf(movement.y) > 12.0 and absf(movement.y) > absf(movement.x):
			_panel_scrolling = true
		if not _panel_scrolling and _panel_control is HSlider and absf(movement.x) > 12.0 and absf(movement.x) > absf(movement.y):
			_panel_slider_drag = true
		if _panel_scrolling:
			_scroll.scroll_vertical = _scroll_origin + roundi(_panel_origin.y - point.y)
		elif _panel_slider_drag:
			_move_slider(_panel_control, point)
		_panel_last = point
	elif event is InputEventScreenTouch and (not event.pressed or event.canceled):
		var control := _panel_control
		var activate: bool = not event.canceled and not _panel_scrolling and is_instance_valid(control) \
				and control == _panel_control_at(point) and _panel_origin.distance_to(point) < 18.0
		_cancel_panel_touch()
		if activate and control is HSlider:
			_move_slider(control, point)
		elif activate and control is BaseButton:
			if control.toggle_mode:
				control.button_pressed = not control.button_pressed
			control.pressed.emit()
	return true


func _panel_control_at(point: Vector2) -> Control:
	for control in _toolbar_controls:
		if control.is_visible_in_tree() and control.get_global_rect().has_point(point):
			return control
	if not _panel.visible or not _scroll.get_global_rect().has_point(point):
		return null
	for control in _panel_controls:
		if control.is_visible_in_tree() and control.get_global_rect().has_point(point):
			if control is BaseButton and control.disabled:
				continue
			return control
	return null


func _ui_contains(point: Vector2) -> bool:
	return (_panel.visible and _panel.get_global_rect().has_point(point)) \
			or _toolbar.get_global_rect().has_point(point)


func _move_slider(slider: HSlider, point: Vector2) -> void:
	var rect := slider.get_global_rect()
	var fraction: float = clampf((point.x - rect.position.x) / maxf(rect.size.x, 1.0), 0.0, 1.0)
	slider.value = lerpf(slider.min_value, slider.max_value, fraction)


func _cancel_panel_touch() -> void:
	_panel_touch = -99
	_panel_control = null
	_panel_scrolling = false
	_panel_slider_drag = false
	_panel_in_scroll = false


func _close() -> void:
	var error := layout.save()
	if error != OK:
		_status.text = "Não foi possível salvar (%d). Tente novamente." % error
		return
	close_requested.emit()


func _draw() -> void:
	if layout == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.005, 0.02, 0.04, 0.12))
	var font := ThemeDB.fallback_font
	for id in layout.get_ids():
		var rect := layout.get_rect(str(id), size)
		var color := Color(1.0, 0.85, 0.2) if str(id) == selected else Color(0.45, 0.8, 1.0, 0.65)
		var enabled := _element_enabled(str(id))
		if not enabled:
			color = Color(1.0, 0.4, 0.5, 0.8) if str(id) != selected else Color(1.0, 0.85, 0.2)
		draw_rect(rect, Color(color, 0.06))
		draw_rect(rect, color, false, 2.0 if str(id) == selected else 1.0)
		var label := layout.get_label(str(id)) + (" · oculto" if not enabled else "")
		draw_string(font, rect.position + Vector2(4, 15), label, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 8, 12, color)
		if str(id) == selected:
			draw_rect(Rect2(rect.end - Vector2(18, 18), Vector2(18, 18)), color)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_drag_id = -99
		_resizing = false
		_cancel_panel_touch()
