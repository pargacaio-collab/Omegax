class_name WeaponEffects
extends Node3D
## Pools finitos: nenhum nó, material, partícula GPU ou luz é criado ao atirar.
## O flash preso ao cano é responsabilidade de SimpleGun.

const TRACE_COUNT: int = 16
const SMOKE_COUNT: int = 18
const SPARK_COUNT: int = 30
const IMPACT_COUNT: int = 12
const MAX_TRACE_LENGTH: float = 220.0
const WATER_RING_COUNT: int = 12
const WATER_DROP_COUNT: int = 48
const WATER_RING_LIFETIME: float = 0.85
const WATER_DROP_LIFETIME: float = 0.60
const EventAudio = preload("res://scripts/event_audio_014.gd")

var _traces: Array[MeshInstance3D] = []
var _smoke: Array[MeshInstance3D] = []
var _sparks: Array[MeshInstance3D] = []
var _impacts: Array[MeshInstance3D] = []
var _trace_time := PackedFloat32Array()
var _smoke_time := PackedFloat32Array()
var _spark_time := PackedFloat32Array()
var _impact_time := PackedFloat32Array()
var _smoke_velocity := PackedVector3Array()
var _spark_velocity := PackedVector3Array()
var _impact_normal := PackedVector3Array()
var _trace_cursor: int = 0
var _smoke_cursor: int = 0
var _spark_cursor: int = 0
var _impact_cursor: int = 0
var _random := RandomNumberGenerator.new()
var _terrain: CartoonTerrain
var _water_rings: Array[MeshInstance3D] = []
var _water_ring_materials: Array[StandardMaterial3D] = []
var _water_ring_time := PackedFloat32Array()
var _water_ring_delay := PackedFloat32Array()
var _water_drops: MultiMeshInstance3D
var _water_drop_time := PackedFloat32Array()
var _water_drop_position := PackedVector3Array()
var _water_drop_velocity := PackedVector3Array()
var _water_ring_cursor: int = 0
var _water_drop_cursor: int = 0
var _water_impact_count: int = 0
var _last_water_impact := Vector3(INF, INF, INF)


func _ready() -> void:
	_random.seed = 5005
	_build_pools()
	set_process(false)


func configure(terrain: CartoonTerrain) -> void:
	_terrain = terrain


static func find_water_intersection(origin: Vector3, target: Vector3, terrain: CartoonTerrain) -> Vector3:
	# O alvo já é o PRIMEIRO hit sólido (câmera e cano). Assim uma parede ou
	# margem anterior à água nunca produz um splash atrás da cobertura.
	var missing := Vector3(INF, INF, INF)
	if not is_instance_valid(terrain) or not origin.is_finite() or not target.is_finite():
		return missing
	var height_delta: float = target.y - origin.y
	if absf(height_delta) < 0.00001:
		return missing
	var fraction: float = (CartoonTerrain.WATER_LEVEL + 0.004 - origin.y) / height_delta
	if fraction < 0.0 or fraction > 1.0:
		return missing
	var point: Vector3 = origin.lerp(target, fraction)
	if not terrain.is_water(point.x, point.z):
		return missing
	return point


