class_name SkinAvatar
extends WhiteMannequin
## Cinco personagens originais com esqueleto humanoide e malha ponderada.
## Os sockets virtuais preservam as armas/IK existentes; a geometria usa Skin.

const KnifeMotion = preload("res://scripts/knife_motion_016.gd")
const Catalog = preload("res://scripts/cosmetic_catalog.gd")
const ConsumableModels = preload("res://scripts/item_models_011.gd")
const EventAudio = preload("res://scripts/event_audio_014.gd")
const SURFACE_SHADER = preload("res://art/skin_surface_017.gdshader")
const RIG_POSITIONS := {
	"Torso": Vector3(0, 1.25, 0), "Neck": Vector3(0, 1.54, 0),
	"Head": Vector3(0, 1.71, -0.004),
	"LeftShoulder": Vector3(-0.242, 1.45, 0), "RightShoulder": Vector3(0.242, 1.45, 0),
	"LeftHip": Vector3(-0.105, 0.94, 0), "RightHip": Vector3(0.105, 0.94, 0)
}
const EMOTE_IDS := ["shuffle_011", "robot_011", "moonwalk_011", "disco_011", "sync_011", "hiphop_011", "festival_011", "fusion_011"]
const ACTION_IDS := ["grenade", "consume", "mini_shield", "large_shield", "medkit", "reload", "recoil", "hit", "death", "land", "jump", "fall", "equip", "melee", "fire"]
signal skin_changed(id: String)
signal emote_changed(id: String)
signal emote_finished(id: String)
var skin_id := "mr_shadow"
## 0.1.9: malha leve (<skin>_lite.glb, sem o nível de subdivisão, ~1/3 dos vértices) para bots e
## outros jogadores. No Android (renderizador GL) a pele é animada em todos os vértices a cada
## quadro, mesmo de longe; 26 personagens completos custavam ~3x a animação da 0.1.6.
@export var lite_model := false
## Jogador local: usa a malha leve só no preset Economia.
@export var lite_on_economy := false
var emote_id := ""
var _accessories: Array[Dictionary] = []
var _clock := 0.0
var _motion_speed := 0.0
var _previous_speed := 0.0
var _model_loaded := false
var _spring_accumulator := 0.0
var _visibility_clock := 0.0
var _spring_tick := 1.0 / 30.0
var _model: Node3D
var _skeleton: Skeleton3D
var _bindings: Array[Dictionary] = []
var _bone_rests: Array[Transform3D] = []
var _last_poses: Array[Transform3D] = []
var _uploaded_poses: Array[Transform3D] = []
var _bone_ids: Dictionary = {}
var _bone_chains: Array[PackedInt32Array] = []
var _bone_local_rests: Array[Transform3D] = []
var _preview_pose := false
var _ground_vertical := 0.0
var _ground_clearance := -1.0
var _ground_motion_known := false
var _ground_motion_clock := 0.0
var _landing_left := 0.0
var _jump_prepare_left := 0.0
var _jump_prepare_duration := 0.085
var _glider_grips: Dictionary = {}
var _ground_jump_active := false
var _jump_phase := "ground"

var _model_to_avatar := Transform3D.IDENTITY
var _avatar_to_model := Transform3D.IDENTITY
var _grounded := true
var _air_clock := 0.0
var _sliding := false
var _weapon_held := false
var _finger_curl := 0.0
var _action := ""
var _action_duration := 0.0
var _action_remaining := 0.0
var _consumable_progress := -1.0
var _consumable_exit_left := 0.0
var _consumable_exit_hands: Dictionary = {}
var _air_pose := ""
var _air_pose_weight := 0.0
var _freefall_weight := 0.0
var _gliding_weight := 0.0
# AnimationPlayer owns the locomotion proxies; weapon IK owns armed hands.
# The final skeletal compositor gives exclusive upper-body ownership to an
# action, emote or flight pose. All transforms remain rigid and rest-relative.
var _pose_owners: Dictionary = {}
var _motion_local := Vector3.ZERO
var _aiming := false
var _aim_pitch := 0.0
var _weapon_id := "rifle"
var _knife_variant := 0
var _emote_phase := ""
var _emote_exit_left := 0.0
var _crouching := false



func set_air_pose(state: String) -> void:
	var next := state if state in ["ship", "fall", "glide"] else ""
	if next == _air_pose:
		return
	_air_pose = next
	if not _air_pose.is_empty():
		_jump_prepare_left = 0.0
		_landing_left = 0.0
		stop_emote(true)
		play_action("", 0.0)
		_grounded = false
		_ground_motion_known = false
		_ground_jump_active = false


func set_motion_direction(local_velocity: Vector3) -> void:
	_motion_local = local_velocity if local_velocity.is_finite() else Vector3.ZERO


func set_weapon_context(aiming: bool, pitch: float, weapon: String = "rifle") -> void:
	_aiming = aiming
	_aim_pitch = clampf(pitch, -1.2, 1.2) if is_finite(pitch) else 0.0
	_weapon_id = weapon

static var _toon_materials: Dictionary = {}
static var _skin_scenes: Dictionary = {}
static var _shared_animation_library: AnimationLibrary


func set_preview_pose(enabled: bool = true) -> void:
	_preview_pose = enabled
	if is_node_ready():
		set_motion(_motion_speed, not _grounded, _crouching)
		animation_player.advance(0.0)
		_sync_skeleton()


func prepare_ground_jump(duration: float = 0.085) -> void:
	if _grounded and _air_pose.is_empty():
		_jump_prepare_duration = clampf(duration, 0.04, 0.16)
		_jump_prepare_left = _jump_prepare_duration
		set_motion(_motion_speed, false, _crouching)


func set_ground_motion(grounded: bool, vertical_velocity: float, clearance: float = -1.0) -> void:
	if not _air_pose.is_empty():
		_ground_motion_known = false
		_ground_jump_active = false
		return
	_ground_motion_known = true
	_ground_motion_clock = _clock
	_ground_vertical = vertical_velocity if is_finite(vertical_velocity) else 0.0
	_ground_clearance = clearance if is_finite(clearance) else -1.0
	if not grounded and _grounded:
		_air_clock = 0.0
		_ground_jump_active = true
	elif grounded and not _grounded:
		_landing_left = 0.26 if _ground_jump_active else 0.0
		_ground_jump_active = false
	_grounded = grounded


func get_ground_jump_phase() -> String:
	return _jump_phase



func _ready() -> void:
	process_priority = 20
	super._ready()
	animation_player.animation_finished.connect(_on_animation_finished)
	set_process(true)
	_sync_skeleton()


func _build_body() -> void:
	var body := _pivot(self, "Body", Vector3.ZERO)
	body.set_meta("skin_part", true)
	for key in RIG_POSITIONS:
		var joint := _pivot(body, str(key), RIG_POSITIONS[key])
		joint.set_meta("skin_part", true)
		if "Shoulder" in key or "Hip" in key:
			var child := _pivot(joint, "Elbow" if "Shoulder" in key else "Knee", Vector3(0, -0.31 if "Shoulder" in key else -0.43, 0))
			child.set_meta("skin_part", true)
			var socket := _pivot(child, "Hand" if "Shoulder" in key else "Foot", Vector3(0, -0.305, -0.004) if "Shoulder" in key else Vector3(0, -0.465, -0.055))
			socket.set_meta("skin_part", true)
	_apply_skin_model()


func set_skin(id: String) -> void:
	var valid_id := str(Catalog.get_skin(id).id)
	if skin_id == valid_id and _model_loaded:
		return
	skin_id = valid_id
	if is_node_ready():
		# Geometria nova mantém o controlador e os sockets na pose atual.
		_apply_skin_model()
		_sync_skeleton()
		skin_changed.emit(skin_id)


func get_skin_id() -> String:
	return skin_id


func set_lite_model(enabled: bool) -> void:
	if lite_model == enabled: return
	lite_model = enabled
	if is_node_ready() and _model_loaded:
		_apply_skin_model()
		_sync_skeleton()


func uses_lite_model() -> bool:
	if lite_model: return true
	return lite_on_economy and is_inside_tree() and str(get_tree().get_meta("graphics_quality", "balanced")) == "economy"


func get_model_path() -> String:
	var path: String = Catalog.get_skin(skin_id).model
	if uses_lite_model():
		var lite := path.trim_suffix(".glb") + "_lite.glb"
		if ResourceLoader.exists(lite): return lite
	return path


func _apply_skin_model() -> void:
	var path: String = get_model_path()
	if not _skin_scenes.has(path):
		_skin_scenes[path] = load(path) as PackedScene
	var scene := _skin_scenes[path] as PackedScene
	if scene == null:
		push_error("Não foi possível carregar a skin: " + path)
		return
	if is_instance_valid(_model):
		_model.free()
	for record in _accessories:
		if is_instance_valid(record.node):
			record.node.free()
	_accessories.clear()
	_model = scene.instantiate() as Node3D
	_model.name = "SkinnedModel"
	add_child(_model)
	_skeleton = _find_skeleton(_model)
	if _skeleton == null:
		push_error("Skin sem esqueleto humanoide: " + path)
		return
	_model_to_avatar = global_transform.affine_inverse() * _skeleton.global_transform
	_avatar_to_model = _model_to_avatar.affine_inverse()
	_configure_materials(_model)
	_bind_skeleton()
	_model_loaded = true


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var result := _find_skeleton(child)
		if result != null:
			return result
	return null


func _configure_materials(node: Node) -> void:
	if node is MeshInstance3D:
		node.set_meta("skin_part", true)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if str(get_tree().get_meta("graphics_quality", "balanced")) == "economy" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		node.custom_aabb = AABB(Vector3(-1.0, -0.12, -1.3), Vector3(2.0, 2.50, 2.60))
		if not _toon_materials.has("cel_vertex_011"):
			var material := ShaderMaterial.new()
			material.shader = SURFACE_SHADER
			_toon_materials["cel_vertex_011"] = material
		node.material_override = _toon_materials["cel_vertex_011"]
	for child in node.get_children():
		_configure_materials(child)


