class_name HudLayout
extends RefCounted
## Um registro compartilhado governa desenho, hitboxes e preferências do HUD.

signal changed(id: String)

const PATH := "user://omega_x_hud_008.cfg"
const SafeConfig = preload("res://scripts/safe_config_023.gd")
const MIN_SCALE := 0.45
const MAX_SCALE := 2.4
static var safe_area_override := Rect2()
var _layout_revision := 0
var _position_fixes: Array = []
var _repair_save_pending := false
var _defaults: Dictionary = {}
var _saved: Dictionary = {}
var _options := {"ammo_mode": 1, "zombie_mode": 1, "room_mode": 1, "show_empty_zombies": 0}


func _init() -> void:
	var config := ConfigFile.new()
	if SafeConfig.read(config, PATH) != OK:
		return
	_layout_revision = int(config.get_value("meta", "layout_revision", 0))
	_position_fixes = config.get_value("meta", "position_fixes_011", [])
	for section in config.get_sections():
		if section == "meta":
			continue
		if section == "options":
			for key in _options:
				_options[key] = clampi(int(config.get_value(section, key, _options[key])), 0, 2)
		else:
			var point: Variant = config.get_value(section, "center", Vector2(0.5, 0.5))
			if not point is Vector2 or not point.is_finite():
				continue
			var scale_value := float(config.get_value(section, "scale", 1.0))
			var opacity_value := float(config.get_value(section, "opacity", 1.0))
			if not is_finite(scale_value) or not is_finite(opacity_value):
				continue
			_saved[section] = {"center": point.clamp(Vector2.ZERO, Vector2.ONE),
					"scale": clampf(scale_value, MIN_SCALE, MAX_SCALE),
					"opacity": clampf(opacity_value, 0.0, 1.0),
					"visible": bool(config.get_value(section, "visible", true))}


func register(id: String, label: String, rectangle: Rect2, viewport_size: Vector2, shown: bool = true) -> void:
	var extent := Vector2(maxf(viewport_size.x, 1.0), maxf(viewport_size.y, 1.0))
	var original := rectangle
	var modern := default_rect(id, viewport_size)
	if modern.has_area():
		rectangle = modern
	# Atualiza apenas os centros do agrupamento antigo padrão. Posições manuais
	# continuam salvas; a escala passa a atuar sobre a nova base compacta.
	var compact_key := "compact_map_014_"+id
	if id in ["minimap","map_toggle","match_stats","room"] and compact_key not in _position_fixes:
		var safe := safe_rect(viewport_size)
		var factor := viewport_size.y/720.0
		var logical_width := safe.size.x/factor
		var previous: Dictionary = {"minimap":Rect2(logical_width-236,4,232,260),"map_toggle":Rect2(logical_width-236,270,92,32),"match_stats":Rect2(logical_width-138,270,134,32),"room":Rect2(logical_width-236,308,232,42)}
		var old_rect: Rect2 = previous[id]
		var previous_center := (safe.position+old_rect.get_center()*factor)/extent
		if _saved.has(id) and Vector2(_saved[id].center).distance_to(previous_center)<0.004:
			_saved[id].center = rectangle.get_center()/extent
		_position_fixes.append(compact_key)
		if not _repair_save_pending:
			_repair_save_pending = true
			call_deferred("_save_position_repairs")
	# Corrige também instalações com o HUD antigo já salvo, sem resetar o resto.
	if id in ["camera", "one_hand", "hud_settings", "leave", "look_hint", "emote_button", "interact"] and id not in _position_fixes:
		var repaired: Dictionary = _saved.get(id, {}).duplicate(true)
		repaired.center = rectangle.get_center() / extent
		if id == "look_hint":
			repaired.visible = false
		if id == "emote_button":
			repaired.scale = 1.0
		_saved[id] = repaired
		_position_fixes.append(id)
		if not _repair_save_pending:
			_repair_save_pending = true
			call_deferred("_save_position_repairs")
	if _layout_revision < 1 and _saved.has(id):
		var old: Vector2 = _saved[id].center
		var legacy := legacy_center(id)
		if old.distance_to(original.get_center() / extent) < 0.003 or (legacy != Vector2(-1, -1) and old.distance_to(legacy) < 0.003):
			_saved[id].center = rectangle.get_center() / extent
	_defaults[id] = {"label": label, "center": rectangle.get_center() / extent,
			"base_size": rectangle.size * (720.0 / extent.y), "scale": 1.0,
			"opacity": 1.0, "visible": shown}


func get_ids() -> Array:
	return _defaults.keys()


