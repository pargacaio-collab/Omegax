class_name ZombieAvatar
extends Node3D
## Zumbi original de pivôs rígidos: malhas pequenas compartilhadas e sem esqueleto.

const HEIGHT := 1.65
const RADIUS := 0.31
const DEATH_DURATION := 0.85
const SPAWN_DURATION := 0.55
const FOLLOW_SPEED := 15.0

static var _materials: Dictionary = {}
static var _meshes: Dictionary = {}
static var _live_count := 0

var zombie_id := 0
var health := 0
var alive := false
var state := "idle"
var _active := false
var _target := Vector3.ZERO
var _target_yaw := 0.0
var _phase := 0.0
var _death_left := 0.0
var _spawn_left := 0.0
var _body: Node3D
var _left_leg: Node3D
var _right_leg: Node3D
var _left_arm: Node3D
var _right_arm: Node3D
var _hit_body: StaticBody3D
var _hit_shape: CollisionShape3D
## 0.2.0: zumbi corrompido (Floresta Corrompida): mesmo modelo, pele roxa e olhos acesos.
var corrupted := false
var _parts: Array = [] # [MeshInstance3D, material_id]
var _aura: CPUParticles3D


func _ready() -> void:
	_live_count += 1
	_prepare_resources()
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	_part(_body, "Torso", "torso", "coat", Vector3(0, 1.05, 0))
	_part(_body, "Belt", "belt", "pants", Vector3(0, 0.80, 0))
	_part(_body, "Head", "head", "skin", Vector3(0, 1.43, -0.035))
	_part(_body, "Jaw", "jaw", "dark_skin", Vector3(0.014, 1.30, -0.11))
	_part(_body, "Eyes", "eyes", "eyes", Vector3(0, 1.46, -0.174))
	_part(_body, "Mouth", "mouth", "pants", Vector3(0.018, 1.35, -0.178))
	for side in [-1.0, 1.0]:
		var prefix := "Left" if side < 0.0 else "Right"
		var leg := Node3D.new()
		leg.name = prefix + "Leg"
		leg.position = Vector3(side * 0.115, 0.79, 0)
		_body.add_child(leg)
		_part(leg, "Leg", "leg", "pants", Vector3(0, -0.33, 0))
		_part(leg, "Foot", "foot", "dark_skin", Vector3(0, -0.72, -0.055))
		var arm := Node3D.new()
		arm.name = prefix + "Arm"
		arm.position = Vector3(side * 0.25, 1.20, -0.025)
		_body.add_child(arm)
		_part(arm, "Arm", "arm", "skin", Vector3(0, -0.26, 0))
		_part(arm, "Cuff", "cuff", "coat", Vector3(0, -0.08, 0))
		if side < 0:
			_left_leg = leg
			_left_arm = arm
		else:
			_right_leg = leg
			_right_arm = arm
	_hit_body = StaticBody3D.new()
	_hit_body.name = "ZombieHitBody"
	_hit_body.collision_layer = 0
	_hit_body.collision_mask = 0
	add_child(_hit_body)
	_hit_shape = CollisionShape3D.new()
	_hit_shape.name = "CollisionShape3D"
	_hit_shape.position.y = HEIGHT * 0.5
	_hit_shape.shape = _meshes["hit_capsule"]
	_hit_body.add_child(_hit_shape)
	_hit_body.set_meta("zombie_id", zombie_id)
	_pose(0.0)
	hide()
	set_process(false)


func _exit_tree() -> void:
	_live_count = maxi(0, _live_count - 1)
	if _live_count == 0:
		_materials.clear()
		_meshes.clear()