func _bind_skeleton() -> void:
	_bindings.clear()
	_bone_rests.clear()
	_last_poses.clear()
	_uploaded_poses.clear()
	_bone_ids.clear()
	_bone_chains.clear()
	_bone_local_rests.clear()
	var paths := {"Hips": "Body", "Spine": "Body/Torso", "Neck": "Body/Neck", "Head": "Body/Head"}
	var origins := {"Hips": Vector3.ZERO, "Spine": RIG_POSITIONS.Torso, "Neck": RIG_POSITIONS.Neck, "Head": RIG_POSITIONS.Head}
	for side in ["Left", "Right"]:
		var sign_x := -1.0 if side == "Left" else 1.0
		for definition in [["UpperArm", "Shoulder", Vector3(sign_x * 0.242, 1.45, 0)],
				["LowerArm", "Shoulder/Elbow", Vector3(sign_x * 0.242, 1.14, 0)],
				["Hand", "Shoulder/Elbow/Hand", Vector3(sign_x * 0.242, 0.835, -0.004)],
				["UpperLeg", "Hip", Vector3(sign_x * 0.105, 0.94, 0)],
				["LowerLeg", "Hip/Knee", Vector3(sign_x * 0.105, 0.51, 0)],
				["Foot", "Hip/Knee/Foot", Vector3(sign_x * 0.105, 0.045, -0.055)]]:
			paths[side + str(definition[0])] = "Body/" + side + str(definition[1])
			origins[side + str(definition[0])] = definition[2]
	for index in _skeleton.get_bone_count():
		var bone_name := _skeleton.get_bone_name(index)
		var rest := _skeleton.get_bone_global_rest(index)
		_bone_rests.append(rest)
		_last_poses.append(rest)
		_uploaded_poses.append(Transform3D(Basis.IDENTITY, Vector3.INF))
		_bone_ids[bone_name] = index
		var parent := _skeleton.get_bone_parent(index)
		_bone_local_rests.append(_skeleton.get_bone_global_rest(parent).affine_inverse() * rest if parent >= 0 else rest)
		var proxy: Node3D
		var origin := Vector3.ZERO
		if paths.has(bone_name):
			proxy = get_node(paths[bone_name]) as Node3D
			origin = origins[bone_name]
		elif bone_name.begins_with("Hair") or bone_name.begins_with("Ear"):
			origin = _model_to_avatar * rest.origin
			proxy = Node3D.new()
			proxy.name = bone_name
			get_node("Body/Head").add_child(proxy)
			proxy.position = origin - RIG_POSITIONS.Head
			_accessories.append({"node": proxy, "base": Vector3.ZERO, "angle": Vector2.ZERO, "velocity": Vector2.ZERO,
					"hair": bone_name.begins_with("Hair"), "seed": float(index) * 1.37, "name": bone_name})
		var finger := bone_name.ends_with("Index") or bone_name.ends_with("Middle") or bone_name.ends_with("Ring") or bone_name.ends_with("Pinky") or bone_name.ends_with("Thumb")
		var rest_inverse := Transform3D(Basis.IDENTITY, origin).affine_inverse()
		_bindings.append({"id": index, "name": bone_name, "parent": parent, "proxy": proxy,
			"foot": bone_name.ends_with("Foot"), "finger": (0.45 if bone_name.ends_with("Index") else (0.35 if bone_name.ends_with("Thumb") else 1.0)) if finger else 0.0,
			"arm": "Arm" in bone_name or "Hand" in bone_name,
			"rest_inverse": rest_inverse, "motion_rest": rest_inverse * _model_to_avatar * rest})
	# Descendants and rest-relative transforms never change between poses.
	for root_index in _bindings.size():
		var chain := PackedInt32Array()
		for index in _bindings.size():
			var ancestor := index
			while ancestor >= 0:
				if ancestor == root_index:
					chain.append(index)
					break
				ancestor = int(_bindings[ancestor].parent)
		_bone_chains.append(chain)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		_spring_accumulator = 0.0
		_previous_speed = _motion_speed
		return
	delta = clampf(delta, 0, 0.1)
	_clock += delta
	# Remote modes without vertical-velocity snapshots retain the timed
	# fallback rather than reusing a stale physical sample from an earlier mode.
	if _ground_motion_known and _clock - _ground_motion_clock > 0.20:
		_ground_motion_known = false
	_landing_left = maxf(0.0, _landing_left - delta)
	_jump_prepare_left = maxf(0.0, _jump_prepare_left - delta)
	_air_pose_weight = move_toward(_air_pose_weight,0.0 if _air_pose.is_empty() else 1.0,delta*5.0)
	_freefall_weight = move_toward(_freefall_weight,1.0 if _air_pose == "fall" else 0.0,delta*3.5)
	_gliding_weight = move_toward(_gliding_weight,1.0 if _air_pose == "glide" else 0.0,delta*3.5)
	_air_clock = 0.0 if _grounded else _air_clock + delta
	_emote_exit_left = maxf(0.0, _emote_exit_left - delta)
	_consumable_exit_left = maxf(0.0,_consumable_exit_left-delta)
	_action_remaining = maxf(0, _action_remaining - delta)
	if _action_remaining <= 0 and _action != "death":
		_action = ""
	# 0.2.2: a mão fecha em volta da garrafa e fica aberta sob o kit.
	var gripping := _weapon_held or _air_pose == "glide"
	var curl_target := 0.86 if gripping else (0.18 if emote_id.is_empty() else 0.3)
	if _action in ["consume", "mini_shield", "large_shield"]:
		curl_target = SHIELD_FINGER_CURL
	elif _action == "medkit":
		curl_target = 0.12
	_finger_curl = lerpf(_finger_curl, curl_target, 1.0 - exp(-delta * 14.0))
	# Indicador meio esticado só no gatilho da arma; na garrafa fecha junto.
	var index_target := 0.9 if not _weapon_held and _action in ["consume", "mini_shield", "large_shield"] else 0.45
	_index_curl = lerpf(_index_curl, index_target, 1.0 - exp(-delta * 14.0))
	_visibility_clock += delta
	if _visibility_clock >= 0.25:
		_visibility_clock = 0
		var camera := get_viewport().get_camera_3d()
		var distance := global_position.distance_squared_to(camera.global_position) if camera != null else 0.0
		_spring_tick = 1.0 / 30.0 if distance < 35.0 * 35.0 else 1.0 / 12.0
	_spring_accumulator += delta
	var secondary_tick := _spring_accumulator >= _spring_tick
	if secondary_tick:
		_tick_hair(minf(_spring_accumulator, 0.1))
		_spring_accumulator = 0
	# Near actors follow weapon IK every frame; distant actors update at12Hz.
	if _spring_tick <= 1.0 / 30.0 or secondary_tick:
		_sync_skeleton()


func _tick_hair(elapsed: float) -> void:
	var steps := maxi(1, ceili(elapsed / 0.02))
	var step := elapsed / steps
	var acceleration := clampf((_motion_speed - _previous_speed) / maxf(elapsed, 0.001), -18, 18)
	_previous_speed = _motion_speed
	var vertical := 0.0
	if get_parent() is CharacterBody3D:
		vertical = (get_parent() as CharacterBody3D).velocity.y
	for record in _accessories:
		var node: Node3D = record.node
		var phase_offset: float = record.seed
		var hair: bool = record.hair
		var target := Vector2(sin(_clock * 2.2 + phase_offset) * 0.018 + sin(_clock * 8.0 + phase_offset) * _motion_speed * 0.007 + acceleration * 0.003 - clampf(vertical, -15, 8) * 0.003,
				sin(_clock * 1.6 + phase_offset) * 0.020 + sin(_clock * 5.0 + phase_offset) * _motion_speed * 0.004)
		if not _grounded:
			target.x += 0.035 + sin(_clock * 4 + phase_offset) * 0.025
		if not emote_id.is_empty():
			target += Vector2(sin(_clock * 6 + phase_offset) * 0.07, cos(_clock * 4 + phase_offset) * 0.055)
		if _action == "land":
			target.x -= sin((1.0 - _action_remaining / maxf(_action_duration, 0.01)) * PI) * 0.12
		if str(record.name) == "HairFront":
			target *= 0.55
		var angle: Vector2 = record.angle
		var speed: Vector2 = record.velocity
		for _index in steps:
			speed += (target - angle) * (125.0 if hair else 75.0) * step
			speed *= exp(-(15.0 if hair else 9.0) * step)
			angle += speed * step
		record.angle = angle.clamp(Vector2(-0.22, -0.20), Vector2(0.22, 0.20))
		record.velocity = speed
		node.rotation = Vector3(record.angle.x, 0, record.angle.y)


func _sync_skeleton() -> void:
	if not is_instance_valid(_skeleton) or _bindings.is_empty():
		return
	_pose_owners.clear()
	# Godot already caches proxy global transforms. Keep that cache and only
	# compose the immutable rest-space product once when binding the rig.
	var to_avatar := global_transform.affine_inverse()
	var base_owner := "emote" if not emote_id.is_empty() else ("presentation" if String(_state).begins_with("presentation_idle") else "locomotion")
	var armed := _weapon_held and emote_id.is_empty()
	for index in _bindings.size():
		var record := _bindings[index]
		var proxy: Node3D = record.proxy
		if is_instance_valid(proxy):
			var relative := to_avatar * proxy.global_transform
			# Never inherit scale from animation tracks, a view model or a body type.
			relative.basis = relative.basis.orthonormalized()
			_pose_owners[record.name] = "weapon" if armed and record.arm else base_owner
			_last_poses[index] = _avatar_to_model * relative * record.motion_rest
			if record.foot and _grounded and emote_id.is_empty():
				# Counter-rotate ankles to keep soles on the support plane through crouch/strides.
				_last_poses[index].basis = _bone_rests[index].basis
		else:
			var parent: int = record.parent
			_last_poses[index] = _last_poses[parent] * _bone_local_rests[index] if parent >= 0 else _bone_rests[index]
	if _air_pose_weight > 0.001 or _freefall_weight > 0.001 or _gliding_weight > 0.001:
		_apply_air_pose()
	elif emote_id.is_empty():
		_apply_ground_jump_pose()
		_apply_action_pose()
	var curl := _finger_curl
	var thumb := Basis(Vector3.RIGHT, curl * 0.35)
	var trigger := Basis(Vector3.RIGHT, curl * _index_curl)
	var fingers := Basis(Vector3.RIGHT, curl)
	for index in _bindings.size():
		var finger: float = _bindings[index].finger
		if finger > 0.0:
			_last_poses[index].basis = _last_poses[index].basis * (thumb if finger == 0.35 else (trigger if finger == 0.45 else fingers))
		_last_poses[index].basis = _last_poses[index].basis.orthonormalized()
		# Persistent overrides already contain unchanged bones. Avoid dirtying
		# the render skeleton twice or forcing a synchronous complete rebuild.
		if not _last_poses[index].is_equal_approx(_uploaded_poses[index]):
			_skeleton.set_bone_global_pose_override(index, _last_poses[index], 1.0, true)
			_uploaded_poses[index] = _last_poses[index]


func get_hand_transform(side: String = "Right") -> Transform3D:
	if is_instance_valid(_skeleton):
		var index := int(_bone_ids.get(side + "Hand", -1))
		if index >= 0 and index < _last_poses.size():
			var pose := _skeleton.global_transform * _last_poses[index]
			pose.basis = pose.basis * _bone_rests[index].basis.inverse()
			return pose
	return (get_node("Body/" + side + "Shoulder/Elbow/Hand") as Node3D).global_transform


func get_action_item_transform(item: String) -> Transform3D:
	# 0.2.2: o item fica de verdade na palma da mão direita (os dedos fecham em
	# volta da garrafa; o kit fica apoiado na palma), seguindo o osso da mão.
	if item not in ["consume", "mini_shield", "big_shield", "large_shield", "medkit"]:
		return get_hand_transform("Right")
	return _hand_frame("Right") * action_item_palm_offset(item)


## Ponto do item (espaço do item) que fica no pulso direito.
func get_action_item_grip(item: String) -> Vector3:
	return action_item_palm_offset(item).affine_inverse().origin


## Quadro ortonormal do osso da mão (global): x = lado oposto ao polegar,
## y = direção dos dedos, z = palma (para onde os dedos fecham).
func _hand_frame(side: String) -> Transform3D:
	var index := int(_bone_ids.get(side + "Hand", -1))
	if not is_instance_valid(_skeleton) or index < 0 or index >= _last_poses.size():
		return get_hand_transform(side)
	var pose := _skeleton.global_transform * _last_poses[index]
	return Transform3D(pose.basis.orthonormalized(), pose.origin)


## Onde o item fica no quadro da mão. Garrafa: o eixo atravessa a palma e o
## gargalo sai do lado do polegar (-x). Kit: deitado sobre a palma aberta.
func action_item_palm_offset(item: String) -> Transform3D:
	var palm := maxf(_hand_extent("Right").end.z, SHIELD_PALM_GAP)
	if item == "medkit":
		# y do kit = palma (z da mão); a caixa (fundo em y=.02) encosta na
		# palma e fica à frente do pulso, sem o antebraço entrar nela.
		return Transform3D(Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)),
				Vector3(0.0, MEDKIT_ALONG_FINGERS, palm - 0.02 + MEDKIT_PALM_GAP))
	var size := 0.72 if item == "mini_shield" else 1.0
	# Garrafa em pé no punho: o eixo atravessa a palma (x da mão), a palma (z)
	# encosta no corpo da garrafa e os dedos (y) dão a volta pela frente dela.
	return Transform3D(Basis(Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)),
			Vector3(-SHIELD_GRIP_HEIGHT * size, SHIELD_PALM_ALONG, 0.105 * size + palm))


