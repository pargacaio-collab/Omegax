class_name WindParticles019
extends Node3D
## 0.1.9: folhas e poeira levadas pelo vento perto da câmera. Poucas partículas
## (CPU, sem sombra), seguem a mesma direção do vento da grama. Desligado no
## preset Mínimo; não aparece embaixo d'água nem durante o voo da nave.

const WIND_DIRECTION := Vector2(0.88, 0.48)
const COUNTS := [0, 18, 28, 40]

var _camera: Camera3D
var _leaves: CPUParticles3D
var _dust: CPUParticles3D
var _level := 1


func configure(camera: Camera3D, quality_level: int) -> void:
	_camera = camera
	_level = clampi(quality_level, 0, 3)
	name = "WindParticles019"
	if COUNTS[_level] <= 0:
		set_process(false)
		visible = false
		return
	_leaves = _make_emitter(COUNTS[_level], _leaf_mesh(), 7.0, Color(0.55, 0.62, 0.22))
	_leaves.name = "Leaves"
	_dust = _make_emitter(maxi(6, COUNTS[_level] / 2), _dust_mesh(), 4.5, Color(0.92, 0.86, 0.70, 0.55))
	_dust.name = "Dust"
	set_process(true)


func get_particle_count() -> int:
	return (_leaves.amount if _leaves != null else 0) + (_dust.amount if _dust != null else 0)


func _make_emitter(amount: int, mesh: Mesh, lifetime: float, color: Color) -> CPUParticles3D:
	var emitter := CPUParticles3D.new()
	emitter.amount = amount
	emitter.lifetime = lifetime
	emitter.preprocess = lifetime
	emitter.local_coords = false
	emitter.mesh = mesh
	emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	emitter.emission_box_extents = Vector3(18.0, 3.0, 18.0)
	var wind := Vector3(WIND_DIRECTION.x, 0.0, WIND_DIRECTION.y).normalized()
	emitter.direction = wind + Vector3.UP * 0.08
	emitter.spread = 18.0
	emitter.initial_velocity_min = 1.4
	emitter.initial_velocity_max = 2.8
	emitter.gravity = Vector3(0.0, -0.18, 0.0)
	emitter.angular_velocity_min = -160.0
	emitter.angular_velocity_max = 160.0
	emitter.angle_min = 0.0
	emitter.angle_max = 360.0
	emitter.scale_amount_min = 0.7
	emitter.scale_amount_max = 1.3
	emitter.color = color
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitter.set_meta("no_geometry_shadows", true)
	add_child(emitter)
	return emitter


func _material(color_alpha: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	if color_alpha:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material


func _leaf_mesh() -> Mesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.14, 0.08)
	quad.material = _material(false)
	return quad


func _dust_mesh() -> Mesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.035, 0.035)
	quad.material = _material(true)
	return quad


func _process(_delta: float) -> void:
	if not is_instance_valid(_camera):
		return
	var at := _camera.global_position
	# Centro um pouco à frente da câmera, para as partículas aparecerem na tela.
	var forward := -_camera.global_basis.z
	forward.y = 0.0
	if forward.length_squared() > 0.001:
		at += forward.normalized() * 8.0
	global_position = at
	# Muito alto (nave/queda) ou abaixo do nível do mar: esconde.
	visible = _camera.global_position.y < 120.0 and _camera.global_position.y > 0.2
