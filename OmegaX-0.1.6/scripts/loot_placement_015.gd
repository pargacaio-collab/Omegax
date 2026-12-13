class_name LootPlacement015
extends RefCounted
## Bounds measured from the actual equipped-source weapons and item meshes.
## Authoritative positions are the footprint centre at the supporting floor.
const CLEARANCE := 0.12
static var _items: Dictionary = {}


static func dimensions(item: String) -> Dictionary:
	if _items.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://art/loot_ground_bounds_015.json"))
		if parsed is Dictionary: _items = parsed.get("items", {})
	return _items.get(item, {"min": [-0.15, 0.0, -0.15], "size": [0.3, 0.3, 0.3], "roll": 0.0})


static func yaw(drop_id: int) -> float:
	return float(drop_id) * 1.7


static func ground_transform(item: String, drop_id: int, extra_yaw := 0.0) -> Transform3D:
	var data := dimensions(item)
	var minimum := _vector(data.min)
	var size := _vector(data.size)
	var turn := Basis(Vector3.UP, yaw(drop_id) + extra_yaw)
	var offset := turn * Vector3(-minimum.x - size.x * 0.5, -minimum.y, -minimum.z - size.z * 0.5)
	return Transform3D(turn * Basis(Vector3.BACK, float(data.roll)), offset)


static func footprint(item: String, drop_id: int, at: Vector3, padding := CLEARANCE * 0.5) -> Dictionary:
	var size := _vector(dimensions(item).size)
	var turn := Basis(Vector3.UP, yaw(drop_id))
	return {"position": at, "right": turn.x, "back": turn.z, "half": Vector2(size.x * 0.5 + padding, size.z * 0.5 + padding), "height": size.y}


static func overlaps(a: Dictionary, b: Dictionary) -> bool:
	var delta: Vector3 = b.position - a.position
	if delta.y >= float(a.height) + CLEARANCE or -delta.y >= float(b.height) + CLEARANCE: return false
	for axis: Vector3 in [a.right, a.back, b.right, b.back]:
		var radius_a: float = absf(axis.dot(a.right)) * a.half.x + absf(axis.dot(a.back)) * a.half.y
		var radius_b: float = absf(axis.dot(b.right)) * b.half.x + absf(axis.dot(b.back)) * b.half.y
		if absf(delta.dot(axis)) >= radius_a + radius_b: return false
	return true


static func _vector(value: Array) -> Vector3:
	return Vector3(float(value[0]), float(value[1]), float(value[2]))