const SHIELD_FINGER_CURL := 1.15
const SHIELD_GRIP_HEIGHT := 0.19
const SHIELD_PALM_ALONG := 0.045
const SHIELD_PALM_GAP := 0.02
const MEDKIT_ALONG_FINGERS := 0.11
const MEDKIT_PALM_GAP := 0.021


var _hand_extents: Dictionary = {}
var _index_curl := 0.45


## Volume da mão (sem os dedos) no quadro ortonormal do osso da mão; serve
## para encostar a garrafa/o kit na superfície real da palma de cada skin.
func _hand_extent(side: String = "Right") -> AABB:
	var extent_key := get_model_path() + ":" + side
	if _hand_extents.has(extent_key): return _hand_extents[extent_key]
	var box := AABB()
	if not is_instance_valid(_model) or not is_instance_valid(_skeleton) or _last_poses.is_empty():
		return box
	var hand_index := int(_bone_ids.get(side + "Hand", -1))
	if hand_index < 0 or hand_index >= _last_poses.size(): return box
	var to_hand: Transform3D = _hand_frame(side).affine_inverse() * _skeleton.global_transform
	var first := true
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mi as MeshInstance3D
		if mesh_instance.skin == null or mesh_instance.mesh == null: continue
		var bind_map: Array[int] = []
		var hand_side: Array[bool] = []
		for b in mesh_instance.skin.get_bind_count():
			var bone := mesh_instance.skin.get_bind_bone(b)
			if bone < 0: bone = _skeleton.find_bone(mesh_instance.skin.get_bind_name(b))
			bind_map.append(bone)
			var bone_name := str(_skeleton.get_bone_name(bone)) if bone >= 0 else ""
			hand_side.append(bone_name == side + "Hand")
		for surface in mesh_instance.mesh.get_surface_count():
			var arrays := mesh_instance.mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var ids = arrays[Mesh.ARRAY_BONES]
			var weights = arrays[Mesh.ARRAY_WEIGHTS]
			if verts.is_empty() or ids == null or weights == null: continue
			var n := int(weights.size() / verts.size())
			for i in verts.size():
				var hand_weight := 0.0
				for j in n:
					if hand_side[int(ids[i*n + j])]: hand_weight += weights[i*n + j]
				if hand_weight < 0.5: continue
				var point := Vector3.ZERO
				for j in n:
					var w: float = weights[i*n + j]
					if w <= 0.0001: continue
					var idx := int(ids[i*n + j])
					if bind_map[idx] < 0 or bind_map[idx] >= _last_poses.size(): continue
					point += (_last_poses[bind_map[idx]] * mesh_instance.skin.get_bind_pose(idx)) * verts[i] * w
				var local: Vector3 = to_hand * point
				if first: box = AABB(local, Vector3.ZERO); first = false
				else: box = box.expand(local)
	if not first:
		box = box.grow(0.003)
		_hand_extents[extent_key] = box
	return box


func get_consumable_choreography(_item: String, _progress: float) -> Dictionary:
	# Retained for callers from older scenes; third-person props stay closed.
	return {"closed_prop": true, "lid": 0.0, "dressing": Transform3D.IDENTITY, "fp_prop_only": true}


func set_weapon_held(enabled: bool) -> void:
	_weapon_held = enabled
	# A restored weapon owns both wrists immediately. A cosmetic consumable
	# exit must never override its grip or delay an interrupting shot.
	if enabled and _action.is_empty():
		_consumable_exit_left = 0.0
		_consumable_exit_hands.clear()


func set_sliding(enabled: bool) -> void:
	_sliding = enabled


func play_action(action: String, duration: float = 0.35) -> void:
	if action.is_empty():
		_consumable_exit_left = 0.0
		_consumable_exit_hands.clear()
		_action = ""
		_action_remaining = 0.0
		_consumable_progress = -1.0
		# Rebuild immediately from the current locomotion/weapon proxies. A
		# cancellation cannot leave a consumable hand or head pose behind.
		_sync_skeleton()
		return
	action = {"hurt": "hit", "drink": "consume", "heal": "medkit", "big_shield": "large_shield", "fire": "recoil"}.get(action, action)
	if action not in ACTION_IDS or not _air_pose.is_empty():
		return
	if _action == action and _action_remaining > 0.0 and action not in ["recoil", "hit"]:
		return
	if _action == "death" and action != "death":
		return
	if _action in ["consume", "mini_shield", "large_shield", "medkit"] and action in ["land", "jump", "fall", "equip"]:
		return
	stop_emote(true)
	_action = action
	_consumable_exit_left = 0.0
	_consumable_exit_hands.clear()
	_consumable_progress = -1.0
	_action_duration = maxf(duration, 0.08)
	_action_remaining = _action_duration


func set_knife_attack(variant: int, seek: float = 0.0) -> void:
	_knife_variant = KnifeMotion.normalize(variant)
	var total := KnifeMotion.duration(_knife_variant)
	play_action("melee", total)
	if _action == "melee": _action_remaining = maxf(0.0, total - seek)


func set_consumable_visual_progress(item: String, progress: float) -> void:
	var action: String = "large_shield" if item in ["big_shield", "large_shield"] else item
	if action == _action and action in ["consume", "mini_shield", "large_shield", "medkit"]:
		_consumable_progress = clampf(progress, 0.0, 1.0)


func _action_progress() -> float:
	if _consumable_progress >= 0.0 and _action in ["consume", "mini_shield", "large_shield", "medkit"]:
		return _consumable_progress
	return clampf(1.0-_action_remaining/maxf(_action_duration,0.01),0.0,1.0)


func _rotate_bone_chain(bone_name: String, rotation_amount: Vector3) -> void:
	var root_index := int(_bone_ids.get(bone_name, -1))
	if root_index < 0:
		return
	var origin := _last_poses[root_index].origin
	var rotation_basis := Basis.from_euler(rotation_amount)
	var change := Transform3D(rotation_basis, origin - rotation_basis * origin)
	var owner_label := "flight" if not _air_pose.is_empty() else "action:" + _action
	for index in _bone_chains[root_index]:
		_last_poses[index] = change * _last_poses[index]
		_pose_owners[_bindings[index].name] = owner_label


func _move_bone_chain(bone_name: String, destination: Transform3D, weight: float) -> void:
	var root_index := int(_bone_ids.get(bone_name, -1))
	if root_index < 0:
		return
	var original := _last_poses[root_index]
	var blended := original.interpolate_with(destination, weight)
	var change := blended * original.affine_inverse()
	var owner_label := "flight" if not _air_pose.is_empty() else "action:" + _action
	for index in _bone_chains[root_index]:
		_last_poses[index] = change * _last_poses[index]
		_pose_owners[_bindings[index].name] = owner_label


func _pose_action_hand(side: String, at: Vector3, weight: float, palm_rotation: Vector3 = Vector3.INF, pose_owner: String = "", elbow_hint: Vector3 = Vector3.INF) -> void:
	var upper := int(_bone_ids.get(side + "UpperArm", -1))
	var lower := int(_bone_ids.get(side + "LowerArm", -1))
	var hand := int(_bone_ids.get(side + "Hand", -1))
	if upper < 0 or lower < 0 or hand < 0 or weight <= 0.001:
		return
	var shoulder := _last_poses[upper].origin
	var upper_length := _bone_rests[upper].origin.distance_to(_bone_rests[lower].origin)
	var lower_length := _bone_rests[lower].origin.distance_to(_bone_rests[hand].origin)
	# Blend the endpoint, then solve one complete rigid chain. Clamping only
	# the cosine-law distance while leaving the hand at the requested point
	# stretched the forearm whenever a crouched player drank a shield.
	var requested := _last_poses[hand].origin.lerp(_avatar_to_model * at, clampf(weight, 0.0, 1.0))
	var offset := requested - shoulder
	var distance := clampf(offset.length(), absf(upper_length - lower_length) + 0.025, upper_length + lower_length - 0.006)
	var direction := offset.normalized() if offset.length_squared() > 0.00001 else Vector3.DOWN
	var target := shoulder + direction * distance
	var along := (upper_length * upper_length - lower_length * lower_length + distance * distance) / (2.0 * distance)
	var height := sqrt(maxf(0.0, upper_length * upper_length - along * along))
	if not elbow_hint.is_finite():
		elbow_hint = Vector3(-0.65 if side == "Left" else 0.65, -0.55, 0.45)
	var hint := _avatar_to_model.basis * elbow_hint
	var bend := (hint - direction * hint.dot(direction)).normalized()
	var elbow := shoulder + direction * along + bend * height
	var upper_direction := (_last_poses[lower].origin - shoulder).normalized()
	var upper_basis := Basis(Quaternion(upper_direction, (elbow - shoulder).normalized())) * _last_poses[upper].basis
	_move_bone_chain(side + "UpperArm", Transform3D(upper_basis.orthonormalized(), shoulder), 1.0)
	var lower_origin := _last_poses[lower].origin
	var lower_direction := (_last_poses[hand].origin - lower_origin).normalized()
	var lower_basis := Basis(Quaternion(lower_direction, (target - lower_origin).normalized())) * _last_poses[lower].basis
	_move_bone_chain(side + "LowerArm", Transform3D(lower_basis.orthonormalized(), lower_origin), 1.0)
	var drinking := _action in ["consume", "mini_shield", "large_shield"]
	if not palm_rotation.is_finite():
		palm_rotation = Vector3(0.80, 0, 0) if drinking else Vector3(-0.18, -0.12 if side == "Right" else 0.12, 0)
	var palm := _avatar_to_model.basis * Basis.from_euler(palm_rotation) * _model_to_avatar.basis * _bone_rests[hand].basis
	var palm_basis := _last_poses[hand].basis.get_rotation_quaternion().slerp(palm.get_rotation_quaternion(), weight)
	_move_bone_chain(side + "Hand", Transform3D(Basis(palm_basis), _last_poses[hand].origin), 1.0)
	for suffix in ["UpperArm", "LowerArm", "Hand"]:
		_pose_owners[side + suffix] = pose_owner if not pose_owner.is_empty() else ("flight" if not _air_pose.is_empty() else "action:" + _action)


func _posed_anchor(bone: String, fallback: Vector3) -> Vector3:
	var index := int(_bone_ids.get(bone, -1))
	return _model_to_avatar * _last_poses[index].origin if index >= 0 else fallback


