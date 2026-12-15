class_name MobileControls
extends Control
## A single input owner keeps the joystick and orbit fingers independent.
## move_vector uses screen axes: negative Y means forward.
## look_dragged is expressed in 720-high logical viewport pixels.

signal look_dragged(delta: Vector2)
signal movement_started
signal movement_ended
signal one_hand_changed(enabled: bool)
signal jump_requested
signal fire_pressed
signal fire_released
signal perspective_toggled
signal aim_pressed
signal aim_released
signal reload_requested
signal melee_requested
signal sprint_changed(enabled: bool)
signal crouch_changed(enabled: bool)
signal auto_run_changed(enabled: bool)

const Settings = preload("res://scripts/user_settings.gd")
const DEADZONE := 0.14
const NO_TOUCH := -1
const MOUSE_TOUCH := -2
const MOUSE_LOOK := -3
const MOUSE_FIRE := -4
const ONLINE_HUD_RECT := Rect2(0.0, 0.0, 360.0, 190.0)

var move_vector := Vector2.ZERO
var one_hand_enabled := false
var joystick_touch_id := NO_TOUCH
var look_touch_id := NO_TOUCH
var jump_touch_id := NO_TOUCH
var fire_touch_id := NO_TOUCH
var aim_touch_id := NO_TOUCH
var combat_enabled := false
var fire_held := false
var aim_held := false
var first_person_display := false
var aim_toggle_enabled := false
# Mobile buttons latch on a completed tap; these fields are requests, not velocity.
var sprint_held := false
var crouch_held := false
var auto_run_enabled := false
var flight_state := "ground"
var flight_jump_allowed := false


func set_flight_state(state: String, jump_allowed := false) -> void:
	if flight_state == state and flight_jump_allowed == jump_allowed: return
	flight_state = state
	flight_jump_allowed = jump_allowed
	queue_redraw()

var _button_touch_id := NO_TOUCH
var _camera_touch_id := NO_TOUCH
var _reload_touch_id := NO_TOUCH
var _melee_touch_id := NO_TOUCH
var _sprint_touch_id := NO_TOUCH
var _crouch_touch_id := NO_TOUCH
var _auto_run_touch_id := NO_TOUCH
var _safe_rect := Rect2()
var _button_rect := Rect2()
var _jump_center := Vector2.ZERO
var _jump_radius := 58.0
var _fire_center := Vector2.ZERO
var _fire_radius := 54.0
var _aim_center := Vector2.ZERO
var _aim_radius := 48.0
var _reload_center := Vector2.ZERO
var _reload_radius := 48.0
var _camera_rect := Rect2()
var _inventory_rect := Rect2()
var _aim_option_rect := Rect2(20.0, 190.0, 336.0, 48.0)
var _melee_center := Vector2.ZERO
var _melee_radius := 44.0
var _sprint_center := Vector2.ZERO
var _crouch_center := Vector2.ZERO
var _auto_run_center := Vector2.ZERO
var _auto_run_radius := 40.0
var _locomotion_radius := 42.0
var _rest_origin := Vector2.ZERO
var _joystick_origin := Vector2.ZERO
var _joystick_touch_origin := Vector2.ZERO
var _knob_offset := Vector2.ZERO
var _radius := 90.0
var _look_scale := 1.0
var _button_style: StyleBoxFlat
var input_blocked := false
var _hud_layout: HudLayout
var _reserved_rects: Array = []
var _dynamic_reservations := false
var _sprint_radius := 42.0
var _crouch_radius := 42.0
var _crosshair_rect := Rect2()
var _hint_rect := Rect2()
var _equipped_weapon := "rifle"
var _hostile_under_aim := false


func _t(portuguese: String, english: String) -> String:
	return Settings.tr_text(portuguese, english)


func set_equipped_weapon(id: String) -> void:
	if _equipped_weapon != id:
		_equipped_weapon = id
		queue_redraw()


func set_crosshair_hostile(hostile: bool) -> void:
	if _hostile_under_aim != hostile:
		_hostile_under_aim = hostile
		queue_redraw()


func toggle_auto_run() -> void:
	if input_blocked or not bool(Settings.get_value("auto_run_enabled", true)):
		return
	set_auto_run(not auto_run_enabled)


