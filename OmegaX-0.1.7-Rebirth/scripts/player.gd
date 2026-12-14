class_name FlatPlayer
extends CharacterBody3D
## Locomoção a 60 Hz: andar, correr, corrida rápida e agachar com cápsula própria.

signal jumped
signal landed(impact_speed: float)
signal flight_action_requested(action: Dictionary)
signal flight_landed

@export_range(0.5, 5.0, 0.1) var walk_speed: float = 2.2
@export_range(2.0, 10.0, 0.1) var run_speed: float = 5.2
@export_range(5.5, 10.0, 0.1) var fast_speed: float = 7.8
@export_range(0.5, 2.0, 0.05) var crouch_speed: float = 1.35
@export_range(0.8, 1.4, 0.05) var crouch_height: float = 1.15
@export_range(2.0, 10.0, 0.5) var stance_response: float = 5.0
@export_range(5.0, 30.0, 0.5) var acceleration: float = 14.0
@export_range(5.0, 30.0, 0.5) var braking: float = 18.0
@export_range(0.4, 0.9, 0.01) var walk_limit: float = 0.72
@export var turn_response: float = 12.0
@export_range(2.0, 9.0, 0.1) var jump_velocity: float = 7.2
@export_range(1.0, 2.5, 0.1) var gravity_multiplier: float = 1.4
@export_range(8.0, 30.0, 0.5) var ground_jump_gravity: float = 18.0
@export_range(0.0, 0.2, 0.01) var jump_buffer_time: float = 0.12
@export_range(0.0, 0.2, 0.01) var coyote_time: float = 0.10
@export_range(0.4, 1.0, 0.05) var water_speed_multiplier: float = 0.72
@export_range(3.5, 7.0, 0.1) var slide_min_speed := 4.2
@export_range(0.5, 2.0, 0.05) var slide_duration := 1.05
@export_range(0.2, 2.0, 0.05) var slide_cooldown := 0.65
@export_range(2.0, 12.0, 0.2) var slide_friction := 6.0

const Settings = preload("res://scripts/user_settings.gd")
const Cosmetics = preload("res://scripts/cosmetic_catalog.gd")
const FlightMotion = preload("res://scripts/flight_motion_012.gd")
const KnifeCombat = preload("res://scripts/knife_combat_021.gd")
enum FlightPhase { IN_SHIP, JUMPING, FREEFALL, GLIDING, LANDING, GROUNDED, ELIMINATED }

@onready var mannequin: WhiteMannequin = $Mannequin
@onready var contact_shadow: MeshInstance3D = $ContactShadow
@onready var collision_shape: CollisionShape3D = $CollisionShape3D

var controls: MobileControls
var camera_rig: OrbitCamera
var terrain: CartoonTerrain
var _movement_yaw: float = 0.0
var _was_moving: bool = false
var _gravity: float = 9.8
## 0.1.9: Granada de Impulso. Enquanto ativo, o ar mantém o empurrão (pouco controle)
## e o pouso não causa dano de queda.
var _impulse_left := 0.0
var _jump_buffer_left: float = 0.0
var _coyote_left: float = 0.0
var _has_been_grounded: bool = false
var _ground_jump_active := false
const JUMP_PREPARATION := 0.085
var _jump_prepare_left := 0.0
var _jump_preparing := false
## 0.1.9: escalada de obstáculos pequenos (caixas, muretas, carros) ao pular de frente para eles.
signal mantled(height: float)
const MANTLE_MIN_HEIGHT := 0.95
const MANTLE_MAX_HEIGHT := 1.9
const MANTLE_DURATION := 0.42
var _mantle_left := 0.0
var _mantle_from := Vector3.ZERO
var _mantle_to := Vector3.ZERO
var _mantle_apex := 0.0
var _mantle_duration := MANTLE_DURATION
const VAULT_DURATION := 0.58
var _capsule: CapsuleShape3D
var _standing_capsule: CapsuleShape3D
var _standing_query: PhysicsShapeQueryParameters3D
var _standing_height: float = 1.78
var _capsule_bottom: float = 0.01
var _crouching: bool = false
var _sprinting: bool = false
## 0.2.1: faca na mão deixa correr um pouco mais rápido (estilo tático).
var knife_speed := false
var _skin_id := "mr_shadow"
var _wrap_id := "classic"
var _melee_skin_id := "classic"
var _glider_color := "violet"
var _emote_id := ""
var _rock_sliding := false
var _lifecycle_left := 0.0
var _lifecycle_duration := 0.85
var _lifecycle_kind := ""
var _avatar_rest_position := Vector3.ZERO
var _last_shadow_position := Vector3(INF, INF, INF)
var _slide_left := 0.0
var _slide_wait := 0.0
var _slide_velocity := Vector3.ZERO
var _crouch_request_last := false
var _action_blocked := false
var flight_state := "ground"
var flight_phase: FlightPhase = FlightPhase.GROUNDED
var _flight_phase_left := 0.0
var _flight_authority_landed := false
var flight_jump_allowed := false
var _flight_position := Vector3.INF
var _flight_velocity := Vector3.ZERO
var _flight_view_saved := false
var _flight_was_first_person := false
var _glider_request_pending := false
var _flight_ground_height := 0.0
var _flight_correction := Vector3.ZERO
var _flight_transport: Node3D
var _landing_prediction_left := 0.0
var _awaiting_landing_ack := false
var _landing_ack_retry := 0.0
var flight_config := {"fall_max":18.0,"glide_descend":3.0,"fall_horizontal":10.0,"glide_horizontal":16.0,"auto_glide_height":30.0,"min_retract_height":40.0,"gravity":10.0,"horizontal_accel":14.0,"glide_brake":18.0}


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	_install_skin_avatar()
	_avatar_rest_position = mannequin.position
	set_process(false)
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) * gravity_multiplier
	floor_snap_length = 0.55
	floor_stop_on_slope = true
	floor_constant_speed = true
	floor_max_angle = deg_to_rad(46.0)
	# A mancha permanece no chão quando o personagem salta.
	contact_shadow.top_level = true
	# Sub-recursos da cena podem ser compartilhados: cada personagem altera só a sua cápsula.
	_capsule = collision_shape.shape.duplicate() as CapsuleShape3D
	collision_shape.shape = _capsule
	_standing_height = _capsule.height
	_capsule_bottom = collision_shape.position.y - _standing_height * 0.5
	_standing_capsule = _capsule.duplicate() as CapsuleShape3D
	# Consultar a forma em pé com os quatro centímetros inferiores recortados
	# evita tratar o contato atual com o piso como um teto que impede levantar.
	_standing_capsule.height = maxf(_standing_height - 0.04, _capsule.radius * 2.0)
	_standing_query = PhysicsShapeQueryParameters3D.new()
	_standing_query.shape = _standing_capsule
	_standing_query.collision_mask = collision_mask
	_standing_query.exclude = [get_rid()]
	_standing_query.margin = 0.002
	_standing_query.collide_with_areas = false