func _apply_action_pose() -> void:
	if _action.is_empty() or (_action_remaining <= 0 and _action != "death"):
		# Weapon IK owns both arms while aiming; the trunk follows the sight
		# gently without rotating shoulders a second time.
		if _weapon_held and _aiming:
			_rotate_bone_chain("Head", Vector3(_aim_pitch * 0.12, 0, 0))

		return
	var progress := _action_progress()
	var weight := smoothstep(0.0, 0.08, progress) * (1.0 - smoothstep(0.92, 1.0, progress))
	var head := _posed_anchor("Head", RIG_POSITIONS.Head)
	var chest := _posed_anchor("Spine", RIG_POSITIONS.Torso)
	match _action:
		"consume", "mini_shield", "large_shield":
			_apply_drink_pose(progress, weight)
		"medkit":
			_apply_medkit_pose(progress, weight)

		"reload":
			# The animated magazine and gun grips drive armed hands together.
			if not _weapon_held:
				_pose_action_hand("Left", chest + Vector3(-0.015, -0.055 + sin(progress * TAU) * 0.035, -0.30), weight)
			_rotate_bone_chain("Head", Vector3(0.10, 0.05, 0) * weight)
		"grenade":
			var throw_phase := smoothstep(0.35, 0.75, progress)
			_rotate_bone_chain("Spine", Vector3(0, (0.16 - throw_phase * 0.3) * weight, 0))
			_pose_action_hand("Right", chest + Vector3(0.24, lerpf(0.55, 0.12, throw_phase), lerpf(0.14, -0.48, throw_phase)), weight)
		"recoil":
			# Gun IK already recoils both hands; add a short chest reaction only.
			_rotate_bone_chain("Spine", Vector3(-0.045 * exp(-progress * 10), 0, 0))
		"equip":
			_rotate_bone_chain("Head", Vector3(0.08, -0.04, 0) * weight)
		"melee":
			# The weapon IK owns the wrists. Rotate the lower torso/head only:
			# rotating Spine after IK also rotated the hand sockets off the knife.
			var turn := KnifeMotion.torso(progress * KnifeMotion.duration(_knife_variant), _knife_variant)
			_rotate_bone_chain("Head", Vector3(turn.x, turn.y * .35, turn.z))
		"hit":
			_rotate_bone_chain("Spine", Vector3(0.10, 0.03, -0.025) * sin(progress * PI))
			_rotate_bone_chain("Head", Vector3(-0.055, 0, 0.035) * sin(progress * PI))
		"land":
			if _landing_left <= 0.0:
				_rotate_bone_chain("Spine", Vector3(-0.09, 0, 0) * sin(progress * PI))
		"death":
			_rotate_bone_chain("Spine", Vector3(0.65, 0.10, -0.23) * smoothstep(0.0, 0.8, progress))
			_rotate_bone_chain("Head", Vector3(0.20, -0.10, 0.08) * smoothstep(0.0, 0.8, progress))
		"jump", "fall":
			if not _ground_jump_active and not _weapon_held:
				_rotate_bone_chain("LeftUpperArm", Vector3(-0.06, 0, -0.08) * weight)
				_rotate_bone_chain("RightUpperArm", Vector3(-0.06, 0, 0.08) * weight)


## 0.2.2: beber o escudo em 3ª pessoa (simples, no espírito dos battle royales
## antigos): a mão fecha em volta da garrafa, sobe com ela em pé, encosta o
## gargalo na boca, inclina a cabeça para trás e dá goles; no fim abaixa.
## O escudo grande é pesado: a mão esquerda apoia o fundo. Pernas não mudam.
const MOUTH_FROM_HEAD := Vector3(0.0, -0.10, -0.105)
const DRINK_LOW_CAP := Vector3(0.14, -0.30, -0.17)

func drink_phase(progress: float) -> float:
	return smoothstep(0.0, 0.18, progress) * (1.0 - smoothstep(0.84, 1.0, progress))


## Peso do braço: entra rápido (≈0,25 s) mesmo em usos longos.
func _consumable_weight(progress: float, weight: float) -> float:
	var ramp := minf(0.08, 0.25 / maxf(_action_duration, 0.01))
	return smoothstep(0.0, ramp, progress) * (1.0 - smoothstep(0.92, 1.0, progress)) * signf(weight + progress)


## Coloca o pulso de `side` exatamente no quadro pedido (espaço do avatar).
func _pose_hand_frame(side: String, frame: Transform3D, weight: float, elbow_hint: Vector3 = Vector3.INF) -> void:
	var hand := int(_bone_ids.get(side + "Hand", -1))
	if hand < 0:
		return
	var rest := (_model_to_avatar.basis * _bone_rests[hand].basis).orthonormalized()
	var turn := frame.basis.orthonormalized() * rest.inverse()
	_pose_action_hand(side, frame.origin, weight, turn.get_euler(), "", elbow_hint)


## Quadro da mão (x, y=dedos, z=palma) a partir da palma e dos dedos desejados.
static func _palm_basis(palm: Vector3, fingers: Vector3) -> Basis:
	var z := palm.normalized()
	var y := (fingers - z * fingers.dot(z)).normalized()
	return Basis(y.cross(z), y, z)


func _mouth_point() -> Vector3:
	var index := int(_bone_ids.get("Head", -1))
	if index < 0:
		return RIG_POSITIONS.Head + MOUTH_FROM_HEAD
	var head := _model_to_avatar * _last_poses[index]
	return head * (head.basis.inverse() * MOUTH_FROM_HEAD)


func _apply_drink_pose(progress: float, weight: float) -> void:
	weight = _consumable_weight(progress, weight)
	if weight <= 0.0:
		return
	var raise := drink_phase(progress)
	var item := "mini_shield" if _action == "mini_shield" else "big_shield"
	var size := 0.72 if item == "mini_shield" else 1.0
	var seconds := progress * _action_duration
	var gulp := (sin(seconds * TAU * 1.6) * 0.5 + 0.5) * smoothstep(0.25, 0.4, progress)
	# Corpo levemente para trás e cabeça inclinada (mais a cada gole).
	_rotate_bone_chain("Spine", Vector3(-0.08 * raise, 0.06 * raise, 0) * weight)
	var rest_mouth := _mouth_point()
	_rotate_bone_chain("Head", Vector3((0.42 + 0.10 * gulp) * raise, -0.05 * raise, 0) * weight)
	var mouth := _mouth_point()
	# Garrafa: em pé perto do peito -> deitada com o gargalo na boca.
	var low_axis := Vector3(0.0, 1.0, 0.08).normalized()
	var drink_axis := Vector3(-0.10, -0.38 - 0.22 * gulp, 0.90).normalized()
	var axis := low_axis.slerp(drink_axis, smoothstep(0.15, 0.85, raise))
	var cap := (rest_mouth + DRINK_LOW_CAP).lerp(mouth + Vector3(0, 0.005, -0.022), raise)
	var bottle_origin := cap - axis * (0.4225 * size)
	# Pegada de verdade: a palma encosta no lado de fora da garrafa, os dedos
	# abraçam pela frente e o pulso/antebraço vêm do lado do corpo. Ao beber,
	# a palma vira um pouco para cima e os dedos passam por cima da garrafa.
	var palm := Vector3(-1.0, 0.0, -0.15).lerp(Vector3(-1.0, 0.3, 0.0), smoothstep(0.15, 0.85, raise))
	palm = (palm - axis * palm.dot(axis)).normalized()
	var hand_basis := Basis(axis, palm.cross(axis), palm)
	var offset := action_item_palm_offset(item)
	var bottle := Transform3D(Basis(-hand_basis.y, axis, hand_basis.z), bottle_origin)
	var wrist := bottle * offset.affine_inverse()
	_pose_hand_frame("Right", wrist, weight)
	if item == "big_shield":
		# Mão esquerda apoia a garrafa grande por baixo, perto do fundo.
		var under := Vector3.DOWN - axis * Vector3.DOWN.dot(axis)
		under = under.normalized() if under.length_squared() > 0.0001 else Vector3.FORWARD
		var left_basis := _palm_basis(-under, axis.cross(under))
		var left_palm := maxf(_hand_extent("Left").end.z, 0.03)
		var support := bottle_origin + axis * (0.11 * size) + under * (0.105 * size + left_palm)
		var left := Transform3D(left_basis, support - left_basis.y * 0.035)
		_pose_hand_frame("Left", left, weight * smoothstep(0.1, 0.5, raise))


## 0.2.2: kit médico em 3ª pessoa: o kit fica apoiado na palma direita na
## altura da barriga; a esquerda pega o curativo no kit (dois toques) e
## aperta/esfrega no peito, em ciclos. Tronco curvado e olhar no kit.
const MEDKIT_CYCLE_SECONDS := 1.8
const MEDKIT_BOTTOM_FROM_HEAD := Vector3(0.07, -0.65, -0.35)

func medkit_cycle(progress: float) -> float:
	return fposmod(progress * _action_duration / MEDKIT_CYCLE_SECONDS, 1.0)


func _apply_medkit_pose(progress: float, weight: float) -> void:
	weight = _consumable_weight(progress, weight)
	if weight <= 0.0:
		return
	var u := medkit_cycle(progress)
	var at_chest := smoothstep(0.40, 0.55, u) * (1.0 - smoothstep(0.85, 1.0, u))
	_rotate_bone_chain("Spine", Vector3(0.17, -0.05, 0) * weight)
	var head_rest := _posed_anchor("Head", RIG_POSITIONS.Head)
	_rotate_bone_chain("Head", Vector3(lerpf(-0.55, -0.30, at_chest), lerpf(0.06, -0.10, at_chest), 0) * weight)
	# Kit deitado na palma direita, de frente para o jogador.
	var tray := _palm_basis(Vector3.UP, Vector3(-0.2, 0, -1))
	var kit_bottom := head_rest + MEDKIT_BOTTOM_FROM_HEAD
	var kit := Transform3D(Basis(tray.x, tray.z, -tray.y), kit_bottom)
	_pose_hand_frame("Right", kit * action_item_palm_offset("medkit").affine_inverse(), weight)
	# Esquerda: pega no kit (toques) -> peito (esfrega em círculos) -> volta.
	var dip := sin(clampf(u / 0.40, 0.0, 1.0) * TAU * 2.0) * 0.025 if u < 0.40 else 0.0
	var on_kit := Transform3D(_palm_basis(Vector3.DOWN, Vector3(0.25, 0, -1)), kit * Vector3(-0.11, 0.37 + dip, 0.0))
	var rub := (u - 0.55) / 0.30 * TAU * 2.0
	var chest := head_rest + Vector3(-0.08, -0.225, -0.14) + Vector3(cos(rub) * 0.025, sin(rub) * 0.018, 0) * smoothstep(0.55, 0.6, u) * (1.0 - smoothstep(0.8, 0.85, u))
	var on_chest := Transform3D(_palm_basis(Vector3.BACK, Vector3(0.45, 1, 0)), chest)
	var left := Transform3D(Basis(on_kit.basis.get_rotation_quaternion().slerp(on_chest.basis.get_rotation_quaternion(), at_chest)), on_kit.origin.lerp(on_chest.origin, at_chest))
	# Cotovelo aberto para o lado: o antebraço passa por cima do kit.
	_pose_hand_frame("Left", left, weight, Vector3(lerpf(-0.75, -0.9, at_chest), lerpf(-0.30, -0.25, at_chest), lerpf(0.45, 0.15, at_chest)))


func _apply_air_pose() -> void:
	if _air_pose_weight <= 0.001 and _freefall_weight <= 0.001 and _gliding_weight <= 0.001: return
	if _air_pose == "ship":
		_rotate_bone_chain("Spine",Vector3(0.08,0,0)*_air_pose_weight)
		for side in ["Left","Right"]:
			_pose_action_hand(side,Vector3(-0.16 if side == "Left" else 0.16,1.23,-0.24),_air_pose_weight)
	var fall := _freefall_weight
	var glide := _gliding_weight
	if fall > 0.001:
		# Original spread-eagle skydiving: bend limbs first, then incline the
		# whole rig around the pelvis. Bending only Spine left legs vertical.
		var breathing := sin(_clock*2.6)*0.025
		_rotate_bone_chain("LeftUpperArm",Vector3(-0.18,0,-1.0)*fall)
		_rotate_bone_chain("RightUpperArm",Vector3(-0.18,0,1.0)*fall)
		_rotate_bone_chain("LeftLowerArm",Vector3(-0.35,0,0)*fall)
		_rotate_bone_chain("RightLowerArm",Vector3(-0.35,0,0)*fall)
		_rotate_bone_chain("LeftUpperLeg",Vector3(0.12,0,-0.23)*fall)
		_rotate_bone_chain("RightUpperLeg",Vector3(0.12,0,0.23)*fall)
		_rotate_bone_chain("LeftLowerLeg",Vector3(-0.5,0,0)*fall)
		_rotate_bone_chain("RightLowerLeg",Vector3(-0.5,0,0)*fall)
		_rotate_bone_chain("Neck",Vector3(0.45,0,0)*fall)
		var pivot := Vector3(0,0.94,0)
		var tilt := Basis(Vector3.RIGHT,(-1.36+breathing)*fall)
		var change := _avatar_to_model*Transform3D(tilt,pivot-tilt*pivot)*_model_to_avatar
		for index in _last_poses.size(): _last_poses[index]=change*_last_poses[index]
	if glide > 0.001:
		for side in ["Left","Right"]:
			_pose_action_hand(side, _glider_grip_target(side), glide, Vector3(1.12, -0.08 if side == "Left" else 0.08, -0.10 if side == "Left" else 0.10), "flight")
		_rotate_bone_chain("LeftUpperLeg",Vector3(0.1,0,-0.04)*glide)
		_rotate_bone_chain("RightUpperLeg",Vector3(0.14,0,0.04)*glide)


