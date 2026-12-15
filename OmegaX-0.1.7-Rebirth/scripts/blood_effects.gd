class_name BloodEffects
extends Node3D
## Sangue estilizado, sem texturas, luzes ou criação de nós durante os acertos.

const DROPLET_COUNT := 48
const SPLAT_COUNT := 12
const DROPLET_DURATION := 0.42
const SPLAT_DURATION := 1.5

var enabled := true
var _droplets: Array[MeshInstance3D] = []
var _splats: Array[MeshInstance3D] = []
var _drop_time := PackedFloat32Array()
var _splat_time := PackedFloat32Array()
var _velocity := PackedVector3Array()
var _drop_index := 0
var _splat_index := 0
var _event_budget := 12.0
var _random := RandomNumberGenerator.new()
var _height_at: Callable


func _ready() -> void:
	_random.seed = 7007
	var drop_mesh := BoxMesh.new()
	drop_mesh.size = Vector3(0.028, 0.028, 0.052)
	var drop_material := _material(Color(0.72, 0.035, 0.055))
	var splat_mesh := CylinderMesh.new()
	splat_mesh.top_radius = 0.5
	splat_mesh.bottom_radius = 0.5
	splat_mesh.height = 0.008
	splat_mesh.radial_segments = 7
	var splat_material := _material(Color(0.32, 0.015, 0.03))
	for index in DROPLET_COUNT:
		_droplets.append(_instance("Drop" + str(index), drop_mesh, drop_material))
	for index in SPLAT_COUNT:
		_splats.append(_instance("Splat" + str(index), splat_mesh, splat_material))
	_drop_time.resize(DROPLET_COUNT)
	_splat_time.resize(SPLAT_COUNT)
	_velocity.resize(DROPLET_COUNT)
	set_process(false)


func configure_height(height_at: Callable) -> void:
	_height_at = height_at


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _instance(label: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	instance.visibility_range_end = 105.0
	instance.hide()
	add_child(instance)
	return instance


func emit_hit(at: Vector3, normal: Vector3 = Vector3.UP, killed: bool = false) -> void:
	if not enabled or not is_node_ready() or not at.is_finite() or _event_budget < 1.0:
		return
	_event_budget -= 1.0
	var facing: Vector3 = normal.normalized() if normal.is_finite() and normal.length_squared() > 0.001 else Vector3.UP
	var count := 9 if killed else 5
	for index in count:
		var node: MeshInstance3D = _droplets[_drop_index]
		node.global_transform = Transform3D(Basis.IDENTITY, at)
		node.rotation = Vector3(_random.randf() * PI, _random.randf() * PI, _random.randf() * PI)
		var size: float = _random.randf_range(0.75, 1.35) * (1.18 if killed else 1.0)
		node.scale = Vector3.ONE * size
		_velocity[_drop_index] = facing * _random.randf_range(0.35, 0.95) \
				+ Vector3(_random.randf_range(-0.8, 0.8), _random.randf_range(0.25, 1.1), _random.randf_range(-0.8, 0.8))
		_drop_time[_drop_index] = DROPLET_DURATION
		node.show()
		_drop_index = (_drop_index + 1) % DROPLET_COUNT
	var splat: MeshInstance3D = _splats[_splat_index]
	var ground: float = at.y - 0.8
	if _height_at.is_valid():
		var value: float = float(_height_at.call(at.x, at.z))
		if is_finite(value):
			ground = value
	splat.global_transform = Transform3D(Basis.IDENTITY, Vector3(at.x, ground + 0.012, at.z))
	splat.rotation.y = _random.randf() * TAU
	splat.scale = Vector3(0.23 if killed else 0.13, 1.0, 0.18 if killed else 0.10)
	splat.show()
	_splat_time[_splat_index] = SPLAT_DURATION
	_splat_index = (_splat_index + 1) % SPLAT_COUNT
	set_process(true)


func _process(delta: float) -> void:
	delta = clampf(delta, 0.0, 0.2)
	_event_budget = minf(12.0, _event_budget + delta * 30.0)
	var active := false
	for index in DROPLET_COUNT:
		if _drop_time[index] <= 0.0:
			continue
		_drop_time[index] = maxf(0.0, _drop_time[index] - delta)
		_droplets[index].visible = _drop_time[index] > 0.0
		_velocity[index].y -= 5.0 * delta
		_droplets[index].global_position += _velocity[index] * delta
		active = active or _droplets[index].visible
	for index in SPLAT_COUNT:
		if _splat_time[index] <= 0.0:
			continue
		_splat_time[index] = maxf(0.0, _splat_time[index] - delta)
		_splats[index].visible = _splat_time[index] > 0.0
		if _splat_time[index] < 0.25:
			_splats[index].scale.x = maxf(0.0, _splats[index].scale.x - delta * 0.40)
			_splats[index].scale.z = maxf(0.0, _splats[index].scale.z - delta * 0.35)
		active = active or _splats[index].visible
	set_process(active)


func clear() -> void:
	for node in _droplets:
		node.hide()
	for node in _splats:
		node.hide()
	_drop_time.fill(0.0)
	_splat_time.fill(0.0)
	_event_budget = 12.0
	set_process(false)


func get_pool_size() -> int:
	return _droplets.size() + _splats.size()


func get_active_count() -> int:
	var total := 0
	for value in _drop_time:
		if value > 0.0:
			total += 1
	for value in _splat_time:
		if value > 0.0:
			total += 1
	return total
