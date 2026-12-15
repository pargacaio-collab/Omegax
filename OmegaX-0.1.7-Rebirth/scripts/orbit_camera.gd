class_name OrbitCamera
extends Node3D
## Uma lente com transições suaves entre órbita, ombro e primeira pessoa.

signal perspective_changed(first_person: bool)
signal aim_changed(enabled: bool)
signal observer_changed(target: Node3D)

@export var follow_response: float = 12.0
@export var rotation_response: float = 18.0
@export var assisted_response: float = 2.4
@export var look_sensitivity: float = 0.0032
@export var min_pitch_degrees: float = -65.0
@export var max_pitch_degrees: float = 8.0
@export var follow_height: float = 1.12
@export var distance: float = 4.8
@export var transition_response: float = 16.0

const THIRD_PERSON_FOV: float = 64.0
const HIP_SHOULDER_OFFSET: float = 0.5
const SHOULDER_HEIGHT: float = 1.45
const SHOULDER_DISTANCE: float = 2.4
const SHOULDER_OFFSET: float = 0.62
const SHOULDER_FOV: float = 50.0
const EYE_HEIGHT: float = 1.67
const FIRST_PERSON_DISTANCE: float = 0.035
const FIRST_PERSON_FOV: float = 74.0
const FIRST_PERSON_AIM_FOV: float = 45.0
# O plano de corte não é o orçamento de LOD. Nuvens e a parede da tempestade
# ficam além dos 120–480 m usados pelos objetos próximos. Cortá-las nesse
# plano removia uma fatia frontal que reaparecia ao girar a câmera.
const WORLD_CLIP_FAR: float = 2400.0

var player: FlatPlayer
var terrain: CartoonTerrain
var one_hand_enabled: bool = false
var _yaw: float = 0.0
var _pitch: float = -0.22
var _target_yaw: float = 0.0
var _target_pitch: float = -0.22
var _manual_cooldown: float = 0.0
var _corrected_view: bool = false
var _first_person: bool = false
var _aiming: bool = false
var _first_person_blend: float = 0.0
var _view_height: float = 1.12
var _view_distance: float = 4.8
var _view_shoulder: float = 0.0
var _weapon_fov_fp: float = FIRST_PERSON_AIM_FOV
var _weapon_fov_tp: float = SHOULDER_FOV
var _spectator_target: Node3D
var _transport_target: Node3D
var _transport_enabled := false
const TRANSPORT_DISTANCE := 74.0 # 0.2.4: nave de transporte maior (48 m)
## Hotfix 0.2.4: depois que o jogador mexe a câmera na nave, ela fica onde ele
## deixou (não volta sozinha para trás da nave ao soltar a tela).
var _transport_manual := false
const TRANSPORT_FOV := 68.0
var camera_sensitivity := 1.0
var aim_sensitivity := 0.65
## Valores negativos conservam compatibilidade com os dois ajustes legados.
var camera_sensitivity_x := -1.0
var camera_sensitivity_y := -1.0
var aim_sensitivity_x := -1.0
var aim_sensitivity_y := -1.0
var _lateral_clearance := SHOULDER_OFFSET
var _lens_distance := -1.0
var _wall_near := false
var _wall_shoulder := 0.0
var _shoulder_min := 0.0
var _shoulder_max := SHOULDER_OFFSET
var _shoulder_query: PhysicsRayQueryParameters3D
# 0.1.7: em corredores e cantos sem espaço lateral a lente sobe por cima da
# cabeça, em vez de cair dentro do corpo ("primeira pessoa" involuntária).
const OVERHEAD_LIFT_MAX := 0.95
const OVERHEAD_TILT := 0.42
var _lift_target := 0.0
var _view_lift := 0.0
var _physics_ready := false
var _spectator_touch := -1
var _spectator_mouse := false
var _spectator_hold := false
var _listener: AudioListener3D


func set_weapon_aim_fov(first_person_fov: float, third_person_fov: float) -> void:
	_weapon_fov_fp = clampf(first_person_fov, 12.0, 74.0)
	_weapon_fov_tp = clampf(third_person_fov, 20.0, 64.0)