func configure(input_controls: MobileControls, orbit_camera: OrbitCamera, map_terrain: CartoonTerrain = null) -> void:
	controls = input_controls
	camera_rig = orbit_camera
	terrain = map_terrain
	controls.movement_started.connect(_capture_heading)
	controls.one_hand_changed.connect(_on_one_hand_changed)
	controls.jump_requested.connect(request_jump)
	controls.auto_run_changed.connect(func(enabled: bool):
		if enabled:
			stop_emote()
			_capture_heading())


func request_jump() -> void:
	# Um pedido por pressão; um toque antecipado perto do pouso fica em buffer.
	if is_instance_valid(controls) and controls.input_blocked:
		_jump_buffer_left = 0.0
		_jump_preparing = false
		_jump_prepare_left = 0.0
		return
	if flight_state in ["ship", "fall", "glide"]:
		if flight_state == "ship":
			if flight_jump_allowed: flight_action_requested.emit({"type":"jump"})
		else:
			if flight_state == "glide" and not flight_jump_allowed: return
			flight_action_requested.emit({"type":"glider","enabled":flight_state != "glide"})
		return
	stop_emote()
	_jump_buffer_left = maxf(jump_buffer_time, 0.001)


func _install_skin_avatar() -> void:
	var avatar_path := "res://scripts/skin_avatar.gd"
	if not mannequin.has_method("set_skin"):
		if not ResourceLoader.exists(avatar_path):
			return
		var source: Script = load(avatar_path)
		if source == null:
			return
		var old := mannequin
		var avatar: WhiteMannequin = source.new()
		avatar.name = "Mannequin"
		avatar.transform = old.transform
		remove_child(old)
		old.free()
		mannequin = avatar
		add_child(avatar)
	var profile_path := "res://scripts/profile_009.gd"
	if ResourceLoader.exists(profile_path):
		var profile: Script = load(profile_path)
		if profile != null and profile.has_method("get_selected"):
			_skin_id = str(profile.get_selected("skin"))
			_wrap_id = str(profile.get_selected("wrap"))
			_melee_skin_id = str(profile.get_selected("melee"))
			_glider_color = str(profile.get_selected("glider_color"))
	apply_cosmetics(_skin_id, _wrap_id, _melee_skin_id)
	if mannequin.has_signal("emote_finished") and not mannequin.is_connected("emote_finished", _on_avatar_emote_finished):
		mannequin.connect("emote_finished", _on_avatar_emote_finished)


func _on_avatar_emote_finished(_id: String) -> void:
	_emote_id = ""


func apply_cosmetics(skin: String, wrap: String = "classic", melee: String = "classic", glider_color: String = "") -> void:
	for entry in Cosmetics.SKINS:
		if str(entry.id) == skin:
			_skin_id = skin
			break
	_wrap_id = wrap
	_melee_skin_id = melee
	if not glider_color.is_empty(): _glider_color = preload("res://scripts/glider_palette_015.gd").canonical(glider_color)
	if is_instance_valid(mannequin) and mannequin.has_method("set_skin"):
		mannequin.call("set_skin", _skin_id)
	for gun in find_children("*", "SimpleGun", true, false):
		if gun.has_method("set_cosmetics"):
			gun.call("set_cosmetics", _wrap_id, _melee_skin_id)
		if gun.has_method("set_skin"):
			gun.call("set_skin", _skin_id)


func get_cosmetics() -> Dictionary:
	return {"skin": _skin_id, "wrap": _wrap_id, "melee": _melee_skin_id, "emote": _emote_id, "glider_color": _glider_color}


func play_emote(id: String) -> bool:
	var valid := false
	for entry in Cosmetics.EMOTES:
		valid = valid or str(entry.id) == id
	if not valid or get_horizontal_speed() > 0.15 or _crouching or _action_blocked or is_sliding():
		return false
	if not is_instance_valid(mannequin) or not mannequin.has_method("play_emote"):
		return false
	_emote_id = id
	cancel_autorun()
	mannequin.call("play_emote", id)
	return true


func stop_emote() -> void:
	if _emote_id.is_empty():
		return
	_emote_id = ""
	if is_instance_valid(mannequin) and mannequin.has_method("stop_emote"):
		mannequin.call("stop_emote")


func is_emoting() -> bool:
	return not _emote_id.is_empty()


func is_rock_sliding() -> bool:
	return _rock_sliding


## Empurrão da Granada de Impulso (velocidade em m/s). Ignorado no voo/paraquedas.
func apply_impulse(push: Vector3) -> void:
	if not push.is_finite() or push.length() < 0.1: return
	if flight_state != "ground": return
	_end_slide()
	_jump_preparing = false
	_ground_jump_active = false
	velocity += push.limit_length(22.0)
	_impulse_left = 2.5
	play_action("jump", 0.2)