func _material(color: Color, transparent: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if transparent:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material


func _pool(count: int, mesh: Mesh, material: Material, prefix: String) -> Array[MeshInstance3D]:
	var nodes: Array[MeshInstance3D] = []
	for index in count:
		var instance := MeshInstance3D.new()
		instance.name = prefix + str(index)
		instance.mesh = mesh
		instance.material_override = material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		instance.visibility_range_end = 150.0 if prefix != "Trace" else 230.0
		instance.visible = false
		add_child(instance)
		nodes.append(instance)
	return nodes


func _build_pools() -> void:
	var trace_mesh := BoxMesh.new()
	trace_mesh.size = Vector3(0.018, 0.018, 1.0)
	_traces = _pool(TRACE_COUNT, trace_mesh, _material(Color(1.0, 0.86, 0.40)), "Trace")
	var smoke_mesh := SphereMesh.new()
	smoke_mesh.radius = 0.5
	smoke_mesh.height = 1.0
	smoke_mesh.radial_segments = 6
	smoke_mesh.rings = 3
	_smoke = _pool(SMOKE_COUNT, smoke_mesh, _material(Color(0.76, 0.81, 0.83, 0.22), true), "Smoke")
	var spark_mesh := BoxMesh.new()
	spark_mesh.size = Vector3(0.012, 0.012, 0.055)
	_sparks = _pool(SPARK_COUNT, spark_mesh, _material(Color(1.0, 0.71, 0.22)), "Spark")
	var impact_mesh := CylinderMesh.new()
	impact_mesh.top_radius = 0.5
	impact_mesh.bottom_radius = 0.5
	impact_mesh.height = 0.015
	impact_mesh.radial_segments = 8
	_impacts = _pool(IMPACT_COUNT, impact_mesh, _material(Color(1.0, 0.90, 0.66)), "Impact")
	_trace_time.resize(TRACE_COUNT)
	_smoke_time.resize(SMOKE_COUNT)
	_spark_time.resize(SPARK_COUNT)
	_impact_time.resize(IMPACT_COUNT)
	_smoke_velocity.resize(SMOKE_COUNT)
	_spark_velocity.resize(SPARK_COUNT)
	_impact_normal.resize(IMPACT_COUNT)
	_build_water_pool()


func _build_water_pool() -> void:
	# Anéis compartilham a mesma malha; só 12 materiais leves para o fade.
	# Todas as gotas compartilham UM MultiMesh, sem emissores GPU ou luzes.
	_water_rings = _pool(WATER_RING_COUNT, _water_ring_mesh(), null, "WaterRing")
	for ring in _water_rings:
		var material: StandardMaterial3D = _material(Color(0.76, 0.94, 1.0, 0.7), true)
		material.disable_receive_shadows = true
		ring.material_override = material
		_water_ring_materials.append(material)
	_water_ring_time.resize(WATER_RING_COUNT)
	_water_ring_delay.resize(WATER_RING_COUNT)
	var mesh := SphereMesh.new()
	mesh.radius = 0.026
	mesh.height = 0.052
	mesh.radial_segments = 6
	mesh.rings = 2
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = mesh
	instances.instance_count = WATER_DROP_COUNT
	_water_drops = MultiMeshInstance3D.new()
	_water_drops.name = "WaterDroplets"
	_water_drops.multimesh = instances
	_water_drops.material_override = _material(Color(0.74, 0.93, 1.0))
	_water_drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_water_drops.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_water_drops.visibility_range_end = 150.0
	_water_drops.hide()
	add_child(_water_drops)
	_water_drop_time.resize(WATER_DROP_COUNT)
	_water_drop_position.resize(WATER_DROP_COUNT)
	_water_drop_velocity.resize(WATER_DROP_COUNT)
	for index in WATER_DROP_COUNT:
		instances.set_instance_transform(index, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))


