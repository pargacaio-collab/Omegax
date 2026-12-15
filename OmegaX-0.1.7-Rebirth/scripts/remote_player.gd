class_name RemotePlayer
extends Node3D
## Representação interpolada de outro jogador. Não lê controles nem cria câmera.
## Somente OnlineWorld/Session fornece estado, dano, morte e respawn.

const HIT_LAYER := 4
const FOLLOW_SPEED := 16.0
const TELEPORT_DISTANCE_SQUARED := 64.0
const ConsumableModels = preload("res://scripts/item_models_011.gd")
const HealLoop = preload("res://scripts/heal_loop_022.gd")
var _use_item: Node3D
var _use_item_id := ""
var _use_visual_queued := false

var peer_id: int = 0:
	set(value):
		peer_id = value
		if is_instance_valid(_hit_body):
			_hit_body.set_meta("peer_id", value)

var health: int = 100
var alive: bool = false
var generation: int = -1
var weapon_id: String = "rifle"
var aim_pitch: float = 0.0
var aiming: bool = false

@onready var mannequin: WhiteMannequin = $Mannequin
@onready var gun: SimpleGun = $Mannequin/Gun
@onready var _hit_body: StaticBody3D = $HitBody
@onready var _shadow: MeshInstance3D = $ContactShadow
@onready var _hit_shape: CollisionShape3D = $HitBody/CollisionShape3D

var _terrain: CartoonTerrain
var _target_position := Vector3.ZERO
var _target_yaw: float = 0.0
var _target_pitch: float = 0.0
var _motion: int = 0
var _has_snapshot: bool = false
var _downed := false
var _emote_revision := -1
var _active_emote := ""
var _skin_id := ""
var _life_tween: Tween
var _life_active := false
var _last_shadow_position := Vector3(INF, INF, INF)
var _action_until := 0.0
var _action_id := ""
var _flight_state := "ground"
var _flight_armed := true
var _flight_glider: Node3D
var _glider_color := "violet"
var _flight_velocity := Vector3.ZERO
var _snapshot_age := 0.0
var _flight_snapshot_owner := false
var _flight_deployment := 0.0
var _flight_bank := 0.0
var _presentation_visible := true
var _glider_visual_dirty := true
## 0.1.7: buffer de interpolação por relógio do servidor. A posição lógica
## (amostras) fica separada da apresentação (global_position suavizada).
const POSE_BUFFER_SIZE := 24
const MAX_EXTRAPOLATION := 0.25
const POSE_SNAP_DISTANCE := 20.0
var _pose_buffer: Array = []
var _pose_driven := false


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# O hitbox é exclusivo por avatar: agachar não altera as cápsulas dos amigos.
	_hit_shape.shape = _hit_shape.shape.duplicate()
	gun.audio_enabled = false
	gun.set_weapon(weapon_id)
	gun.set_aim_pitch(aim_pitch)
	gun.set_aiming(aiming)
	_hit_body.set_meta("peer_id", peer_id)
	_shadow.top_level = true
	_apply_life_state()
	_apply_motion()
	_update_shadow()
	set_process(_has_snapshot and alive)


func set_terrain(terrain: CartoonTerrain) -> void:
	_terrain = terrain
	_last_shadow_position = Vector3(INF, INF, INF)
	if is_node_ready():
		_update_shadow()


