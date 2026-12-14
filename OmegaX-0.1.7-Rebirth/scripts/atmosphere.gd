class_name CartoonAtmosphere
extends Node3D
## Céu original: nuvens em lotes, iluminação solar/lunar e ciclo contínuo.
## OpenGL Compatibility: sem SSR, volumetria GPU ou leitura de tela.

signal time_updated(hours: float, daylight: float)

const CLOUD_SHADER: Shader = preload("res://art/cloud.gdshader")
const SKY_SHADER: Shader = preload("res://art/omega_sky.gdshader")
const CLOUD_SEED: int = 48157
const PROFILES := ["economy", "balanced", "high", "ultra"]
const SKY_UPDATE_INTERVAL := 0.4
const DEFAULT_CYCLE_SECONDS := 1200.0

@export_range(6, 32, 1) var cloud_count: int = 18
@export_range(120.0, 7200.0, 30.0) var cycle_duration_seconds: float = 1200.0
@export_range(0.0, 24.0, 0.1) var time_of_day: float = 9.5
@export var cycle_enabled: bool = true
@export var enabled: bool = true:
	set(value):
		enabled = value
		visible = enabled

var _built: bool = false
var _quality: String = "balanced"
var _quality_level: int = 1
## 0.1.9: -1 segue o preset; 0/1 forçam (opções gráficas individuais).
var shadow_override := -1
var effects_override := -1
var _cloud_meshes: Array[ArrayMesh] = []
var _cloud_batches: Array[MultiMeshInstance3D] = []
var _cloud_transforms: Array[Transform3D] = []
var _cloud_varieties := PackedInt32Array()
var _triangle_count: int = 0
var _material: ShaderMaterial
var _sky_material: ShaderMaterial
var _sun: DirectionalLight3D
var _moon: DirectionalLight3D
var _environment: Environment
var _water_materials: Array[ShaderMaterial] = []
var _scene_materials: Array[ShaderMaterial] = []
var _elapsed: float = 0.0
var _update_clock: float = 0.0
var _daylight: float = 1.0
var _sun_direction := Vector3(0.4, 0.7, 0.4).normalized()
var _sun_color := Color(1.0, 0.94, 0.80)
var _sky_clock := SKY_UPDATE_INTERVAL
var _sky_update_count := 0
var _network_clock := false
var _network_clock_revision := -1
var _network_correction := 0.0


func _ready() -> void:
	visible = enabled
	set_process(_built and cycle_enabled)
	set_physics_process(false)


func _shadows_active() -> bool:
	return _quality_level >= 2 if shadow_override < 0 else shadow_override == 1


func _effects_active() -> bool:
	return _quality_level >= 2 if effects_override < 0 else effects_override == 1


func configure_overrides(shadows: bool, effects: bool) -> void:
	shadow_override = 1 if shadows else 0
	effects_override = 1 if effects else 0
	if _built and _environment != null:
		_configure_environment()
		_update_lighting(true)


func configure_quality(profile: String) -> void:
	_quality = profile if profile in PROFILES else "balanced"
	_quality_level = PROFILES.find(_quality)
	if _built:
		_configure_environment()
		if _material != null:
			_material.set_shader_parameter("quality_level", float(_quality_level))
		_update_lighting(true)


func setup(sun: DirectionalLight3D, world_environment: WorldEnvironment) -> void:
	if not is_instance_valid(sun) or not is_instance_valid(world_environment):
		return
	_sun = sun
	if world_environment.environment == null:
		world_environment.environment = Environment.new()
	_environment = world_environment.environment
	_configure_environment()
	if not _built:
		_built = true
		_material = ShaderMaterial.new()
		_material.shader = CLOUD_SHADER
		_material.set_shader_parameter("quality_level", float(_quality_level))
		_cloud_meshes = [_build_cloud_mesh(false), _build_cloud_mesh(true)]
		_create_cloud_positions()
		_create_batches()
		_moon = DirectionalLight3D.new()
		_moon.name = "MoonLight"
		_moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
		add_child(_moon)
	_update_lighting(true)
	set_process(cycle_enabled)


func set_time_of_day(hours: float) -> void:
	if not is_finite(hours):
		return
	time_of_day = fposmod(hours, 24.0)
	if _built:
		_update_lighting(true)


func get_time_of_day() -> float:
	return time_of_day


func get_daylight() -> float:
	return _daylight


func get_sun_direction() -> Vector3:
	return _sun_direction


func set_cycle_enabled(value: bool) -> void:
	cycle_enabled = value
	set_process(_built and cycle_enabled)