func is_impulse_protected() -> bool:
	return _impulse_left > 0.0


func is_sliding() -> bool:
	return _slide_left > 0.0


func cancel_autorun() -> void:
	if is_instance_valid(controls):
		controls.cancel_auto_run()


func play_action(action: String, duration: float = 0.35) -> void:
	if not action.is_empty():
		stop_emote()
	if is_instance_valid(mannequin) and mannequin.has_method("play_action"):
		mannequin.play_action(action, duration)


func set_action_blocked(blocked: bool) -> void:
	_action_blocked = blocked
	if blocked:
		cancel_autorun()
		stop_emote()
		_end_slide()
		_jump_buffer_left = 0.0


func play_lifecycle(kind: String) -> void:
	if kind not in ["spawn", "death"] or not is_instance_valid(mannequin):
		return
	if flight_state == "ship":
		_cancel_flight_lifecycle()
		return
	if kind == "spawn": reset_physics_interpolation()
	stop_emote()
	if kind == "death":
		cancel_autorun()
		_end_slide()
	_lifecycle_kind = kind
	_lifecycle_duration = 0.65 if kind == "spawn" else 0.85
	if mannequin.has_method("play_action"):
		mannequin.play_action("" if kind == "spawn" else "death", _lifecycle_duration)
	_lifecycle_left = _lifecycle_duration
	mannequin.position = _avatar_rest_position
	mannequin.scale = Vector3.ONE * (0.05 if kind == "spawn" else 1.0)
	set_process(true)


func is_lifecycle_playing() -> bool:
	return _lifecycle_left > 0.0


func _process(delta: float) -> void:
	if flight_state == "ship":
		_cancel_flight_lifecycle()
		mannequin.hide()
		return
	if _lifecycle_left <= 0.0 or not is_instance_valid(mannequin):
		set_process(false)
		return
	_lifecycle_left = maxf(0.0, _lifecycle_left - clampf(delta, 0.0, 0.1))
	var progress := 1.0 - _lifecycle_left / _lifecycle_duration
	if _lifecycle_kind == "spawn":
		mannequin.scale = Vector3.ONE * maxf(0.05, 1.0 - pow(1.0 - progress, 3.0))
	else:
		mannequin.scale = Vector3.ONE * maxf(0.02, 1.0 - pow(progress, 2.4))
		mannequin.position = _avatar_rest_position + Vector3.UP * progress * 0.45
	if _lifecycle_left <= 0.0:
		mannequin.position = _avatar_rest_position
		mannequin.scale = Vector3.ONE
		if _lifecycle_kind == "death":
			mannequin.hide()
		_lifecycle_kind = ""
		set_process(false)


func _capture_heading() -> void:
	if is_instance_valid(camera_rig):
		_movement_yaw = camera_rig.get_movement_yaw()


func _on_one_hand_changed(_enabled: bool) -> void:
	_capture_heading()


func analog_speed(strength: float) -> float:
	strength = clampf(strength, 0.0, 1.0)
	if strength <= walk_limit:
		return walk_speed * strength / walk_limit
	return lerpf(walk_speed, run_speed, (strength - walk_limit) / (1.0 - walk_limit))


func is_crouching() -> bool:
	return _crouching


func is_sprinting() -> bool:
	return _sprinting


func get_horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func get_stance_height() -> float:
	return _capsule.height if _capsule != null else _standing_height


func get_crouch_blend() -> float:
	return clampf((_standing_height - get_stance_height()) / maxf(_standing_height - crouch_height, 0.01), 0.0, 1.0)


func reset_stance() -> void:
	_jump_preparing = false
	_jump_prepare_left = 0.0
	_crouching = false
	_sprinting = false
	_end_slide()
	_slide_wait = 0.0
	_crouch_request_last = false
	_action_blocked = false
	if _capsule != null:
		_set_capsule_height(_standing_height)
	if is_instance_valid(controls):
		controls.set_crouching(false)
		controls.set_sprinting(false)
	if is_instance_valid(mannequin):
		mannequin.set_motion(0, false, false, false)


func get_locomotion_state() -> int:
	if is_sliding():
		return 7
	if not is_on_floor():
		return 3
	var speed: float = get_horizontal_speed()
	if _crouching:
		return 5 if speed > 0.08 else 6
	if _sprinting and speed > run_speed + 0.2:
		return 4
	return 2 if speed > 3.0 else (1 if speed > 0.08 else 0)


## Procura um degrau alto à frente: parede perto do peito, topo plano entre
## MANTLE_MIN_HEIGHT e MANTLE_MAX_HEIGHT e espaço livre para ficar em pé lá em cima.
func find_mantle_target(direction: Vector3) -> Vector3:
	direction.y = 0.0
	if not is_inside_tree() or direction.length_squared() < 0.25 or _standing_query == null:
		return Vector3.INF
	direction = direction.normalized()
	var space := get_world_3d().direct_space_state
	var feet := global_position
	var exclude := [get_rid()]
	var wall_hit: Dictionary = {}
	for height in [0.55, 1.05]:
		var wall := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * height, feet + Vector3.UP * height + direction * 0.95, collision_mask, exclude)
		wall_hit = space.intersect_ray(wall)
		if not wall_hit.is_empty(): break
	if wall_hit.is_empty() or absf(Vector3(wall_hit.normal).y) > 0.45:
		return Vector3.INF
	var probe: Vector3 = Vector3(wall_hit.position) + direction * 0.4
	var top_query := PhysicsRayQueryParameters3D.create(Vector3(probe.x, feet.y + MANTLE_MAX_HEIGHT + 0.25, probe.z), Vector3(probe.x, feet.y + 0.3, probe.z), collision_mask, exclude)
	var top_hit := space.intersect_ray(top_query)
	if top_hit.is_empty() or Vector3(top_hit.normal).y < 0.7:
		return Vector3.INF
	var rise := float(top_hit.position.y) - feet.y
	if rise < MANTLE_MIN_HEIGHT or rise > MANTLE_MAX_HEIGHT:
		return Vector3.INF
	var target := Vector3(probe.x, float(top_hit.position.y) + 0.04, probe.z)
	var local := Vector3(collision_shape.position.x, _capsule_bottom + _standing_height * 0.5 + 0.02, collision_shape.position.z)
	_standing_query.transform = Transform3D(global_basis, target) * Transform3D(Basis.IDENTITY, local)
	_standing_query.collision_mask = collision_mask
	if not space.intersect_shape(_standing_query, 1).is_empty():
		return Vector3.INF
	# A cabeça não pode bater em nada durante a subida vertical.
	var head := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 1.0, feet + Vector3.UP * (rise + _standing_height), collision_mask, exclude)
	if not space.intersect_ray(head).is_empty():
		return Vector3.INF
	return target