func _glider_grip_target(side: String) -> Vector3:
	var grip: Node3D = _glider_grips.get(side)
	if not is_instance_valid(grip):
		grip = get_node_or_null("OmegaGravityGlider/GliderCore/Grip" + side) as Node3D
		if is_instance_valid(grip): _glider_grips[side] = grip
	if is_instance_valid(grip):
		return global_transform.affine_inverse() * grip.global_position
	return Vector3(-0.32 if side == "Left" else 0.32, 2.03, -0.02)


func set_motion(speed: float, in_air: bool = false, crouching: bool = false, sprinting: bool = false) -> void:
	_motion_speed = maxf(0.0, speed) if is_finite(speed) else 0.0
	_crouching = crouching
	if animation_player == null:
		return
	if in_air and _grounded:
		_air_clock = 0.0
		_ground_jump_active = _air_pose.is_empty()
	if not _ground_motion_known:
		if not in_air and not _grounded and _ground_jump_active:
			_landing_left = 0.26
			_ground_jump_active = false
	_grounded = not in_air
	if not emote_id.is_empty():
		if speed > 0.12 or in_air or crouching or sprinting:
			stop_emote(true)
		else:
			return
	if _emote_phase == "exit" and _emote_exit_left > 0.0 and speed < 0.08 and not in_air and not crouching:
		return
	var next: StringName = &"idle"
	var rate := 1.0
	var run_threshold := 2.85 if _state == &"run" else 3.15
	if not _air_pose.is_empty():
		next = &"air_neutral"
	elif in_air:
		next = &"jump"
	elif _sliding:
		next = &"slide"
	elif crouching:
		next = &"crouch_walk" if speed > 0.08 else &"crouch_idle"
		rate = clampf(speed / 1.35, 0.4, 1.25) if speed > 0.08 else 1.0
	elif _jump_prepare_left > 0.0:
		next = &"jump_prepare"
	elif _landing_left > 0.0:
		next = &"jump_land"
	elif _preview_pose and _action.is_empty() and not _weapon_held and _air_pose.is_empty() and speed < 0.08:
		next = StringName("presentation_idle_" + skin_id)
	elif sprinting and speed > 5.5:
		next = &"sprint"
		rate = clampf(speed / SPRINT_SPEED, 0.65, 1.2)
	elif speed > 0.08:
		next = &"run" if speed > run_threshold else &"walk"
		rate = clampf(speed / RUN_SPEED, 0.65, 1.2) if next == &"run" else clampf(speed / WALK_SPEED, 0.35, 1.5)
		# Local velocity comes from the owning player; this changes only the
		# stride, never facing, position or the physics body's motion.
		if _motion_local.length_squared() > 0.01:
			if _motion_local.z > absf(_motion_local.x) * 0.75:
				next = &"walk_back"
			elif absf(_motion_local.x) > absf(_motion_local.z):
				next = &"strafe_left" if _motion_local.x < 0.0 else &"strafe_right"
			if next in [&"walk_back", &"strafe_left", &"strafe_right"]:
				rate = clampf(speed / WALK_SPEED, 0.35, 1.8)
	var held_jump := next == &"jump" and _state == next and animation_player.assigned_animation == "jump"
	if next != _state or (animation_player.current_animation != str(next) and not held_jump):
		var moving_states := [&"walk", &"walk_back", &"strafe_left", &"strafe_right", &"run", &"sprint", &"crouch_walk"]
		var phase := -1.0
		if _state in moving_states and next in moving_states:
			phase = animation_player.current_animation_position / maxf(animation_player.current_animation_length, 0.001)
		animation_player.play(next, 0.045 if next in [&"jump_prepare", &"jump", &"jump_land"] or _state in [&"jump_prepare", &"jump", &"jump_land"] else 0.16)
		if phase >= 0.0:
			animation_player.seek(fmod(phase, 1.0) * animation_player.get_animation(next).length)
		_state = next
	animation_player.speed_scale = rate


func play_emote(id: String) -> void:
	if id not in EMOTE_IDS or _air_pose != "" or _action == "death":
		return
	if emote_id == id:
		return
	emote_id = id
	_emote_phase = "enter"
	_emote_exit_left = 0.0
	_action = ""
	_action_remaining = 0
	if animation_player != null:
		animation_player.speed_scale = 1
		animation_player.play(StringName("emote_enter_" + id), 0.12)
		emote_changed.emit(id)
		_play_emote_sound(&"emote_start")


func _play_emote_sound(event: StringName) -> void:
	var owner_node := get_parent()
	# Preview viewports have their own silent choreography; only world actors
	# emit spatial events once at an actual state transition.
	if owner_node is CharacterBody3D or (is_instance_valid(owner_node) and owner_node.has_method("set_snapshot")):
		EventAudio.play_at(self, event, global_position)


func is_emoting() -> bool:
	return not emote_id.is_empty()


func _on_animation_finished(animation_name: StringName) -> void:
	if not emote_id.is_empty() and str(animation_name) == "emote_enter_" + emote_id:
		_emote_phase = "loop"
		animation_player.play(StringName("emote_" + emote_id), 0.05)
	elif _emote_phase == "exit" and str(animation_name).begins_with("emote_exit_"):
		_emote_phase = ""
		_state = &"idle"
		animation_player.play(&"idle", 0.10)


func stop_emote(interrupted: bool = false) -> void:
	if emote_id.is_empty():
		if interrupted:
			_emote_phase = ""
			_emote_exit_left = 0.0
		return
	var completed := emote_id
	emote_id = ""
	_state = &"idle"
	_emote_phase = "" if interrupted else "exit"
	_emote_exit_left = 0.0 if interrupted else 0.30
	if animation_player != null:
		animation_player.speed_scale = 1.0
		animation_player.play(&"idle" if interrupted else StringName("emote_exit_" + completed), 0.14)
	emote_changed.emit("")
	emote_finished.emit(completed)
	_play_emote_sound(&"emote_stop")


func _build_animations() -> void:
	if _shared_animation_library != null:
		animation_player = AnimationPlayer.new()
		animation_player.name = "AnimationPlayer"
		add_child(animation_player)
		animation_player.root_node = NodePath("..")
		animation_player.add_animation_library(&"", _shared_animation_library)
		return
	super._build_animations()
	var library := animation_player.get_animation_library(&"")
	library.add_animation(&"presentation_idle", _make_presentation_idle("mr_shadow"))
	for entry in Catalog.SKINS:
		library.add_animation(StringName("presentation_idle_" + str(entry.id)), _make_presentation_idle(str(entry.id)))
	library.add_animation(&"jump_prepare", _make_ground_contact_clip(true))
	library.add_animation(&"jump_land", _make_ground_contact_clip(false))
	library.add_animation(&"slide", _make_slide())
	library.add_animation(&"fall", _make_fall())
	library.add_animation(&"air_neutral", _make_air_base())
	for kind in ["walk_back", "strafe_left", "strafe_right"]:
		library.add_animation(StringName(kind), _make_animation(kind, WALK_CYCLE))
	for id in EMOTE_IDS:
		var choreography := _make_emote(id)
		library.add_animation(StringName("emote_" + id), choreography)
		library.add_animation(StringName("emote_enter_" + id), _make_emote_transition(choreography, true))
		library.add_animation(StringName("emote_exit_" + id), _make_emote_transition(choreography, false))
	_shared_animation_library = library


func _upper_body_tracks(animation: Animation, crouch: bool, duration: float) -> void:
	var offset := WhiteMannequin.CROUCH_UPPER_OFFSET if crouch else 0.0
	for joint_name in ["Torso", "Neck", "Head"]:
		_track(animation, "Body/" + joint_name + ":position", [RIG_POSITIONS[joint_name] + Vector3.UP * offset, RIG_POSITIONS[joint_name] + Vector3.UP * offset], duration)
	for joint_name in ["Torso", "Neck", "Head"]:
		_track(animation, "Body/" + joint_name + ":rotation", [Vector3.ZERO, Vector3.ZERO], duration)
	_track(animation, "Body/Torso:scale", [Vector3.ONE, Vector3.ONE], duration)
	for side in ["Left", "Right"]:
		_track(animation, "Body/" + side + "Shoulder:position", [RIG_POSITIONS[side + "Shoulder"] + Vector3.UP * offset, RIG_POSITIONS[side + "Shoulder"] + Vector3.UP * offset], duration)
		for joint in ["Shoulder/Elbow/Hand", "Hip/Knee/Foot"]:
			_track(animation, "Body/" + side + joint + ":rotation", [Vector3.ZERO, Vector3.ZERO], duration)


# 0.1.7 REBIRTH: pose de lobby própria por personagem, descrita pela posição
# das mãos (IK analítico de dois ossos), com respiração visível, troca de peso
# entre as pernas, uma olhada para o lado e um gesto de tédio no meio do ciclo.
const PRESENTATION_LENGTH := 12.0
const PRESENTATION_FRAMES := 97