func set_auto_run(enabled: bool) -> void:
	enabled = enabled and bool(Settings.get_value("auto_run_enabled", true)) and not input_blocked
	if auto_run_enabled == enabled:
		return
	auto_run_enabled = enabled
	if enabled:
		set_sprinting(true)
	else:
		set_sprinting(false)
	auto_run_changed.emit(enabled)
	queue_redraw()


func cancel_auto_run() -> void:
	if not auto_run_enabled:
		return
	set_auto_run(false)
	set_sprinting(false)


func configure_hud_layout(registry: HudLayout) -> void:
	_hud_layout = registry
	_register_layout_defaults()
	_apply_hud_layout()
	if not _hud_layout.changed.is_connected(_on_layout_changed):
		_hud_layout.changed.connect(_on_layout_changed)


func set_input_blocked(blocked: bool) -> void:
	input_blocked = blocked
	if blocked:
		reset_input()


func set_reserved_rects(rectangles: Array) -> void:
	_dynamic_reservations = true
	_reserved_rects = rectangles.duplicate()


func _on_layout_changed(_id: String) -> void:
	_apply_hud_layout()


func _register_layout_defaults() -> void:
	if _hud_layout == null:
		return
	# Os limites de toque do layout antigo eram pixels físicos. O editor precisa
	# de bases lógicas estáveis para uma preferência não encolher em outra tela.
	var factor := size.y / 720.0
	var circles := {"joystick": [_rest_origin, 90.0, "Joystick"],
		"jump": [_jump_center, 57.6, "Pular"], "fire": [_fire_center, 54.0, "Atirar"],
		"aim": [_aim_center, 48.6, "Mira"], "reload": [_reload_center, 48.6, "Recarregar"],
		"melee": [_melee_center, 44.28, "Corpo a corpo"],
		"sprint": [_sprint_center, 46.0, "Correr"],
		"crouch": [_crouch_center, 46.0, "Agachar / deslizar"],
		"auto_run": [_auto_run_center, 40.0, "Corrida automática"]}
	for id in circles:
		var item: Array = circles[id]
		var radius := float(item[1]) * factor
		var default_rect := Rect2(Vector2(item[0]) - Vector2.ONE * radius, Vector2.ONE * radius * 2)
		if _hud_layout.has_method("default_rect"):
			var centralized: Rect2 = _hud_layout.default_rect(id, size)
			if centralized.has_area():
				default_rect = centralized
		_hud_layout.register(id, str(item[2]), default_rect, size)
	_hud_layout.register("camera", "Câmera 1ª / 3ª pessoa", Rect2(_camera_rect.get_center() - Vector2(70, 24) * factor, Vector2(140, 48) * factor), size)
	_hud_layout.register("one_hand", "Modo de uma mão", Rect2(_button_rect.get_center() - Vector2(92, 24) * factor, Vector2(184, 48) * factor), size, false)
	_hud_layout.register("crosshair", "Retículo de mira", Rect2(size * 0.5 - Vector2(18, 18) * factor, Vector2(36, 36) * factor), size)
	_hud_layout.register("look_hint", "Dica da câmera", Rect2(Vector2(size.x - 350 * factor, 140 * factor), Vector2(310, 28) * factor), size, false)


func _apply_hud_layout() -> void:
	if _hud_layout == null:
		return
	var rect := _hud_layout.get_rect("joystick", size)
	_rest_origin = rect.get_center()
	_radius = rect.size.x * 0.5
	if joystick_touch_id == NO_TOUCH:
		_joystick_origin = _rest_origin
	for id in ["jump", "fire", "aim", "reload", "melee", "sprint", "crouch", "auto_run"]:
		rect = _hud_layout.get_rect(id, size)
		set("_" + id + "_center", rect.get_center())
		set("_" + id + "_radius", minf(rect.size.x, rect.size.y) * 0.5)
	_button_rect = _hud_layout.get_rect("one_hand", size)
	_camera_rect = _hud_layout.get_rect("camera", size)
	_crosshair_rect = _hud_layout.get_rect("crosshair", size)
	_hint_rect = _hud_layout.get_rect("look_hint", size)
	queue_redraw()


func _element_visible(id: String) -> bool:
	return _hud_layout == null or _hud_layout.is_visible(id)