func _water_ring_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	for index in 24:
		var from: float = float(index) * TAU / 24.0
		var to: float = float(index + 1) * TAU / 24.0
		var a := Vector3(cos(from), 0.0, sin(from))
		var b := Vector3(cos(to), 0.0, sin(to))
		for point in [a * 0.46, a * 0.5, b * 0.5, a * 0.46, b * 0.5, b * 0.46]:
			vertices.append(point)
			normals.append(Vector3.UP)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func play_shot(origin: Vector3, target: Vector3, weapon_id: String, hit: bool, normal: Vector3 = Vector3.UP) -> void:
	if not is_inside_tree() or not origin.is_finite() or not target.is_finite():
		return
	var delta: Vector3 = target - origin
	if delta.length_squared() < 0.0001:
		return
	var direction: Vector3 = delta.normalized()
	var water_hit: Vector3 = find_water_intersection(origin, target, _terrain)
	if water_hit.is_finite():
		# Eventos remotos de servidores antigos nem sempre trazem a colisão
		# de cenário. Um ray só quando cruza água protege também esse caminho.
		var query := PhysicsRayQueryParameters3D.create(origin, water_hit, 1)
		var blocker: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
		if not blocker.is_empty() and origin.distance_to(blocker.position) + 0.025 < origin.distance_to(water_hit):
			target = blocker.position
			normal = blocker.normal
			hit = true
			water_hit = Vector3(INF, INF, INF)
	# O rastro termina na superfície. A lógica de dano continua independente
	# para preservar os tiros existentes em alvos submersos.
	var visual_target: Vector3 = water_hit if water_hit.is_finite() else target
	var endpoint: Vector3 = origin + direction * minf(origin.distance_to(visual_target), MAX_TRACE_LENGTH)
	if origin.distance_squared_to(endpoint) > 0.0001:
		_spawn_trace(origin, endpoint, weapon_id in ["sniper", "dmr"])
	_spawn_smoke(origin + direction * 0.075, direction * 0.22 + Vector3.UP * 0.30)
	_spawn_spark(origin + direction * 0.08, direction * 1.2 + _jitter() * 0.50, 0.10)
	if weapon_id in ["shotgun", "heavy", "tactical_shotgun"]:
		_spawn_smoke(origin + direction * 0.12, direction * 0.30 + Vector3.UP * 0.35)
		_spawn_spark(origin + direction * 0.07, direction * 1.5 + _jitter() * 0.85, 0.13)
	if water_hit.is_finite():
		_spawn_water_impact(water_hit, direction)
		EventAudio.play_at(self,&"impact_water",water_hit)
	elif hit:
		_spawn_impact(target, normal)
		_play_material_impact(target,normal)
	_play_near_miss(origin,visual_target)
	set_process(true)


func _play_material_impact(point: Vector3, normal: Vector3) -> void:
	# Query only scenery. Actor hit confirmation already has its dedicated cue.
	var query := PhysicsRayQueryParameters3D.create(point+normal*.08,point-normal*.16,1)
	var collision := get_world_3d().direct_space_state.intersect_ray(query)
	if collision.is_empty(): return
	var material := StringName(collision.collider.get_meta("surface_type","stone"))
	if material in [&"grass",&"sand"]: material = &"dirt"
	elif material == &"rock": material = &"stone"
	if not material in [&"dirt",&"stone",&"wood",&"metal"]: material = &"stone"
	EventAudio.play_at(self,StringName("impact_"+String(material)),point)


func _play_near_miss(origin: Vector3, endpoint: Vector3) -> void:
	var listener := EventAudio.listener_position(self)
	if not listener.is_finite() or listener.distance_squared_to(origin)<16.0: return
	var near := Geometry3D.get_closest_point_to_segment(listener,origin,endpoint)
	if near.distance_squared_to(listener)<2.25:
		EventAudio.play_at(self,&"bullet_whiz",near)


func play_melee(origin: Vector3, target: Vector3, hit: bool, receipt: String = "") -> void:
	if not is_inside_tree() or not origin.is_finite() or not target.is_finite():
		return
	if hit:
		EventAudio.play_at(self, &"knife_hit", target, receipt)
		var normal: Vector3 = (origin - target).normalized()
		_spawn_impact(target, normal if normal.length_squared() > 0.5 else Vector3.UP)
		set_process(true)


func _jitter() -> Vector3:
	return Vector3(_random.randf_range(-1, 1), _random.randf_range(-1, 1), _random.randf_range(-1, 1))


func _spawn_trace(origin: Vector3, target: Vector3, strong: bool) -> void:
	var instance: MeshInstance3D = _traces[_trace_cursor]
	var direction: Vector3 = (target - origin).normalized()
	instance.global_transform = Transform3D(Basis.IDENTITY, (origin + target) * 0.5)
	instance.look_at(target, Vector3.RIGHT if absf(direction.dot(Vector3.UP)) > 0.99 else Vector3.UP)
	instance.scale = Vector3(1.5 if strong else 1.0, 1.5 if strong else 1.0, origin.distance_to(target))
	instance.show()
	_trace_time[_trace_cursor] = 0.075 if strong else 0.055
	_trace_cursor = (_trace_cursor + 1) % TRACE_COUNT


func _spawn_smoke(origin: Vector3, velocity: Vector3) -> void:
	var instance: MeshInstance3D = _smoke[_smoke_cursor]
	instance.global_position = origin
	instance.scale = Vector3.ONE * 0.045
	instance.show()
	_smoke_velocity[_smoke_cursor] = velocity
	_smoke_time[_smoke_cursor] = 0.28
	_smoke_cursor = (_smoke_cursor + 1) % SMOKE_COUNT