@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var camera: Camera3D = $SpringArm3D/Camera3D


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# Follow the final presentation transform once per rendered frame.
	process_priority = 100
	ensure_world_clip()


func ensure_world_clip() -> void:
	if is_instance_valid(camera): camera.far = maxf(camera.far, WORLD_CLIP_FAR)


func configure(follow_player: FlatPlayer, follow_terrain: CartoonTerrain = null) -> void:
	ensure_world_clip()
	if is_instance_valid(_listener): _listener.clear_current()
	_spectator_target = null
	_spectator_hold = false
	_spectator_touch = -1
	_spectator_mouse = false
	observer_changed.emit(null)
	_transport_enabled = false
	if is_instance_valid(player):
		spring_arm.remove_excluded_object(player.get_rid())
	player = follow_player
	terrain = follow_terrain
	if not is_instance_valid(player):
		return
	# Respawn reposiciona a lente sem esquecer a perspectiva escolhida.
	_physics_ready = false
	_lateral_clearance = SHOULDER_OFFSET
	_wall_near = false
	_shoulder_min = 0.0
	_shoulder_max = SHOULDER_OFFSET
	_lens_distance = -1.0
	_view_height = _desired_height()
	_view_distance = _desired_distance()
	_view_shoulder = _desired_shoulder()
	_first_person_blend = 1.0 if _first_person else 0.0
	global_position = player.global_position + Vector3.UP * _view_height
	rotation = Vector3(_pitch, _yaw, 0.0)
	spring_arm.position = Vector3(_view_shoulder, 0.0, 0.0)
	spring_arm.spring_length = _view_distance
	spring_arm.add_excluded_object(player.get_rid())
	_shoulder_query = PhysicsRayQueryParameters3D.new()
	_shoulder_query.collision_mask = spring_arm.collision_mask
	_shoulder_query.exclude = [player.get_rid()]
	_shoulder_query.collide_with_areas = false
	_lateral_clearance = SHOULDER_OFFSET
	camera.position = Vector3(0.0, 0.0, _view_distance)
	camera.rotation = Vector3.ZERO
	camera.fov = _desired_fov()
	_corrected_view = false


func toggle_perspective() -> void:
	set_first_person(not _first_person)


func set_first_person(enabled: bool) -> void:
	if enabled and is_instance_valid(player) and player.flight_state in ["ship","fall","glide"]:
		return
	if _first_person == enabled:
		return
	_first_person = enabled
	_target_pitch = clampf(_target_pitch, _minimum_pitch(), _maximum_pitch())
	_manual_cooldown = 1.0
	perspective_changed.emit(_first_person)


func is_first_person() -> bool:
	return _first_person


func get_first_person_blend() -> float:
	# Only an explicit perspective selection may hide the third-person body.
	return _first_person_blend


func set_aiming(enabled: bool) -> void:
	if _aiming == enabled:
		return
	_aiming = enabled
	_target_pitch = clampf(_target_pitch, _minimum_pitch(), _maximum_pitch())
	_manual_cooldown = 0.7
	aim_changed.emit(_aiming)


func is_aiming() -> bool:
	return _aiming


func add_look(delta: Vector2) -> void:
	if not delta.is_finite():
		return
	var horizontal := aim_sensitivity_x if _aiming else camera_sensitivity_x
	var vertical := aim_sensitivity_y if _aiming else camera_sensitivity_y
	var fallback := aim_sensitivity if _aiming else camera_sensitivity
	horizontal = clampf(horizontal if horizontal >= 0.0 else fallback, 0.1, 3.0)
	vertical = clampf(vertical if vertical >= 0.0 else fallback, 0.1, 3.0)
	_target_yaw = wrapf(_target_yaw - delta.x * look_sensitivity * horizontal, -PI, PI)
	_target_pitch = clampf(_target_pitch - delta.y * look_sensitivity * vertical, _minimum_pitch(), _maximum_pitch())
	_manual_cooldown = 1.0
	if _transport_enabled:
		_transport_manual = true


