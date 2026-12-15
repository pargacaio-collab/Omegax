class_name OmegaWorldMarker
extends Node3D
## Um feixe por jogador: poucas malhas simples, sem partículas nem colisão.
## 0.2.1: bem mais alto e grosso (estilo battle royale), engrossa com a distância para
## continuar fácil de ver de longe, e o nome/distância ficam sempre legíveis.

const Settings = preload("res://scripts/user_settings.gd")
const BeamShader = preload("res://art/location_column_011.gdshader")
@export_range(30.0, 140.0) var column_height := 90.0
@export_range(1.5, 6.0) var column_width := 3.2
const FAR_WIDEN_START := 40.0   # a partir daqui o feixe engrossa com a distância
const FAR_WIDEN_MAX := 6.0      # no máximo 6x a grossura escolhida
const LABEL_HEIGHT := 5.5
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
var _halo: MeshInstance3D
var _widen := 1.0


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
	column_height = clampf(float(data.get("height", Settings.get_value("marker_height", column_height))), 30.0, 140.0)
	column_width = clampf(float(data.get("width", Settings.get_value("marker_width", column_width))), 1.5, 6.0)
	if _label == null:
		_build()
	_outer.position.y = column_height * 0.5
	_core.position.y = column_height * 0.5
	_halo.position.y = column_height * 0.5
	_base.scale = Vector3.ONE * maxf(1.2, column_width * 0.9)
	_label.position.y = LABEL_HEIGHT
	_widen = _widen_for_player()
	_apply_width()
	_last_distance = -1
	_update_label()


func _widen_for_player() -> float:
	if not is_instance_valid(_player):
		return 1.0
	var distance := global_position.distance_to(_player.global_position)
	return clampf(distance / FAR_WIDEN_START, 1.0, FAR_WIDEN_MAX)


func _apply_width() -> void:
	var width := column_width * _widen
	_outer.scale = Vector3(width, column_height, width)
	_core.scale = Vector3(width * 0.34, column_height, width * 0.34)
	_halo.scale = Vector3(width * 1.9, column_height, width * 1.9)
	if _pin != null:
		_pin.scale = Vector3.ONE * maxf(2.2, width * 0.9)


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
	var soft := ShaderMaterial.new()
	soft.shader = BeamShader
	soft.set_shader_parameter("beam_color", Color(0.05, 0.45, 1.0, 0.16))
	_halo = _mesh(cylinder, soft, "SoftHalo")
	var base_material := StandardMaterial3D.new()
	base_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	base_material.albedo_color = Color(0.12, 0.7, 1.0)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.80
	ring.outer_radius = 1.10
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
	_label.no_depth_test = true
	_label.fixed_size = true
	_label.render_priority = 10
	_label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_label.font_size = 48
	_label.pixel_size = 0.0017
	_label.modulate = Color(1.0, 1.0, 1.0)
	_label.offset = Vector2(0, -26)
	_label.outline_size = 16
	_label.outline_modulate = Color(0.02, 0.10, 0.22, 0.95)
	add_child(_label)


func _process(delta: float) -> void:
	if expires_at > 0 and Time.get_ticks_msec() / 1000.0 > expires_at:
		queue_free()
		return
	_clock += delta
	if _outer != null:
		var widen := _widen_for_player()
		if absf(widen - _widen) > 0.02:
			_widen = widen
			_apply_width()
	if _pin != null:
		_pin.position.y = column_height + 1.5 + sin(_clock * 2.0) * 0.4
		_pin.rotation.y += delta * 0.4
	_label_clock += delta
	if _label_clock >= 0.2:
		_label_clock = fmod(_label_clock, 0.2)
		_update_label()


func _update_label() -> void:
	if _label == null or not is_instance_valid(_player):
		return
	var distance := roundi(global_position.distance_to(_player.global_position))
	if distance != _last_distance:
		_last_distance = distance
		_label.text = "%s\n%d m" % [nickname, distance]