func _spawn_spark(origin: Vector3, velocity: Vector3, duration: float) -> void:
	var instance: MeshInstance3D = _sparks[_spark_cursor]
	instance.global_transform = Transform3D(Basis.IDENTITY, origin)
	if velocity.length_squared() > 0.001:
		instance.look_at(origin + velocity, Vector3.RIGHT if absf(velocity.normalized().dot(Vector3.UP)) > 0.99 else Vector3.UP)
	instance.show()
	_spark_velocity[_spark_cursor] = velocity
	_spark_time[_spark_cursor] = duration
	_spark_cursor = (_spark_cursor + 1) % SPARK_COUNT


func _spawn_impact(origin: Vector3, surface_normal: Vector3) -> void:
	var normal: Vector3 = surface_normal.normalized() if surface_normal.is_finite() and surface_normal.length_squared() > 0.001 else Vector3.UP
	var instance: MeshInstance3D = _impacts[_impact_cursor]
	instance.global_transform = Transform3D(Basis.IDENTITY, origin + normal * 0.015)
	var tangent: Vector3 = normal.cross(Vector3.RIGHT if absf(normal.x) < 0.8 else Vector3.FORWARD).normalized()
	var bitangent: Vector3 = tangent.cross(normal).normalized()
	instance.global_basis = Basis(tangent, normal, bitangent)
	instance.scale = Vector3.ONE * 0.075
	instance.show()
	_impact_time[_impact_cursor] = 0.15
	_impact_normal[_impact_cursor] = normal
	_impact_cursor = (_impact_cursor + 1) % IMPACT_COUNT
	for index in 3:
		_spawn_spark(origin + normal * 0.025, normal * 1.4 + _jitter() * 1.5, 0.18)
	_spawn_smoke(origin + normal * 0.03, normal * 0.18 + Vector3.UP * 0.18)


func _spawn_water_impact(point: Vector3, direction: Vector3) -> void:
	_water_impact_count += 1
	_last_water_impact = point
	for echo in 2:
		var ring: MeshInstance3D = _water_rings[_water_ring_cursor]
		ring.global_transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * (0.016 + float(echo) * 0.002))
		ring.scale = Vector3.ONE * 0.16
		ring.visible = echo == 0
		_water_ring_time[_water_ring_cursor] = WATER_RING_LIFETIME
		_water_ring_delay[_water_ring_cursor] = float(echo) * 0.10
		_water_ring_materials[_water_ring_cursor].albedo_color = Color(0.76, 0.94, 1.0, 0.72)
		_water_ring_cursor = (_water_ring_cursor + 1) % WATER_RING_COUNT
	var forward := Vector3(direction.x, 0.0, direction.z).normalized() * 0.35
	for drop in 8:
		var angle: float = float(drop) * TAU / 8.0 + _random.randf_range(-0.15, 0.15)
		var radial := Vector3(cos(angle), 0.0, sin(angle))
		_water_drop_position[_water_drop_cursor] = point + radial * 0.035 + Vector3.UP * 0.025
		_water_drop_velocity[_water_drop_cursor] = radial * _random.randf_range(0.65, 1.20) + forward \
				+ Vector3.UP * _random.randf_range(1.75, 3.10)
		_water_drop_time[_water_drop_cursor] = WATER_DROP_LIFETIME
		_write_drop_transform(_water_drop_cursor)
		_water_drop_cursor = (_water_drop_cursor + 1) % WATER_DROP_COUNT
	_water_drops.show()


func _write_drop_transform(index: int) -> void:
	var remaining: float = _water_drop_time[index]
	var scale_amount: float = minf(remaining / 0.10, 1.0) if remaining > 0.0 else 0.0
	var stretch := Basis.IDENTITY.scaled(Vector3(scale_amount, scale_amount * 1.7, scale_amount))
	_water_drops.multimesh.set_instance_transform(index,
			Transform3D(stretch, _water_drops.to_local(_water_drop_position[index])))