func _physics_process(_delta: float) -> void:
	_physics_ready = true
	if not is_instance_valid(player) or _first_person or is_spectating():
		_lateral_clearance = SHOULDER_OFFSET
		_wall_near = false
		_lift_target = 0.0
		return
	if _shoulder_query == null:
		return
	# O SpringArm protege a distância para trás; este raio protege o pequeno
	# deslocamento lateral para que ele também não comece dentro de uma parede.
	var origin := player.global_position + Vector3.UP * _desired_height()
	var right := Basis(Vector3.UP, _yaw).x
	var grounded := player.flight_state == "ground"
	_wall_near = grounded and spring_arm.get_hit_length() < (1.3 if _wall_near else 1.0)
	var offset := 0.8 if _wall_near else (SHOULDER_OFFSET if _aiming else HIP_SHOULDER_OFFSET)
	_shoulder_query.from = origin
	_shoulder_query.to = origin + right * offset
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(_shoulder_query)
	_lateral_clearance = maxf(0.0, origin.distance_to(hit.position) - 0.24) if not hit.is_empty() else offset
	_shoulder_max = _lateral_clearance
	_shoulder_min = 0.0
	# Keep the lens beside the body when a rear wall compresses the arm.
	# The opposite shoulder is considered only in tight spaces or while restoring.
	if (_wall_near and _lateral_clearance < 0.55) or _view_shoulder < -0.01:
		_shoulder_query.to = origin - right * 0.8
		hit = space.intersect_ray(_shoulder_query)
		_shoulder_min = -maxf(0.0, origin.distance_to(hit.position) - 0.24) if not hit.is_empty() else -0.8
	_wall_shoulder = _shoulder_min if -_shoulder_min > _shoulder_max else _shoulder_max
	_lift_target = 0.0
	var compression := 1.0 - clampf(spring_arm.get_hit_length() / 1.25, 0.0, 1.0)
	var lateral := maxf(_shoulder_max, -_shoulder_min)
	if grounded and compression > 0.0 and lateral < 0.5:
		_shoulder_query.to = origin + Vector3.UP * (OVERHEAD_LIFT_MAX + 0.3)
		hit = space.intersect_ray(_shoulder_query)
		var headroom := OVERHEAD_LIFT_MAX if hit.is_empty() else maxf(0.0, origin.distance_to(hit.position) - 0.3)
		_lift_target = minf(OVERHEAD_LIFT_MAX * smoothstep(0.0, 0.6, compression), headroom)


func set_spectator_target(target: Node3D) -> void:
	if _spectator_target == target: return
	_spectator_target = target
	_spectator_hold = false
	_spectator_touch = -1
	_spectator_mouse = false
	spring_arm.clear_excluded_objects()
	if is_instance_valid(player): spring_arm.add_excluded_object(player.get_rid())
	if is_instance_valid(target):
		set_aiming(false)
		set_first_person(false)
		_manual_cooldown = 0.0
		_target_pitch = -0.22
		_target_yaw = _observed_heading(target)
		camera.rotation = Vector3.ZERO
		var hit_body := target.get_node_or_null("HitBody") as CollisionObject3D
		if is_instance_valid(hit_body): spring_arm.add_excluded_object(hit_body.get_rid())
		if not is_instance_valid(_listener):
			_listener = AudioListener3D.new()
			_listener.name = "SpectatorEars012"
			add_child(_listener)
		_listener.global_position = target.global_position + Vector3.UP * 1.5
		_listener.make_current()
	elif is_instance_valid(_listener):
		_listener.clear_current()
	observer_changed.emit(target)


func clear_spectator(hold_view: bool = false) -> void:
	set_spectator_target(null)
	_spectator_hold = hold_view
	_spectator_touch = -1
	_spectator_mouse = false
	if is_instance_valid(_listener): _listener.clear_current()


func get_spectator_target() -> Node3D:
	return _spectator_target if is_instance_valid(_spectator_target) else null


func _spectator_ui_open() -> bool:
	if get_tree().paused: return true
	var scene := get_tree().current_scene
	if not is_instance_valid(scene): return false
	var ui: Node = scene.get("match_ui") if "match_ui" in scene else null
	return is_instance_valid(ui) and ((ui.has_method("_scene_overlay_active") and ui._scene_overlay_active()) or (ui.has_method("_active_modal") and ui._active_modal() != null))