func set_snapshot(at: Vector3, yaw: float, motion: int, new_health: int,
		is_alive: bool, new_generation: int) -> void:
	# Não propagar NaN/INF para transformações, interpolação ou física.
	if not at.is_finite() or not is_finite(yaw):
		return
	var teleport_limit := 2500.0 if _flight_airborne() else TELEPORT_DISTANCE_SQUARED
	var generation_changed := new_generation != generation
	if generation_changed:
		_pose_buffer.clear()
	var pose_owned := _pose_driven and not generation_changed and _has_snapshot and not _flight_snapshot_owner
	var snap := not _has_snapshot or generation_changed \
			or (not pose_owned and not _flight_snapshot_owner and global_position.distance_squared_to(at) > teleport_limit)
	if not pose_owned:
		_target_position = at
		_snapshot_age = 0.0
		_target_yaw = wrapf(yaw, -PI, PI)
		_motion = clampi(motion, 0, 7)
	health = clampi(new_health, 0, 100)
	var was_alive := alive
	var previous_generation := generation
	alive = is_alive
	generation = new_generation
	_has_snapshot = true
	if snap:
		global_position = at
		rotation.y = _target_yaw
	if is_node_ready():
		if alive and (not was_alive or previous_generation != new_generation): _play_lifecycle("spawn")
		elif was_alive and not alive and not _downed: _play_lifecycle("death")
		_hit_body.set_meta("peer_id", peer_id)
		_apply_life_state()
		_apply_motion()
		_update_shadow()
		set_process(alive)


func set_equipment(id: String, pitch: float = 0.0, is_aiming: bool = false) -> void:
	if not id in SimpleGun.WEAPON_IDS or not is_finite(pitch):
		return
	weapon_id = id
	_target_pitch = clampf(pitch, -1.2, 1.2)
	if not _has_snapshot:
		aim_pitch = _target_pitch
	aiming = is_aiming and id != "melee"
	if is_node_ready():
		gun.set_weapon(weapon_id)
		if _presentation_visible: gun.set_aim_pitch(aim_pitch)
		gun.set_aiming(aiming)
		set_process(alive)


func play_melee(seek: float = 0.0, variant: int = -1) -> void:
	if alive and is_node_ready():
		gun.play_melee(false, seek, variant)


func play_shot() -> void:
	if alive and is_node_ready():
		gun.flash_shot(false)


func _process(delta: float) -> void:
	if not _action_id.is_empty() and Time.get_ticks_msec() * 0.001 >= _action_until:
		stop_action()
	_update_consumable_visual()
	delta = clampf(delta, 0.0, 0.1)
	var prior_age := _snapshot_age
	_snapshot_age = minf(_snapshot_age + delta, 0.2)
	var blend := 1.0 - exp(-FOLLOW_SPEED * delta)
	var predicted := _target_position
	if _flight_state in ["fall", "glide"]:
		predicted += _flight_velocity * _snapshot_age
		# Feed-forward makes motion continuous between packets. Reconciliation is
		# speed-limited even after packet loss; it never snaps a falling actor.
		# When a packet gap exceeds the bounded prediction horizon, stop feeding
		# velocity forward. Previously it continued forever below the last packet,
		# faster than the correction could recover: avatars fell through houses.
		var prediction_step := maxf(0.0,_snapshot_age-prior_age)
		var next := global_position+_flight_velocity*prediction_step
		global_position = next+(predicted-next).limit_length(delta*8.0)
	elif _pose_driven and not _flight_snapshot_owner and not _pose_buffer.is_empty():
		_sample_pose_buffer()
		# A amostra interpolada já é suave; o filtro curto só absorve a troca
		# de segmento sem atrasar a resposta visível.
		if global_position.distance_to(_target_position) > POSE_SNAP_DISTANCE:
			global_position = _target_position
		else:
			global_position = global_position.lerp(_target_position, 1.0 - exp(-30.0 * delta))
	else:
		var displacement := (predicted-global_position)*blend
		if _flight_snapshot_owner: displacement=displacement.limit_length(delta*18.0)
		global_position += displacement
	rotation.y = lerp_angle(rotation.y, _target_yaw, 1.0 - exp(-24.0 * delta) if _pose_driven else blend)
	_update_flight_glider(delta)
	aim_pitch = lerpf(aim_pitch, _target_pitch, blend)
	# Interpolation and hitboxes remain authoritative while a replica is culled.
	# Hidden meshes need neither weapon IK nor repeated terrain normal samples.
	if _presentation_visible:
		gun.set_aim_pitch(aim_pitch)
		_update_shadow()
	if global_position.distance_squared_to(_target_position) < 0.000001 \
			and absf(angle_difference(rotation.y, _target_yaw)) < 0.0001 \
			and absf(aim_pitch - _target_pitch) < 0.0001:
		global_position = _target_position
		rotation.y = _target_yaw
		aim_pitch = _target_pitch
		if _presentation_visible: gun.set_aim_pitch(aim_pitch)
		set_process(not _action_id.is_empty() or _flight_state in ["fall", "glide"] or _flight_deployment > 0.001 or (_pose_driven and alive))