func _element_color(id: String, color: Color) -> Color:
	if _hud_layout != null:
		color.a *= _hud_layout.get_opacity(id)
	return color


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	_button_style = StyleBoxFlat.new()
	_button_style.bg_color = Color(0.10, 0.14, 0.17, 0.70)
	_button_style.set_corner_radius_all(12)
	_button_style.border_color = Color(1.0, 1.0, 1.0, 0.18)
	_button_style.set_border_width_all(1)
	resized.connect(_on_resized)
	_on_resized()
	aim_toggle_enabled = str(Settings.get_value("aim_mode", "hold")) == "toggle"


func is_moving_touch_active() -> bool:
	return joystick_touch_id != NO_TOUCH


func set_combat_enabled(enabled: bool) -> void:
	if combat_enabled == enabled:
		return
	combat_enabled = enabled
	reset_input()


func set_first_person_display(enabled: bool) -> void:
	if first_person_display != enabled:
		first_person_display = enabled
		queue_redraw()


func set_aim_toggle_enabled(enabled: bool) -> void:
	if aim_toggle_enabled == enabled:
		return
	aim_toggle_enabled = enabled
	Settings.set_value("aim_mode", "toggle" if enabled else "hold")
	clear_aim()
	queue_redraw()


func clear_aim() -> void:
	# A weapon switch, death or focus loss must never leave ADS latched.
	aim_touch_id = NO_TOUCH
	_set_aiming(false)


func set_sprinting(enabled: bool) -> void:
	var released_crouch: bool = enabled and crouch_held
	var changed: bool = sprint_held != enabled
	if enabled:
		crouch_held = false
	sprint_held = enabled
	if not enabled and auto_run_enabled:
		set_auto_run(false)
	if released_crouch:
		crouch_changed.emit(false)
	if changed:
		sprint_changed.emit(enabled)
	if changed or released_crouch:
		queue_redraw()


func set_crouching(enabled: bool) -> void:
	if enabled:
		cancel_auto_run()
	var released_sprint: bool = enabled and sprint_held
	var changed: bool = crouch_held != enabled
	if enabled:
		sprint_held = false
	crouch_held = enabled
	if released_sprint:
		sprint_changed.emit(false)
	if changed:
		crouch_changed.emit(enabled)
	if changed or released_sprint:
		queue_redraw()


func reset_input() -> void:
	var was_moving := joystick_touch_id != NO_TOUCH
	joystick_touch_id = NO_TOUCH
	look_touch_id = NO_TOUCH
	jump_touch_id = NO_TOUCH
	fire_touch_id = NO_TOUCH
	aim_touch_id = NO_TOUCH
	_set_firing(false)
	_set_aiming(false)
	cancel_auto_run()
	set_sprinting(false)
	set_crouching(false)
	_button_touch_id = NO_TOUCH
	_camera_touch_id = NO_TOUCH
	_reload_touch_id = NO_TOUCH
	_melee_touch_id = NO_TOUCH
	_sprint_touch_id = NO_TOUCH
	_crouch_touch_id = NO_TOUCH
	_auto_run_touch_id = NO_TOUCH
	move_vector = Vector2.ZERO
	_knob_offset = Vector2.ZERO
	_joystick_origin = _rest_origin
	if was_moving:
		movement_ended.emit()
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT \
			or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT \
			or what == NOTIFICATION_APPLICATION_PAUSED \
			or what == NOTIFICATION_PAUSED:
		reset_input()