func _unhandled_input(event: InputEvent) -> void:
	# Combat controls remain blocked after death. Observation has its own drag
	# ownership, after GUI handling, so minimap/buttons never turn the camera.
	if not is_spectating() or _spectator_ui_open():
		_spectator_touch = -1
		_spectator_mouse = false
		return
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled and _spectator_touch < 0:
			_spectator_touch = event.index
		elif event.index == _spectator_touch and not event.pressed:
			_spectator_touch = -1
	elif event is InputEventScreenDrag and event.index == _spectator_touch:
		add_look(event.relative)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		_spectator_mouse = event.pressed
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and _spectator_mouse:
		add_look(event.relative)
		get_viewport().set_input_as_handled()


func set_transport_target(target: Node3D, enabled: bool) -> void:
	var entering := enabled and not _transport_enabled
	_transport_target = target
	_transport_enabled = enabled and is_instance_valid(target)
	if entering and _transport_enabled:
		set_aiming(false)
		set_first_person(false)
		_target_pitch = -0.29
		_target_yaw = target.global_rotation.y + 0.48
		_manual_cooldown = 0.0
		_transport_manual = false


func is_spectating() -> bool:
	return is_instance_valid(_spectator_target)


func set_one_hand(enabled: bool) -> void:
	one_hand_enabled = enabled
	_manual_cooldown = 0.7


func get_movement_yaw() -> float:
	return _yaw


func _process(delta: float) -> void:
	if is_instance_valid(_spectator_target):
		_process_spectator(minf(delta, 0.1))
		return
	if _spectator_hold or not is_instance_valid(player):
		return
	if _transport_enabled and is_instance_valid(_transport_target):
		_process_transport(minf(delta, 0.1))
		return
	# Evita saltos após suspensão, sem depender da taxa de quadros.
	delta = minf(delta, 0.1)
	var transition: float = 1.0 - exp(-transition_response * delta)
	_view_height = lerpf(_view_height, _desired_height(), transition)
	_view_distance = lerpf(_view_distance, _desired_distance(), transition)
	_view_shoulder = lerpf(_view_shoulder, _desired_shoulder(), transition)
	if _physics_ready and not _first_person:
		_view_shoulder = clampf(_view_shoulder, _shoulder_min, _shoulder_max)
	_first_person_blend = lerpf(_first_person_blend, 1.0 if _first_person else 0.0, transition)
	spring_arm.spring_length = _view_distance
	spring_arm.position.x = _view_shoulder
	# Sobe rápido quando a parede encosta; desce suave ao sair do aperto.
	_view_lift = lerpf(_view_lift, _lift_target, 1.0 - exp(-(14.0 if _lift_target > _view_lift else 5.0) * delta))
	spring_arm.position.y = _view_lift
	camera.fov = lerpf(camera.fov, _desired_fov(), transition)
	# The lens follows the same interpolated transform Godot renders for the
	# physical actor; render frames never sample a staircase of 60 Hz poses.
	var follow_point := player.get_global_transform_interpolated().origin
	# Logo após um teleporte (respawn, pouso, reposicionamento) a pose
	# interpolada ainda aponta para o lugar antigo por um quadro: a lente
	# atravessaria o mapa voando de volta. Nenhum passo real anda 4 m num tick.
	if follow_point.distance_squared_to(player.global_position) > 16.0:
		follow_point = player.global_position
	global_position = global_position.lerp(follow_point + Vector3.UP * _view_height, 1.0 - exp(-follow_response * delta))
	# Na subida o pivô não pode ficar para trás abaixo dos pés do jogador.
	var minimum_follow: float = 0.85 - player.get_crouch_blend() * 0.40
	global_position.y = maxf(global_position.y, follow_point.y + minimum_follow)
	_manual_cooldown = maxf(_manual_cooldown - delta, 0.0)
	if one_hand_enabled and not _first_person and not _aiming and _manual_cooldown <= 0.0 and Vector2(player.velocity.x, player.velocity.z).length_squared() > 0.04:
		_target_yaw = lerp_angle(_target_yaw, player.mannequin.rotation.y, 1.0 - exp(-assisted_response * delta))
	_yaw = lerp_angle(_yaw, _target_yaw, 1.0 - exp(-rotation_response * delta))
	_pitch = lerpf(_pitch, _target_pitch, 1.0 - exp(-rotation_response * delta))
	rotation = Vector3(_pitch, _yaw, 0.0)
	# SpringArm keeps its full requested length for the next collision query.
	# Shorten immediately for safety, restore the lens smoothly after the obstacle.
	var safe_distance := minf(_view_distance, maxf(0.0, spring_arm.get_hit_length())) if _physics_ready else _view_distance
	_lens_distance = safe_distance if _lens_distance < 0.0 or safe_distance < _lens_distance else lerpf(_lens_distance, safe_distance, 1.0 - exp(-8.0 * delta))
	camera.position.z = minf(_lens_distance, safe_distance)
	_keep_lens_above_ground()
	if not _corrected_view:
		camera.rotation.x = -OVERHEAD_TILT * (_view_lift / OVERHEAD_LIFT_MAX)
	_update_close_fade()


