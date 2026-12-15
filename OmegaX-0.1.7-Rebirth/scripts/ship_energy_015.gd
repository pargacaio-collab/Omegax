class_name ShipEnergy015
extends RefCounted
## One shared ribbon mesh/material family, 28 local particles, three small
## shadowless lights. Native particles and shaders animate without script ticks.
const ENERGY_SHADER = preload("res://shaders/ship_energy_015.gdshader")
const LIGHT_SHADER = preload("res://shaders/ship_light_015.gdshader")
static var _ribbon_mesh: ArrayMesh
static var _spark_mesh: QuadMesh
static var _spark_material: StandardMaterial3D
static var _light_material: ShaderMaterial

static func light_material() -> ShaderMaterial:
	if _light_material == null:
		_light_material = ShaderMaterial.new()
		_light_material.shader = LIGHT_SHADER
	return _light_material

static func attach(parent: Node3D, label: String, outlet: Vector3, radius: float, length: float) -> Node3D:
	var socket := Node3D.new()
	socket.name = label
	socket.position = outlet
	socket.set_meta("nozzle_local_position", outlet)
	parent.add_child(socket)
	var ribbon := MeshInstance3D.new()
	ribbon.name = "EnergyFlow"
	ribbon.mesh = _ribbons()
	ribbon.scale = Vector3(radius * 1.5, radius * 1.5, length)
	ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ribbon.visibility_range_end = 170.0 if radius < 0.9 else 420.0
	var material := ShaderMaterial.new()
	material.shader = ENERGY_SHADER
	material.set_shader_parameter("phase", outlet.x * 0.21)
	material.set_shader_parameter("diamonds", 1.0 if radius >= 0.9 else 0.0)
	ribbon.material_override = material
	socket.add_child(ribbon)
	var sparks := CPUParticles3D.new()
	sparks.name = "EnergySparks"
	sparks.local_coords = true
	sparks.amount = 8 if radius < 0.4 else 10
	sparks.lifetime = 0.72
	sparks.preprocess = 0.72
	sparks.randomness = 0.28
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = radius * 0.48
	sparks.direction = Vector3.BACK
	sparks.spread = 5.0
	sparks.gravity = Vector3.ZERO
	sparks.initial_velocity_min = length * 0.75
	sparks.initial_velocity_max = length * 1.2
	var spark_size := maxf(1.0, radius / 0.47)
	sparks.scale_amount_min = 0.055 * spark_size
	sparks.scale_amount_max = 0.12 * spark_size
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.77, 0.43, 1.0, 0.72))
	ramp.add_point(0.35, Color(0.52, 0.14, 1.0, 0.48))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.33, 0.04, 0.8, 0.0))
	sparks.color_ramp = ramp
	sparks.mesh = _sparks()
	sparks.visibility_range_end = 130.0 if radius < 0.9 else 320.0
	socket.add_child(sparks)
	var light := OmniLight3D.new()
	light.name = "NozzleLight"
	light.light_color = Color(0.57, 0.20, 1.0)
	light.light_energy = 0.36 if radius < 0.4 else (0.65 if radius < 0.9 else 1.1)
	light.omni_range = 2.2 if radius < 0.4 else minf(3.4 * maxf(1.0, radius / 0.47), 9.0)
	light.omni_attenuation = 1.6
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 45.0 if radius < 0.9 else 140.0
	light.distance_fade_length = 22.0 if radius < 0.9 else 60.0
	socket.add_child(light)
	return socket

static func _ribbons() -> ArrayMesh:
	if _ribbon_mesh != null: return _ribbon_mesh
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# All points are fixed in [0,1] along local +Z. There is no origin-centered
	# animated scale; the first edge always starts at the engine outlet.
	for axis in [Vector3.RIGHT, Vector3.UP]:
		var vertices := [-axis, axis, axis + Vector3.BACK, -axis + Vector3.BACK]
		var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for index in [0, 1, 2, 0, 2, 3]:
			tool.set_normal(axis.cross(Vector3.BACK))
			tool.set_uv(uv[index])
			tool.add_vertex(vertices[index])
	tool.index()
	_ribbon_mesh = tool.commit()
	return _ribbon_mesh

static func _sparks() -> QuadMesh:
	if _spark_mesh != null: return _spark_mesh
	_spark_mesh = QuadMesh.new()
	_spark_mesh.size = Vector2.ONE
	_spark_material = StandardMaterial3D.new()
	_spark_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_spark_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_spark_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_spark_material.vertex_color_use_as_albedo = true
	_spark_material.albedo_color = Color(0.66, 0.25, 1.0, 0.72)
	_spark_material.no_depth_test = false
	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var r := Vector2(x - 7.5, y - 7.5).length() / 7.5
			var opacity := pow(maxf(0.0, 1.0 - r * r), 2.0)
			image.set_pixel(x, y, Color(1, 1, 1, opacity))
	_spark_material.albedo_texture = ImageTexture.create_from_image(image)
	_spark_mesh.material = _spark_material
	return _spark_mesh
