class_name DirectionIndicator019
extends Control

## HUD-only helper: shows where damage came from (red arcs) and where nearby
## gunfire was heard (small white marks). It only reads positions already known
## by the client, so it never changes combat results.

const DAMAGE_LIFETIME := 1.6
const SOUND_LIFETIME := 1.2
const MAX_MARKS := 6
const SOUND_RANGE := 120.0
const DAMAGE_COLOR := Color(1.0, 0.18, 0.12)
const SOUND_COLOR := Color(1.0, 1.0, 1.0)

var _camera: Camera3D
var _anchor: Node3D
var _marks: Array[Dictionary] = []


func _ready() -> void:
	name = "DirectionIndicator019"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(false)


func bind(camera: Camera3D, anchor: Node3D) -> void:
	_camera = camera
	_anchor = anchor


func push_damage(source: Vector3) -> void:
	_push("damage", source, DAMAGE_LIFETIME)


func push_sound(source: Vector3) -> void:
	if not is_instance_valid(_anchor) or _anchor.global_position.distance_to(source) > SOUND_RANGE:
		return
	# A fresh sound close to an existing mark only refreshes it.
	for mark in _marks:
		if mark.kind == "sound" and Vector3(mark.source).distance_to(source) < 6.0:
			mark.source = source
			mark.time = SOUND_LIFETIME
			return
	_push("sound", source, SOUND_LIFETIME)


func clear() -> void:
	_marks.clear()
	queue_redraw()
	set_process(false)


func get_active_marks() -> Array[Dictionary]:
	return _marks.duplicate(true)


func _push(kind: String, source: Vector3, lifetime: float) -> void:
	if not source.is_finite():
		return
	_marks.append({"kind": kind, "source": source, "time": lifetime, "life": lifetime})
	while _marks.size() > MAX_MARKS:
		_marks.remove_at(0)
	set_process(true)
	queue_redraw()


## Screen angle (0 = straight ahead/top of the screen, clockwise positive).
func angle_to(source: Vector3) -> float:
	if not is_instance_valid(_camera) or not is_instance_valid(_anchor):
		return 0.0
	var forward := -_camera.global_basis.z
	forward.y = 0.0
	var to_source := source - _anchor.global_position
	to_source.y = 0.0
	if forward.length_squared() < 0.0001 or to_source.length_squared() < 0.0001:
		return 0.0
	forward = forward.normalized()
	to_source = to_source.normalized()
	var right := Vector3(-forward.z, 0.0, forward.x)
	return atan2(to_source.dot(right), to_source.dot(forward))


func _process(delta: float) -> void:
	for index in range(_marks.size() - 1, -1, -1):
		_marks[index].time = float(_marks[index].time) - delta
		if float(_marks[index].time) <= 0.0:
			_marks.remove_at(index)
	queue_redraw()
	if _marks.is_empty():
		set_process(false)


func _draw() -> void:
	if _marks.is_empty():
		return
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.24
	for mark in _marks:
		var fade := clampf(float(mark.time) / float(mark.life), 0.0, 1.0)
		var angle := angle_to(mark.source) - PI * 0.5
		if mark.kind == "damage":
			var color := DAMAGE_COLOR
			color.a = 0.85 * fade
			draw_arc(center, radius, angle - 0.32, angle + 0.32, 18, color, 7.0, true)
			var tip := center + Vector2(cos(angle), sin(angle)) * (radius + 16.0)
			var side := Vector2(cos(angle + PI * 0.5), sin(angle + PI * 0.5)) * 9.0
			var base := center + Vector2(cos(angle), sin(angle)) * (radius + 3.0)
			draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), color)
		else:
			var color := SOUND_COLOR
			color.a = 0.55 * fade
			var outer := radius + 34.0
			draw_arc(center, outer, angle - 0.12, angle + 0.12, 8, color, 4.0, true)
			draw_arc(center, outer + 9.0, angle - 0.08, angle + 0.08, 6, color, 3.0, true)