func apply_network_clock(clock: Dictionary) -> void:
	if clock.is_empty():
		return
	var hours := float(clock.get("hours", time_of_day))
	var duration := float(clock.get("cycle_seconds", DEFAULT_CYCLE_SECONDS))
	if not is_finite(hours) or not is_finite(duration):
		return
	cycle_duration_seconds = maxf(120.0, duration)
	var difference := wrapf(hours - time_of_day, -12.0, 12.0)
	var revision := int(clock.get("revision", 0))
	var enabled := bool(clock.get("cycle_enabled", true))
	if not _network_clock or revision != _network_clock_revision or not enabled or absf(difference) > 1.0:
		set_time_of_day(hours)
		_network_correction = 0.0
	else:
		_network_correction = difference
	_network_clock = true
	_network_clock_revision = revision
	set_cycle_enabled(enabled)


func bind_water_material(material: ShaderMaterial) -> void:
	if material != null and not _water_materials.has(material):
		_water_materials.append(material)
		_update_water_material(material)


func bind_scene_material(material: ShaderMaterial) -> void:
	# Materiais opcionais que declarem os uniforms correspondentes.
	if material != null and not _scene_materials.has(material):
		_scene_materials.append(material)
		_update_scene_material(material)


func _process(delta: float) -> void:
	if not _built or not cycle_enabled or not is_finite(delta) or delta <= 0.0:
		return
	_elapsed += delta
	_sky_clock += delta
	time_of_day = fposmod(time_of_day + delta * 24.0 / maxf(cycle_duration_seconds, 120.0), 24.0)
	if _network_clock and absf(_network_correction) > 0.00001:
		var correction := _network_correction * (1.0 - exp(-delta * 4.0))
		time_of_day = fposmod(time_of_day + correction, 24.0)
		_network_correction -= correction
	_update_clock += delta
	var interval: float = 0.30 if _quality_level == 0 else (0.20 if _quality_level == 1 else 0.10)
	if _update_clock >= interval:
		_update_clock = fmod(_update_clock, interval)
		_update_lighting()


func get_cloud_count() -> int:
	return _cloud_transforms.size()


func get_triangle_count() -> int:
	return _triangle_count


func get_batch_count() -> int:
	return _cloud_batches.size()


func _configure_environment() -> void:
	if _environment == null:
		return
	if _environment.sky == null:
		_environment.sky = Sky.new()
	if _sky_material == null:
		_sky_material = ShaderMaterial.new()
		_sky_material.shader = SKY_SHADER
	_environment.sky.sky_material = _sky_material
	_environment.background_mode = Environment.BG_SKY
	_environment.background_energy_multiplier = 1.0
	_environment.sky.radiance_size = Sky.RADIANCE_SIZE_256 if _quality_level == 3 else Sky.RADIANCE_SIZE_128
	_environment.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY if _quality_level >= 2 else Environment.REFLECTION_SOURCE_DISABLED
	_environment.ambient_light_sky_contribution = 0.30 if _quality_level >= 2 else 0.0
	# 0.1.7 Rebirth: grading cartoon de BR — filmic em todos os perfis (sem
	# estouro branco no peito dos personagens), saturação e contraste leves.
	_environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_environment.tonemap_exposure = 1.0
	_environment.tonemap_white = 5.0
	# 0.1.9: no OpenGL móvel o ajuste de cor força um passe extra de tela cheia
	# a cada quadro; só vale a pena em Alto/Ultra.
	_environment.adjustment_enabled = _effects_active()
	_environment.adjustment_brightness = 1.0
	_environment.adjustment_contrast = 1.06
	_environment.adjustment_saturation = 1.06
	_environment.glow_enabled = _effects_active()
	_environment.glow_intensity = 0.35
	_environment.glow_strength = 0.9
	_environment.glow_bloom = 0.04
	_environment.glow_hdr_threshold = 1.15
	_environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	_environment.fog_enabled = _quality_level >= 1
	_environment.fog_density = 0.0006 if _quality_level >= 2 else 0.00045
	_environment.fog_height = 0.0
	_environment.fog_height_density = 0.0
	_environment.fog_sky_affect = 0.0
	_sky_material.set_shader_parameter("quality_level", float(_quality_level))