static func _material(color: Color, unshaded: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	material.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if unshaded else BaseMaterial3D.SHADING_MODE_PER_VERTEX
	return material


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func _capsule(radius: float, height: float) -> CapsuleMesh:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 6
	mesh.rings = 1
	return mesh


static func _prepare_resources() -> void:
	if not _meshes.is_empty():
		return
	_materials["skin"] = _material(Color(0.34, 0.70, 0.24))
	_materials["dark_skin"] = _material(Color(0.19, 0.42, 0.15))
	_materials["coat"] = _material(Color(0.29, 0.22, 0.39))
	_materials["pants"] = _material(Color(0.16, 0.20, 0.23))
	_materials["eyes"] = _material(Color(0.95, 0.91, 0.42), true)
	_materials["corrupted_skin"] = _material(Color(0.52, 0.30, 0.78))
	_materials["corrupted_dark_skin"] = _material(Color(0.30, 0.14, 0.48))
	_materials["corrupted_coat"] = _material(Color(0.14, 0.09, 0.20))
	_materials["corrupted_pants"] = _material(Color(0.10, 0.07, 0.14))
	var glow := _material(Color(0.96, 0.52, 1.0), true)
	_materials["corrupted_eyes"] = glow
	_meshes["torso"] = _capsule(0.21, 0.49)
	_meshes["belt"] = _box(Vector3(0.33, 0.20, 0.23))
	_meshes["head"] = _box(Vector3(0.28, 0.30, 0.27))
	_meshes["jaw"] = _box(Vector3(0.22, 0.105, 0.16))
	_meshes["mouth"] = _box(Vector3(0.12, 0.025, 0.008))
	var eyes := ArrayMesh.new()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	for x in [-0.061, 0.061]:
		for point in [Vector3(x - 0.027, -0.02, 0), Vector3(x + 0.027, 0.02, 0), Vector3(x + 0.027, -0.02, 0),
				Vector3(x - 0.027, -0.02, 0), Vector3(x - 0.027, 0.02, 0), Vector3(x + 0.027, 0.02, 0)]:
			vertices.append(point)
			normals.append(Vector3.FORWARD)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	eyes.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_meshes["eyes"] = eyes
	_meshes["leg"] = _capsule(0.09, 0.68)
	_meshes["foot"] = _box(Vector3(0.13, 0.14, 0.25))
	_meshes["arm"] = _capsule(0.069, 0.55)
	_meshes["cuff"] = _capsule(0.078, 0.19)
	var shape := CapsuleShape3D.new()
	shape.radius = RADIUS
	shape.height = HEIGHT
	_meshes["hit_capsule"] = shape


func _part(parent: Node3D, label: String, mesh_id: String, material_id: String, at: Vector3) -> void:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = _meshes[mesh_id]
	instance.material_override = _materials[material_id]
	instance.position = at
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	instance.visibility_range_end = 110.0
	parent.add_child(instance)
	_parts.append([instance, material_id])


func _apply_look(value: bool) -> void:
	corrupted = value
	for part in _parts:
		var id: String = part[1]
		(part[0] as MeshInstance3D).material_override = _materials["corrupted_" + id] if value and _materials.has("corrupted_" + id) else _materials[id]
	_body.set_meta("corrupted", value)
	if value and _aura == null:
		_aura = CPUParticles3D.new()
		_aura.name = "CorruptedAura"
		var quad := QuadMesh.new()
		quad.size = Vector2(0.12, 0.12)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		material.vertex_color_use_as_albedo = true
		quad.material = material
		_aura.mesh = quad
		_aura.amount = 10
		_aura.lifetime = 1.4
		_aura.position = Vector3(0, 0.9, 0)
		_aura.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_aura.emission_sphere_radius = 0.45
		_aura.direction = Vector3.UP
		_aura.gravity = Vector3(0, 0.6, 0)
		_aura.initial_velocity_min = 0.1
		_aura.initial_velocity_max = 0.4
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.9, 0.5, 1.0, 0.9))
		ramp.set_color(1, Color(0.5, 0.15, 1.0, 0.0))
		_aura.color_ramp = ramp
		_aura.visibility_range_end = 45.0
		add_child(_aura)
	if _aura != null:
		_aura.emitting = value
		_aura.visible = value