func _process_spectator(delta: float) -> void:
	camera.rotation = Vector3.ZERO
	var center := _spectator_target.global_position + Vector3.UP * 1.35
	global_position = global_position.lerp(center, 1.0 - exp(-follow_response * delta))
	_manual_cooldown = maxf(0.0, _manual_cooldown - delta)
	# Preserve the chosen orbit; movement of the observed actor never steals yaw.
	var transition := 1.0 - exp(-6.0 * delta)
	_view_distance = lerpf(_view_distance, 5.8, transition)
	_view_shoulder = lerpf(_view_shoulder, 0.0, transition)
	spring_arm.spring_length = _view_distance
	spring_arm.position.x = _view_shoulder
	_view_lift = 0.0
	spring_arm.position.y = 0.0
	if not _corrected_view: camera.rotation.x = 0.0
	camera.fov = lerpf(camera.fov, THIRD_PERSON_FOV, transition)
	_first_person_blend = lerpf(_first_person_blend, 0.0, transition)
	_yaw = lerp_angle(_yaw, _target_yaw, 1.0 - exp(-rotation_response * delta))
	_pitch = lerpf(_pitch, _target_pitch, 1.0 - exp(-rotation_response * delta))
	rotation = Vector3(_pitch, _yaw, 0)
	if is_instance_valid(_listener):
		_listener.global_position = _spectator_target.global_position + Vector3.UP * 1.5
		_listener.global_basis = camera.global_basis
	if is_instance_valid(terrain):
		var lens := camera.global_position
		var minimum := terrain.get_height(lens.x, lens.z) + 0.26
		if lens.y < minimum:
			lens.y = minimum
			camera.global_position = lens
			camera.look_at(center)


func _process_transport(delta: float) -> void:
	var blend := 1.0 - exp(-6.0 * delta)
	_view_distance = lerpf(_view_distance, TRANSPORT_DISTANCE, blend)
	_view_shoulder = lerpf(_view_shoulder, 0.0, blend)
	_view_height = lerpf(_view_height, 4.0, blend) # 0.2.4: centro da nave maior
	_first_person_blend = lerpf(_first_person_blend, 0.0, blend)
	spring_arm.spring_length = _view_distance
	spring_arm.position.x = _view_shoulder
	_view_lift = 0.0
	spring_arm.position.y = 0.0
	if not _corrected_view: camera.rotation.x = 0.0
	camera.fov = lerpf(camera.fov, TRANSPORT_FOV, blend)
	camera.rotation = Vector3.ZERO
	global_position = global_position.lerp(_transport_target.global_position + Vector3.UP * _view_height, 1.0 - exp(-follow_response * delta))
	_manual_cooldown = maxf(0.0, _manual_cooldown - delta)
	if _manual_cooldown <= 0.0 and not _transport_manual:
		_target_yaw = lerp_angle(_target_yaw, _transport_target.global_rotation.y + 0.48, blend)
		_target_pitch = lerpf(_target_pitch, -0.29, blend)
	_yaw = lerp_angle(_yaw, _target_yaw, 1.0 - exp(-rotation_response * delta))
	_pitch = lerpf(_pitch, _target_pitch, 1.0 - exp(-rotation_response * delta))
	rotation = Vector3(_pitch, _yaw, 0.0)