var last_vault_reason := ""


func _vault_fail(reason: String) -> Dictionary:
	last_vault_reason = reason
	return {}


## Janela ou mureta fina: peitoril entre 0,45 e 1,9 m acima dos pés, vão livre
## acima dele, parede fina e chão do outro lado. Devolve {target, apex} ou vazio.
func find_window_vault(direction: Vector3) -> Dictionary:
	direction.y = 0.0
	if not is_inside_tree() or direction.length_squared() < 0.25 or _standing_query == null:
		return _vault_fail("sem_direcao")
	direction = direction.normalized()
	var space := get_world_3d().direct_space_state
	var feet := global_position
	var exclude := [get_rid()]
	# Procura o peitoril à frente, do mais perto para o mais longe.
	var sill := INF
	var face := Vector3.INF
	for distance in [0.35, 0.5, 0.65, 0.8, 0.95]:
		var at: Vector3 = feet + direction * float(distance)
		var down := PhysicsRayQueryParameters3D.create(Vector3(at.x, feet.y + 2.15, at.z), Vector3(at.x, feet.y + 0.3, at.z), collision_mask, exclude)
		var top := space.intersect_ray(down)
		if top.is_empty() or Vector3(top.normal).y < 0.7:
			continue
		var rise := float(top.position.y) - feet.y
		if rise < 0.45 or rise > MANTLE_MAX_HEIGHT:
			continue
		sill = float(top.position.y)
		var front := PhysicsRayQueryParameters3D.create(Vector3(feet.x, sill - 0.08, feet.z), Vector3(at.x, sill - 0.08, at.z) + direction * 0.05, collision_mask, exclude)
		var front_hit := space.intersect_ray(front)
		face = Vector3(front_hit.position.x, sill, front_hit.position.z) if not front_hit.is_empty() else Vector3(at.x, sill, at.z) - direction * 0.05
		break
	if not is_finite(sill):
		return _vault_fail("sem_peitoril")
	# Espessura: volta do outro lado em direção à parede, logo abaixo do peitoril.
	var back := PhysicsRayQueryParameters3D.create(face + direction * 0.9 + Vector3.DOWN * 0.12, face + Vector3.DOWN * 0.12, collision_mask, exclude)
	var back_hit := space.intersect_ray(back)
	var thickness := 0.0 if back_hit.is_empty() else face.distance_to(Vector3(back_hit.position.x, face.y, back_hit.position.z))
	if back_hit.is_empty() or thickness > 0.7:
		return _vault_fail("espessura")
	# O vão acima do peitoril precisa estar livre (cabeça e tronco passam).
	for height in [0.18, 0.75]:
		var pass_query := PhysicsRayQueryParameters3D.create(face + Vector3.UP * height - direction * 0.3, face + Vector3.UP * height + direction * (thickness + 0.6), collision_mask, exclude)
		if not space.intersect_ray(pass_query).is_empty():
			return _vault_fail("vao_bloqueado")
	var probe := face + direction * (thickness + 0.55)
	var land_query := PhysicsRayQueryParameters3D.create(Vector3(probe.x, sill + 0.4, probe.z), Vector3(probe.x, sill - 3.0, probe.z), collision_mask, exclude)
	var land_hit := space.intersect_ray(land_query)
	if land_hit.is_empty() or Vector3(land_hit.normal).y < 0.7:
		return _vault_fail("sem_chao")
	var target := Vector3(probe.x, float(land_hit.position.y) + 0.04, probe.z)
	if target.y > sill - 0.3:
		return _vault_fail("chao_alto")
	var local := Vector3(collision_shape.position.x, _capsule_bottom + _standing_height * 0.5 + 0.02, collision_shape.position.z)
	_standing_query.transform = Transform3D(global_basis, target) * Transform3D(Basis.IDENTITY, local)
	_standing_query.collision_mask = collision_mask
	if not space.intersect_shape(_standing_query, 1).is_empty():
		return _vault_fail("sem_espaco")
	return {"target": target, "apex": sill + 0.12}


func _try_begin_mantle(direction: Vector3) -> bool:
	var target := find_mantle_target(direction)
	_mantle_apex = target.y
	_mantle_duration = MANTLE_DURATION
	if not target.is_finite():
		var vault := find_window_vault(direction)
		if vault.is_empty():
			return false
		target = vault.target
		_mantle_apex = float(vault.apex)
		_mantle_duration = VAULT_DURATION
	_end_slide()
	_jump_preparing = false
	_ground_jump_active = false
	_mantle_from = global_position
	_mantle_to = target
	_mantle_left = _mantle_duration
	velocity = Vector3.ZERO
	play_action("land", _mantle_duration)
	mantled.emit(_mantle_apex - _mantle_from.y)
	return true


func is_mantling() -> bool:
	return _mantle_left > 0.0