func _apply_life_state() -> void:
	if not alive: _clear_consumable_visual()
	if not alive and is_instance_valid(_flight_glider):
		_flight_deployment = 0.0
		_flight_glider.hide()
	mannequin.visible = _flight_state != "ship" and (alive or _downed or _life_active)
	mannequin.rotation.z = -1.15 if _downed else 0.0
	mannequin.process_mode = Node.PROCESS_MODE_INHERIT if _presentation_visible and (alive or _downed or _life_active) else Node.PROCESS_MODE_DISABLED
	gun.set_enabled(alive and _active_emote.is_empty() and _action_id.is_empty() and not _flight_airborne() and _flight_armed)
	if not alive:
		gun.reset_locomotion()
	_hit_body.collision_layer = HIT_LAYER if alive and _flight_state != "ship" else 0
	_shadow.visible = alive and not _flight_airborne()


func _apply_motion() -> void:
	var speed := 0.0
	match _motion:
		1: speed = 2.2
		2, 3: speed = 5.2
		4: speed = 7.8
		5: speed = 1.35
		7: speed = 7.5
	var crouching := _motion in [5, 6, 7]
	var sprinting := _motion == 4
	# Novos argumentos são opcionais no manequim; chamadas antigas continuam válidas.
	# Reconciliation displacement is not travel intent. Preserve the motion
	# enum's cadence until the network supplies an explicit local direction.
	mannequin.set_motion(speed, _motion == 3, crouching, sprinting)
	if mannequin.has_method("set_sliding"):
		mannequin.set_sliding(_motion == 7)
	gun.set_locomotion(speed if alive else 0.0, sprinting, crouching, _motion != 3)
	var capsule := _hit_shape.shape as CapsuleShape3D
	var desired_height := 1.15 if crouching else 1.8
	if capsule != null and not is_equal_approx(capsule.height, desired_height):
		capsule.height = desired_height
		_hit_shape.position.y = desired_height * 0.5


func _update_shadow() -> void:
	if not _presentation_visible or not alive or _flight_airborne():
		return
	if global_position.is_equal_approx(_last_shadow_position):
		return
	_last_shadow_position = global_position
	var ground_y := 0.0
	var ground_normal := Vector3.UP
	if is_instance_valid(_terrain):
		ground_y = _terrain.get_height(global_position.x, global_position.z)
		ground_normal = _terrain.get_normal(global_position.x, global_position.z)
	var tangent := Vector3.FORWARD.cross(ground_normal).normalized()
	var shadow_basis := Basis(tangent, ground_normal, tangent.cross(ground_normal).normalized())
	var height := maxf(global_position.y - ground_y, 0.0)
	_shadow.transparency = minf(height * 0.3, 0.7)
	var size := 1.0 - minf(height * 0.18, 0.4)
	var at := Vector3(global_position.x, ground_y, global_position.z)
	_shadow.global_transform = Transform3D(shadow_basis.scaled(Vector3(size, 1.0, size)),
			at + ground_normal * 0.006)


func set_life_metadata(downed: bool) -> void:
	_downed = downed