func _observed_heading(target: Node3D) -> float:
	var body := target.get_node_or_null("Mannequin") as Node3D
	return body.global_rotation.y if is_instance_valid(body) else target.global_rotation.y


func _minimum_pitch() -> float:
	if is_spectating(): return deg_to_rad(-75.0)
	return deg_to_rad(-80.0 if _first_person or _aiming else min_pitch_degrees)


func _maximum_pitch() -> float:
	if is_spectating(): return deg_to_rad(55.0)
	return deg_to_rad(75.0 if _first_person or _aiming else max_pitch_degrees)


func _desired_height() -> float:
	if is_instance_valid(player) and player.flight_state in ["ship","fall","glide"]:
		return 1.4
	var height: float = EYE_HEIGHT if _first_person else (SHOULDER_HEIGHT if _aiming else follow_height)
	var crouch: float = player.get_crouch_blend() if is_instance_valid(player) else 0.0
	return height - crouch * 0.55


func _desired_distance() -> float:
	if is_instance_valid(player) and player.flight_state in ["ship","fall","glide"]:
		return TRANSPORT_DISTANCE if player.flight_state=="ship" else 6.5
	return FIRST_PERSON_DISTANCE if _first_person else (SHOULDER_DISTANCE if _aiming else distance)


func _desired_shoulder() -> float:
	if is_instance_valid(player) and player.flight_state in ["ship", "fall", "glide"]: return 0.0
	if _first_person: return 0.0
	if _wall_near: return _wall_shoulder
	return minf(SHOULDER_OFFSET if _aiming else HIP_SHOULDER_OFFSET, _lateral_clearance)


func _desired_fov() -> float:
	if _transport_enabled: return TRANSPORT_FOV
	if _first_person:
		return _weapon_fov_fp if _aiming else FIRST_PERSON_FOV
	return _weapon_fov_tp if _aiming else THIRD_PERSON_FOV


func _keep_lens_above_ground() -> void:
	if _corrected_view:
		camera.rotation = Vector3.ZERO
		_corrected_view = false
	if not is_instance_valid(terrain):
		return
	# Complementa o SpringArm entre os passos de física, sem outro raycast.
	var lens := camera.global_position
	var minimum_y: float = terrain.get_height(lens.x, lens.z) + 0.26
	if lens.y < minimum_y:
		lens.y = minimum_y
		camera.global_position = lens
		# A lente em primeira pessoa conserva a direção da mira.
		if _first_person:
			return
		var target := player.get_global_transform_interpolated().origin + Vector3.UP * _view_height
		var direction := target - lens
		if direction.length_squared() > 0.01 and absf(direction.normalized().dot(Vector3.UP)) < 0.999:
			camera.look_at(target, Vector3.UP)
			_corrected_view = true


var _close_fade := 0.0
var _fade_meshes: Array[GeometryInstance3D] = []
var _fade_owner: Node = null


## Esmaece o próprio personagem quando a lente encosta nele (paredes, cantos),
## para nunca encher a tela com a cabeça/orelhas do avatar.
func _update_close_fade() -> void:
	var fade := 0.0
	if not _first_person and is_instance_valid(player):
		var head := player.get_global_transform_interpolated().origin + Vector3.UP * 1.62
		fade = 1.0 - smoothstep(0.45, 0.95, camera.global_position.distance_to(head))
	fade = snappedf(minf(fade, 0.82), 0.02)
	if is_equal_approx(fade, _close_fade):
		return
	_close_fade = fade
	var avatar: Node = player.get("mannequin") if is_instance_valid(player) else null
	if avatar == null:
		return
	if avatar != _fade_owner or _fade_meshes.any(func(m): return not is_instance_valid(m)):
		_fade_owner = avatar
		_fade_meshes.clear()
		for node in avatar.find_children("*", "MeshInstance3D", true, false):
			var material: Material = (node as MeshInstance3D).material_override
			if material is ShaderMaterial and (material as ShaderMaterial).shader != null and (material as ShaderMaterial).shader.resource_path.ends_with("skin_surface_017.gdshader"):
				_fade_meshes.append(node)
	for mesh in _fade_meshes:
		mesh.set_instance_shader_parameter("close_fade", fade)


func get_close_fade() -> float:
	return _close_fade