func _physics_mantle(delta: float) -> void:
	_mantle_left = maxf(0.0, _mantle_left - delta)
	var t := 1.0 - _mantle_left / _mantle_duration
	# Sobe até o topo/peitoril, avança e (na janela) desce do outro lado.
	var rise_t := clampf(t / 0.5, 0.0, 1.0)
	var forward_t := clampf((t - 0.3) / 0.55, 0.0, 1.0)
	var drop_t := clampf((t - 0.78) / 0.22, 0.0, 1.0)
	var height := lerpf(_mantle_from.y, _mantle_apex, 1.0 - pow(1.0 - rise_t, 2.0))
	height = lerpf(height, _mantle_to.y, drop_t * drop_t)
	var flat := Vector2(_mantle_from.x, _mantle_from.z).lerp(Vector2(_mantle_to.x, _mantle_to.z), smoothstep(0.0, 1.0, forward_t))
	global_position = Vector3(flat.x, height, flat.y)
	velocity = Vector3.ZERO
	if _mantle_left <= 0.0:
		global_position = _mantle_to
		_has_been_grounded = true
	if mannequin.has_method("set_motion"):
		mannequin.set_motion(0.0, _mantle_left > 0.0, false, false)


func can_stand() -> bool:
	if not is_inside_tree() or _standing_query == null:
		return false
	var at := Vector3(collision_shape.position.x, _capsule_bottom + _standing_height * 0.5 + 0.02, collision_shape.position.z)
	_standing_query.transform = global_transform * Transform3D(Basis.IDENTITY, at)
	_standing_query.collision_mask = collision_mask
	return get_world_3d().direct_space_state.intersect_shape(_standing_query, 1).is_empty()


func _set_capsule_height(height: float) -> void:
	_capsule.height = maxf(height, _capsule.radius * 2.0)
	# A sola fica no mesmo lugar tanto ao baixar quanto ao levantar.
	collision_shape.position.y = _capsule_bottom + _capsule.height * 0.5


func _update_stance(delta: float) -> void:
	if _capsule == null:
		return
	# Um campo de texto não muda a postura; a cápsula continua respeitando tetos.
	var requested: bool = _crouching if controls.input_blocked else bool(controls.get("crouch_held"))
	requested = requested or is_sliding()
	if not requested and _capsule.height < _standing_height - 0.002 and not can_stand():
		requested = true
		if controls.has_method("set_crouching"):
			controls.set_crouching(true)
		if controls.has_method("set_sprinting"):
			controls.set_sprinting(false)
	var target: float = maxf(crouch_height, _capsule.radius * 2.0) if requested else _standing_height
	_set_capsule_height(move_toward(_capsule.height, target, maxf(delta, 0.0) * stance_response))
	_crouching = requested or _capsule.height < _standing_height - 0.02


func is_in_water() -> bool:
	return is_instance_valid(terrain) and terrain.is_water(global_position.x, global_position.z) \
			and global_position.y < terrain.get_water_level(global_position.x, global_position.z) + 0.13


func _update_slide_request(delta: float, accept_input: bool) -> void:
	_slide_wait = maxf(0.0, _slide_wait - delta)
	var requested := controls.crouch_held and accept_input
	if not bool(Settings.get_value("slide_enabled", true)):
		_end_slide()
	elif requested and not _crouch_request_last and _slide_wait <= 0.0 \
			and is_on_floor() and get_horizontal_speed() >= slide_min_speed \
			and not camera_rig.is_aiming() and not is_in_water() and not _action_blocked:
		_slide_left = slide_duration
		var direction := Vector3(velocity.x, 0, velocity.z).normalized()
		_slide_velocity = direction * clampf(get_horizontal_speed(), 5.8, 10.0)
		_set_capsule_height(crouch_height)
		stop_emote()
		cancel_autorun()
		mannequin.set_sliding(true)
	elif is_sliding() and (not requested or not accept_input or not is_on_floor()):
		_end_slide()
	_crouch_request_last = requested


func _end_slide() -> void:
	if _slide_left <= 0.0:
		return
	_slide_left = 0.0
	_slide_wait = slide_cooldown
	_slide_velocity = Vector3.ZERO
	if is_instance_valid(mannequin):
		mannequin.set_sliding(false)


func _slide_motion(delta: float, steering: Vector3) -> Vector3:
	_slide_left = maxf(0.001, _slide_left - delta)
	var speed := maxf(0.0, _slide_velocity.length() - slide_friction * delta)
	var direction := _slide_velocity.normalized()
	if steering.length_squared() > 0.01:
		# Controle suave: não permite inverter a velocidade instantaneamente.
		direction = direction.lerp(steering.normalized(), minf(delta * 1.7, 0.12)).normalized()
	var motion := direction * speed
	var normal := get_floor_normal()
	if normal.y > 0.2:
		var gravity_on_floor := Vector3.DOWN - normal * Vector3.DOWN.dot(normal)
		motion += gravity_on_floor * _gravity * delta * 0.70
	if motion.length() > 11.0:
		motion = motion.normalized() * 11.0
	_slide_velocity = motion
	return motion


