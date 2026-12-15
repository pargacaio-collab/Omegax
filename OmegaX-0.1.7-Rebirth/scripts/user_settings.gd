class_name OmegaSettings
extends RefCounted

const PATH := "user://omega_x_settings_009.cfg"
const SafeConfig = preload("res://scripts/safe_config_023.gd")
# Rendering cadence is independent from visual quality and the 60 Hz simulation.
const FPS_LIMITS := [30, 60, 90, 120, 0]
const DEFAULTS := {"language": "pt", "camera_sensitivity": 1.0, "aim_sensitivity": 0.65,
	"show_fps": false, "fps_limit": 60, "vsync": false, "music_volume": 0.55, "sfx_volume": 0.8, "ui_volume": 0.8, "ambient_volume": 0.75, "aim_assist": 0.5, "chat_visible": true,
	"camera_sensitivity_x": 1.0, "camera_sensitivity_y": 1.0, "aim_sensitivity_x": 0.65, "aim_sensitivity_y": 0.65,
	"aim_mode": "hold", "auto_run_enabled": true, "auto_pickup_ammo": true, "slide_enabled": true, "hit_markers": true,
	"zombie_detection_radius": 80.0, "high_contrast_hud": false,
	"marker_height": 90.0, "marker_width": 3.2, "marker_style": 21, "diagnostics_overlay": false}
static var _cache: Dictionary = {}
static var _revision := 0


static func _ensure_loaded() -> void:
	if _cache.is_empty():
		var config := ConfigFile.new()
		SafeConfig.read(config, PATH)
		var migrated_aim := false
		for key in DEFAULTS:
			_cache[key] = config.get_value("settings", key, DEFAULTS[key])
		for axis in ["camera_sensitivity_x", "camera_sensitivity_y", "aim_sensitivity_x", "aim_sensitivity_y"]:
			if not config.has_section_key("settings", axis):
				_cache[axis] = _cache.camera_sensitivity if axis.begins_with("camera") else _cache.aim_sensitivity
		if not config.has_section_key("settings", "aim_mode"):
			var legacy := ConfigFile.new()
			if legacy.load("user://omega_x_inventory.cfg") == OK and legacy.has_section_key("controls", "aim_toggle"):
				_cache.aim_mode = "toggle" if bool(legacy.get_value("controls", "aim_toggle", false)) else "hold"
				migrated_aim = true
		_cache.aim_mode = "toggle" if str(_cache.aim_mode) == "toggle" else "hold"
		_cache.language = "en" if str(_cache.language) == "en" else "pt"
		_cache.fps_limit = _normalize_fps_limit(_cache.fps_limit)
		_cache.vsync = bool(_cache.vsync)
		for key in ["camera_sensitivity", "aim_sensitivity", "camera_sensitivity_x", "camera_sensitivity_y", "aim_sensitivity_x", "aim_sensitivity_y"]:
			var value := float(_cache[key])
			_cache[key] = clampf(value, 0.1, 3.0) if is_finite(value) else float(DEFAULTS[key])
		for key in ["music_volume", "sfx_volume", "ui_volume", "ambient_volume", "aim_assist"]:
			var value := float(_cache[key])
			_cache[key] = clampf(value, 0, 1) if is_finite(value) else float(DEFAULTS[key])
		for key in ["show_fps", "chat_visible", "auto_run_enabled", "auto_pickup_ammo", "slide_enabled", "hit_markers", "high_contrast_hud"]:
			_cache[key] = bool(_cache[key])
		for spec in [["zombie_detection_radius", 10.0, 160.0], ["marker_height", 30.0, 140.0], ["marker_width", 1.5, 6.0]]:
			var key := str(spec[0])
			var value := float(_cache[key])
			_cache[key] = clampf(value, float(spec[1]), float(spec[2])) if is_finite(value) else DEFAULTS[key]
		# 0.2.1: o marcador azul ficou bem mais alto e grosso. Quem tinha o tamanho antigo salvo
		# recebe o novo padrão uma única vez.
		if int(config.get_value("settings", "marker_style", 0)) < 21:
			_cache.marker_height = DEFAULTS.marker_height
			_cache.marker_width = DEFAULTS.marker_width
			_cache.marker_style = 21
		_revision += 1
		if migrated_aim:
			# Persistir só este campo preserva opções legadas/desconhecidas e garante
			# que uma escolha explícita posterior prevaleça sobre o arquivo antigo.
			config.set_value("settings", "aim_mode", _cache.aim_mode)
			SafeConfig.write(config, PATH)


