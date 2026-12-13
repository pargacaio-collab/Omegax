class_name CartoonWater
extends Node3D
## Dois lagos e um rio, apoiados em depressões reais do terreno.
## Os polígonos são recortados à margem do leito, sem colliders na superfície.

const WATER_SHADER: Shader = preload("res://art/water.gdshader")
const MESH_STEP: float = 4.0

var _terrain: CartoonTerrain
var _built: bool = false
var _triangle_count: int = 0
var _bodies: Array[MeshInstance3D] = []
var _material: ShaderMaterial


func _ready() -> void:
	set_process(false)
	set_physics_process(false)


func setup(terrain: CartoonTerrain) -> void:
	if _built:
		return
	_terrain = terrain
	_material = ShaderMaterial.new()
	_material.shader = WATER_SHADER
	# Regiões sem sobreposição: a união compartilha exatamente o mesmo nível.
	_build_region("LagoOeste", Rect2(-132.0, 44.0, 76.0, 64.0))
	_build_region("Rio", Rect2(-56.0, 44.0, 136.0, 64.0))
	_build_region("LagoLeste", Rect2(80.0, 44.0, 76.0, 72.0))
	_built = true


func is_in_water(x: float, z: float) -> bool:
	return is_instance_valid(_terrain) and _terrain.is_water(x, z)


func get_surface_height(x: float, z: float) -> float:
	return _terrain.get_water_level(x, z) if is_in_water(x, z) else -INF


func get_water_depth(x: float, z: float) -> float:
	return _terrain.get_water_depth(x, z) if is_instance_valid(_terrain) else 0.0


func get_body_count() -> int:
	return _bodies.size()


func get_mesh_triangle_count() -> int:
	return _triangle_count


func _wet_amount(point: Vector2) -> float:
	return minf(CartoonTerrain.WATER_LEVEL - _terrain.get_height(point.x, point.y),
			-_terrain.get_water_signed_distance(point.x, point.y) * 0.20)


func _clip_triangle(points: Array[Vector2]) -> Array[Vector2]:
	# Sutherland–Hodgman em uma função escalar interpolada na grade do terreno.
	var result: Array[Vector2] = []
	var previous: Vector2 = points.back()
	var previous_amount: float = _wet_amount(previous)
	for current in points:
		var current_amount: float = _wet_amount(current)
		var previous_inside: bool = previous_amount >= 0.0
		var current_inside: bool = current_amount >= 0.0
		if current_inside != previous_inside:
			var denominator: float = previous_amount - current_amount
			var fraction: float = previous_amount / denominator if absf(denominator) > 0.00001 else 0.5
			result.append(previous.lerp(current, clampf(fraction, 0.0, 1.0)))
		if current_inside:
			result.append(current)
		previous = current
		previous_amount = current_amount
	return result


func _build_region(body_name: String, area: Rect2) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var columns: int = int(round(area.size.x / MESH_STEP))
	var rows: int = int(round(area.size.y / MESH_STEP))
	for row in rows:
		for column in columns:
			var a: Vector2 = area.position + Vector2(column, row) * MESH_STEP
			var b: Vector2 = a + Vector2(MESH_STEP, 0.0)
			var c: Vector2 = a + Vector2(0.0, MESH_STEP)
			var d: Vector2 = a + Vector2(MESH_STEP, MESH_STEP)
			for triangle in [[a, b, c], [b, d, c]]:
				var source: Array[Vector2] = []
				source.assign(triangle)
				var polygon: Array[Vector2] = _clip_triangle(source)
				for index in range(1, polygon.size() - 1):
					for point in [polygon[0], polygon[index], polygon[index + 1]]:
						vertices.append(Vector3(point.x, CartoonTerrain.WATER_LEVEL + 0.004, point.y))
						normals.append(Vector3.UP)
						var depth: float = maxf(CartoonTerrain.WATER_LEVEL - _terrain.get_height(point.x, point.y), 0.0)
						uvs.append(Vector2(0.0, depth))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var visual := MeshInstance3D.new()
	visual.name = body_name
	visual.mesh = mesh
	visual.material_override = _material
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)
	_bodies.append(visual)
	_triangle_count += vertices.size() / 3