func has_element(id: String) -> bool:
	return _defaults.has(id)


func get_label(id: String) -> String:
	return str(_defaults.get(id, {}).get("label", id))


func get_state(id: String) -> Dictionary:
	var state: Dictionary = _defaults.get(id, {}).duplicate(true)
	state.merge(_saved.get(id, {}), true)
	return state


func get_rect(id: String, viewport_size: Vector2) -> Rect2:
	if not _defaults.has(id):
		return Rect2()
	var state := get_state(id)
	var dimensions: Vector2 = Vector2(state.base_size) * (viewport_size.y / 720.0) * float(state.scale)
	dimensions *= minf(1.0, minf(viewport_size.x / maxf(1, dimensions.x), viewport_size.y / maxf(1, dimensions.y)))
	var center: Vector2 = Vector2(state.center) * viewport_size
	var safe := safe_rect(viewport_size) if id not in ["damage", "respawn", "hit_marker", "crosshair"] else Rect2(Vector2.ZERO, viewport_size)
	dimensions = dimensions.min(safe.size)
	var at := (center - dimensions * 0.5).clamp(safe.position, (safe.end - dimensions).max(safe.position))
	return Rect2(at, dimensions)


func is_visible(id: String) -> bool:
	return bool(get_state(id).get("visible", true))


func get_opacity(id: String) -> float:
	return float(get_state(id).get("opacity", 1.0))


func is_customized(id: String) -> bool:
	return _saved.has(id)


func update(id: String, values: Dictionary) -> void:
	if not _defaults.has(id):
		return
	var state := get_state(id)
	for key in ["center", "scale", "opacity", "visible"]:
		if not values.has(key):
			continue
		if key == "center":
			var point: Variant = values[key]
			if point is Vector2 and point.is_finite():
				state[key] = point.clamp(Vector2.ZERO, Vector2.ONE)
		elif key in ["scale", "opacity"]:
			var number := float(values[key])
			if is_finite(number):
				state[key] = clampf(number, MIN_SCALE, MAX_SCALE) if key == "scale" else clampf(number, 0.0, 1.0)
		else:
			state[key] = bool(values[key])
	_saved[id] = {"center": state.center, "scale": state.scale,
			"opacity": state.opacity, "visible": state.visible}
	changed.emit(id)


func move_pixels(id: String, center: Vector2, viewport_size: Vector2) -> void:
	update(id, {"center": center / viewport_size.max(Vector2.ONE)})


func resize_pixels(id: String, dimensions: Vector2, viewport_size: Vector2) -> void:
	var base: Vector2 = _defaults[id].base_size * (viewport_size.y / 720.0)
	update(id, {"scale": maxf(dimensions.x / maxf(base.x, 1.0), dimensions.y / maxf(base.y, 1.0))})


func get_option(key: String) -> int:
	return int(_options.get(key, 1))


func set_option(key: String, value: int) -> void:
	if _options.has(key):
		_options[key] = clampi(value, 0, 2)
		changed.emit("")


func reset_element(id: String) -> void:
	_saved.erase(id)
	changed.emit(id)


func reset_all() -> void:
	_saved.clear()
	_options = {"ammo_mode": 1, "zombie_mode": 1, "room_mode": 1, "show_empty_zombies": 0}
	changed.emit("")


func save() -> Error:
	var config := ConfigFile.new()
	_layout_revision = 2
	config.set_value("meta", "layout_revision", 2)
	config.set_value("meta", "position_fixes_011", _position_fixes)
	for id in _saved:
		for key in _saved[id]:
			config.set_value(id, key, _saved[id][key])
	for key in _options:
		config.set_value("options", key, _options[key])
	return SafeConfig.write(config, PATH)


func _save_position_repairs() -> void:
	_repair_save_pending = false
	save()


static func safe_rect(viewport_size: Vector2) -> Rect2:
	var safe := Rect2(Vector2.ZERO, viewport_size)
	if safe_area_override.has_area():
		safe = safe.intersection(safe_area_override)
	elif OS.has_feature("android") or OS.has_feature("ios"):
		var physical := Rect2(DisplayServer.get_display_safe_area())
		var window := Rect2(Vector2(DisplayServer.window_get_position()), Vector2(DisplayServer.window_get_size()))
		if physical.has_area() and window.has_area():
			var clipped := physical.intersection(window)
			if clipped.has_area():
				var ratio := viewport_size / window.size
				safe = Rect2((clipped.position - window.position) * ratio, clipped.size * ratio)
	var inset := 12.0 * viewport_size.y / 720.0
	return safe.grow(-inset)