func _physics_process(delta: float) -> void:
	if not is_instance_valid(controls) or not is_instance_valid(camera_rig):
		return
	_landing_prediction_left = maxf(0.0, _landing_prediction_left - delta)
	_flight_phase_left = maxf(0.0, _flight_phase_left - delta)
	if flight_phase == FlightPhase.JUMPING and _flight_phase_left <= 0.0:
		flight_phase = FlightPhase.FREEFALL
	elif flight_phase == FlightPhase.LANDING and _flight_phase_left <= 0.0:
		flight_phase = FlightPhase.GROUNDED
	if _awaiting_landing_ack:
		_landing_ack_retry -= delta
		if _landing_ack_retry <= 0.0:
			_landing_ack_retry = 0.2
			flight_action_requested.emit({"type":"land","position":[global_position.x,global_position.y,global_position.z]})
	if flight_state in ["ship", "fall", "glide"]:
		_mantle_left = 0.0
		_physics_flight(delta)
		return
	if _mantle_left > 0.0:
		_physics_mantle(delta)
		return
	var accept_input := not controls.input_blocked and not _action_blocked
	if controls.auto_run_enabled and not bool(Settings.get_value("auto_run_enabled", true)):
		controls.cancel_auto_run()
	if not accept_input:
		# Descarta o pedido pendente para não saltar quando o chat for fechado.
		_jump_buffer_left = 0.0
	_update_slide_request(delta, accept_input)
	_update_stance(delta)
	var stick: Vector2 = controls.move_vector if accept_input else Vector2.ZERO
	var from_touch: bool = stick.length_squared() > 0.0001
	var move_input: Vector2 = stick
	if accept_input and not from_touch:
		move_input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var automatic := accept_input and controls.auto_run_enabled
	if automatic:
		if move_input.y > 0.35:
			controls.cancel_auto_run()
			automatic = false
		else:
			move_input = Vector2(move_input.x, -maxf(0.55, absf(move_input.y)))
			if move_input.length_squared() < 0.5:
				move_input.y = -1.0
			move_input = move_input.normalized()
	var strength: float = minf(move_input.length(), 1.0)
	var moving: bool = strength > 0.001
	if moving:
		stop_emote()
	if moving and not _was_moving:
		_capture_heading()
	_was_moving = moving
	var assisted: bool = controls.one_hand_enabled and not automatic and not camera_rig.is_first_person() and not camera_rig.is_aiming()
	var yaw: float = _movement_yaw if assisted else camera_rig.get_movement_yaw()
	var desired: Vector3 = Vector3.ZERO
	var fast_requested: bool = accept_input and (bool(controls.get("sprint_held")) or Input.is_action_pressed("sprint"))
	_sprinting = fast_requested and moving and not _crouching and not camera_rig.is_aiming()
	if moving:
		var speed: float = analog_speed(strength)
		if not from_touch and not automatic:
			speed = walk_speed
		if _crouching:
			speed = crouch_speed * strength
		elif _sprinting:
			speed = fast_speed * strength
		if knife_speed and not _crouching:
			speed *= KnifeCombat.SPRINT_MULTIPLIER if _sprinting else KnifeCombat.RUN_MULTIPLIER
		if is_in_water():
			speed *= water_speed_multiplier
		var direction: Vector3 = Basis(Vector3.UP, yaw) * Vector3(move_input.x, 0.0, move_input.y).normalized()
		desired = direction * speed
		var target_angle: float = camera_rig.get_movement_yaw() if camera_rig.is_first_person() or camera_rig.is_aiming() else atan2(-direction.x, -direction.z)
		mannequin.rotation.y = lerp_angle(mannequin.rotation.y, target_angle, 1.0 - exp(-turn_response * delta))
	elif camera_rig.is_first_person() or camera_rig.is_aiming():
		mannequin.rotation.y = camera_rig.get_movement_yaw()
	var grounded: bool = is_on_floor()
	_rock_sliding = false
	if grounded and is_instance_valid(terrain) and terrain.has_method("is_rocky_surface") \
			and bool(terrain.call("is_rocky_surface", global_position.x, global_position.z)):
		var normal := get_floor_normal()
		if normal.y < 0.84 and normal.y > 0.20:
			var downhill := (Vector3.DOWN - normal * Vector3.DOWN.dot(normal)).normalized()
			var slide_speed := 2.6 + (0.84 - normal.y) * 8.0
			desired += downhill * slide_speed
			_rock_sliding = true
	var slide_expired := false
	if is_sliding():
		var remaining := _slide_left - delta
		desired = _slide_motion(delta, desired)
		slide_expired = remaining <= 0.0 or desired.length() < 1.6
		_sprinting = false
	floor_stop_on_slope = not _rock_sliding and not is_sliding()
	var horizontal: Vector2 = Vector2(velocity.x, velocity.z)
	var horizontal_rate: float = acceleration if moving or _rock_sliding else braking
	if _impulse_left > 0.0:
		_impulse_left = maxf(0.0, _impulse_left - delta)
		if not grounded or _impulse_left > 2.3: horizontal_rate = acceleration * 0.12
	horizontal = Vector2(desired.x, desired.z) if is_sliding() else horizontal.move_toward(Vector2(desired.x, desired.z), horizontal_rate * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.y
	_coyote_left = maxf(coyote_time, 0.001) if grounded else maxf(_coyote_left - delta, 0.0)
	if accept_input and Input.is_action_just_pressed("jump"):
		request_jump()
	var jump_allowed: bool = _jump_buffer_left > 0.0 and _coyote_left > 0.0 and not _jump_preparing
	if jump_allowed and _crouching:
		if can_stand():
			if controls.has_method("set_crouching"):
				controls.set_crouching(false)
			_set_capsule_height(_standing_height)
			_crouching = false
		else:
			jump_allowed = false
			_jump_buffer_left = 0.0
	if jump_allowed and grounded and not _crouching and _try_begin_mantle(Vector3(desired.x, 0.0, desired.z)):
		jump_allowed = false
		_jump_buffer_left = 0.0
		_coyote_left = 0.0
	if jump_allowed:
		_end_slide()
		_jump_preparing = true
		_jump_prepare_left = JUMP_PREPARATION if grounded else 0.0
		_jump_buffer_left = 0.0
		_coyote_left = 0.0
		if mannequin.has_method("prepare_ground_jump"):
			mannequin.call("prepare_ground_jump", maxf(_jump_prepare_left, 0.001))
	var launch_now := false
	if _jump_preparing:
		if not accept_input:
			_jump_preparing = false
			_jump_prepare_left = 0.0
		else:
			_jump_prepare_left = maxf(0.0, _jump_prepare_left - delta)
			launch_now = _jump_prepare_left <= 0.0
	if launch_now:
		_jump_preparing = false
		_ground_jump_active = true
		velocity.y = jump_velocity
		_jump_buffer_left = 0.0
		_coyote_left = 0.0
		jumped.emit()
	else:
		if grounded: _ground_jump_active = false
		velocity.y = -0.1 if grounded and not _impulse_left > 2.3 else velocity.y
	# A grounded jump has its own ballistic arc; skydiving/gliding keep their
	# independent 10 m/s² authority integrator. Sweep the midpoint velocity so
	# the launch/apex height does not depend on the physics tick rate.
	var jump_next_y := velocity.y
	if _ground_jump_active:
		jump_next_y = velocity.y - ground_jump_gravity * delta
		velocity.y = (velocity.y + jump_next_y) * 0.5
	elif not grounded:
		velocity.y -= _gravity * delta
	_jump_buffer_left = maxf(_jump_buffer_left - delta, 0.0)
	var falling_speed: float = maxf(-velocity.y, 0.0)
	move_and_slide()
	if _ground_jump_active and not is_on_floor() and not is_on_ceiling(): velocity.y = jump_next_y
	if is_sliding():
		_slide_velocity = Vector3(velocity.x, 0, velocity.z)
		if slide_expired or not is_on_floor() or get_horizontal_speed() < 1.2:
			_end_slide()
	if is_on_floor():
		if not grounded and _has_been_grounded and falling_speed > 1.0:
			landed.emit(falling_speed)
			play_action("land", 0.16)
		_has_been_grounded = true
	if _emote_id.is_empty():
		if mannequin.has_method("set_ground_motion"):
			var support := terrain.get_height(global_position.x,global_position.z) if is_instance_valid(terrain) else global_position.y
			mannequin.call("set_ground_motion",is_on_floor(),velocity.y,maxf(0.0,global_position.y-support))
		if mannequin.has_method("set_motion_direction"):
			mannequin.call("set_motion_direction", mannequin.global_basis.orthonormalized().inverse() * Vector3(horizontal.x, 0, horizontal.y))
		mannequin.set_motion(horizontal.length(), not is_on_floor(), _crouching, _sprinting)
	_update_contact_shadow()


func set_flight_state(state: String, at: Vector3 = Vector3.INF, motion: Vector3 = Vector3.ZERO, jump_allowed := false) -> void:
	if state not in ["ship","fall","glide","ground","eliminated"]: return
	var previous := flight_state
	# A safety deployment already predicted near the ground must not be closed
	# by an older fall packet while its acknowledgement is travelling.
	if previous == "glide" and state == "fall" and _glider_request_pending: state = "glide"
	# A late airborne packet must not lift feet that have already collided with
	# the floor while the authority acknowledges the predicted landing.
	if previous == "ground" and state in ["fall", "glide"] and (_landing_prediction_left > 0.0 or _awaiting_landing_ack):
		return
	# The authority runs at 10 Hz and can touch a support one frame before this
	# CharacterBody. Keep collision ownership here until our own swept move lands;
	# switching to ground in mid-air used to close the canopy and change gravity.
	if state == "ground" and previous in ["fall", "glide"] and not is_on_floor() and at.is_finite():
		_flight_authority_landed = true
		_flight_position = at
		_flight_correction = (at - global_position).limit_length(24.0)
		_landing_prediction_left = maxf(_landing_prediction_left, 0.6)
		return
	if state in ["ground", "eliminated", "ship"]:
		_awaiting_landing_ack = false
	flight_state = state
	if state != "ground":
		_jump_preparing = false
		_jump_prepare_left = 0.0
	if previous != state:
		match state:
			"ship": flight_phase = FlightPhase.IN_SHIP
			"fall":
				flight_phase = FlightPhase.JUMPING if previous == "ship" else FlightPhase.FREEFALL
				_flight_phase_left = 0.25 if previous == "ship" else 0.0
			"glide": flight_phase = FlightPhase.GLIDING
			"ground":
				flight_phase = FlightPhase.LANDING if previous in ["fall", "glide"] else FlightPhase.GROUNDED
				_flight_phase_left = 0.35 if flight_phase == FlightPhase.LANDING else 0.0
			"eliminated": flight_phase = FlightPhase.ELIMINATED
	flight_jump_allowed = jump_allowed
	_flight_position = at
	_flight_velocity = motion
	if not _flight_velocity.is_finite(): _flight_velocity = Vector3.ZERO
	if is_instance_valid(controls): controls.set_flight_state(state,jump_allowed)
	if state in ["ship","fall","glide"]:
		stop_emote()
		cancel_autorun()
		_end_slide()
		if state == "ship": _flight_authority_landed = false
		if not _flight_view_saved and is_instance_valid(camera_rig):
			_flight_was_first_person = camera_rig.is_first_person()
			_flight_view_saved = true
		if is_instance_valid(camera_rig): camera_rig.set_first_person(false)
		if at.is_finite() and previous not in ["ship", "fall", "glide"]:
			global_position = at
			reset_physics_interpolation()
			_flight_correction = Vector3.ZERO
		elif at.is_finite() and state != "ship":
			# Reconcile inside the physics step; snapshots never move the camera's
			# target in the middle of a rendered frame.
			_flight_correction = (at - global_position).limit_length(24.0)
		if previous != state:
			if previous not in ["fall", "glide"]: velocity = _flight_velocity
			_glider_request_pending = false
			mannequin.set_air_pose(state)
		if state == "ship":
			_cancel_flight_lifecycle()
			mannequin.hide()
		else:
			mannequin.show()
		contact_shadow.hide()
	elif previous in ["ship","fall","glide"]:
		mannequin.set_air_pose("")
		_glider_request_pending = false
		if state == "ground":
			# A confirmação da autoridade não reposiciona o corpo após a colisão.
			# Pacotes anteriores ao pouso podem estar alguns metros atrasados.
			_landing_prediction_left = maxf(_landing_prediction_left,0.6)
			velocity = Vector3.ZERO
			play_action("land",0.35)
			flight_landed.emit()
		contact_shadow.visible = state != "eliminated"
		mannequin.visible = state != "eliminated"
		_flight_correction = Vector3.ZERO
		_flight_authority_landed = false
		_flight_transport = null
		_flight_view_saved = false
		# Landing intentionally keeps the combat view in third person.
		if is_instance_valid(camera_rig): camera_rig.set_first_person(false)
	elif state == "eliminated":
		mannequin.hide()
		contact_shadow.hide()


func set_transport_target(target: Node3D) -> void:
	_flight_transport = target


func is_flight_landing_settling() -> bool:
	return _landing_prediction_left > 0.0 or _awaiting_landing_ack


func get_flight_phase_name() -> String:
	return FlightPhase.keys()[flight_phase]


func _cancel_flight_lifecycle() -> void:
	_lifecycle_left = 0.0
	_lifecycle_kind = ""
	mannequin.scale = Vector3.ONE
	mannequin.position = _avatar_rest_position
	set_process(false)


func get_flight_steering() -> Vector2:
	if not is_instance_valid(controls) or controls.input_blocked: return Vector2.ZERO
	var stick := controls.move_vector
	if stick.length_squared() < 0.001: stick = Input.get_vector("move_left","move_right","move_forward","move_back")
	var world_direction := Basis(Vector3.UP,camera_rig.get_movement_yaw()) * Vector3(stick.x,0,stick.y)
	return Vector2(world_direction.x,world_direction.z).limit_length()


func _physics_flight(delta: float) -> void:
	if flight_state == "ship":
		velocity = Vector3.ZERO
		# FlightPresentation owns the only transport trajectory. No second
		# extrapolator competes with it or with the camera.
		if is_instance_valid(_flight_transport): global_position = _flight_transport.global_position
		elif _flight_position.is_finite(): global_position = _flight_position
		mannequin.hide()
		contact_shadow.hide()
		if not controls.input_blocked and Input.is_action_just_pressed("jump"): request_jump()
		return
	# Correction participates in the collision sweep; no mid-frame position writes.
	var correction := _flight_correction * (1.0-exp(-delta*4.0))
	correction.y = clampf(correction.y,-delta*2.0,delta*2.0)
	var flat_correction := Vector2(correction.x,correction.z).limit_length(delta*4.0)
	correction.x = flat_correction.x
	correction.z = flat_correction.y
	var steering := get_flight_steering()
	if _flight_authority_landed:
		# A confirmed support ends steering, while gravity still completes the
		# physical descent. No snapshot can directly place the body on that support.
		steering = Vector2.ZERO
	var prior_velocity := velocity
	velocity = FlightMotion.advance(velocity,steering,flight_state == "glide",delta,flight_config)
	if steering.length_squared() > 0.001:
		mannequin.rotation.y = lerp_angle(mannequin.rotation.y,atan2(-steering.x,-steering.y),1.0-exp(-delta*7.0))
	var ground := terrain.get_height(global_position.x,global_position.z) if is_instance_valid(terrain) else 0.0
	_flight_ground_height = ground
	if flight_state == "fall" and global_position.y-ground <= float(flight_config.auto_glide_height) and not _glider_request_pending:
		_glider_request_pending = true
		flight_action_requested.emit({"type":"glider","enabled":true,"automatic":true})
		# Abre a pose prevista sem aguardar a rede, mantendo a frenagem contínua.
		flight_state = "glide"
		flight_phase = FlightPhase.GLIDING
	var simulated_velocity := velocity
	velocity = (prior_velocity + simulated_velocity) * 0.5 + correction/maxf(delta,0.001)
	move_and_slide()
	_flight_correction -= correction
	# O integrador conserva a velocidade real, sem reaplicar a correção no tick seguinte.
	if not is_on_floor():
		velocity.y = simulated_velocity.y
	if not is_on_wall():
		velocity.x = simulated_velocity.x
		velocity.z = simulated_velocity.z
	mannequin.set_air_pose(flight_state)
	if is_on_floor() and velocity.y <= 0.0:
		set_flight_state("ground",global_position)
		_awaiting_landing_ack = true
		_landing_ack_retry = 0.2
		_landing_prediction_left = 0.6
		flight_action_requested.emit({"type":"land","position":[global_position.x,global_position.y,global_position.z]})
	elif not controls.input_blocked and Input.is_action_just_pressed("jump"):
		request_jump()


func _update_contact_shadow() -> void:
	if global_position.distance_squared_to(_last_shadow_position) < 0.000001:
		return
	_last_shadow_position = global_position
	var ground_y: float = 0.0
	var ground_normal := Vector3.UP
	if is_instance_valid(terrain):
		ground_y = terrain.get_height(global_position.x, global_position.z)
		ground_normal = terrain.get_normal(global_position.x, global_position.z)
	var ground_position := Vector3(global_position.x, ground_y, global_position.z)
	var tangent: Vector3 = Vector3.FORWARD.cross(ground_normal).normalized()
	var shadow_basis := Basis(tangent, ground_normal, tangent.cross(ground_normal).normalized())
	var height: float = maxf(global_position.y - ground_y, 0.0)
	contact_shadow.transparency = minf(height * 0.3, 0.7)
	var shadow_size: float = 1.0 - minf(height * 0.18, 0.4)
	contact_shadow.global_transform = Transform3D(shadow_basis.scaled(Vector3(shadow_size, 1.0, shadow_size)), ground_position + ground_normal * 0.006)


func stop() -> void:
	_jump_preparing = false
	_jump_prepare_left = 0.0
	stop_emote()
	cancel_autorun()
	_end_slide()
	velocity = Vector3.ZERO
	_was_moving = false
	_jump_buffer_left = 0.0
	_coyote_left = 0.0
	_has_been_grounded = false
	_sprinting = false
	if is_instance_valid(mannequin):
		mannequin.set_motion(0.0, false, _crouching, false)