func set_snapshot(data: Dictionary) -> void:
	var point: Vector3 = _vector(data.get("position", []))
	var yaw: float = float(data.get("yaw", 0.0))
	if not point.is_finite() or not is_finite(yaw):
		return
	var next_id: int = int(data.get("id", 0))
	var is_new: bool = next_id != zombie_id or not is_active()
	var was_alive := alive
	zombie_id = next_id
	health = maxi(0, int(data.get("hp", data.get("health", 0))))
	alive = bool(data.get("alive", health > 0)) and health > 0
	state = str(data.get("state", "walk" if alive else "dead"))
	_target = point
	_target_yaw = wrapf(yaw, -PI, PI)
	if bool(data.get("corrupted", false)) != corrupted:
		_apply_look(bool(data.get("corrupted", false)))
	_hit_body.set_meta("zombie_id", zombie_id)
	_hit_body.collision_layer = 8 if alive else 0
	if is_new or global_position.distance_squared_to(point) > 36.0:
		global_position = point
		rotation.y = _target_yaw
		_phase = float(zombie_id % 19) * 0.47
		_body.transform = Transform3D.IDENTITY
		_spawn_left = SPAWN_DURATION if alive else 0.0
		_body.scale = Vector3.ONE * (0.05 if alive else 1.0)
	if alive:
		_death_left = 0.0
		show()
	elif was_alive and not is_new:
		_death_left = DEATH_DURATION
	elif _death_left <= 0.0:
		hide()
	_active = alive or _death_left > 0.0
	set_process(_active)


func retire() -> void:
	if alive:
		alive = false
		health = 0
		state = "dead"
		_death_left = DEATH_DURATION
		set_process(true)
	_hit_body.collision_layer = 0


func clear() -> void:
	alive = false
	health = 0
	zombie_id = 0
	_active = false
	_death_left = 0.0
	_spawn_left = 0.0
	_body.scale = Vector3.ONE
	_hit_body.collision_layer = 0
	hide()
	set_process(false)


func is_active() -> bool:
	return _active or _death_left > 0.0


func is_reusable() -> bool:
	return not alive


func _process(delta: float) -> void:
	delta = clampf(delta, 0.0, 0.1)
	if not alive:
		_death_left = maxf(0.0, _death_left - delta)
		var progress: float = 1.0 - _death_left / DEATH_DURATION
		# Eliminação em energia: a pose perde peso e se recolhe no feixe original.
		_body.rotation = Vector3(-0.1 - progress * 0.15, progress * 0.7, progress * 0.12)
		_body.position.y = progress * 0.40
		_body.scale = Vector3.ONE * maxf(0.02, 1.0 - pow(progress, 2.6))
		if _death_left <= 0.0:
			_active = false
			hide()
			set_process(false)
		return
	global_position = global_position.lerp(_target, 1.0 - exp(-FOLLOW_SPEED * delta))
	rotation.y = lerp_angle(rotation.y, _target_yaw, 1.0 - exp(-FOLLOW_SPEED * delta))
	_phase = fmod(_phase + delta * (8.5 if state in ["attack", "2"] else 5.2), TAU)
	_pose(_phase)
	if _spawn_left > 0.0:
		_spawn_left = maxf(0.0, _spawn_left - delta)
		var amount := 1.0 - _spawn_left / SPAWN_DURATION
		_body.scale = Vector3.ONE * maxf(0.05, 1.0 - pow(1.0 - amount, 3.0))
	else:
		_body.scale = Vector3.ONE
	if _spawn_left <= 0.0 and state in ["idle", "0"] and global_position.distance_squared_to(_target) < 0.00001 and absf(angle_difference(rotation.y, _target_yaw)) < 0.001:
		set_process(false)


func _pose(phase: float) -> void:
	var moving := state in ["walk", "chase", "attack", "1", "2"]
	var stride: float = sin(phase) * 0.33 if moving else 0.0
	_left_leg.rotation.x = stride
	_right_leg.rotation.x = -stride
	_body.position = Vector3(0, absf(sin(phase)) * 0.025 if moving else 0.0, 0)
	_body.rotation = Vector3(-0.08, 0, 0)
	var attack: float = sin(phase) * 0.30 if state in ["attack", "2"] else 0.0
	_left_arm.rotation = Vector3(1.1 + attack + stride * 0.15, 0.0, -0.12)
	_right_arm.rotation = Vector3(1.17 + attack - stride * 0.15, 0.0, 0.12)


static func _vector(value: Variant) -> Vector3:
	if value is Vector3:
		return value
	if value is Array and value.size() == 3:
		for element in value:
			if not element is float and not element is int:
				return Vector3.INF
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return Vector3.INF