static func _presentation_style(character: String) -> Dictionary:
	# Coordenadas no espaço do Body: +X = direita do personagem, -Z = frente.
	var hang_l := Vector3(-0.285, 0.875, -0.03)
	var hang_r := Vector3(0.285, 0.875, -0.03)
	var hip_l := Vector3(-0.215, 1.0, 0.035)
	var hip_r := Vector3(0.215, 1.0, 0.035)
	var behind_l := Vector3(-0.06, 0.99, 0.17)
	var behind_r := Vector3(0.06, 0.96, 0.17)
	var pocket_l := Vector3(-0.175, 0.905, -0.045)
	var pocket_r := Vector3(0.175, 0.905, -0.045)
	var styles := {
		"mr_shadow": {"stance": 0.105, "lean": -0.035, "head": Vector3(-0.05, 0.0, 0.0), "hip_shift": 0.012,
			"l": behind_l, "r": behind_r, "pole_l": Vector3(-1, -0.2, 0.7), "pole_r": Vector3(1, -0.2, 0.7),
			"fidget_r": Vector3(0.03, 1.40, -0.175), "fidget_head": Vector3(0.12, -0.10, 0.04), "fidget_pole_r": Vector3(1, -0.8, 0.1)},
		"tuneco": {"stance": 0.13, "lean": 0.0, "head": Vector3(0.0, 0.06, -0.03), "hip_shift": 0.022,
			"l": hip_l, "r": hang_r, "pole_l": Vector3(-1, 0.1, 0.35), "pole_r": Vector3(0.5, -0.2, 0.8),
			"fidget_r": Vector3(0.08, 1.80, 0.06), "fidget_head": Vector3(0.10, -0.12, 0.10), "fidget_pole_r": Vector3(1, 0.3, -0.2)},
		"martin": {"stance": 0.125, "lean": -0.02, "head": Vector3(-0.03, -0.08, 0.0), "hip_shift": 0.014,
			"l": Vector3(0.155, 1.215, -0.215), "r": Vector3(-0.165, 1.25, -0.235), "pole_l": Vector3(-1, -0.8, -0.1), "pole_r": Vector3(1, -0.8, -0.1),
			"fidget_head": Vector3(-0.02, 0.55, 0.03)},
		"kuro": {"stance": 0.115, "lean": 0.045, "head": Vector3(0.07, 0.05, 0.07), "hip_shift": 0.026,
			"l": pocket_l, "r": pocket_r, "pole_l": Vector3(-1, -0.1, 0.6), "pole_r": Vector3(1, -0.1, 0.6),
			"fidget_head": Vector3(0.0, -0.75, 0.02), "fidget_yaw": -0.16},
		"maino": {"stance": 0.15, "lean": 0.03, "head": Vector3(0.05, 0.0, 0.0), "hip_shift": 0.018,
			"l": Vector3(-0.27, 0.93, -0.07), "r": Vector3(0.27, 0.93, -0.07), "pole_l": Vector3(-0.6, -0.1, 0.8), "pole_r": Vector3(0.6, -0.1, 0.8),
			"fidget_l": Vector3(-0.02, 1.16, -0.30), "fidget_r": Vector3(0.03, 1.17, -0.33), "fidget_pole_l": Vector3(-1, -0.6, 0.2), "fidget_pole_r": Vector3(1, -0.6, 0.2),
			"fidget_head": Vector3(0.16, 0.0, 0.0), "fist": true},
		"void": {"stance": 0.12, "lean": 0.06, "head": Vector3(0.20, 0.0, 0.0), "hip_shift": 0.010,
			"l": Vector3(-0.27, 0.86, -0.08), "r": Vector3(0.27, 0.86, -0.08), "pole_l": Vector3(-0.6, -0.1, 0.8), "pole_r": Vector3(0.6, -0.1, 0.8),
			"fidget_head": Vector3(-0.12, 0.40, 0.0), "fidget_yaw": 0.10},
		"zero": {"stance": 0.16, "lean": -0.02, "head": Vector3(-0.02, 0.0, 0.0), "hip_shift": 0.008,
			"l": behind_l, "r": behind_r, "pole_l": Vector3(-1, -0.2, 0.7), "pole_r": Vector3(1, -0.2, 0.7),
			"fidget_l": Vector3(-0.04, 1.22, -0.33), "fidget_r": Vector3(-0.07, 1.21, -0.25), "fidget_pole_l": Vector3(-1, -0.7, 0.0), "fidget_pole_r": Vector3(1, -0.7, 0.2),
			"fidget_head": Vector3(0.38, 0.12, 0.0)},
		"raven": {"stance": 0.085, "lean": 0.0, "head": Vector3(0.0, -0.05, 0.06), "hip_shift": 0.034,
			"l": hang_l + Vector3(0.0, 0.02, 0.0), "r": hip_r, "pole_l": Vector3(-0.5, -0.2, 0.8), "pole_r": Vector3(1, 0.1, 0.35),
			"fidget_l": Vector3(-0.15, 1.72, -0.06), "fidget_pole_l": Vector3(-1, 0.1, -0.3), "fidget_head": Vector3(-0.04, -0.10, -0.12)},
		"vex": {"stance": 0.14, "lean": -0.01, "head": Vector3(-0.03, 0.08, -0.05), "hip_shift": 0.02,
			"l": hip_l, "r": hip_r, "pole_l": Vector3(-1, 0.1, 0.35), "pole_r": Vector3(1, 0.1, 0.35),
			"fidget_l": Vector3(-0.10, 2.02, -0.02), "fidget_r": Vector3(0.10, 2.02, -0.02), "fidget_pole_l": Vector3(-1, 0, 0.3), "fidget_pole_r": Vector3(1, 0, 0.3),
			"fidget_head": Vector3(-0.22, 0.0, 0.0)},
	}
	return styles.get(character, styles["mr_shadow"])


## IK analítico do braço no espaço do Body: devolve as rotações do ombro e do
## cotovelo (dobradiça em X) que levam a mão até o alvo, com o cotovelo virado
## para o polo indicado.
static func _arm_frame(side: String, target: Vector3, pole: Vector3) -> Dictionary:
	var shoulder: Vector3 = RIG_POSITIONS[side + "Shoulder"]
	var upper := 0.31
	var lower := 0.305
	var offset := target - shoulder
	var distance := clampf(offset.length(), 0.08, upper + lower - 0.004)
	var interior := acos(clampf((upper * upper + lower * lower - distance * distance) / (2.0 * upper * lower), -1.0, 1.0))
	var bend := PI - interior
	var hand_local := Vector3(0, -upper, 0) + Basis(Vector3.RIGHT, bend) * Vector3(0, -lower, 0)
	var u0 := hand_local.normalized()
	var e0 := Vector3(0, -1, 0)
	e0 = (e0 - u0 * e0.dot(u0)).normalized()
	var u1 := offset.normalized() if offset.length_squared() > 0.0001 else Vector3.DOWN
	var e1 := pole.normalized() - u1 * pole.normalized().dot(u1)
	if e1.length_squared() < 0.0001:
		e1 = Vector3.BACK - u1 * Vector3.BACK.dot(u1)
	e1 = e1.normalized()
	var from := Basis(u0, e0, u0.cross(e0))
	var to := Basis(u1, e1, u1.cross(e1))
	var shoulder_basis := (to * from.inverse()).orthonormalized()
	return {"shoulder": shoulder_basis.get_euler(), "elbow": Vector3(bend, 0, 0)}


func _make_presentation_idle(character: String) -> Animation:
	var animation := Animation.new()
	animation.length = PRESENTATION_LENGTH
	animation.loop_mode = Animation.LOOP_LINEAR
	_upper_body_tracks(animation, false, animation.length)
	var style := _presentation_style(character)
	var poses := {}
	for path in ["Body:position", "Body:rotation", "Body/Torso:rotation", "Body/Neck:rotation", "Body/Head:rotation"]:
		poses[path] = []
	for side in ["Left", "Right"]:
		for joint in ["Hip", "Hip/Knee", "Hip/Knee/Foot", "Shoulder", "Shoulder/Elbow", "Shoulder/Elbow/Hand"]:
			poses["Body/" + side + joint + ":rotation"] = []
	for frame in PRESENTATION_FRAMES:
		var t := float(frame) / float(PRESENTATION_FRAMES - 1) * PRESENTATION_LENGTH
		var phase := t / PRESENTATION_LENGTH * TAU
		# Três respirações por ciclo; peso alterna de perna uma vez por ciclo.
		var breath := sin(phase * 3.0)
		var weight := sin(phase)
		var glance := smoothstep(1.4, 2.2, t) * (1.0 - smoothstep(3.2, 4.0, t))
		var fidget := smoothstep(5.6, 6.5, t) * (1.0 - smoothstep(8.7, 9.6, t))
		var shift := float(style.hip_shift)
		var body_at := Vector3(weight * shift, -0.018 + breath * 0.004 - absf(weight) * 0.006, 0)
		var body_rot := Vector3(float(style.lean), weight * 0.025 + fidget * float(style.get("fidget_yaw", 0.0)), -weight * shift * 1.6)
		var torso := Vector3(-0.02 - breath * 0.028, -weight * 0.02, weight * shift * 0.9)
		var head: Vector3 = style.head
		head = head + Vector3(breath * 0.012, glance * 0.28 * (1.0 if character.length() % 2 == 0 else -1.0), -weight * 0.03)
		head = head.lerp(head + (style.get("fidget_head", Vector3.ZERO) as Vector3), fidget)
		poses["Body:position"].append(body_at)
		poses["Body:rotation"].append(body_rot)
		poses["Body/Torso:rotation"].append(torso)
		poses["Body/Neck:rotation"].append(Vector3(head.x * 0.35, head.y * 0.3, 0))
		poses["Body/Head:rotation"].append(Vector3(head.x * 0.65, head.y * 0.7, head.z))
		var body_frame := Transform3D(Basis.from_euler(body_rot), body_at)
		for side in ["Left", "Right"]:
			var key := "l" if side == "Left" else "r"
			var sign_x := -1.0 if side == "Left" else 1.0
			var stance := float(style.stance)
			var foot := Vector3(sign_x * stance, 0.045, -0.06 if side == "Left" else -0.02)
			var leg := _leg_frame(side, foot, body_frame)
			poses["Body/" + side + "Hip:rotation"].append(leg.hip)
			poses["Body/" + side + "Hip/Knee:rotation"].append(leg.knee)
			poses["Body/" + side + "Hip/Knee/Foot:rotation"].append(leg.foot)
			var hand: Vector3 = style[key]
			var pole: Vector3 = style["pole_" + key]
			if style.has("fidget_" + key):
				hand = hand.lerp(style["fidget_" + key], fidget)
				pole = pole.lerp(style.get("fidget_pole_" + key, pole), fidget)
			# Ombros sobem e descem com a respiração.
			hand += Vector3(0, breath * 0.006, 0)
			var arm := _arm_frame(side, hand, pole)
			poses["Body/" + side + "Shoulder:rotation"].append(arm.shoulder)
			poses["Body/" + side + "Shoulder/Elbow:rotation"].append(arm.elbow)
			var wrist := Vector3(0.04, sign_x * 0.08, sign_x * 0.04)
			if bool(style.get("fist", false)):
				wrist = Vector3(-0.15, sign_x * 0.25, 0)
			poses["Body/" + side + "Shoulder/Elbow/Hand:rotation"].append(wrist)
	for path in poses: _replace_track(animation, path, poses[path], animation.length)
	return animation

func _make_animation(kind: String, duration: float) -> Animation:
	if kind == "idle":
		var idle_animation := super._make_animation(kind, duration)
		_replace_track(idle_animation, "Body/Torso:scale", [Vector3.ONE, Vector3.ONE], duration)
		_replace_track(idle_animation, "Body/Head:rotation", [Vector3.ZERO, Vector3(-0.008, 0.012, 0), Vector3(-0.012, 0, 0), Vector3(-0.006, -0.01, 0), Vector3.ZERO], duration)
		_replace_track(idle_animation, "Body/Torso:rotation", [Vector3.ZERO, Vector3(-0.008, 0, 0), Vector3.ZERO], duration)
		return idle_animation
	var animation := Animation.new()
	animation.length = duration
	animation.loop_mode = Animation.LOOP_LINEAR
	_upper_body_tracks(animation, false, duration)
	var walking := kind in ["walk", "walk_back", "strafe_left", "strafe_right"]
	var speed := SPRINT_SPEED if kind == "sprint" else (RUN_SPEED if kind == "run" else WALK_SPEED)
	var duty := 0.38 if kind == "sprint" else (0.42 if kind == "run" else 0.60)
	var span := minf(0.78, speed * duration * duty)
	var drop := 0.13 if kind in ["run", "sprint"] else 0.075
	var poses := {}
	for path in ["Body:position", "Body:rotation"]:
		poses[path] = []
	for side in ["Left", "Right"]:
		for suffix in ["Hip:rotation", "Hip/Knee:rotation", "Shoulder:rotation", "Shoulder/Elbow:rotation"]:
			poses["Body/" + side + suffix] = []
	for frame in 33:
		var phase := float(frame) / 32.0
		var bounce := sin(phase * TAU * 2.0) * 0.010 if walking else pow(absf(sin(phase * TAU)), 2) * 0.040
		var body_y := -drop + bounce
		var body_at := Vector3(0, body_y, 0)
		var body_rot := Vector3(-0.12 if kind == "sprint" else (-0.065 if kind == "run" else -0.025), sin(phase * TAU) * 0.018, sin(phase * TAU) * 0.012)
		var body_pose := Transform3D(Basis.from_euler(body_rot), body_at)
		poses["Body:position"].append(body_at)
		poses["Body:rotation"].append(body_rot)
		for side in ["Left", "Right"]:
			var leg_phase := fmod(phase + (0.5 if side == "Right" else 0.0), 1.0)
			var z := 0.0
			var lift := 0.0
			if leg_phase <= duty:
				z = lerpf(-span * 0.5, span * 0.5, leg_phase / duty)
			else:
				var swing := (leg_phase - duty) / (1.0 - duty)
				z = lerpf(span * 0.5, -span * 0.5, smoothstep(0, 1, swing))
				lift = sin(swing * PI) * (0.075 if walking else 0.18)
			var sign_x := -1.0 if side == "Left" else 1.0
			var foot := Vector3(sign_x * 0.105, 0.045 + lift, -0.055 + z)
			if kind == "walk_back":
				foot.z = -0.055 - z
			elif kind in ["strafe_left", "strafe_right"]:
				foot.x += z * (1.0 if kind == "strafe_right" else -1.0)
				foot.z = -0.055
			var leg := _leg_frame(side, foot, body_pose)
			poses["Body/" + side + "Hip:rotation"].append(leg.hip)
			poses["Body/" + side + "Hip/Knee:rotation"].append(leg.knee)
			var wave := sin(phase * TAU) * sign_x
			poses["Body/" + side + "Shoulder:rotation"].append(Vector3(-wave * (0.38 if walking else 0.65), 0, sign_x * 0.06))
			poses["Body/" + side + "Shoulder/Elbow:rotation"].append(Vector3(0.24 if walking else 1.1, 0, 0))
	for path in poses:
		_replace_track(animation, path, poses[path], duration)
	return animation