func _tick_water(delta: float) -> bool:
	var active: bool = false
	for index in WATER_RING_COUNT:
		if _water_ring_time[index] <= 0.0:
			continue
		if _water_ring_delay[index] > 0.0:
			_water_ring_delay[index] = maxf(0.0, _water_ring_delay[index] - delta)
			active = true
			continue
		_water_ring_time[index] = maxf(0.0, _water_ring_time[index] - delta)
		var life: float = _water_ring_time[index] / WATER_RING_LIFETIME
		var ring: MeshInstance3D = _water_rings[index]
		ring.visible = life > 0.0
		ring.scale = Vector3.ONE * lerpf(1.85, 0.16, life)
		_water_ring_materials[index].albedo_color = Color(0.76, 0.94, 1.0, 0.72 * life * life)
		active = active or ring.visible
	var drops_active: bool = false
	for index in WATER_DROP_COUNT:
		if _water_drop_time[index] <= 0.0:
			continue
		_water_drop_time[index] = maxf(0.0, _water_drop_time[index] - delta)
		_water_drop_velocity[index].y -= delta * 9.8
		_water_drop_position[index] += _water_drop_velocity[index] * delta
		# Gotas deixam de existir ao retornar à água; não caem pelo leito.
		if _water_drop_position[index].y < CartoonTerrain.WATER_LEVEL + 0.004:
			_water_drop_time[index] = 0.0
		_write_drop_transform(index)
		drops_active = drops_active or _water_drop_time[index] > 0.0
	_water_drops.visible = drops_active
	return active or drops_active


func _process(delta: float) -> void:
	var active: bool = _tick_water(maxf(delta, 0.0))
	for index in TRACE_COUNT:
		if _trace_time[index] <= 0.0:
			continue
		_trace_time[index] = maxf(0.0, _trace_time[index] - delta)
		_traces[index].visible = _trace_time[index] > 0.0
		active = active or _traces[index].visible
	for index in SMOKE_COUNT:
		if _smoke_time[index] <= 0.0:
			continue
		_smoke_time[index] = maxf(0.0, _smoke_time[index] - delta)
		var instance: MeshInstance3D = _smoke[index]
		instance.visible = _smoke_time[index] > 0.0
		instance.global_position += _smoke_velocity[index] * delta
		var age: float = 0.28 - _smoke_time[index]
		instance.scale = Vector3.ONE * (0.045 + age * 0.35) * minf(_smoke_time[index] / 0.055, 1.0)
		active = active or instance.visible
	for index in SPARK_COUNT:
		if _spark_time[index] <= 0.0:
			continue
		_spark_time[index] = maxf(0.0, _spark_time[index] - delta)
		_sparks[index].visible = _spark_time[index] > 0.0
		_spark_velocity[index].y -= delta * 3.0
		_sparks[index].global_position += _spark_velocity[index] * delta
		active = active or _sparks[index].visible
	for index in IMPACT_COUNT:
		if _impact_time[index] <= 0.0:
			continue
		_impact_time[index] = maxf(0.0, _impact_time[index] - delta)
		_impacts[index].visible = _impact_time[index] > 0.0
		_impacts[index].scale = Vector3.ONE * (0.075 + (0.15 - _impact_time[index]) * 0.35)
		active = active or _impacts[index].visible
	set_process(active)


func clear() -> void:
	for pool in [_traces, _smoke, _sparks, _impacts, _water_rings]:
		for instance in pool:
			instance.hide()
	_trace_time.fill(0.0)
	_smoke_time.fill(0.0)
	_spark_time.fill(0.0)
	_impact_time.fill(0.0)
	_water_ring_time.fill(0.0)
	_water_ring_delay.fill(0.0)
	_water_drop_time.fill(0.0)
	_water_drops.hide()
	for index in WATER_DROP_COUNT:
		_write_drop_transform(index)
	set_process(false)


func get_pool_size() -> int:
	return TRACE_COUNT + SMOKE_COUNT + SPARK_COUNT + IMPACT_COUNT + WATER_RING_COUNT + 1


func get_water_impact_count() -> int:
	return _water_impact_count


func get_last_water_impact() -> Vector3:
	return _last_water_impact
