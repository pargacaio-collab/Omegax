class_name StormRain013
extends CanvasLayer
## One transparent draw: original purple rain and haze only in the BR storm.
## Exposure follows the observed actor; it never grants health or changes weather rules.
const StormRules = preload("res://network/storm_rules_012.gd")
const RAIN_SHADER: Shader = preload("res://shaders/storm_rain_013.gdshader")
var exposure := 0.0
var _world: Node3D
var _player: Node3D
var _observer: Node3D
var _state: Dictionary = {}
var _overlay: ColorRect
var _material: ShaderMaterial


func configure(world: Node3D) -> void:
	_world = world
	_player = world.get("player")
	layer = 0 # Below the HUD, above the 3D scene.
	if is_instance_valid(_overlay): return
	_material = ShaderMaterial.new()
	_material.shader = RAIN_SHADER
	_overlay = ColorRect.new()
	_overlay.name = "StormRainOverlay013"
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.material = _material
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)
	hide()
	set_process(false)


func apply_snapshot(snapshot: Dictionary) -> void:
	_state = snapshot.duplicate(true)
	if not _active_storm(_state, _mode()):
		_clear()
		return
	set_process(true)


func set_observer_target(target: Node3D) -> void:
	_observer = target


func _process(delta: float) -> void:
	if not _active_storm(_state, _mode()):
		_clear()
		return
	var target: Node3D = _observed_actor()
	var flight_state := actor_flight_state(target, _state)
	# A spectator can switch directly from an exposed survivor to a passenger.
	if flight_state == "ship":
		exposure = 0.0
		hide()
		if is_instance_valid(_material): _material.set_shader_parameter("exposure", 0.0)
		return
	var outside := is_instance_valid(target) and is_storm_exposed(target.global_position, _state, _mode(), flight_state)
	exposure = move_toward(exposure, 1.0 if outside else 0.0, maxf(0.0, delta) * (1.8 if outside else 2.8))
	visible = exposure > 0.001
	if is_instance_valid(_material): _material.set_shader_parameter("exposure", exposure)


func _observed_actor() -> Node3D:
	# The camera already knows which survivor is being spectated.
	var rig: Node = _world.get("camera_rig") if is_instance_valid(_world) else null
	if is_instance_valid(rig) and rig.has_method("get_spectator_target"):
		var followed: Node3D = rig.get_spectator_target()
		if is_instance_valid(followed): return followed
	return _observer if is_instance_valid(_observer) else _player


func _mode() -> String:
	var session := get_node_or_null("/root/Session")
	return str(session.get("game_mode")) if is_instance_valid(session) else str(get_tree().get_meta("game_mode", "explore"))


func _clear() -> void:
	exposure = 0.0
	hide()
	set_process(false)
	if is_instance_valid(_material): _material.set_shader_parameter("exposure", 0.0)


static func _active_storm(snapshot: Dictionary, mode: String) -> bool:
	return StormRules.has_formed_zone(snapshot, mode) and bool(snapshot.get("exposure_enabled", true))


static func actor_flight_state(actor: Node, snapshot: Dictionary = {}) -> String:
	if is_instance_valid(actor):
		if "flight_state" in actor: return str(actor.get("flight_state"))
		if "_flight_state" in actor: return str(actor.get("_flight_state"))
	return str(snapshot.get("viewer_flight_state", "ground"))


static func is_storm_exposed(at: Vector3, snapshot: Dictionary, mode: String, flight_state: String = "ground") -> bool:
	return StormRules.is_storm_exposed(at, snapshot, mode, flight_state)