func _on_resized() -> void:
	_safe_rect = Rect2(Vector2.ZERO, size)
	# Android reports physical pixels; input and drawing use viewport coordinates.
	if OS.has_feature("android") or OS.has_feature("ios"):
		var window_size := Vector2(DisplayServer.window_get_size())
		var physical_safe := DisplayServer.get_display_safe_area()
		if window_size.x > 0.0 and window_size.y > 0.0 and physical_safe.has_area():
			var factor := size / window_size
			var candidate := Rect2(Vector2(physical_safe.position) * factor,
					Vector2(physical_safe.size) * factor)
			_safe_rect = _safe_rect.intersection(candidate)
	_radius = clampf(minf(size.x, size.y) * 0.125, 72.0, 96.0)
	_rest_origin = Vector2(_safe_rect.position.x + _radius + 34.0,
			_safe_rect.end.y - _radius - 34.0)
	_button_rect = Rect2(Vector2(_safe_rect.end.x - 204.0,
			_safe_rect.position.y + 20.0), Vector2(184.0, 48.0))
	_jump_radius = clampf(minf(size.x, size.y) * 0.08, 52.0, 64.0)
	_jump_center = _safe_rect.end - Vector2(_jump_radius + 36.0, _jump_radius + 38.0)
	_fire_radius = clampf(minf(size.x, size.y) * 0.075, 50.0, 60.0)
	_fire_center = _jump_center - Vector2(0.0, 175.0)
	_aim_radius = _fire_radius * 0.9
	_reload_radius = _fire_radius * 0.9
	_aim_center = _fire_center - Vector2(135.0, 0.0)
	_reload_center = _jump_center - Vector2(135.0, 0.0)
	_melee_radius = _fire_radius * 0.82
	_melee_center = _fire_center - Vector2(0.0, 142.0)
	var inventory_width := minf(size.x * 0.38, 456.0)
	_inventory_rect = Rect2(Vector2(size.x * 0.5 - inventory_width * 0.5 - 8.0,
			size.y - 210.0), Vector2(inventory_width + 16.0, 210.0))
	# Locomotion buttons stay between the header and the resting joystick.
	# They occupy the left margin, outside the centered inventory and combat pad.
	_locomotion_radius = clampf(minf(size.x, size.y) * 0.066, 42.0, 46.0)
	var locomotion_y: float = _rest_origin.y - _radius - _locomotion_radius - 20.0
	_sprint_center = Vector2(_safe_rect.position.x + _locomotion_radius + 34.0, locomotion_y)
	_crouch_center = _sprint_center + Vector2(_locomotion_radius * 2.0 + 48.0, 0.0)
	_auto_run_radius = _locomotion_radius * 0.78
	_auto_run_center = Vector2(_rest_origin.x, locomotion_y - _locomotion_radius - _auto_run_radius - 16.0)
	_camera_rect = Rect2(Vector2(_safe_rect.end.x - 360.0,
			_safe_rect.position.y + 20.0), Vector2(140.0, 48.0))
	# Keep the room/health panel usable when an editor window is narrow.
	if _camera_rect.intersects(ONLINE_HUD_RECT):
		_camera_rect.position.y = maxf(_safe_rect.position.y + 20.0, ONLINE_HUD_RECT.end.y + 12.0)
	_look_scale = 720.0 / maxf(size.y, 1.0)
	_sprint_radius = _locomotion_radius
	_crouch_radius = _locomotion_radius
	_crosshair_rect = Rect2(size * 0.5 - Vector2(18, 18), Vector2(36, 36))
	_hint_rect = Rect2(Vector2(size.x - 350, 140), Vector2(310, 28))
	_register_layout_defaults()
	_apply_hud_layout()
	reset_input()


func _input(event: InputEvent) -> void:
	if get_tree().paused or input_blocked:
		return
	if event is InputEventKey:
		if InputMap.has_action("crouch") and event.is_action_pressed("crouch") and not event.echo:
			set_crouching(not crouch_held)
			get_viewport().set_input_as_handled()
			return
		if aim_toggle_enabled and combat_enabled and event.is_action_pressed("aim") and not event.echo:
			_set_aiming(not aim_held)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and not touch.canceled:
			_begin_touch(touch.index, touch.position)
		else:
			_end_touch(touch.index, touch.position, touch.canceled)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		_drag_touch(drag.index, drag.position, drag.relative)
	elif event is InputEventMouseButton:
		# Project settings also disable emulation; guard here for external hosts.
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		var mouse_button := event as InputEventMouseButton
		if mouse_button.button_index == MOUSE_BUTTON_LEFT:
			if mouse_button.pressed:
				if _owns_pointer(MOUSE_TOUCH) or _owns_pointer(MOUSE_FIRE):
					return
				if _in_online_hud(mouse_button.position):
					return
				if _in_fire_button(mouse_button.position):
					_begin_fire(MOUSE_FIRE)
				elif _in_action_button(mouse_button.position) \
						or _in_joystick_region(mouse_button.position):
					_begin_touch(MOUSE_TOUCH, mouse_button.position)
				elif combat_enabled and not _in_online_hud(mouse_button.position):
					_begin_fire(MOUSE_FIRE)
			else:
				_end_touch(MOUSE_TOUCH, mouse_button.position, false)
				_end_touch(MOUSE_FIRE, mouse_button.position, false)
		elif mouse_button.button_index == MOUSE_BUTTON_RIGHT:
			if mouse_button.pressed:
				if not _owns_pointer(MOUSE_LOOK) and not _in_action_button(mouse_button.position) \
						and not _in_online_hud(mouse_button.position):
					if look_touch_id == NO_TOUCH:
						look_touch_id = MOUSE_LOOK
					_begin_aim(MOUSE_LOOK)
			else:
				_end_touch(MOUSE_LOOK, mouse_button.position, false)
	elif event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		var mouse_motion := event as InputEventMouseMotion
		# Independent button masks allow desktop testing of movement + orbit.
		if mouse_motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
			if joystick_touch_id == MOUSE_TOUCH:
				_update_joystick(mouse_motion.position)
		if mouse_motion.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			if look_touch_id == MOUSE_LOOK:
				look_dragged.emit(mouse_motion.relative * _look_scale)


