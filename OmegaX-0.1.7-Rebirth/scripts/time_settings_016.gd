class_name TimeSettings016
extends VBoxContainer
const SafeConfig = preload("res://scripts/safe_config_023.gd")
## Shared view of the existing clock; this control never advances simulation time.

const Rules = preload("res://scripts/time_rules_011.gd")
const Choice = preload("res://scripts/pvp_touch_choice_013.gd")
const Settings = preload("res://scripts/user_settings.gd")
const HOURS := [6.0, 9.0, 12.0, 15.0, 18.0, 22.0, 2.0]
const LABELS_PT := ["Amanhecer", "Manhã", "Meio-dia", "Tarde", "Entardecer", "Noite", "Madrugada"]
const LABELS_EN := ["Dawn", "Morning", "Midday", "Afternoon", "Dusk", "Night", "Late night"]

var _session: Node
var _scene: WeakRef
var _mode := "explore"
var _hours: Choice
var _cycle: CheckButton
var _notice: Label
var _syncing := false


func configure(session: Node, mode: String, scene: Node = null) -> void:
	_session = session
	_mode = mode
	_scene = weakref(scene) if scene != null else null
	if is_node_ready():
		_connect_clock()
		refresh()


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	_hours = Choice.new()
	_hours.name = "WorldTimePreset016"
	_hours.custom_minimum_size = Vector2(160, 44)
	_hours.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var labels: Array = LABELS_EN if _english() else LABELS_PT
	for caption in labels:
		_hours.add_item(caption)
	_hours.item_selected.connect(_select_hour)
	row.add_child(_hours)
	_cycle = CheckButton.new()
	_cycle.name = "WorldCycle016"
	_cycle.text = "Day / night cycle" if _english() else "Ciclo de dia e noite"
	_cycle.custom_minimum_size.y = 44
	_cycle.toggled.connect(_select_cycle)
	row.add_child(_cycle)
	_notice = Label.new()
	_notice.name = "WorldTimePermission016"
	_notice.add_theme_font_size_override("font_size", 13)
	_notice.modulate = Color(0.75, 0.68, 0.88)
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_notice)
	_connect_clock()
	refresh()


func _connect_clock() -> void:
	if is_instance_valid(_session) and _session.has_signal("match_clock_updated") and not _session.is_connected("match_clock_updated", _on_clock):
		_session.connect("match_clock_updated", _on_clock)


func _on_clock(_clock: Dictionary) -> void:
	refresh()


func _in_room() -> bool:
	return is_instance_valid(_session) and bool(_session.call("is_in_room"))


func _allowed() -> bool:
	var host := is_instance_valid(_session) and int(_session.get("peer_id")) == int(_session.get("room_owner"))
	return Rules.can_choose_time(_mode, _in_room(), host)


func refresh(mode: String = "") -> void:
	if not mode.is_empty():
		_mode = mode
	if not is_instance_valid(_hours):
		return
	var in_room := _in_room()
	if in_room:
		_mode = str(_session.get("game_mode"))
	var config := ConfigFile.new()
	SafeConfig.read(config, "user://graphics.cfg")
	var hours := Rules.saved_time(_mode, config)
	var enabled := Rules.saved_cycle(_mode, config)
	var scene: Node = _scene.get_ref() if _scene != null else null
	if in_room and _session.has_method("get_match_clock"):
		var clock: Dictionary = _session.call("get_match_clock")
		hours = float(clock.get("hours", hours))
		enabled = bool(clock.get("cycle_enabled", enabled))
	elif is_instance_valid(scene):
		var atmosphere: Variant = scene.get("atmosphere")
		if is_instance_valid(atmosphere):
			hours = float(atmosphere.get_time_of_day())
			enabled = bool(atmosphere.cycle_enabled)
	var nearest := 0
	var distance := INF
	for index in HOURS.size():
		var difference := absf(wrapf(hours - HOURS[index], -12.0, 12.0))
		if difference < distance:
			distance = difference
			nearest = index
	_syncing = true
	_hours.select(nearest)
	_cycle.set_pressed_no_signal(enabled)
	_syncing = false
	var allowed := _allowed()
	_hours.disabled = not allowed
	_cycle.disabled = not allowed
	if _mode in ["battle_royale", "br"]:
		_notice.text = "Battle Royale · automatic time" if _english() else "Battle Royale · horário automático"
	elif in_room and not allowed:
		_notice.text = "Only the host can change world time" if _english() else "Somente o anfitrião pode alterar o horário"
	else:
		_notice.text = "WORLD TIME" if _english() else "HORÁRIO DO MUNDO"
	if _mode not in ["battle_royale", "br"]:
		_notice.text += " · %02d:%02d" % [floori(hours) % 24, floori(fmod(hours, 1.0) * 60.0)]


func _select_hour(index: int) -> void:
	if _syncing or not _allowed() or index < 0 or index >= HOURS.size():
		return
	var scene: Node = _scene.get_ref() if _scene != null else null
	if is_instance_valid(scene) and scene.has_method("set_manual_time"):
		scene.call("set_manual_time", HOURS[index])
	elif _in_room() and _session.has_method("request_match_clock"):
		_session.call("request_match_clock", {"hours": HOURS[index]})
	else:
		Rules.save_time(_mode, HOURS[index])
	refresh()


func _select_cycle(enabled: bool) -> void:
	if _syncing or not _allowed():
		return
	var scene: Node = _scene.get_ref() if _scene != null else null
	if is_instance_valid(scene) and scene.has_method("set_manual_cycle"):
		scene.call("set_manual_cycle", enabled)
	elif _in_room() and _session.has_method("request_match_clock"):
		_session.call("request_match_clock", {"cycle_enabled": enabled})
	else:
		Rules.save_cycle(_mode, enabled)
	refresh()


func get_controls() -> Array[Control]:
	var controls: Array[Control] = _hours.get_controls() if is_instance_valid(_hours) else []
	if is_instance_valid(_cycle):
		controls.append(_cycle)
	return controls


func _english() -> bool:
	return str(Settings.get_value("language", "pt")) == "en"
