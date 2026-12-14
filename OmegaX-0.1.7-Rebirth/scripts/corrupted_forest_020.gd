class_name CorruptedForest020
extends Node3D
## 0.2.0: visual da Floresta Corrompida — a árvore-mãe gigante esculpida no Blender
## (tools/rebirth/build_corrupted_trees_020.py), névoa de faíscas roxas subindo
## entre as árvores e uma luz roxa fraca no centro. Só visual: a colisão do tronco
## da árvore-mãe fica em PoiSites019 (exportada para o servidor como os outros locais).

const Layout = preload("res://scripts/world_layout.gd")
const TREE_SHADER: Shader = preload("res://art/corrupted_tree_020.gdshader")
const BARK_TEXTURE: Texture2D = preload("res://art/tree_bark.png")
const FOLIAGE_TEXTURE: Texture2D = preload("res://art/tree_foliage.png")
const MOTES := [70, 140, 220, 300]
const MOTE_RANGE := [95.0, 130.0, 170.0, 210.0]

var _quality := 1
var _mother_near: MeshInstance3D
var _mother_far: MeshInstance3D
var _motes: CPUParticles3D
var _crown_motes: CPUParticles3D
var _light: OmniLight3D
var _material: ShaderMaterial
var _aerial := false
var _near := true
var _check_clock := 0.0


func setup(center: Vector3, quality_profile: String = "balanced") -> void:
	position = center
	_quality = maxi(0, ["economy", "balanced", "high", "ultra"].find(quality_profile))
	_material = ShaderMaterial.new()
	_material.shader = TREE_SHADER
	_material.set_shader_parameter("bark_texture", BARK_TEXTURE)
	_material.set_shader_parameter("foliage_texture", FOLIAGE_TEXTURE)
	_material.set_shader_parameter("glow_energy", 1.6)
	_mother_near = _mesh_instance("MotherTree", "near")
	_mother_far = _mesh_instance("MotherTreeFar", "far")
	_motes = _make_motes("CorruptionMotes", Layout.CORRUPTED_ZONE_RADIUS * 0.8, Vector3(0, 3.5, 0), 4.0)
	_crown_motes = _make_motes("MotherTreeMotes", 9.0, Vector3(0, 13.0, 0), 6.5)
	_light = OmniLight3D.new()
	_light.name = "MotherGlow"
	_light.light_color = Color(0.74, 0.36, 1.0)
	_light.omni_range = 18.0
	_light.light_energy = 1.4
	_light.shadow_enabled = false
	_light.position = Vector3(0, 4.5, 0)
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 70.0
	_light.distance_fade_length = 20.0
	add_child(_light)
	configure_quality(quality_profile)


func configure_quality(profile: String) -> void:
	_quality = maxi(0, ["economy", "balanced", "high", "ultra"].find(profile))
	if not is_instance_valid(_mother_near): return
	var lod := "far" if _quality == 0 else ("hi" if _quality >= 2 else "near")
	var mesh := CartoonForest.load_glb_mesh("res://art/models/trees/corrupted_mother_%s.glb" % lod)
	if mesh != null: _mother_near.mesh = mesh
	_material.set_shader_parameter("quality_level", float(_quality))
	var near_end: float = [110.0, 150.0, 200.0, 240.0][_quality]
	_mother_near.visibility_range_end = near_end
	_mother_far.visibility_range_begin = near_end
	_mother_far.visibility_range_end = 1800.0
	_mother_near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _quality >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_motes.amount = MOTES[_quality]
	_crown_motes.amount = MOTES[_quality] / 3
	for particles in [_motes, _crown_motes]:
		particles.visibility_range_end = MOTE_RANGE[_quality]
	# A luz roxa só onde o aparelho aguenta (Alto/Ultra).
	_light.visible = _quality >= 2 and not _aerial


func set_aerial_view(value: bool) -> void:
	_aerial = value
	if not is_instance_valid(_mother_near): return
	_apply_motes()
	_light.visible = _quality >= 2 and not value


## 0.2.1: longe da floresta as faíscas param de ser simuladas (economia no celular).
func _process(delta: float) -> void:
	_check_clock += delta
	if _check_clock < 0.5 or not is_instance_valid(_motes): return
	_check_clock = 0.0
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null: return
	var near: bool = camera.global_position.distance_to(global_position) < float(MOTE_RANGE[_quality]) + 40.0
	if near != _near:
		_near = near
		_apply_motes()


func is_simulating_motes() -> bool:
	return is_instance_valid(_motes) and _motes.process_mode != Node.PROCESS_MODE_DISABLED


func _apply_motes() -> void:
	var active := _near and not _aerial
	for particles in [_motes, _crown_motes]:
		particles.emitting = active
		particles.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED


func get_mote_amount() -> int:
	return _motes.amount + _crown_motes.amount if is_instance_valid(_motes) else 0


func _mesh_instance(label: String, lod: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = CartoonForest.load_glb_mesh("res://art/models/trees/corrupted_mother_%s.glb" % lod)
	node.material_override = _material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_to_group(&"corrupted_trees")
	add_child(node)
	return node


func _make_motes(label: String, radius: float, offset: Vector3, height: float) -> CPUParticles3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.22, 0.22)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = _mote_texture()
	material.disable_receive_shadows = true
	quad.material = material
	var particles := CPUParticles3D.new()
	particles.name = label
	particles.mesh = quad
	particles.position = offset
	particles.lifetime = 6.0
	particles.preprocess = 6.0
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = Vector3(radius, height, radius)
	particles.direction = Vector3.UP
	particles.spread = 25.0
	particles.gravity = Vector3(0, 0.22, 0)
	particles.initial_velocity_min = 0.15
	particles.initial_velocity_max = 0.55
	particles.scale_amount_min = 0.6
	particles.scale_amount_max = 1.7
	particles.local_coords = false
	particles.draw_order = CPUParticles3D.DRAW_ORDER_INDEX
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.85, 0.45, 1.0, 0.0))
	ramp.set_color(1, Color(0.55, 0.20, 1.0, 0.0))
	ramp.add_point(0.25, Color(0.92, 0.55, 1.0, 0.95))
	ramp.add_point(0.7, Color(0.62, 0.28, 1.0, 0.7))
	particles.color_ramp = ramp
	particles.visibility_aabb = AABB(Vector3(-radius - 2.0, -radius * 0.5 - height, -radius - 2.0), Vector3(radius * 2.0 + 4.0, radius + height * 3.0, radius * 2.0 + 4.0))
	add_child(particles)
	return particles


static var _texture: ImageTexture
static func _mote_texture() -> ImageTexture:
	if _texture != null: return _texture
	var size := 32
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5 - size * 0.5, y + 0.5 - size * 0.5).length() / (size * 0.5)
			var a := clampf(1.0 - d, 0.0, 1.0)
			image.set_pixel(x, y, Color(1, 1, 1, a * a))
	_texture = ImageTexture.create_from_image(image)
	return _texture