func _in_joystick_region(point: Vector2) -> bool:
	if not _element_visible("joystick"):
		return false
	if _hud_layout != null and _hud_layout.is_customized("joystick"):
		return _hud_layout.get_rect("joystick", size).has_point(point)
	return point.distance_squared_to(_rest_origin) <= pow(_radius * 1.12, 2.0)


func _in_jump_button(point: Vector2) -> bool:
	return _element_visible("jump") and point.distance_squared_to(_jump_center) <= _jump_radius * _jump_radius


func _in_fire_button(point: Vector2) -> bool:
	return _element_visible("fire") and combat_enabled and point.distance_squared_to(_fire_center) <= _fire_radius * _fire_radius


func _in_aim_button(point: Vector2) -> bool:
	return _element_visible("aim") and combat_enabled and point.distance_squared_to(_aim_center) <= _aim_radius * _aim_radius


func _in_reload_button(point: Vector2) -> bool:
	return _element_visible("reload") and combat_enabled and point.distance_squared_to(_reload_center) <= _reload_radius * _reload_radius


func _in_melee_button(point: Vector2) -> bool:
	return _element_visible("melee") and combat_enabled and point.distance_squared_to(_melee_center) <= _melee_radius * _melee_radius


func _in_sprint_button(point: Vector2) -> bool:
	return _element_visible("sprint") and point.distance_squared_to(_sprint_center) <= _sprint_radius * _sprint_radius


func _in_crouch_button(point: Vector2) -> bool:
	return _element_visible("crouch") and point.distance_squared_to(_crouch_center) <= _crouch_radius * _crouch_radius


func _in_auto_run_button(point: Vector2) -> bool:
	return _element_visible("auto_run") and point.distance_squared_to(_auto_run_center) <= _auto_run_radius * _auto_run_radius


func _in_camera_button(point: Vector2) -> bool:
	return _element_visible("camera") and combat_enabled and _camera_rect.has_point(point)


func _in_action_button(point: Vector2) -> bool:
	return (_element_visible("one_hand") and _button_rect.has_point(point)) or _in_jump_button(point) \
			or _in_fire_button(point) or _in_aim_button(point) \
			or _in_reload_button(point) or _in_camera_button(point) or _in_melee_button(point) \
			or _in_sprint_button(point) or _in_crouch_button(point) \
			or _in_auto_run_button(point)


func _in_online_hud(point: Vector2) -> bool:
	if not combat_enabled:
		return false
	if _dynamic_reservations:
		for rectangle in _reserved_rects:
			if Rect2(rectangle).has_point(point):
				return true
		return false
	return ONLINE_HUD_RECT.has_point(point) or _inventory_rect.has_point(point) or _aim_option_rect.has_point(point)


func _owns_pointer(id: int) -> bool:
	return id == joystick_touch_id or id == look_touch_id or id == jump_touch_id \
			or id == fire_touch_id or id == aim_touch_id or id == _button_touch_id \
			or id == _camera_touch_id or id == _reload_touch_id or id == _melee_touch_id \
			or id == _sprint_touch_id or id == _crouch_touch_id \
			or id == _auto_run_touch_id


func _begin_fire(id: int) -> void:
	if combat_enabled and fire_touch_id == NO_TOUCH:
		fire_touch_id = id
		_set_firing(true)


func _set_firing(held: bool) -> void:
	if fire_held == held:
		return
	fire_held = held
	if held:
		fire_pressed.emit()
	else:
		fire_released.emit()
	queue_redraw()


func _begin_aim(id: int) -> void:
	if combat_enabled and aim_touch_id == NO_TOUCH:
		aim_touch_id = id
		_set_aiming(not aim_held if aim_toggle_enabled else true)