func _replace_track(animation: Animation, path: String, values: Array, duration: float) -> void:
	var old := animation.find_track(NodePath(path), Animation.TYPE_VALUE)
	if old >= 0:
		animation.remove_track(old)
	_track(animation, path, values, duration)
	animation.track_set_interpolation_type(animation.find_track(NodePath(path), Animation.TYPE_VALUE), Animation.INTERPOLATION_CUBIC)


func _make_jump_animation() -> Animation:
	var animation := Animation.new()
	animation.length = 0.8
	animation.loop_mode = Animation.LOOP_NONE
	_upper_body_tracks(animation, false, animation.length)
	# Translation belongs to physics. The small visual recoil is entirely local
	# and is already composed before the weapon controller solves its hands.
	_replace_track(animation, "Body:position", [Vector3(0,-0.065,0), Vector3(0,0.015,0), Vector3.ZERO, Vector3.ZERO, Vector3.ZERO], animation.length)
	_replace_track(animation, "Body:rotation", [Vector3(0.04,0,0), Vector3(-0.025,0,0), Vector3.ZERO, Vector3(0.04,0,0), Vector3(0.055,0,0)], animation.length)
	for side in ["Left", "Right"]:
		for joint in ["Hip", "Hip/Knee", "Shoulder", "Shoulder/Elbow"]:
			_track(animation, "Body/" + side + joint + ":rotation", [Vector3.ZERO, Vector3.ZERO], animation.length)
	return animation


func _make_air_base() -> Animation:
	# Transport/freefall/gliding never inherit the finite ground-jump recoil.
	var animation := Animation.new()
	animation.length = 1.0
	animation.loop_mode = Animation.LOOP_LINEAR
	_upper_body_tracks(animation, false, animation.length)
	_track(animation, "Body:position", [Vector3.ZERO, Vector3.ZERO], animation.length)
	_track(animation, "Body:rotation", [Vector3.ZERO, Vector3.ZERO], animation.length)
	for side in ["Left", "Right"]:
		for joint in ["Hip", "Hip/Knee", "Shoulder", "Shoulder/Elbow"]:
			_track(animation, "Body/" + side + joint + ":rotation", [Vector3.ZERO, Vector3.ZERO], animation.length)
	return animation


func _make_ground_contact_clip(preparing: bool) -> Animation:
	var animation := Animation.new()
	animation.length = 0.085 if preparing else 0.26
	_upper_body_tracks(animation, false, animation.length)
	var poses := {}
	for path in ["Body:position", "Body:rotation"]: poses[path] = []
	for side in ["Left", "Right"]:
		for joint in ["Hip", "Hip/Knee", "Hip/Knee/Foot", "Shoulder", "Shoulder/Elbow"]:
			poses["Body/" + side + joint + ":rotation"] = []
	for frame in 17:
		var progress := float(frame) / 16.0
		var pressure := smoothstep(0.0, 1.0, progress) if preparing else sin(progress * PI) * (1.0 - progress * 0.30)
		var body_at := Vector3(0, -pressure * (0.065 if preparing else 0.095), 0)
		var body_rot := Vector3(pressure * 0.055, 0, 0)
		poses["Body:position"].append(body_at)
		poses["Body:rotation"].append(body_rot)
		for side in ["Left", "Right"]:
			var leg := _leg_frame(side, Vector3(-0.105 if side == "Left" else 0.105, 0.045, -0.055), Transform3D(Basis.from_euler(body_rot), body_at))
			poses["Body/" + side + "Hip:rotation"].append(leg.hip)
			poses["Body/" + side + "Hip/Knee:rotation"].append(leg.knee)
			poses["Body/" + side + "Hip/Knee/Foot:rotation"].append(leg.foot)
			poses["Body/" + side + "Shoulder:rotation"].append(Vector3(-0.16 * pressure, 0, -0.10 if side == "Left" else 0.10))
			poses["Body/" + side + "Shoulder/Elbow:rotation"].append(Vector3(0.22 + pressure * 0.18, 0, 0))
	for path in poses: _replace_track(animation, path, poses[path], animation.length)
	return animation


func _jump_keyframe(time: float) -> Dictionary:
	# Entirely new asymmetrical jump phrase: drive knee, trail leg, gather at
	# apex, extend for support. Values are radians on rest-relative rigid bones.
	var frames := [
		[0.00, Vector3(0.10, -0.18, -0.02), Vector3(0.10, -0.18, -0.02), Vector3(-0.30, 0.35, 0.00)],
		[0.12, Vector3(0.82, -1.10, 0.16), Vector3(-0.12, -0.48, 0.05), Vector3(0.26, 0.78, 0.00)],
		[0.34, Vector3(0.64, -1.02, 0.12), Vector3(0.30, -0.72, 0.10), Vector3(0.36, 0.92, 0.00)],
		[0.52, Vector3(0.45, -0.82, 0.07), Vector3(0.42, -0.80, 0.08), Vector3(0.18, 0.70, 0.00)],
		[0.76, Vector3(0.16, -0.34, -0.06), Vector3(0.13, -0.31, -0.04), Vector3(-0.10, 0.42, 0.00)],
		[1.00, Vector3(0.05, -0.10, -0.04), Vector3(0.05, -0.10, -0.04), Vector3(-0.08, 0.28, 0.00)]
	]
	for index in range(1, frames.size()):
		if time <= float(frames[index][0]):
			var before: Array = frames[index - 1]
			var after: Array = frames[index]
			var weight := smoothstep(float(before[0]), float(after[0]), time)
			return {"left": (before[1] as Vector3).lerp(after[1], weight), "right": (before[2] as Vector3).lerp(after[2], weight), "arms": (before[3] as Vector3).lerp(after[3], weight)}
	return {"left": frames[-1][1], "right": frames[-1][2], "arms": frames[-1][3]}


func _apply_ground_jump_pose() -> void:
	_jump_phase = "ground"
	if not _air_pose.is_empty() or _action == "death": return
	if _grounded:
		if _jump_prepare_left > 0.0: _jump_phase = "anticipation"
		elif _landing_left > 0.0: _jump_phase = "contact" if _landing_left > 0.18 else "recovery"
		return
	if not _ground_jump_active: return
	var vertical := _ground_vertical if _ground_motion_known else 7.2 - 18.0 * _air_clock
	# Vertical velocity supplies phase, so a collision or remote interpolation
	# never plays an unrelated loop. Clearance extends legs before actual contact.
	var physical_phase := clampf((7.2 - vertical) / 14.4, 0.0, 1.0)
	var phrase := _jump_keyframe(physical_phase)
	var near_floor := (1.0 - smoothstep(0.12, 0.48, _ground_clearance)) if _ground_clearance >= 0.0 and vertical < 0.0 else 0.0
	_jump_phase = "takeoff" if _air_clock < 0.09 else ("apex" if absf(vertical) < 1.1 else ("fall" if vertical < 0.0 else "tuck"))
	for side in ["Left", "Right"]:
		var pose: Vector3 = phrase.left if side == "Left" else phrase.right
		pose = pose.lerp(Vector3(0.045, -0.08, -0.04), near_floor * 0.84)
		_rotate_bone_chain(side + "UpperLeg", Vector3(pose.x, 0, -0.025 if side == "Left" else 0.025))
		_rotate_bone_chain(side + "LowerLeg", Vector3(pose.y, 0, 0))
		_rotate_bone_chain(side + "Foot", Vector3(pose.z, 0, 0))
		if not _weapon_held and _action in ["", "jump", "fall", "land"]:
			var arms: Vector3 = phrase.arms
			_rotate_bone_chain(side + "UpperArm", Vector3(arms.x * (0.85 if side == "Right" else 1.0), 0, -0.17 if side == "Left" else 0.17))
			_rotate_bone_chain(side + "LowerArm", Vector3(arms.y, 0, 0))
	# Armed and consuming shoulders remain owned by the current grip/action.


func _make_fall() -> Animation:
	var animation := super._make_jump_animation()
	for side in ["Left", "Right"]:
		_replace_track(animation, "Body/" + side + "Hip:rotation", [Vector3(0.10, 0, 0), Vector3(0.10, 0, 0)], animation.length)
		_replace_track(animation, "Body/" + side + "Hip/Knee:rotation", [Vector3(-0.27, 0, 0), Vector3(-0.27, 0, 0)], animation.length)
	return animation


func _make_slide() -> Animation:
	var animation := Animation.new()
	animation.length = 1.0
	animation.loop_mode = Animation.LOOP_LINEAR
	_upper_body_tracks(animation, true, animation.length)
	_track(animation, "Body:position", [Vector3(0, -0.55, 0), Vector3(0, -0.55, 0)], animation.length)
	_track(animation, "Body:rotation", [Vector3(-0.10, 0, 0.06), Vector3(-0.10, 0, 0.06)], animation.length)
	for side in ["Left", "Right"]:
		var angles := WhiteMannequin._crouch_leg_angles(Vector2(-0.345, -0.28 if side == "Left" else 0.13))
		_track(animation, "Body/" + side + "Hip:rotation", [Vector3(angles.x, 0, 0), Vector3(angles.x, 0, 0)], animation.length)
		_track(animation, "Body/" + side + "Hip/Knee:rotation", [Vector3(angles.y, 0, 0), Vector3(angles.y, 0, 0)], animation.length)
	return animation


func _make_emote_transition(choreography: Animation, entering: bool) -> Animation:
	var animation := Animation.new()
	animation.length = 0.34 if entering else 0.30
	for old_track in choreography.get_track_count():
		var path := str(choreography.track_get_path(old_track))
		var choreography_pose = choreography.track_get_key_value(old_track, 0)
		var neutral := Vector3.ONE if path.ends_with(":scale") else Vector3.ZERO
		if path.ends_with(":position") and path != "Body:position":
			var part := path.trim_prefix("Body/").trim_suffix(":position")
			neutral = RIG_POSITIONS.get(part, Vector3.ZERO)
		_track(animation, path, [neutral, choreography_pose] if entering else [choreography_pose, neutral], animation.length)
	return animation


