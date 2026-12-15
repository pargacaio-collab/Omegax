class_name WhiteMannequin
extends Node3D
## Manequim sem arquivos de modelo ou texturas. A origem fica na sola dos pés.
## Todos os membros compartilham um material; só pivôs rígidos são animados.

const WALK_SPEED := 2.2
const RUN_SPEED := 5.2
const SPRINT_SPEED := 7.8
const WALK_CYCLE := 0.88
const RUN_CYCLE := 0.62
const CROUCH_BODY_DROP := 0.62
const CROUCH_UPPER_OFFSET := -0.06

var animation_player: AnimationPlayer
var _state: StringName = &"idle"
var _white: StandardMaterial3D


func set_sliding(_enabled: bool) -> void:
	# A versão jogável SkinAvatar mantém a pose de slide no controlador comum.
	pass


func play_action(_action: String, _duration: float = 0.35) -> void:
	# Compatibilidade do manequim de testes/zumbis; as cinco skins implementam
	# os estados de ação no mesmo rig sem substituir este contrato.
	pass


func _ready() -> void:
	_build_body()
	_build_animations()
	animation_player.play(&"idle")
	set_process(false)


func set_motion(speed: float, in_air: bool = false, crouching: bool = false, sprinting: bool = false) -> void:
	if animation_player == null:
		return
	var next_state: StringName = &"idle"
	# Histerese evita alternar animações repetidamente perto da transição.
	var run_threshold := 2.85 if _state == &"run" else 3.15
	if in_air:
		next_state = &"jump"
	elif crouching:
		next_state = &"crouch_walk" if speed > 0.08 else &"crouch_idle"
	elif sprinting and speed > 5.5:
		next_state = &"sprint"
	elif speed > run_threshold:
		next_state = &"run"
	elif speed > 0.08:
		next_state = &"walk"
	var playback_rate := 1.0
	if next_state == &"walk":
		playback_rate = clampf(speed / WALK_SPEED, 0.35, 1.5)
	elif next_state == &"run":
		playback_rate = clampf(speed / RUN_SPEED, 0.65, 1.2)
	elif next_state == &"sprint":
		playback_rate = clampf(speed / SPRINT_SPEED, 0.65, 1.2)
	elif next_state == &"crouch_walk":
		playback_rate = clampf(speed / 1.35, 0.4, 1.25)
	if next_state != _state or animation_player.current_animation != str(next_state):
		var phase := 0.0
		if _state in [&"walk", &"run", &"sprint", &"crouch_walk"] and next_state in [&"walk", &"run", &"sprint", &"crouch_walk"]:
			phase = animation_player.current_animation_position / maxf(
				animation_player.current_animation_length, 0.001)
		animation_player.play(next_state, 0.16)
		if phase > 0.0:
			var next_length := animation_player.get_animation(next_state).length
			animation_player.seek(fmod(phase, 1.0) * next_length)
		_state = next_state
	animation_player.speed_scale = playback_rate


func _build_body() -> void:
	_white = StandardMaterial3D.new()
	_white.albedo_color = Color(0.95, 0.96, 0.97)
	_white.roughness = 1.0
	_white.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_white.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	_white.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
	var body := _pivot(self, "Body", Vector3.ZERO)
	_mesh(body, "Pelvis", _capsule(0.145, 0.29), Vector3(0, 0.94, 0), Vector3(1.18, 1, 0.76))
	_mesh(body, "Torso", _capsule(0.185, 0.50), Vector3(0, 1.25, 0), Vector3(1.08, 1, 0.68))
	_mesh(body, "Neck", _capsule(0.058, 0.12), Vector3(0, 1.54, 0))
	var head := SphereMesh.new()
	head.radius = 0.115
	head.height = 0.255
	head.radial_segments = 10
	head.rings = 5
	_mesh(body, "Head", head, Vector3(0, 1.71, -0.004), Vector3(1, 1, 0.92))
	# Pivôs locais permitem AnimationPlayer sem Skeleton3D nem skinning.
	for side in [-1.0, 1.0]:
		var prefix := "Left" if side < 0.0 else "Right"
		var shoulder := _pivot(body, prefix + "Shoulder", Vector3(side * 0.242, 1.45, 0))
		_mesh(shoulder, "UpperArm", _capsule(0.062, 0.31), Vector3(0, -0.155, 0))
		var elbow := _pivot(shoulder, "Elbow", Vector3(0, -0.31, 0))
		_mesh(elbow, "Forearm", _capsule(0.048, 0.27), Vector3(0, -0.135, 0))
		_mesh(elbow, "Hand", _capsule(0.044, 0.12), Vector3(0, -0.305, -0.004), Vector3(1, 1, 0.72))
		var hip := _pivot(body, prefix + "Hip", Vector3(side * 0.105, 0.94, 0))
		_mesh(hip, "Thigh", _capsule(0.083, 0.43), Vector3(0, -0.215, 0))
		var knee := _pivot(hip, "Knee", Vector3(0, -0.43, 0))
		_mesh(knee, "Shin", _capsule(0.061, 0.42), Vector3(0, -0.21, 0))
		var foot := BoxMesh.new()
		foot.size = Vector3(0.112, 0.09, 0.23)
		_mesh(knee, "Foot", foot, Vector3(0, -0.465, -0.055))