static func load_settings() -> Dictionary:
	_ensure_loaded()
	return _cache.duplicate(true)


static func get_value(key: String, fallback: Variant = null) -> Variant:
	_ensure_loaded()
	return _cache.get(key, fallback)


static func get_revision() -> int:
	_ensure_loaded()
	return _revision


static func set_value(key: String, value: Variant) -> Error:
	_ensure_loaded()
	if not DEFAULTS.has(key):
		return ERR_INVALID_PARAMETER
	var normalized: Variant = value
	if key == "language":
		normalized = "en" if str(value) == "en" else "pt"
	elif key == "fps_limit":
		normalized = _normalize_fps_limit(value)
	elif key == "aim_mode":
		normalized = "toggle" if str(value) == "toggle" else "hold"
	elif key.ends_with("sensitivity") or key in ["camera_sensitivity_x", "camera_sensitivity_y", "aim_sensitivity_x", "aim_sensitivity_y", "music_volume", "sfx_volume", "ui_volume", "ambient_volume", "aim_assist", "zombie_detection_radius", "marker_height", "marker_width"]:
		var number := float(value)
		if not is_finite(number):
			number = float(DEFAULTS[key])
		if "sensitivity" in key:
			normalized = clampf(number, 0.1, 3.0)
		elif key == "zombie_detection_radius":
			normalized = clampf(number, 10, 160)
		elif key == "marker_height":
			normalized = clampf(number, 30, 140)
		elif key == "marker_width":
			normalized = clampf(number, 1.5, 6)
		else:
			normalized = clampf(number, 0, 1)
	else:
		normalized = bool(value)
	if _cache[key] == normalized:
		if key in ["fps_limit", "vsync"]:
			apply_display()
		return OK
	var previous := _cache.duplicate(true)
	_cache[key] = normalized
	if key in ["camera_sensitivity", "aim_sensitivity"]:
		_cache[key + "_x"] = normalized
		_cache[key + "_y"] = normalized
	var config := ConfigFile.new()
	for setting in _cache:
		config.set_value("settings", setting, _cache[setting])
	var result := SafeConfig.write(config, PATH)
	if result != OK:
		_cache = previous
		return result
	_revision += 1
	if key in ["music_volume", "sfx_volume", "ui_volume", "ambient_volume"]:
		apply_audio()
	elif key in ["fps_limit", "vsync"]:
		apply_display()
	return result


static func _normalize_fps_limit(value: Variant) -> int:
	if not (value is int or value is float or value is String):
		return 60
	if value is String and not value.is_valid_int():
		return 60
	var limit := int(value)
	return limit if limit in FPS_LIMITS else 60


static func apply_display() -> void:
	_ensure_loaded()
	# Zero means unlimited. Never derive this value from graphics quality.
	Engine.max_fps = int(_cache.fps_limit)
	if DisplayServer.get_name() != "headless":
		# Drivers/platforms may still impose their own refresh policy.
		var mode := DisplayServer.VSYNC_ENABLED if bool(_cache.vsync) else DisplayServer.VSYNC_DISABLED
		DisplayServer.window_set_vsync_mode(mode)


static func apply_audio() -> void:
	_ensure_loaded()
	# 0.1.9: música, efeitos, interface e ambiente têm volumes independentes;
	# os quatro barramentos vão direto ao Master.
	for pair in [["Music", "music_volume"], ["SFX", "sfx_volume"], ["UI", "ui_volume"], ["Ambient", "ambient_volume"]]:
		var index := AudioServer.get_bus_index(str(pair[0]))
		if index < 0:
			AudioServer.add_bus()
			index = AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, str(pair[0]))
		AudioServer.set_bus_send(index, &"Master")
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(0.0001, float(_cache[pair[1]]))))
		AudioServer.set_bus_mute(index, float(_cache[pair[1]]) <= 0.001)


static func tr_text(portuguese: String, english: String) -> String:
	return english if str(get_value("language", "pt")) == "en" else portuguese