func set_cosmetics(profile: Dictionary) -> void:
	if not is_node_ready() or profile.is_empty():
		return
	_glider_color = preload("res://scripts/glider_palette_015.gd").canonical(str(profile.get("glider_color", "violet")))
	if is_instance_valid(_flight_glider): preload("res://scripts/glider_palette_015.gd").apply(_flight_glider, _glider_color)
	var skin := str(profile.get("skin", "mr_shadow"))
	if skin != _skin_id and mannequin.has_method("set_skin"):
		_skin_id = skin
		mannequin.call("set_skin", skin)
	gun.set_cosmetics(str(profile.get("wrap", "classic")), str(profile.get("melee", "classic")))
	var revision := int(profile.get("emote_revision", 0))
	if revision != _emote_revision:
		_emote_revision = revision
		_active_emote = str(profile.get("active_emote", ""))
		if _active_emote.is_empty():
			if mannequin.has_method("stop_emote"): mannequin.call("stop_emote")
		elif alive and mannequin.has_method("play_emote"):
			mannequin.call("play_emote", _active_emote)
		gun.set_enabled(alive and _active_emote.is_empty() and _action_id.is_empty() and not _flight_airborne() and _flight_armed)


func play_action(action: String, duration: float) -> void:
	if not alive: return
	action = "medkit" if action == "heal" else ("big_shield" if duration >= 4.5 else "mini_shield") if action == "drink" else action
	_action_id = action
	_action_until = Time.get_ticks_msec() * 0.001 + maxf(0.0, duration)
	gun.set_enabled(false)
	if action in ["mini_shield", "big_shield", "large_shield", "medkit"]:
		var item := "big_shield" if action == "large_shield" else action
		if item != _use_item_id:
			_clear_consumable_visual()
			_use_item = ConsumableModels.create_item(item)
			add_child(_use_item)
			_use_item_id = item
			# 0.2.2: quem está perto ouve o escudo/kit sendo usado.
			HealLoop.attach_remote(_use_item, item)
	else:
		_clear_consumable_visual()
	if mannequin.has_method("play_action"): mannequin.play_action(action, duration)
	_update_consumable_visual()
	set_process(true)


func stop_action() -> void:
	_action_id = ""
	_action_until = 0.0
	_clear_consumable_visual()
	if mannequin.has_method("play_action"): mannequin.play_action("", 0.0)
	gun.set_enabled(alive and _active_emote.is_empty() and not _flight_airborne() and _flight_armed)


func _clear_consumable_visual() -> void:
	if is_instance_valid(_use_item):
		HealLoop.stop(_use_item)
		_use_item.hide()
		_use_item.queue_free()
	_use_item = null
	_use_item_id = ""


func _update_consumable_visual() -> void:
	if not is_instance_valid(_use_item): return
	if not alive or _flight_airborne():
		_clear_consumable_visual()
		return
	var duration := float(ConsumableModels.Catalog.get_item(_use_item_id).get("duration", 1.0))
	var phase := clampf(1.0 - (_action_until - Time.get_ticks_msec() * 0.001) / duration, 0.0, 1.0)
	mannequin.set_consumable_visual_progress(_use_item_id, phase)
	_use_item.visible = _presentation_visible
	if not _presentation_visible or _use_visual_queued: return
	# Remote interpolation runs before the avatar compositor. Position the
	# shared prop afterwards, using this frame's final, exclusive hand pose.
	_use_visual_queued = true
	_position_consumable_visual.call_deferred()


func _position_consumable_visual() -> void:
	_use_visual_queued = false
	if not is_instance_valid(_use_item) or not is_inside_tree(): return
	_use_item.global_transform = mannequin.get_action_item_transform(_use_item_id)
	ConsumableModels.set_held_item_closed(_use_item, _use_item_id)