func _update_lighting(force_sky: bool = false) -> void:
	if not is_instance_valid(_sun) or _environment == null:
		return
	var angle: float = (time_of_day - 6.0) * TAU / 24.0
	_sun_direction = Vector3(cos(angle) * 0.88, sin(angle), -0.38).normalized()
	_daylight = smoothstep(-0.13, 0.18, _sun_direction.y)
	var twilight: float = 1.0 - smoothstep(0.0, 0.34, absf(_sun_direction.y))
	var warm: float = 1.0 - smoothstep(0.02, 0.52, maxf(_sun_direction.y, 0.0))
	_sun_color = Color(1.0, 0.95, 0.84).lerp(Color(1.0, 0.52, 0.26), warm)
	_orient_light(_sun, _sun_direction)
	_sun.light_color = _sun_color
	_sun.light_energy = maxf(0.0, _sun_direction.y) * 1.05 + _daylight * 0.45
	# 0.1.9: luz apagada não entra no shader de nenhum objeto (sol à noite, lua de dia).
	_sun.visible = _sun.light_energy > 0.002
	_sun.light_angular_distance = 1.0
	_sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	# Equilibrado (meta: 30 FPS no Galaxy A07) não liga sombra do sol.
	_set_light_shadows(_sun, _shadows_active() and _sun_direction.y > 0.02)
	if is_instance_valid(_moon):
		_orient_light(_moon, -_sun_direction)
		_moon.light_color = Color(0.46, 0.61, 1.0)
		_moon.light_energy = (1.0 - _daylight) * 0.24
		_moon.visible = _moon.light_energy > 0.002
		_moon.light_angular_distance = 0.75
		_set_light_shadows(_moon, _shadows_active() and _sun_direction.y < -0.16)
	# Sombras azuladas e preenchidas (nunca pretas), como em BRs cartoon.
	_environment.ambient_light_color = Color(0.30, 0.38, 0.66).lerp(Color(0.62, 0.74, 1.0), _daylight)
	_environment.ambient_light_energy = lerpf(0.38, 0.78, _daylight)
	_environment.fog_light_color = Color(0.045, 0.075, 0.16).lerp(Color(0.64, 0.82, 1.0), _daylight).lerp(Color(0.78, 0.48, 0.36), twilight * 0.30)
	_environment.fog_light_energy = lerpf(0.50, 0.80, _daylight)
	# Uniforms do céu invalidam também o cubemap/reflexos. Dar tempo para a
	# atualização incremental terminar evita reconstruí-lo antes de ficar pronto.
	# Luz e sombras continuam no ritmo original; o deslocamento distante é suave.
	if force_sky or _sky_clock >= SKY_UPDATE_INTERVAL:
		_sky_clock = 0.0
		_sky_update_count += 1
		_sky_material.set_shader_parameter("sun_direction", _sun_direction)
		_sky_material.set_shader_parameter("sun_color", Vector3(_sun_color.r, _sun_color.g, _sun_color.b))
		_sky_material.set_shader_parameter("daylight", _daylight)
		_sky_material.set_shader_parameter("twilight", twilight)
		_sky_material.set_shader_parameter("cloud_offset", Vector2(_elapsed * 0.00035, _elapsed * 0.00012))
	if _material != null:
		_material.set_shader_parameter("sun_direction", _sun_direction)
		_material.set_shader_parameter("sun_color", Vector3(_sun_color.r, _sun_color.g, _sun_color.b))
		_material.set_shader_parameter("daylight", _daylight)
	for material in _water_materials:
		_update_water_material(material)
	for material in _scene_materials:
		_update_scene_material(material)
	time_updated.emit(time_of_day, _daylight)


func _orient_light(light: DirectionalLight3D, to_light: Vector3) -> void:
	var up := Vector3.FORWARD if absf(to_light.dot(Vector3.UP)) > 0.98 else Vector3.UP
	light.look_at(light.global_position - to_light, up)


func _set_light_shadows(light: DirectionalLight3D, active: bool) -> void:
	if light.shadow_enabled != active:
		light.shadow_enabled = active
	if int(light.get_meta("omega_shadow_level", -1)) == _quality_level:
		return
	light.set_meta("omega_shadow_level", _quality_level)
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if _quality_level == 3 else (DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if _quality_level == 2 else DirectionalLight3D.SHADOW_ORTHOGONAL)
	light.directional_shadow_max_distance = 110.0 if _quality_level == 3 else (70.0 if _quality_level == 2 else 38.0)
	light.shadow_opacity = 0.82
	light.directional_shadow_blend_splits = true
	light.directional_shadow_fade_start = 0.82
	light.shadow_bias = 0.035
	light.shadow_normal_bias = 1.0
	light.shadow_blur = 2.0 if _quality_level == 3 else 1.5


func _update_water_material(material: ShaderMaterial) -> void:
	material.set_shader_parameter("sun_direction", _sun_direction)
	material.set_shader_parameter("sunlight_color", Vector3(_sun_color.r, _sun_color.g, _sun_color.b))
	material.set_shader_parameter("daylight", _daylight)
	material.set_shader_parameter("quality_level", float(_quality_level))


func _update_scene_material(material: ShaderMaterial) -> void:
	material.set_shader_parameter("sun_direction", _sun_direction)
	material.set_shader_parameter("daylight", _daylight)