func _capsule(radius: float, height: float) -> CapsuleMesh:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 1
	return mesh


func _pivot(parent: Node, node_name: String, at: Vector3) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = node_name
	pivot.position = at
	parent.add_child(pivot)
	return pivot


func _mesh(parent: Node, node_name: String, shape: Mesh, at: Vector3,
		mesh_scale := Vector3.ONE) -> void:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = shape
	instance.material_override = _white
	instance.position = at
	instance.scale = mesh_scale
	var quality := str(get_tree().get_meta("graphics_quality", "medium"))
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if quality in ["high", "ultra"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)


func _build_animations() -> void:
	animation_player = AnimationPlayer.new()
	animation_player.name = "AnimationPlayer"
	add_child(animation_player)
	animation_player.root_node = NodePath("..")
	var library := AnimationLibrary.new()
	library.add_animation(&"idle", _make_animation("idle", 2.8))
	library.add_animation(&"walk", _make_animation("walk", WALK_CYCLE))
	library.add_animation(&"run", _make_animation("run", RUN_CYCLE))
	library.add_animation(&"jump", _make_jump_animation())
	library.add_animation(&"sprint", _make_animation("sprint", 0.46))
	library.add_animation(&"crouch_idle", _make_crouch_animation(false))
	library.add_animation(&"crouch_walk", _make_crouch_animation(true))
	animation_player.add_animation_library(&"", library)


func _make_jump_animation() -> Animation:
	# Pose de salto sustentada até o pouso: só pivôs, sem rig adicional.
	var animation := Animation.new()
	animation.length = 0.3
	_upper_body_tracks(animation, false, 0.3)
	_track(animation, "Body:position", [Vector3.ZERO, Vector3.ZERO], 0.3)
	_track(animation, "Body:rotation", [Vector3(-0.08, 0, 0), Vector3(-0.08, 0, 0)], 0.3)
	for side in [-1.0, 1.0]:
		var prefix := "Left" if side < 0.0 else "Right"
		var hip_pose := Vector3(0.32, 0, 0)
		var knee_pose := Vector3(-0.65, 0, 0)
		var arm_pose := Vector3(-0.35, 0, side * 0.30)
		var elbow_pose := Vector3(0.55, 0, 0)
		_track(animation, "Body/" + prefix + "Hip:rotation", [hip_pose, hip_pose], 0.3)
		_track(animation, "Body/" + prefix + "Hip/Knee:rotation", [knee_pose, knee_pose], 0.3)
		_track(animation, "Body/" + prefix + "Shoulder:rotation", [arm_pose, arm_pose], 0.3)
		_track(animation, "Body/" + prefix + "Shoulder/Elbow:rotation", [elbow_pose, elbow_pose], 0.3)
	return animation


func _make_animation(kind: String, duration: float) -> Animation:
	var animation := Animation.new()
	animation.length = duration
	animation.loop_mode = Animation.LOOP_LINEAR
	var sprint := kind == "sprint"
	var run := kind == "run" or sprint
	var idle := kind == "idle"
	var leg_swing := 0.86 if sprint else (0.68 if run else 0.40)
	var arm_swing := 0.86 if sprint else (0.75 if run else 0.33)
	var elbow_bend := 1.22 if run else 0.20
	var stride_height := 0.065 if sprint else (0.052 if run else 0.024)
	var lean := -0.15 if sprint else (-0.10 if run else 0.0)
	_upper_body_tracks(animation, false, duration)
	var body_positions: Array = []
	var body_rotations: Array = []
	for quarter in range(5):
		var lift := (0.0 if quarter % 2 == 0 else stride_height)
		if idle:
			lift = 0.004 if quarter == 2 else 0.0
		body_positions.append(Vector3(0, lift, 0))
		body_rotations.append(Vector3(lean, 0, 0))
	_track(animation, "Body:position", body_positions, duration)
	_track(animation, "Body:rotation", body_rotations, duration)
	for side in [-1.0, 1.0]:
		var prefix := "Left" if side < 0.0 else "Right"
		var phase: float = side
		var hips: Array = []
		var knees: Array = []
		var shoulders: Array = []
		var elbows: Array = []
		for quarter in range(5):
			var wave := cos(float(quarter) * PI * 0.5) * phase
			var knee_angle := -maxf(-wave, 0.0) * (1.12 if run else 0.58)
			# Pé esquerdo e direito alternam; o joelho dobra só na recuperação.
			hips.append(Vector3(0.0 if idle else wave * leg_swing, 0, 0))
			knees.append(Vector3(0.0 if idle else knee_angle, 0, 0))
			shoulders.append(Vector3(0.0 if idle else -wave * arm_swing, 0, side * 0.075))
			elbows.append(Vector3(0.10 if idle else elbow_bend, 0, 0))
		_track(animation, "Body/" + prefix + "Hip:rotation", hips, duration)
		_track(animation, "Body/" + prefix + "Hip/Knee:rotation", knees, duration)
		_track(animation, "Body/" + prefix + "Shoulder:rotation", shoulders, duration)
		_track(animation, "Body/" + prefix + "Shoulder/Elbow:rotation", elbows, duration)
	return animation