# A full leg is solved from a requested foot contact in avatar coordinates.
# This makes a planted foot stay planted while the trunk rocks or twists.
func _leg_frame(side: String, foot: Vector3, body: Transform3D, toe_pitch: float = 0.0) -> Dictionary:
	var hip_at: Vector3 = RIG_POSITIONS[side + "Hip"]
	var offset := body.affine_inverse() * foot - hip_at
	var distance := clampf(offset.length(), 0.08, 0.895)
	var direction := offset.normalized()
	var along := (0.43 * 0.43 - 0.4682413907 * 0.4682413907 + distance * distance) / (2.0 * distance)
	var bend := Vector3.FORWARD - direction * Vector3.FORWARD.dot(direction)
	if bend.length_squared() < 0.001:
		bend = Vector3.DOWN.cross(direction)
	var knee := direction * along + bend.normalized() * sqrt(maxf(0.0, 0.43 * 0.43 - along * along))
	var upper := Basis(Quaternion(Vector3.DOWN, knee.normalized()))
	var lower_direction := upper.inverse() * (direction * distance - knee).normalized()
	var lower := Basis(Quaternion(Vector3(0, -0.465, -0.055).normalized(), lower_direction))
	var ankle := (body.basis * upper * lower).inverse() * Basis(Vector3.RIGHT, toe_pitch)
	return {"hip": upper.get_euler(), "knee": lower.get_euler(), "foot": ankle.get_euler()}


func _make_emote(id: String) -> Animation:
	var animation := Animation.new()
	var duration: float = {"shuffle_011": 4.0, "robot_011": 6.0, "moonwalk_011": 5.2, "disco_011": 4.8, "sync_011": 4.0, "hiphop_011": 5.6, "festival_011": 4.8, "fusion_011": 8.0}.get(id, 6.4)
	animation.length = duration
	animation.loop_mode = Animation.LOOP_LINEAR
	_upper_body_tracks(animation, false, duration)
	var poses := {}
	for path in ["Body:position", "Body:rotation", "Body/Torso:rotation", "Body/Neck:rotation", "Body/Head:rotation"]:
		poses[path] = []
	for side in ["Left", "Right"]:
		for suffix in ["Hip:rotation", "Hip/Knee:rotation", "Hip/Knee/Foot:rotation", "Shoulder:rotation", "Shoulder/Elbow:rotation", "Shoulder/Elbow/Hand:rotation"]:
			poses["Body/" + side + suffix] = []
	for frame in 129:
		var phase := float(frame) / 128.0 * TAU
		var beat := sin(phase * 4.0)
		var sway := sin(phase * 2.0)
		var body_at := Vector3(0, -0.075, 0)
		var body_rot := Vector3(-0.02, 0, 0)
		var torso := Vector3.ZERO
		var neck := Vector3.ZERO
		var head := Vector3.ZERO
		# 0.2.1: oito coreografias novas (do zero). Os códigos internos continuam os mesmos
		# para o que já foi equipado; nomes novos ficam em cosmetic_catalog.gd.
		match id:
			"shuffle_011": # Passinho Turbo: pés rápidos, quadril quicando
				body_at += Vector3(sin(phase * 8.0) * 0.03, -0.06 - absf(sin(phase * 8.0)) * 0.03, 0)
				body_rot = Vector3(-0.08, sin(phase * 4.0) * 0.20, 0)
				torso.y = -body_rot.y * 0.6
				head = Vector3(0.05 * absf(sin(phase * 8.0)), -body_rot.y * 0.4, 0)
			"robot_011": # Mímica Parede: empurra uma parede invisível
				body_at += Vector3(sway * 0.05, -0.04, 0)
				body_rot = Vector3(0.05, 0, sway * 0.05)
				torso = Vector3(0.06, sway * 0.12, 0)
				head = Vector3(-0.05, -sway * 0.25, 0)
			"moonwalk_011": # Laço de Vaqueiro: gira o laço acima da cabeça
				body_at += Vector3(0, -0.05 - absf(sin(phase * 4.0)) * 0.02, 0)
				body_rot = Vector3(-0.03, sin(phase) * 0.35, 0)
				torso = Vector3(0, sin(phase * 2.0) * 0.08, -0.04)
				head = Vector3(-0.15, sin(phase * 2.0 + 0.5) * 0.2, 0)
			"disco_011": # Guitarra Aérea: palhetada com o corpo inclinado
				body_at += Vector3(0, -0.10 - absf(beat) * 0.04, 0)
				body_rot = Vector3(-0.18 + absf(beat) * 0.08, 0.30, 0.05)
				torso = Vector3(absf(beat) * 0.12, 0.10, 0)
				head = Vector3(0.22 * absf(beat) - 0.05, -0.15, 0)
			"sync_011": # Polichinelo: salto abrindo braços e pernas
				var jump := absf(sin(phase * 4.0))
				body_at.y += jump * 0.16 - 0.02
				body_rot = Vector3(-0.02, 0, 0)
				head = Vector3(-0.05 * jump, 0, 0)
			"hiphop_011": # Onda Elétrica: onda passa de um braço ao outro
				body_at += Vector3(sin(phase * 2.0) * 0.04, -0.05, 0)
				body_rot = Vector3(0, 0, sin(phase * 2.0) * 0.06)
				torso = Vector3(0, 0, -sin(phase * 2.0 - 0.4) * 0.10)
				head = Vector3(0, 0, -sin(phase * 2.0 - 0.8) * 0.12)
			"festival_011": # Torcida: pulinhos com socos no ar alternados
				body_at += Vector3(0, -0.03 + maxf(0.0, beat) * 0.09, 0)
				body_rot = Vector3(-0.06, sin(phase * 2.0) * 0.12, 0)
				torso.z = sin(phase * 2.0) * 0.06
				head = Vector3(-0.12, sin(phase * 2.0) * 0.10, 0)
			"fusion_011": # Meditação Flutuante: sobe e desce de pernas cruzadas
				body_at += Vector3(0, -0.36 + sin(phase) * 0.07, 0)
				body_rot = Vector3(0, sin(phase * 0.5) * 0.25, 0)
				torso = Vector3(0.04, 0, sin(phase) * 0.03)
				head = Vector3(0.10, 0, 0)
		poses["Body:position"].append(body_at)
		poses["Body:rotation"].append(body_rot)
		poses["Body/Torso:rotation"].append(torso)
		poses["Body/Neck:rotation"].append(neck)
		poses["Body/Head:rotation"].append(head)
		var body_pose := Transform3D(Basis.from_euler(body_rot), body_at)
		for side in ["Left", "Right"]:
			var sign_x := -1.0 if side == "Left" else 1.0
			var p := phase + (PI * 0.5 if side == "Right" else 0.0)
			var wave := sin(p * 2.0)
			var lift := 0.0
			var toe := 0.0
			var foot := Vector3(sign_x * 0.115, 0.045, -0.055)
			var arm := Vector3.ZERO
			var elbow := Vector3(0.4, 0, 0)
			var hand := Vector3.ZERO
			match id:
				"shuffle_011":
					var step := phase * 8.0 + (PI if side == "Right" else 0.0)
					foot.z += sin(step) * 0.14
					foot.x += sign_x * maxf(0.0, cos(step)) * 0.06
					lift = maxf(0.0, cos(step)) * 0.10
					toe = maxf(0.0, -sin(step)) * -0.25
					arm = Vector3(0.15, sign_x * 0.2, sign_x * 0.55)
					elbow = Vector3(1.6, 0, 0)
					hand = Vector3(0, 0, sign_x * 0.4)
				"robot_011":
					var push := (sin(phase * 2.0 + (0.0 if side == "Left" else PI * 0.5)) + 1.0) * 0.5
					foot.z += (0.05 if side == "Left" else -0.06)
					arm = Vector3(-1.35 - push * 0.15, sign_x * 0.10, sign_x * 0.15)
					elbow = Vector3(0.25 + (1.0 - push) * 0.9, 0, 0)
					hand = Vector3(-1.2, 0, 0)
				"moonwalk_011":
					foot.x += sign_x * 0.06
					lift = maxf(0.0, sin(phase * 4.0 + (PI if side == "Right" else 0.0))) * 0.03
					if side == "Right":
						var spin := phase * 6.0
						arm = Vector3(-0.2 + sin(spin) * 0.25, cos(spin) * 0.3, 2.6)
						elbow = Vector3(0.35, 0, 0)
						hand = Vector3(sin(spin) * 0.6, 0, cos(spin) * 0.6)
					else:
						arm = Vector3(-0.3, -0.1, -0.35)
						elbow = Vector3(1.3, 0, 0)
						hand = Vector3(0, 0, -0.3)
				"disco_011":
					foot.x += sign_x * 0.10
					foot.z += (-0.08 if side == "Left" else 0.07)
					if side == "Right":
						var strum := sin(phase * 16.0)
						arm = Vector3(-0.55 + strum * 0.25, 0.2, 0.25)
						elbow = Vector3(1.1 + strum * 0.2, 0, 0)
						hand = Vector3(strum * 0.5, 0, 0)
					else:
						arm = Vector3(-1.05, -0.35, -0.35)
						elbow = Vector3(0.65, 0, 0)
						hand = Vector3(0.2, 0, -0.5 + sin(phase * 4.0) * 0.15)
				"sync_011":
					var open := absf(sin(phase * 4.0))
					foot.x += sign_x * open * 0.14
					arm = Vector3(0.0, 0, sign_x * (0.25 + open * 2.6))
					elbow = Vector3(0.15, 0, 0)
					hand = Vector3(0, 0, sign_x * open * 0.3)
				"hiphop_011":
					var delay := 0.0 if side == "Left" else 1.4
					var wave_at := sin(phase * 2.0 - delay)
					foot.x += sign_x * 0.05
					lift = maxf(0.0, sin(phase * 4.0 + (PI if side == "Right" else 0.0))) * 0.02
					arm = Vector3(0, 0, sign_x * (1.45 + wave_at * 0.25))
					elbow = Vector3(0, 0, sign_x * wave_at * 0.75)
					hand = Vector3(0, 0, -sign_x * wave_at * 0.7)
				"festival_011":
					var punch := maxf(0.0, sin(phase * 4.0 + (0.0 if side == "Left" else PI)))
					foot.x += sign_x * 0.03
					lift = maxf(0.0, beat) * 0.03
					arm = Vector3(-0.2, 0, sign_x * (0.6 + punch * 2.3))
					elbow = Vector3(1.4 - punch * 1.2, 0, 0)
					hand = Vector3(0, 0, sign_x * 0.2)
				"fusion_011":
					# Pernas cruzadas: os pés trocam de lado sob o corpo.
					foot = Vector3(-sign_x * 0.06, 0.30, -0.02)
					toe = -0.3
					var circle := phase * 2.0 + (PI if side == "Right" else 0.0)
					arm = Vector3(-0.4 + cos(circle) * 0.12, sign_x * 0.1, sign_x * (0.75 + sin(circle) * 0.12))
					elbow = Vector3(0.9, 0, 0)
					hand = Vector3(0.5, 0, sign_x * 0.6)
			foot.y += lift
			var leg := _leg_frame(side, foot, body_pose, toe)
			poses["Body/" + side + "Hip:rotation"].append(leg.hip)
			poses["Body/" + side + "Hip/Knee:rotation"].append(leg.knee)
			poses["Body/" + side + "Hip/Knee/Foot:rotation"].append(leg.foot)
			# The rig faces -Z: a positive shoulder X reaches forwards.
			# Keep the moonwalk's relaxed rearward arm trail as its own motif.
			arm.x = -arm.x
			poses["Body/" + side + "Shoulder:rotation"].append(arm)
			poses["Body/" + side + "Shoulder/Elbow:rotation"].append(elbow)
			poses["Body/" + side + "Shoulder/Elbow/Hand:rotation"].append(hand)
	for path in poses:
		_replace_track(animation, path, poses[path], duration)
	return animation