func _create_cloud_positions() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = CLOUD_SEED
	var count: int = clampi(cloud_count + (6 if _quality_level >= 2 else 0), 6, 32)
	for index in count:
		var at: Vector3
		if index < 16:
			at = Vector3(float(index % 4) * 150.0 - 225.0,
					113.0 + rng.randf_range(-6.0, 9.0), float(index / 4) * 150.0 - 225.0)
		else:
			var angle: float = float(index - 16) * TAU / float(maxi(count - 16, 1)) + 0.35
			at = Vector3(cos(angle) * 290.0, 117.0 + rng.randf_range(-5.0, 7.0), sin(angle) * 290.0)
		at.x += rng.randf_range(-24.0, 24.0)
		at.z += rng.randf_range(-24.0, 24.0)
		var size: float = rng.randf_range(0.92, 1.30)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, rng.randf_range(0.85, 1.1), size))
		_cloud_transforms.append(Transform3D(basis, at))
		_cloud_varieties.append(index % 2)


func _create_batches() -> void:
	for variety in 2:
		var members := PackedInt32Array()
		for index in _cloud_transforms.size():
			if _cloud_varieties[index] == variety:
				members.append(index)
		if members.is_empty():
			continue
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.use_custom_data = true
		instances.mesh = _cloud_meshes[variety]
		instances.instance_count = members.size()
		var bounds := AABB()
		for local_index in members.size():
			var index: int = members[local_index]
			var transform: Transform3D = _cloud_transforms[index]
			instances.set_instance_transform(local_index, transform)
			instances.set_instance_custom_data(local_index, Color(float(index % 7) / 6.0, 0.0, 0.0, 1.0))
			var cloud_bounds: AABB = transform * _cloud_meshes[variety].get_aabb()
			bounds = cloud_bounds if local_index == 0 else bounds.merge(cloud_bounds)
		# O shader move suavemente as nuvens em até 30 m, sem upload por instância.
		instances.custom_aabb = bounds.grow(35.0)
		var batch := MultiMeshInstance3D.new()
		batch.name = "CloudBank%d" % variety
		batch.multimesh = instances
		batch.material_override = _material
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(batch)
		_cloud_batches.append(batch)
		_triangle_count += _cloud_meshes[variety].surface_get_array_index_len(0) / 3 * members.size()


func _build_cloud_mesh(long_cloud: bool) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var material_uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var centers: Array[Vector3] = [Vector3.ZERO, Vector3(-11, -0.8, 0), Vector3(11, -0.4, 0.8),
			Vector3(3.4, 7.0, -0.5), Vector3(-4.0, 4.8, 4.2), Vector3(7, 3.5, -4.5), Vector3(-8, 3, -4)]
	var sizes: Array[Vector3] = [Vector3(13.5, 7.2, 8), Vector3(9.2, 6.1, 6.5), Vector3(10, 6.6, 7),
			Vector3(8.2, 6.4, 6.4), Vector3(9, 6.2, 6.8), Vector3(7.5, 5.4, 5.5), Vector3(7.8, 5.7, 6)]
	var puff_count: int = 5 if _quality_level <= 1 else 7
	for puff in puff_count:
		var sphere := SphereMesh.new()
		sphere.radius = 1.0
		sphere.height = 2.0
		sphere.radial_segments = 8 if _quality_level <= 1 else (12 if _quality_level == 2 else 16)
		sphere.rings = 2 if _quality_level <= 1 else (4 if _quality_level == 2 else 5)
		var size: Vector3 = sizes[puff]
		var at: Vector3 = centers[puff]
		if long_cloud:
			size.x *= 1.25
			size.y *= 0.88
			at.x *= 1.25
		var transform := Transform3D(Basis.IDENTITY.scaled(size), at)
		var normal_basis := transform.basis.inverse().transposed()
		var arrays: Array = sphere.surface_get_arrays(0)
		var source_vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var source_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var source_indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var first: int = vertices.size()
		for vertex in source_vertices.size():
			var point: Vector3 = transform * source_vertices[vertex]
			vertices.append(point)
			normals.append((normal_basis * source_normals[vertex]).normalized())
			material_uvs.append(Vector2(0.0, clampf((point.y + 7.2) / 20.6, 0.0, 1.0)))
		for index in source_indices:
			indices.append(first + index)
	var mesh_arrays: Array = []
	mesh_arrays.resize(Mesh.ARRAY_MAX)
	mesh_arrays[Mesh.ARRAY_VERTEX] = vertices
	mesh_arrays[Mesh.ARRAY_NORMAL] = normals
	mesh_arrays[Mesh.ARRAY_TEX_UV] = material_uvs
	mesh_arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh_arrays)
	return mesh