func _set_aiming(held: bool) -> void:
	if aim_held == held:
		return
	aim_held = held
	if held:
		cancel_auto_run()
	if held:
		aim_pressed.emit()
	else:
		aim_released.emit()
	queue_redraw()


func _begin_touch(id: int, point: Vector2) -> void:
	# Cada dedo mantém seu dono até soltar, mesmo atravessando outros botões.
	if input_blocked or get_tree().paused:
		return
	if _owns_pointer(id):
		return
	if _in_online_hud(point):
		return
	if _in_auto_run_button(point):
		if _auto_run_touch_id == NO_TOUCH:
			_auto_run_touch_id = id
			queue_redraw()
		return
	if _in_sprint_button(point):
		if _sprint_touch_id == NO_TOUCH:
			_sprint_touch_id = id
			queue_redraw()
		return
	if _in_crouch_button(point):
		if _crouch_touch_id == NO_TOUCH:
			_crouch_touch_id = id
			queue_redraw()
		return
	if _in_fire_button(point):
		_begin_fire(id)
		return
	if _in_aim_button(point):
		_begin_aim(id)
		return
	if _in_melee_button(point):
		if _melee_touch_id == NO_TOUCH:
			_melee_touch_id = id
			melee_requested.emit()
			queue_redraw()
		return
	if _in_reload_button(point):
		if _reload_touch_id == NO_TOUCH:
			_reload_touch_id = id
			reload_requested.emit()
			queue_redraw()
		return
	if _in_camera_button(point):
		if _camera_touch_id == NO_TOUCH:
			_camera_touch_id = id
			perspective_toggled.emit()
			queue_redraw()
		return
	if _in_jump_button(point):
		if jump_touch_id == NO_TOUCH:
			jump_touch_id = id
			jump_requested.emit()
			queue_redraw()
		return
	if _element_visible("one_hand") and _button_rect.has_point(point):
		if _button_touch_id == NO_TOUCH:
			_button_touch_id = id
		return
	if _in_joystick_region(point):
		if joystick_touch_id == NO_TOUCH:
			joystick_touch_id = id
			# A base permanece fixa, acima das barras, em qualquer toque.
			_joystick_touch_origin = _rest_origin
			_joystick_origin = _rest_origin
			_knob_offset = Vector2.ZERO
			move_vector = Vector2.ZERO
			movement_started.emit()
			_update_joystick(point)
			queue_redraw()
		return
	if look_touch_id == NO_TOUCH:
		look_touch_id = id


func _drag_touch(id: int, point: Vector2, relative: Vector2) -> void:
	if id == aim_touch_id or id == fire_touch_id:
		# ADS e tiro continuam pressionados; o arraste desses dedos também mira.
		# Nenhum dedo é transferido ao analógico ao atravessar sua região.
		look_dragged.emit(relative * _look_scale)
	elif id == jump_touch_id \
			or id == _camera_touch_id or id == _reload_touch_id or id == _button_touch_id \
			or id == _melee_touch_id or id == _sprint_touch_id or id == _crouch_touch_id or id == _auto_run_touch_id:
		return
	elif id == joystick_touch_id:
		_update_joystick(point)
	elif id == look_touch_id:
		look_dragged.emit(relative * _look_scale)


func _end_touch(id: int, point: Vector2, canceled: bool) -> void:
	if id == _auto_run_touch_id:
		_auto_run_touch_id = NO_TOUCH
		if not canceled and _in_auto_run_button(point):
			toggle_auto_run()
		queue_redraw()
	if id == _sprint_touch_id:
		_sprint_touch_id = NO_TOUCH
		if not canceled and _in_sprint_button(point):
			set_sprinting(not sprint_held)
		queue_redraw()
	if id == _crouch_touch_id:
		_crouch_touch_id = NO_TOUCH
		if not canceled and _in_crouch_button(point):
			set_crouching(not crouch_held)
		queue_redraw()
	if id == fire_touch_id:
		fire_touch_id = NO_TOUCH
		_set_firing(false)
	if id == aim_touch_id:
		aim_touch_id = NO_TOUCH
		if canceled or not aim_toggle_enabled:
			_set_aiming(false)
	if id == _melee_touch_id:
		_melee_touch_id = NO_TOUCH
		queue_redraw()
	if id == _camera_touch_id:
		_camera_touch_id = NO_TOUCH
		queue_redraw()
	if id == _reload_touch_id:
		_reload_touch_id = NO_TOUCH
		queue_redraw()
	if id == jump_touch_id:
		jump_touch_id = NO_TOUCH
		queue_redraw()
	if id == _button_touch_id:
		_button_touch_id = NO_TOUCH
		if not canceled and _button_rect.has_point(point):
			one_hand_enabled = not one_hand_enabled
			one_hand_changed.emit(one_hand_enabled)
			queue_redraw()
	if id == joystick_touch_id:
		joystick_touch_id = NO_TOUCH
		move_vector = Vector2.ZERO
		_knob_offset = Vector2.ZERO
		_joystick_origin = _rest_origin
		movement_ended.emit()
		queue_redraw()
	if id == look_touch_id:
		look_touch_id = NO_TOUCH