func _upper_body_tracks(animation: Animation, crouch: bool, duration: float) -> void:
	# Posições extras também são restauradas nas poses normais, evitando deixar
	# cabeça/ombros comprimidos depois de levantar ou saltar.
	var offset := CROUCH_UPPER_OFFSET if crouch else 0.0
	var torso := Vector3(0, 1.25 + offset, 0)
	var neck := Vector3(0, 1.54 + offset, 0)
	var head := Vector3(0, 1.71 + offset, -0.004)
	_track(animation, "Body/Torso:position", [torso, torso], duration)
	_track(animation, "Body/Neck:position", [neck, neck], duration)
	_track(animation, "Body/Head:position", [head, head], duration)
	for side in [-1.0, 1.0]:
		var prefix := "Left" if side < 0.0 else "Right"
		var shoulder := Vector3(side * 0.242, 1.45 + offset, 0)
		_track(animation, "Body/" + prefix + "Shoulder:position", [shoulder, shoulder], duration)


func _make_crouch_animation(moving: bool) -> Animation:
	var animation := Animation.new()
	var duration := 0.90 if moving else 2.8
	animation.length = duration
	animation.loop_mode = Animation.LOOP_LINEAR
	_upper_body_tracks(animation, true, duration)
	var body_positions: Array = []
	for quarter in 5:
		var lift := 0.008 if moving and quarter % 2 == 1 else 0.0
		body_positions.append(Vector3(0, -CROUCH_BODY_DROP + lift, 0))
	_track(animation, "Body:position", body_positions, duration)
	_track(animation, "Body:rotation", [Vector3.ZERO, Vector3.ZERO], duration)
	for side in [-1.0, 1.0]:
		var prefix := "Left" if side < 0.0 else "Right"
		var hips: Array = []
		var knees: Array = []
		var shoulders: Array = []
		var elbows: Array = []
		for quarter in 5:
			var wave: float = cos(float(quarter) * PI * 0.5) * float(side) if moving else 0.0
			var lift := 0.008 if moving and quarter % 2 == 1 else 0.0
			var foot_lift := maxf(0.0, sin(float(quarter) * PI * 0.5) * side) * 0.025 if moving else 0.0
			# Resolve a perna até a sola real: não escalar coxas nem afundar os pés.
			var leg := _crouch_leg_angles(Vector2(0.045 + foot_lift - (0.94 - CROUCH_BODY_DROP + lift), wave * 0.070))
			hips.append(Vector3(leg.x, 0, 0))
			knees.append(Vector3(leg.y, 0, 0))
			shoulders.append(Vector3(-0.15 if moving else 0.0, 0, side * 0.075))
			elbows.append(Vector3(0.45, 0, 0))
		_track(animation, "Body/" + prefix + "Hip:rotation", hips, duration)
		_track(animation, "Body/" + prefix + "Hip/Knee:rotation", knees, duration)
		_track(animation, "Body/" + prefix + "Shoulder:rotation", shoulders, duration)
		_track(animation, "Body/" + prefix + "Shoulder/Elbow:rotation", elbows, duration)
	return animation


static func _crouch_leg_angles(to_foot: Vector2) -> Vector2:
	const UPPER := 0.43
	const LOWER := 0.4682413907 # comprimento até o socket (-0.465, -0.055)
	const FOOT_OFFSET := 0.117731
	var distance := clampf(to_foot.length(), 0.08, UPPER + LOWER - 0.002)
	var direction := atan2(-to_foot.y, -to_foot.x)
	var hip := direction + acos(clampf((UPPER * UPPER + distance * distance - LOWER * LOWER) / (2.0 * UPPER * distance), -1, 1))
	var knee := -acos(clampf((distance * distance - UPPER * UPPER - LOWER * LOWER) / (2.0 * UPPER * LOWER), -1, 1)) - FOOT_OFFSET
	return Vector2(hip, knee)


func _track(animation: Animation, path: String, values: Array, duration: float) -> void:
	var track := animation.add_track(Animation.TYPE_VALUE)
	animation.track_set_path(track, NodePath(path))
	animation.track_set_interpolation_type(track, Animation.INTERPOLATION_LINEAR)
	for index in range(values.size()):
		animation.track_insert_key(track, duration * float(index) / float(values.size() - 1), values[index])