func _play_lifecycle(kind: String) -> void:
	if _flight_state == "ship":
		_cancel_transport_lifecycle()
		return
	if is_instance_valid(_life_tween): _life_tween.kill()
	_life_active = true
	if mannequin.has_method("play_action"):
		mannequin.play_action("" if kind == "spawn" else "death", 0.65 if kind == "spawn" else 0.85)
	mannequin.scale = Vector3.ONE * (0.05 if kind == "spawn" else 1.0)
	mannequin.position.y = 0.25 if kind == "spawn" else 0.0
	_life_tween = create_tween().set_parallel(true)
	_life_tween.tween_property(mannequin, "scale", Vector3.ONE if kind == "spawn" else Vector3.ONE * 0.04, 0.65 if kind == "spawn" else 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_life_tween.tween_property(mannequin, "position:y", 0.0 if kind == "spawn" else 0.65, 0.65 if kind == "spawn" else 0.85)
	_life_tween.chain().tween_callback(func():
		_life_active = false
		mannequin.scale = Vector3.ONE
		mannequin.position.y = 0.0
		_apply_life_state())


func _flight_airborne() -> bool:
	return _flight_state in ["ship", "fall", "glide"]


func set_flight_state(state: String, armed := true) -> void:
	if state not in ["ship", "fall", "glide", "ground", "eliminated"]: return
	_flight_state = state
	if state in ["ship", "eliminated"]: _flight_deployment = 0.0
	if state in ["ship","fall","glide"]: _flight_snapshot_owner = true
	_flight_armed = armed
	if not is_node_ready(): return
	if state == "ship": _cancel_transport_lifecycle()
	visible = _presentation_visible and state != "ship"
	mannequin.set_air_pose(state)
	if state == "glide" and not is_instance_valid(_flight_glider):
		_flight_glider = preload("res://scripts/flight_models_012.gd").glider(_glider_color)
		mannequin.add_child(_flight_glider)
		_flight_glider.position.y = 2.3
	if is_instance_valid(_flight_glider): _flight_glider.visible = alive and (state == "glide" or _flight_deployment > 0.001)
	gun.set_enabled(alive and _active_emote.is_empty() and _action_id.is_empty() and not _flight_airborne() and armed)
	_shadow.visible = alive and not _flight_airborne()
	_apply_life_state()
	if alive and (state in ["fall", "glide"] or _flight_deployment > 0.001): set_process(true)


func set_presentation_visible(in_view: bool) -> void:
	# Snapshot/life updates must preserve the visibility budget. Hidden actors
	# retain their motion and hitboxes, but never restart skeletal presentation.
	if _presentation_visible == in_view: return
	_presentation_visible = in_view
	_glider_visual_dirty = true
	visible = in_view and _flight_state != "ship"
	if is_node_ready():
		_apply_life_state()
		if in_view:
			gun.set_aim_pitch(aim_pitch)
			_last_shadow_position = Vector3(INF, INF, INF)
			_update_shadow()


func _update_flight_glider(delta: float) -> void:
	if not is_instance_valid(_flight_glider): return
	var deployed := alive and _flight_state == "glide"
	_flight_deployment = move_toward(_flight_deployment, 1.0 if deployed else 0.0, delta / (0.45 if deployed else 0.22))
	var turning := clampf(angle_difference(rotation.y, _target_yaw) * 2.0, -1.0, 1.0)
	_flight_bank = lerpf(_flight_bank, turning, 1.0 - exp(-delta * 6.0))
	_flight_glider.visible = deployed or _flight_deployment > 0.001
	if not _presentation_visible or not _flight_glider.visible:
		_glider_visual_dirty = true
		return
	preload("res://scripts/flight_models_012.gd").animate_glider(_flight_glider, _flight_deployment, _flight_bank, delta, _glider_visual_dirty)
	_glider_visual_dirty = false


func has_flight_snapshot_owner() -> bool:
	return _flight_snapshot_owner


func set_flight_motion(motion: Vector3) -> void:
	_flight_velocity = motion if motion.is_finite() else Vector3.ZERO


func _cancel_transport_lifecycle() -> void:
	if is_instance_valid(_life_tween): _life_tween.kill()
	_life_active = false
	mannequin.scale = Vector3.ONE
	mannequin.position.y = 0.0
	mannequin.hide()
	_shadow.hide()
	gun.set_enabled(false)


# --- 0.1.7 Rebirth: interpolação por buffer ---

func push_pose(pose: Dictionary) -> void:
	var at: Vector3 = pose.get("position", Vector3.INF)
	var server_time := float(pose.get("server_time", NAN))
	if not at.is_finite() or not is_finite(server_time):
		return
	if generation >= 0 and int(pose.get("generation", -1)) != generation & 0xFFFF:
		return # A troca de geração (respawn) chega pelo estado confiável.
	if not _pose_buffer.is_empty() and server_time <= float(_pose_buffer.back().t):
		return # Pacote atrasado/duplicado: descartado.
	_pose_buffer.append({"t": server_time, "p": at, "yaw": float(pose.get("yaw", 0.0)), "pitch": float(pose.get("pitch", 0.0))})
	while _pose_buffer.size() > POSE_BUFFER_SIZE:
		_pose_buffer.pop_front()
	_pose_driven = true
	var motion := clampi(int(pose.get("motion", 0)), 0, 7)
	if motion != _motion:
		_motion = motion
		if is_node_ready(): _apply_motion()
	aiming = bool(pose.get("aiming", aiming)) and weapon_id != "melee"
	if _has_snapshot and alive and is_node_ready():
		set_process(true)


func _sample_pose_buffer() -> void:
	# Busca pela árvore: o script também compila fora do jogo (testes/ferramentas).
	var session := get_node_or_null("/root/Session")
	if session == null or not session.has_method("estimated_server_time"):
		var last: Dictionary = _pose_buffer[_pose_buffer.size() - 1]
		_set_pose_target(last.p, last.yaw, last.pitch)
		return
	var render_time: float = float(session.estimated_server_time()) - float(session.interpolation_delay())
	var first: Dictionary = _pose_buffer[0]
	if render_time <= float(first.t):
		_set_pose_target(first.p, first.yaw, first.pitch)
		return
	for index in range(_pose_buffer.size() - 1):
		var a: Dictionary = _pose_buffer[index]
		var b: Dictionary = _pose_buffer[index + 1]
		if render_time <= float(b.t):
			var span := maxf(float(b.t) - float(a.t), 0.001)
			var weight := clampf((render_time - float(a.t)) / span, 0.0, 1.0)
			_set_pose_target(a.p.lerp(b.p, weight), lerp_angle(float(a.yaw), float(b.yaw), weight), lerpf(float(a.pitch), float(b.pitch), weight))
			# Amostras já consumidas saem do buffer (mantém uma para trás).
			while index > 0:
				_pose_buffer.pop_front()
				index -= 1
			return
	# Sem amostra futura (perda/atraso): extrapolação limitada pela velocidade
	# dos dois últimos estados; depois de MAX_EXTRAPOLATION o avatar para.
	var last: Dictionary = _pose_buffer.back()
	var extrapolated: Vector3 = last.p
	if _pose_buffer.size() >= 2:
		var previous: Dictionary = _pose_buffer[_pose_buffer.size() - 2]
		var span := maxf(float(last.t) - float(previous.t), 0.001)
		var velocity: Vector3 = (last.p - previous.p) / span
		if velocity.length() < 14.0:
			extrapolated += velocity * minf(render_time - float(last.t), MAX_EXTRAPOLATION)
	_set_pose_target(extrapolated, last.yaw, last.pitch)


func _set_pose_target(at: Vector3, yaw: float, pitch: float) -> void:
	_target_position = at
	_target_yaw = wrapf(yaw, -PI, PI)
	_target_pitch = clampf(pitch, -1.2, 1.2)
	_snapshot_age = 0.0


func get_pose_buffer_size() -> int:
	return _pose_buffer.size()