func _update_joystick(point: Vector2) -> void:
	var displacement := (point - _joystick_touch_origin) / _radius
	var amount := minf(displacement.length(), 1.0)
	var direction := displacement.normalized()
	_knob_offset = direction * amount * _radius
	if amount <= DEADZONE:
		move_vector = Vector2.ZERO
	else:
		move_vector = direction * ((amount - DEADZONE) / (1.0 - DEADZONE))
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	if font == null:
		return
	if _element_visible("joystick"):
		var active := joystick_touch_id != NO_TOUCH
		draw_circle(_joystick_origin, _radius, _element_color("joystick", Color(0.03, 0.04, 0.07, 0.30 if active else 0.18)))
		draw_arc(_joystick_origin, _radius, 0, TAU, 64, _element_color("joystick", Color(1, 1, 1, 0.30 if active else 0.18)), 1.5, true)
		if active and _knob_offset.length() > 2.0:
			var heading := _knob_offset.angle()
			draw_arc(_joystick_origin, _radius - 3.0, heading - 0.45, heading + 0.45, 16, _element_color("joystick", Color(1, 1, 1, 0.75)), 3, true)
		var knob := _joystick_origin + _knob_offset
		draw_circle(knob + Vector2(0, 2), _radius * 0.30, _element_color("joystick", Color(0, 0, 0, 0.18)))
		draw_circle(knob, _radius * 0.30, _element_color("joystick", Color(1, 1, 1, 0.78 if active else 0.42)))
	_draw_control_circle(font, "sprint", _sprint_center, _sprint_radius, "CORRER", "»", sprint_held or _sprint_touch_id != NO_TOUCH)
	_draw_control_circle(font, "auto_run", _auto_run_center, _auto_run_radius, "AUTO", "⇈", auto_run_enabled or _auto_run_touch_id != NO_TOUCH)
	_draw_control_circle(font, "crouch", _crouch_center, _crouch_radius, "AGACHAR", "⌄", crouch_held or _crouch_touch_id != NO_TOUCH)
	var jump_label := "PULAR"
	var jump_icon := "↑"
	if flight_state == "ship":
		jump_label = "SALTAR" if flight_jump_allowed else "AGUARDE"
		jump_icon = "↓"
	elif flight_state in ["fall","glide"]:
		jump_label = "PLANADOR" if flight_state == "fall" else ("RECOLHER" if flight_jump_allowed else "PLANANDO")
		jump_icon = "◇"
	_draw_control_circle(font, "jump", _jump_center, _jump_radius, jump_label, jump_icon, jump_touch_id != NO_TOUCH)
	if combat_enabled:
		if _element_visible("crosshair"):
			var center := _crosshair_rect.get_center()
			var factor := _crosshair_rect.size.x / 36.0
			if _equipped_weapon in ["shotgun", "tactical_shotgun"]:
				# Quatro cantos deixam clara a região maior de dispersão da escopeta.
				for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
					var at: Vector2 = center + corner * 25 * factor
					var color := _element_color("crosshair", Color(1.0, 0.16, 0.14, 0.98) if _hostile_under_aim else Color(1, 1, 1, 0.95))
					draw_line(at, at - Vector2(corner.x * 10 * factor, 0), Color(0, 0, 0, color.a * 0.7), 4 * factor, true)
					draw_line(at, at - Vector2(0, corner.y * 10 * factor), Color(0, 0, 0, color.a * 0.7), 4 * factor, true)
					draw_line(at, at - Vector2(corner.x * 10 * factor, 0), color, 2 * factor, true)
					draw_line(at, at - Vector2(0, corner.y * 10 * factor), color, 2 * factor, true)
				factor *= 1.3
			for direction in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				draw_line(center + direction * 5 * factor, center + direction * 13 * factor, _element_color("crosshair", Color(0.02, 0.06, 0.1, 0.7)), 4 * factor, true)
				draw_line(center + direction * 5 * factor, center + direction * 13 * factor, _element_color("crosshair", Color(1.0, 0.16, 0.14, 0.98) if _hostile_under_aim else Color(1, 1, 1, 0.95)), 2 * factor, true)
		_draw_control_circle(font, "fire", _fire_center, _fire_radius, "ATIRAR", "⊕", fire_held)
		_draw_control_circle(font, "aim", _aim_center, _aim_radius, "MIRA", "◎", aim_held)
		_draw_control_circle(font, "reload", _reload_center, _reload_radius, "RECARGA", "↻", _reload_touch_id != NO_TOUCH)
		_draw_control_circle(font, "melee", _melee_center, _melee_radius, "MELEE", "✦", _melee_touch_id != NO_TOUCH)
		_draw_chip(font, "camera", _camera_rect, _t("1ª pessoa", "1st person") if first_person_display else _t("3ª pessoa", "3rd person"))
	_draw_chip(font, "one_hand", _button_rect, _t("1 mão: ligada", "1 hand: on") if one_hand_enabled else _t("1 mão: desligada", "1 hand: off"))
	if _element_visible("look_hint"):
		draw_string(font, _hint_rect.position + Vector2(0, _hint_rect.size.y * 0.7), _t("Câmera acompanha", "Camera follows") if one_hand_enabled else _t("Arraste para olhar", "Drag to look"), HORIZONTAL_ALIGNMENT_CENTER, _hint_rect.size.x, 15, _element_color("look_hint", Color(1, 1, 1, 0.6)))


