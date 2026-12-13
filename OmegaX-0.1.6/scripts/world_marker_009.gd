class_name OmegaWorldMarker
extends Node3D
## Um feixe por jogador: quatro malhas simples, sem partículas nem colisão.

const Settings = preload("res://scripts/user_settings.gd")
const BeamShader = preload("res://art/location_column_011.gdshader")
@export_range(12.0, 80.0) var column_height := 32.0
@export_range(0.5, 3.0) var column_width := 1.2
var peer_id := 0
var nickname := ""
var expires_at := 0.0
var _label: Label3D
var _pin: Node3D
var _player: Node3D
var _clock := 0.0
var _label_clock := 0.0
var _last_distance := -1
var _outer: MeshInstance3D
var _core: MeshInstance3D
var _base: MeshInstance3D


func configure(data: Dictionary, terrain: Node3D, player: Node3D) -> void:
	if bool(data.get("cancelled", false)):
		queue_free()
		return
	peer_id = int(data.get("peer_id", 0))
	nickname = str(data.get("nick", "")).left(20)
	_player = player
	var raw: Variant = data.get("position", Vector3.ZERO)
	var at := Vector3.ZERO
	if raw is Vector3:
		at = raw
	elif raw is Array and raw.size() == 3:
		at = Vector3(float(raw[0]), float(raw[1]), float(raw[2]))
	if not at.is_finite():
		return
	if is_instance_valid(terrain):
		at.y = maxf(at.y, float(terrain.get_height(at.x, at.z)))
	global_position = at + Vector3.UP * 0.05
	expires_at = Time.get_ticks_msec() / 1000.0 + 120.0
	column_height = clampf(float(data.get("height", Settings.get_value("marker_height", column_height))), 12.0, 80.0)
	column_width = clampf(float(data.get("width", Settings.get_value("marker_width", column_width))), 0.5, 3.0)
	if _label == null:
		_build()
	_outer.scale = Vector3(column_width, column_height, column_width)
	_outer.position.y = column_height * 0.5
	_core.scale = Vector3(column_width * 0.21, column_height, column_width * 0.21)
	_core.position.y = column_height * 0.5
	_base.scale = Vector3.ONE * maxf(0.8, column_width)
	_label.position.y = column_height + 3.0
	_last_distance = -1


func _mesh(mesh: Mesh, material: Material, node_name: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _build() -> void:
	set_meta("no_geometry_shadows", true)
	var glow := ShaderMaterial.new()
	glow.shader = BeamShader
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.5
	cylinder.bottom_radius = 0.5
	cylinder.height = 1.0
	cylinder.radial_segments = 12
	cylinder.cap_top = false
	cylinder.cap_bottom = false
	_outer = _mesh(cylinder, glow, "BlueLocationColumn")
	var center := ShaderMaterial.new()
	center.shader = BeamShader
	center.set_shader_parameter("beam_color", Color(0.32, 0.83, 1.0, 0.9))
	_core = _mesh(cylinder, center, "LuminousCore")
	var base_material := StandardMaterial3D.new()
	base_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	base_material.albedo_color = Color(0.12, 0.7, 1.0)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.62
	ring.outer_radius = 0.85
	ring.rings = 20
	ring.ring_segments = 4
	_base = _mesh(ring, base_material, "ExactLocationBase")
	_base.position.y = 0.08
	_pin = Node3D.new()
	add_child(_pin)
	var pin_mesh := CylinderMesh.new()
	pin_mesh.top_radius = 0.42
	pin_mesh.bottom_radius = 0.0
	pin_mesh.height = 1.0
	pin_mesh.radial_segments = 4
	var pin := MeshInstance3D.new()
	pin.mesh = pin_mesh
	pin.material_override = base_material
	pin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pin.add_child(pin)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = false
	_label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_label.font_size = 32
	_label.pixel_size = 0.024
	_label.modulate = Color(0.56, 0.88, 1.0)
	_label.outline_size = 6
	add_child(_label)


func _process(delta: float) -> void:
	if expires_at > 0 and Time.get_ticks_msec() / 1000.0 > expires_at:
		queue_free()
		return
	_clock += delta
	if _pin != null:
		_pin.position.y = column_height + 0.8 + sin(_clock * 2.0) * 0.14
		_pin.rotation.y += delta * 0.4
	_label_clock += delta
	if _label != null and is_instance_valid(_player) and _label_clock >= 0.2:
		_label_clock = fmod(_label_clock, 0.2)
		var distance := roundi(global_position.distance_to(_player.global_position))
		if distance != _last_distance:
			_last_distance = distance
			_label.text = "%s\n%d m" % [nickname, distance]