static func default_rect(id: String, viewport_size: Vector2) -> Rect2:
	var safe := safe_rect(viewport_size)
	var f := viewport_size.y / 720.0
	var logical := safe.size / f
	var w := logical.x
	var h := logical.y
	var rect := Rect2()
	var rectangles := {
		"health": Rect2(4, h - 96, 246, 40), "shield": Rect2(4, h - 52, 246, 40),
		"joystick": Rect2(16, h - 288, 164, 164),
		"auto_run": Rect2(58, h - 386, 68, 68), "sprint": Rect2(196, h - 292, 64, 64),
		"minimap": Rect2(w - 188, 4, 184, 208), "map_toggle": Rect2(w - 188, 218, 76, 30),
		"match_stats": Rect2(w - 106, 218, 102, 30), "room": Rect2(w - 188, 254, 184, 38),
		"compass": Rect2((w - 320) * 0.5, 4, 320, 42),
		"fire": Rect2(w - 144, h - 330, 104, 104), "aim": Rect2(w - 248, h - 322, 84, 84),
		"jump": Rect2(w - 140, h - 206, 80, 80), "crouch": Rect2(w - 248, h - 204, 76, 76),
		"reload": Rect2(w - 350, h - 202, 72, 72), "melee": Rect2(w - 350, h - 318, 72, 72),
		"interact": Rect2(w - 452, h - 412, 72, 72), "consume": Rect2(w - 452, h - 318, 72, 72),
		"grenade": Rect2(w - 452, h - 202, 72, 72), "emote_button": Rect2(w - 350, h - 412, 72, 72),
		"inventory": Rect2(w - 500, h - 72, 78, 62), "ammo": Rect2(w - 284, h - 116, 280, 38),
		"hud_settings": Rect2(132, 52, 118, 34), "aim_mode": Rect2(132, 4, 120, 38),
		"camera": Rect2(4, 4, 118, 42), "leave": Rect2(260, 52, 74, 34),
		"fps": Rect2((w - 70) * 0.5, 52, 70, 18),
		"zombies": Rect2(4, 102, 250, 40), "chat_toggle": Rect2(4, 148, 86, 36),
		"squad_button": Rect2(100, 148, 112, 36), "chat": Rect2(320, 102, 290, 130),
		"feed": Rect2(4, 192, 310, 100), "one_hand": Rect2(4, 52, 118, 34),
		"look_hint": Rect2(4, h - 326, 246, 24)
	}
	if id.begins_with("slot_"):
		var index := clampi(int(id.trim_prefix("slot_")), 0, 5)
		rect = Rect2(w - 410 + index * 69, h - 72, 64, 62)
	elif rectangles.has(id):
		rect = rectangles[id]
	else:
		return Rect2()
	var result := Rect2(safe.position + rect.position * f, rect.size * f)
	# Em telas estreitas (4:3) a coluna direita alcança o centro. Nenhum
	# controle padrão pode cobrir o retículo: ele se afasta na vertical, para
	# cima ou para baixo conforme o lado em que já estava, mantendo a coluna.
	var reticle := Rect2(viewport_size * 0.5 - Vector2(24, 24) * f, Vector2(48, 48) * f)
	if result.intersects(reticle):
		if result.get_center().y < reticle.get_center().y:
			result.position.y = reticle.position.y - 6.0 * f - result.size.y
		else:
			result.position.y = reticle.end.y + 6.0 * f
	return result


static func legacy_center(id: String) -> Vector2:
	var entries := {"health":Vector2(129,42), "room":Vector2(129,100), "leave":Vector2(281,98),
		"ammo":Vector2(640,613), "zombies":Vector2(640,34), "inventory":Vector2(640,532),
		"hud_settings":Vector2(79,157), "aim_mode":Vector2(228,157), "minimap":Vector2(409,167),
		"map_toggle":Vector2(409,37), "match_stats":Vector2(875,102), "emote_button":Vector2(390,595),
		"joystick":Vector2(124,596), "jump":Vector2(1186.4,624.4), "fire":Vector2(1186.4,449.4),
		"aim":Vector2(1051.4,449.4), "reload":Vector2(1051.4,624.4), "melee":Vector2(1186.4,307.4),
		"sprint":Vector2(80,440), "crouch":Vector2(220,440), "camera":Vector2(990,44)}
	if id.begins_with("slot_"):
		return Vector2(444.0 + clampi(int(id.trim_prefix("slot_")), 0, 5) * 76.8333, 675) / Vector2(1280,720)
	return Vector2(entries[id]) / Vector2(1280,720) if entries.has(id) else Vector2(-1,-1)