func _draw_control_circle(font: Font, id: String, center: Vector2, radius: float, label: String, glyph: String, active: bool) -> void:
	if str(Settings.get_value("language", "pt")) == "en":
		label = str({"sprint": "SPRINT", "crouch": "CROUCH", "jump": "JUMP", "fire": "FIRE", "aim": "AIM", "reload": "RELOAD", "melee": "MELEE"}.get(id, label))
	if not _element_visible(id):
		return
	# Botão minimalista: disco de vidro, aro fino, ícone grande e legenda discreta.
	var fill := Color(0.03, 0.04, 0.07, 0.34)
	var ring := Color(1, 1, 1, 0.22)
	var ink := Color(1, 1, 1, 0.92)
	if active:
		fill = Color(1, 1, 1, 0.82)
		ring = Color(1, 1, 1, 0.95)
		ink = Color(0.05, 0.06, 0.09, 0.95)
	if id == "fire":
		fill = Color(1.0, 0.32, 0.28, 0.88) if active else Color(0.06, 0.03, 0.04, 0.38)
		ring = Color(1.0, 0.42, 0.38, 0.95 if active else 0.62)
		ink = Color.WHITE
	draw_circle(center + Vector2(0, 2), radius, _element_color(id, Color(0, 0, 0, 0.10)))
	draw_circle(center, radius, _element_color(id, fill))
	draw_arc(center, radius - 0.75, 0, TAU, 64, _element_color(id, ring), 1.5, true)
	var glyph_size := maxi(14, roundi(radius * 0.74))
	var width := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, glyph_size).x
	draw_string(font, center + Vector2(-width * 0.5, glyph_size * 0.30 - radius * 0.10), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, glyph_size, _element_color(id, ink))
	var font_size := maxi(7, roundi(radius * 0.21))
	width = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, center + Vector2(-width * 0.5, radius * 0.58), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, _element_color(id, Color(ink, ink.a * 0.62)))


func _draw_chip(font: Font, id: String, rect: Rect2, caption: String) -> void:
	if not _element_visible(id):
		return
	HudStyle.pill(self, rect, _element_color(id, HudStyle.GLASS), _element_color(id, HudStyle.EDGE))
	HudStyle.text_centered(self, font, rect.get_center(), caption, maxi(8, roundi(rect.size.y * 0.33)), _element_color(id, HudStyle.TEXT), rect.size.x - 12)
