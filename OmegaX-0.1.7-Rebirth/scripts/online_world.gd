class_name OnlineWorld
extends Node3D
## Predição só para o personagem local; vida/tiros/respawn vêm do servidor.

signal match_stats_changed(data: Dictionary)
signal lifecycle_changed(data: Dictionary)

signal local_attack(weapon_id: String, origin: Vector3, direction: Vector3, sequence: int, max_distance: float, melee: bool)

const KnifeMotion = preload("res://scripts/knife_motion_016.gd")
const KnifeCombat = preload("res://scripts/knife_combat_021.gd")
const RemoteScene = preload("res://scenes/remote_player.tscn")
const GunScript = preload("res://scripts/simple_gun.gd")
const EffectsScript = preload("res://scripts/weapon_effects.gd")
var _player: FlatPlayer
var _camera: OrbitCamera
var _controls: MobileControls
var _terrain: CartoonTerrain
var _hud: GameHUD
var _gun: SimpleGun
var _view_gun: SimpleGun
var _remotes: Dictionary = {}
var _send_clock := 0.0
var _fire_clock := 0.0
var _sequence := 0
var _generation := -1
var _alive := true
var _leaving := false
var _ammo: int = RoomRegistry.MAGAZINE_SIZE
var _reloading := false
var _reload_remaining := 0.0
var _reload_pending := false
var _reload_sound_delay := -1.0
var _reload_request_id := -1
var _pending_shots: Array[int] = []
var _ammo_display := Vector3i(-1, -1, -1)
var _weapon_id: String = "rifle"
var _weapon_stats: Dictionary = WeaponCatalog.get_weapon("rifle")
var _equip_request_revision: int = 0
var _magazines: Dictionary = WeaponCatalog.default_magazines()
var _effects: Node3D
var _was_fire_held: bool = false
var _equipment_pending: bool = false
var _melee_queued: bool = false
var _knife_contact_left := -1.0
var _knife_contact_generation := -1
var _knife_contact_heavy := false
var _was_knife_aim_held := false
## 0.2.1: o último golpe de faca enviado foi o forte (lido pela partida solo).
var last_knife_heavy := false
var _solo_health := 100
var _solo_respawn_left := 0.0
var _solo_protection := 1.5
const Profile009 = preload("res://scripts/profile_009.gd")
const Feedback009 = preload("res://scripts/combat_feedback_009.gd")
var _feedback: Node3D
var _direction: DirectionIndicator019
var _threat_msec := -100000
var _flight_landed_msec := -100000
var _downed := false
var _downed_remaining := 0.0
var _revive_remaining := 0.0
var _solo_kills := 0
var _solo_zombie_kills := 0
var _solo_xp := 0
var _stats_clock := 0.0
var _spectating_peer := 0
var _pvp_spectator_state: Dictionary = {}
var _seen_life_events: Dictionary = {}
var _battle_snapshot: Dictionary = {}
var _active_emote := ""
var _emote_revision := -1
var _last_stats: Dictionary = {}
var _emote_restore_first_person := false
var _stage_one: Node
var _battle: Node
var _terminal_result: Dictionary = {}
var _respawns_used := 0
const Rewards012 = preload("res://scripts/match_rewards_012.gd")
var _equipped_stage_slot := -1
var _shield := 0
var _target_clock := 0.0
var _hit_audio: AudioStreamPlayer
var _world_audio: Node3D
const Settings011 = preload("res://scripts/user_settings.gd")


func is_local_alive() -> bool:
	return _alive


func confirm_enemy_hit(kind: String = "normal") -> void:
	if not bool(Settings011.get_value("hit_markers", true)):
		return
	if is_instance_valid(_hud):
		_hud.set_hit_feedback(kind)
	var host := get_parent()
	var match_ui: Node = host.get("match_ui") if is_instance_valid(host) else null
	var personal_confirmation := kind == "elimination" and Session.game_mode != "zombies" and is_instance_valid(match_ui) and match_ui.has_method("notify_elimination")
	# The authority feed owns the new kill sting; retain hit-marker visuals and
	# the existing zombie feedback without layering the former kill sound.
	if is_instance_valid(_hit_audio) and not personal_confirmation:
		_hit_audio.confirm(kind)


func bind_stage_one(controller: Node) -> void:
	_stage_one = controller
	_equipped_stage_slot = int(controller.get_selected_slot())
	if is_instance_valid(_hud):
		_hud.bind_stage_one(controller)


func get_health() -> int:
	return _solo_health


func get_shield() -> int:
	return _shield


func apply_stage_vitals(health: int, shield: int) -> void:
	var previous_health := _solo_health
	var previous_shield := _shield
	_solo_health = clampi(health, 0, 100)
	_shield = clampi(shield, 0, 100)
	if is_instance_valid(_feedback) and previous_shield != _shield:
		if previous_shield > 0 and _shield == 0:
			_feedback.emit_lifecycle(_player.global_position, "shield_break")
		elif _shield > previous_shield:
			_feedback.emit_lifecycle(_player.global_position, "shield_restore")
	if previous_health > _solo_health and is_instance_valid(_player):
		_player.play_action("hurt", 0.25)
	if previous_health + previous_shield > _solo_health + _shield:
		_point_untracked_damage()
	if not Session.is_in_room() and _solo_health == 0 and _alive:
		_enter_solo_death()
	if is_instance_valid(_hud):
		_hud.set_vitals(_solo_health, _shield, _alive)
	match_stats_changed.emit(get_match_stats())


func set_zombie_status(snapshot: Dictionary) -> void:
	if is_instance_valid(_hud):
		_hud.set_zombie_status(int(snapshot.get("wave", 0)), int(snapshot.get("alive", 0)), int(snapshot.get("remaining", 0)),
				float(snapshot.get("countdown", 0.0)), str(snapshot.get("mode", "explore")),
				int(snapshot.get("max_waves",10)), bool(snapshot.get("completed",false)))


## 0.1.9: dano de queda; pouso de paraquedas/planador não conta.
func _on_player_flight_landed() -> void:
	_flight_landed_msec = Time.get_ticks_msec()


func _on_player_landed(impact_speed: float) -> void:
	if not _alive or not _terminal_result.is_empty() or not is_instance_valid(_player):
		return
	if str(_player.get("flight_state")) != "ground" or Time.get_ticks_msec() - _flight_landed_msec < 1500:
		return
	if _player.has_method("is_impulse_protected") and bool(_player.call("is_impulse_protected")):
		return
	var amount := CombatAssist019.fall_damage_for(impact_speed)
	if amount <= 0:
		return
	if is_instance_valid(_battle):
		if _battle.has_method("apply_fall_damage"): _battle.apply_fall_damage(amount)
		return
	if Session.is_in_room():
		Session.report_fall_damage(amount)
		return
	apply_enemy_damage(amount)


func apply_enemy_damage(amount: int) -> void:
	if not _terminal_result.is_empty(): return
	if is_instance_valid(_battle):
		_battle.apply_damage(amount)
		return
	if Session.is_in_room() or not _alive or amount <= 0 or _solo_protection > 0.0:
		return
	if is_instance_valid(_stage_one) and bool(_stage_one.absorb_damage(amount)):
		return
	var shield_damage := mini(_shield, amount)
	apply_stage_vitals(maxi(0, _solo_health - (amount - shield_damage)), _shield - shield_damage)


func _enter_solo_death() -> void:
	if not _alive: return
	_alive = false
	_solo_respawn_left = 3.0
	_cancel_item_action()
	stop_emote()
	_player.stop()
	_player.set_physics_process(false)
	_player.contact_shadow.hide()
	_controls.reset_input()
	_controls.cancel_auto_run()
	_reset_weapon()
	_ammo = 0
	_player.play_action("death", 0.8)
	_player.play_lifecycle("death")
	_update_viewmodels()
	_feedback.emit_lifecycle(_player.global_position, "death")
	_feedback.play_cue("death", _player.global_position)
	lifecycle_changed.emit(get_match_stats())


func _tick_solo_health(delta: float) -> void:
	if Session.is_in_room():
		return
	_solo_protection = maxf(0.0, _solo_protection - delta)
	if _alive:
		return
	_solo_respawn_left = maxf(0.0, _solo_respawn_left - delta)
	_hud.set_health(0, false, _solo_respawn_left)



func _stats() -> Dictionary:
	return _weapon_stats


func select_weapon(id: String) -> void:
	if not _alive or _downed or not WeaponCatalog.is_valid(id):
		return
	if is_instance_valid(_stage_one) and not _stage_one.has_weapon(id):
		return
	if is_instance_valid(_stage_one) and _stage_one.has_method("is_switching_slot") and not _stage_one.is_switching_slot():
		var slots: Array = _stage_one.get_slots()
		var selected := int(_stage_one.get_selected_slot())
		if selected < 0 or selected >= slots.size() or str(slots[selected].get("id", "")) != id:
			for index in slots.size():
				if str(slots[index].get("id", "")) == id:
					_stage_one.select_slot(index)
					return
	_cancel_item_action()
	stop_emote()
	var slot_changed := is_instance_valid(_stage_one) and int(_stage_one.get_selected_slot()) != _equipped_stage_slot
	if id == _weapon_id and not slot_changed:
		_update_viewmodels()
		return
	if is_instance_valid(_stage_one):
		_equipped_stage_slot = int(_stage_one.get_selected_slot())
	_magazines[_weapon_id] = _ammo
	_melee_queued = false
	_weapon_id = id
	_weapon_stats = WeaponCatalog.get_weapon(id)
	_ammo = int(_magazines.get(id, _stats().capacity))
	if is_instance_valid(_stage_one) and _stage_one.has_method("get_weapon_magazine"):
		_ammo = clampi(int(_stage_one.get_weapon_magazine(id)), 0, int(_stats().capacity))
	_reloading = false
	_reload_remaining = 0.0
	_reload_pending = false
	_reload_sound_delay = -1.0
	_reload_request_id = -1
	_pending_shots.clear()
	_controls.clear_aim()
	_set_aim(false)
	_gun.stop_sounds()
	_view_gun.stop_sounds()
	_gun.set_weapon(id)
	_view_gun.set_weapon(id)
	_gun.set_reload_progress(0.0)
	_view_gun.set_reload_progress(0.0)
	_fire_clock = maxf(_fire_clock, 0.16)
	_camera.set_weapon_aim_fov(float(_stats().aim_fov_fp), float(_stats().aim_fov_tp))
	_hud.set_selected_weapon(id)
	_hud.set_weapon_name(str(_stats().name))
	_ammo_display = Vector3i(-1, -1, -1)
	_equipment_pending = Session.is_in_room()
	if Session.is_in_room():
		_equip_request_revision = Session.send_equip(id)
	elif is_instance_valid(_battle):
		_battle.equip_weapon(id)
	_update_viewmodels()
	_update_ammo_hud()


func request_melee() -> void:
	if not _alive or _downed or _controls.input_blocked or _fire_clock > 0.0:
		return
	select_weapon("melee")
	_melee_queued = _equipment_pending
	_fire_clock = KnifeCombat.LIGHT_INTERVAL
	_attack_melee()


func _on_aim_mode_changed(enabled: bool) -> void:
	_controls.set_aim_toggle_enabled(enabled)
	_set_aim(false)



func configure(player: FlatPlayer, terrain: CartoonTerrain, camera: OrbitCamera, controls: MobileControls, layer: CanvasLayer) -> void:
	_player = player
	_camera = camera
	_controls = controls
	_terrain = terrain
	_gun = GunScript.new()
	_player.mannequin.add_child(_gun)
	_view_gun = GunScript.new()
	_view_gun.name = "FirstPersonWeapon"
	_camera.camera.add_child(_view_gun)
	_view_gun.set_viewmodel(true)
	_view_gun.set_enabled(false)
	_hud = GameHUD.new()
	_hud.name = "GameHUD"
	layer.add_child(_hud)
	_direction = DirectionIndicator019.new()
	layer.add_child(_direction)
	_direction.bind(_camera.camera, _player)
	if _player.has_signal(&"landed") and not _player.landed.is_connected(_on_player_landed):
		_player.landed.connect(_on_player_landed)
	if _player.has_signal(&"flight_landed") and not _player.flight_landed.is_connected(_on_player_flight_landed):
		_player.flight_landed.connect(_on_player_flight_landed)
	_hud.leave_requested.connect(leave_to_lobby)
	_controls.set_combat_enabled(true)
	_controls.perspective_toggled.connect(_toggle_view)
	_controls.reload_requested.connect(request_reload)
	_controls.melee_requested.connect(request_melee)
	_hud.weapon_selected.connect(select_weapon)
	_hud.aim_mode_changed.connect(_on_aim_mode_changed)
	_hud.set_inventory(_hud.get_inventory_order(), _weapon_id)
	_hud.set_weapon_name(str(_stats().name))
	_controls.set_aim_toggle_enabled(str(Settings011.get_value("aim_mode", "hold")) == "toggle")
	_gun.set_weapon(_weapon_id)
	_view_gun.set_weapon(_weapon_id)
	_camera.set_weapon_aim_fov(float(_stats().aim_fov_fp), float(_stats().aim_fov_tp))
	_camera.perspective_changed.connect(_on_perspective_changed)
	_controls.set_first_person_display(_camera.is_first_person())
	Session.snapshot_received.connect(_on_snapshot)
	Session.poses_received.connect(_on_poses)
	Session.position_corrected.connect(_on_position_corrected)
	Session.shot_received.connect(_on_shot)
	Session.room_updated.connect(_on_room_updated)
	Session.room_left.connect(_on_room_left)
	Session.connection_status.connect(_on_connection_status)
	Session.weapon_state_received.connect(_on_weapon_state)
	Session.reload_acknowledged.connect(_on_reload_acknowledged)
	_hud.set_connection_mode(Session.get_connection_mode(), Session.is_direct_host(), Session.host_port)
	_hud.configure_room(Session.room_code, Session.player_count)
	_effects = EffectsScript.new()
	_effects.name = "WeaponEffects"
	add_child(_effects)
	_effects.configure(_terrain)
	_feedback = Feedback009.new()
	_feedback.name = "CombatFeedback009"
	add_child(_feedback)
	_hit_audio = preload("res://scripts/hit_audio_011.gd").new()
	_hit_audio.name = "ConfirmedHitAudio011"
	add_child(_hit_audio)
	_world_audio = preload("res://scripts/world_audio_012.gd").new()
	_world_audio.name = "WorldAudio012"
	add_child(_world_audio)
	_world_audio.configure(get_parent(),self)
	Session.social_updated.connect(_on_social_updated)
	Session.feed_event.connect(_on_feed_event)
	Session.stage_state_received.connect(_on_stage_spectator_state)
	Session.marker_received.connect(_on_marker_received)
	set_cosmetics(Profile009.data())
	_player.play_lifecycle("spawn")
	_feedback.emit_lifecycle(_player.global_position, "spawn")
	_feedback.play_cue("spawn", _player.global_position)
	if Session.is_in_room():
		_on_snapshot(PackedInt32Array())
		_on_weapon_state(Session.local_ammo, Session.local_reloading, Session.local_reload_remaining)
	_update_viewmodels()
	_update_ammo_hud()


func _process(delta: float) -> void:
	if not is_instance_valid(_player):
		return
	_tick_solo_health(delta)
	_stats_clock += delta
	if _stats_clock >= 0.2:
		_stats_clock = 0.0
		var stats := get_match_stats()
		if stats != _last_stats:
			_last_stats = stats
			match_stats_changed.emit(stats)
	# A saudação termina no avatar; libere a arma mesmo sem movimento/tiro.
	if not _active_emote.is_empty() and not _player.is_emoting():
		stop_emote()
	if not _active_emote.is_empty() and (_player.get_horizontal_speed() > 0.15 or (not _controls.input_blocked and (_controls.fire_held or _controls.aim_held or Input.is_action_pressed("fire")))):
		stop_emote()
	if Session.game_mode != "battle_royale" and not is_authority_spectating() and _spectating_peer > 0 and (not _remotes.has(_spectating_peer) or not bool(_remotes[_spectating_peer].alive)):
		spectate_next()
	var movement_speed: float = _player.get_horizontal_speed()
	_gun.set_locomotion(movement_speed, _player.is_sprinting(), _player.is_crouching(), _player.is_on_floor())
	_view_gun.set_locomotion(movement_speed, _player.is_sprinting(), _player.is_crouching(), _player.is_on_floor())
	_tick_reload(delta)
	var keyboard_aim: bool = not _controls.input_blocked and Input.is_action_pressed("aim") and not _controls.aim_toggle_enabled
	_set_aim(_alive and not _downed and not _controls.input_blocked and not _reloading and _weapon_id != "melee" and (_controls.aim_held or keyboard_aim))
	# 0.2.1: com a faca, o botão de mira vira o golpe forte (estocada).
	var knife_aim: bool = _weapon_id == "melee" and not _controls.input_blocked and (_controls.aim_held or Input.is_action_pressed("aim"))
	if knife_aim and not _was_knife_aim_held and _alive and not _downed and _fire_clock <= 0.0:
		if _attack_melee(true):
			_fire_clock = KnifeCombat.HEAVY_INTERVAL
	_was_knife_aim_held = knife_aim
	if is_instance_valid(_player) and "knife_speed" in _player:
		_player.knife_speed = _weapon_id == "melee" and _alive and not _downed
	_gun.set_aim_pitch(asin(clampf((-_camera.camera.global_basis.z).y, -1.0, 1.0)))
	_update_viewmodels()
	_fire_clock = maxf(0.0, _fire_clock - delta)
	var firing: bool = not _controls.input_blocked and (_controls.fire_held or Input.is_action_pressed("fire"))
	var deferred_fire := false
	if _alive and not _downed and firing and _fire_clock <= 0.0 and (bool(_stats().automatic) or not _was_fire_held):
		var fired := false
		if _weapon_id == "melee":
			fired = _attack_melee()
		else:
			fired = _try_fire()
		_fire_clock = (KnifeCombat.LIGHT_INTERVAL if _weapon_id == "melee" else float(_stats().interval)) if fired else 0.05
		deferred_fire = not fired
	_was_fire_held = firing and not deferred_fire
	_update_ammo_hud()
	if not Session.is_in_room():
		return
	_quality_clock += delta
	if _quality_clock >= 1.0:
		_quality_clock = 0.0
		if _hud.has_method("set_connection_quality"): _hud.set_connection_quality(Session.get_connection_quality())
	_send_clock += delta
	if _alive and _send_clock >= MOVE_SEND_INTERVAL:
		_send_clock = fmod(_send_clock, MOVE_SEND_INTERVAL)
		var motion: int = _player.get_locomotion_state()
		Session.send_movement(_player.global_position, _player.mannequin.rotation.y, motion, _generation, _camera.rotation.x, _camera.is_aiming())


func _authoritative_eye_height() -> float:
	# O serviço antigo usa origem em pé; rede local/IP acompanha a cápsula agachada.
	return 0.85 if _player.is_crouching() and (not Session.is_in_room() or Session.supports_stance_hitboxes()) else 1.35


func _try_fire() -> bool:
	if not _terminal_result.is_empty() or _player.flight_state in ["ship","fall","glide"]: return false
	if not _alive or _downed or _controls.input_blocked or _reloading or _equipment_pending or _weapon_id == "melee":
		return false
	_cancel_item_action()
	if not _ensure_current_weapon_slot() or _equipment_pending:
		return false
	_update_viewmodels()
	if _ammo <= 0:
		_active_gun().play_empty_sound()
		request_reload(true)
		return false
	stop_emote()
	var camera: Camera3D = _camera.camera
	var origin: Vector3 = camera.global_position
	var direction: Vector3 = -camera.global_basis.z.normalized()
	direction = assisted_direction(origin, direction, float(_stats().range), float(Settings011.get_value("aim_assist", 0.5)))
	var end: Vector3 = origin + direction * float(_stats().range)
	var query := PhysicsRayQueryParameters3D.create(origin, end, 13, [_player.get_rid()])
	var hit: Dictionary = _player.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		end = hit.position
	var facing: Vector3 = end - _player.global_position
	_player.mannequin.rotation.y = atan2(-facing.x, -facing.z)
	# Uma segunda consulta do cano ao alvo impede tiros através de coberturas próximas.
	var muzzle: Vector3 = _active_gun().get_muzzle_global_position()
	var eye: Vector3 = _player.global_position + Vector3.UP * _authoritative_eye_height()
	# Um cano comprido pode ultrapassar uma parede fina. A consulta a partir do
	# jogador detecta essa cobertura antes da boca, mesmo com a câmera por cima.
	var cover_query := PhysicsRayQueryParameters3D.create(eye, muzzle, 1, [_player.get_rid()])
	var cover_hit: Dictionary = _player.get_world_3d().direct_space_state.intersect_ray(cover_query)
	if not cover_hit.is_empty():
		hit = cover_hit
		end = hit.position
		muzzle = end + Vector3(hit.normal) * 0.025
	else:
		var barrel_query := PhysicsRayQueryParameters3D.create(muzzle, end, 13, [_player.get_rid()])
		var barrel_hit: Dictionary = _player.get_world_3d().direct_space_state.intersect_ray(barrel_query)
		if not barrel_hit.is_empty():
			hit = barrel_hit
			end = hit.position
	var aim: Vector3 = (end - eye).normalized()
	if aim.length_squared() < 0.5:
		return false
	_active_gun().flash_shot()
	_ammo -= 1
	_magazines[_weapon_id] = _ammo
	_record_magazine()
	_sequence += 1
	if Session.is_in_room():
		_pending_shots.append(_sequence)
		Session.send_shot(aim, _sequence)
	else:
		_solo_protection = 0.0
		local_attack.emit(_weapon_id, eye, aim,
				_sequence, float(_stats().range), false)
	# Previsão visual imediata; confirmação online só mostra o marcador de dano.
	_effects.play_shot(muzzle, end, _weapon_id, not hit.is_empty(), hit.get("normal", Vector3.UP))
	if _ammo == 0:
		_active_gun().play_empty_sound()
		request_reload(true)
	_update_ammo_hud()
	return true


func _attack_melee(heavy := false) -> bool:
	if not _terminal_result.is_empty() or not is_instance_valid(_player) or _player.flight_state in ["ship","fall","glide"] or (is_instance_valid(_stage_one) and not _stage_one.has_weapon("melee")): return false
	if not _alive or _downed or _controls.input_blocked or _equipment_pending or _knife_contact_left >= 0.0:
		return false
	_cancel_item_action()
	stop_emote()
	_controls.clear_aim()
	_set_aim(false)
	var variant := KnifeMotion.HEAVY if heavy else posmod(_sequence + 1, KnifeMotion.VARIANTS)
	_active_gun().play_melee(true, 0.0, variant)
	# The cut is predicted immediately; only its contact frame requests the
	# existing authoritative range/LOS/cooldown/inventory validation.
	_knife_contact_left = KnifeMotion.impact(variant)
	_knife_contact_heavy = heavy
	_knife_contact_generation = _generation
	return true


func _tick_knife_contact(delta: float) -> void:
	if _knife_contact_left < 0.0: return
	if not is_instance_valid(_player) or not is_instance_valid(_camera) or not _alive or _downed or not _terminal_result.is_empty() or _weapon_id != "melee" or _generation != _knife_contact_generation or _player.flight_state != "ground" or _controls.input_blocked or (is_instance_valid(_stage_one) and _stage_one.is_busy()):
		_knife_contact_left = -1.0
		return
	_knife_contact_left -= maxf(0.0, delta)
	if _knife_contact_left > 0.000001: return
	_knife_contact_left = -1.0
	var origin: Vector3 = _player.global_position + Vector3.UP * (0.7 if _player.is_crouching() and Session.supports_stance_hitboxes() else 1.05)
	var direction: Vector3 = -_camera.camera.global_basis.z.normalized()
	_player.mannequin.rotation.y = atan2(-direction.x, -direction.z)
	_sequence += 1
	last_knife_heavy = _knife_contact_heavy
	if Session.is_in_room():
		Session.send_melee(direction, _sequence, _knife_contact_heavy)
	else:
		_solo_protection = 0.0
		local_attack.emit("melee", origin, direction, _sequence, KnifeCombat.reach(_knife_contact_heavy), true)


func confirm_melee_impact(origin: Vector3, target: Variant, key: String = "") -> void:
	var point := Vector3.INF
	if target is Vector3: point = target
	elif target is Array and target.size() == 3: point = Vector3(float(target[0]), float(target[1]), float(target[2]))
	if point.is_finite() and is_instance_valid(_effects): _effects.play_melee(origin, point, true, key)


func request_reload(after_empty: bool = false) -> void:
	# 0.2.1: com a faca, recarregar vira "inspecionar a faca" (só visual).
	if _weapon_id == "melee" and not after_empty and _alive and not _downed and not _controls.input_blocked and _knife_contact_left < 0.0:
		_active_gun().inspect_knife()
		return
	if not _alive or _downed or _controls.input_blocked or _reloading or _weapon_id == "melee" or _equipment_pending or _ammo >= int(_stats().capacity):
		return
	if is_instance_valid(_stage_one) and int(_stage_one.get_ammo_reserve(_weapon_id)) <= 0:
		return
	_cancel_item_action()
	if not _ensure_current_weapon_slot() or _equipment_pending:
		return
	stop_emote()
	_reloading = true
	_reload_remaining = float(_stats().reload_time)
	_reload_pending = Session.is_in_room()
	_reload_sound_delay = 0.12 if after_empty else 0.0
	_set_aim(false)
	_player.play_action("reload", _reload_remaining)
	if Session.is_in_room():
		_reload_request_id = Session.send_reload()
	elif is_instance_valid(_battle):
		_battle.request_reload()
	_update_ammo_hud()


func _tick_reload(delta: float) -> void:
	if _reload_sound_delay >= 0.0:
		_reload_sound_delay -= delta
		if _reload_sound_delay <= 0.0:
			_reload_sound_delay = -1.0
			if _alive and _reloading:
				_active_gun().play_reload_sound()
	if _reloading:
		_reload_remaining = maxf(0.0, _reload_remaining - delta)
		if _reload_remaining <= 0.0:
			if not Session.is_in_room() and not is_instance_valid(_battle):
				var needed := int(_stats().capacity) - _ammo
				_ammo += int(_stage_one.take_reload_ammo(_weapon_id, needed)) if is_instance_valid(_stage_one) else needed
				_magazines[_weapon_id] = _ammo
				_record_magazine()
				_reloading = false
			# Online: o relógio só anima a recarga. A confirmação do servidor a conclui.
	var progress: float = 1.0 - _reload_remaining / maxf(float(_stats().reload_time), 0.01) if _reloading else 0.0
	_gun.set_reload_progress(progress)
	_view_gun.set_reload_progress(progress)


func _on_weapon_state(ammo: int, reloading: bool, remaining: float) -> void:
	if not Session.is_in_room() or Session.local_weapon_generation < _generation or Session.local_weapon_id != _weapon_id or Session.local_equip_revision < _equip_request_revision:
		return
	_equipment_pending = false
	if _melee_queued and _weapon_id == "melee":
		_melee_queued = false
		_attack_melee()
	for index in range(_pending_shots.size() - 1, -1, -1):
		if _pending_shots[index] <= Session.local_weapon_sequence:
			_pending_shots.remove_at(index)
	_ammo = clampi(ammo - _pending_shots.size(), 0, int(_stats().capacity))
	if reloading:
		if not _reloading and _alive:
			_reload_sound_delay = 0.0
		_reloading = true
		_reload_pending = false
		_reload_remaining = clampf(remaining, 0.0, float(_stats().reload_time))
	elif not _reload_pending:
		_reloading = false
		_reload_remaining = 0.0
	_update_ammo_hud()


func _on_reload_acknowledged(request_id: int, ammo: int, reloading: bool, remaining: float) -> void:
	if request_id != _reload_request_id or Session.local_weapon_generation < _generation or Session.local_weapon_id != _weapon_id or Session.local_equip_revision < _equip_request_revision:
		return
	_reload_pending = false
	_reloading = reloading
	_reload_remaining = remaining if reloading else 0.0
	_ammo = clampi(ammo - _pending_shots.size(), 0, int(_stats().capacity))
	if not reloading:
		_reload_sound_delay = -1.0
	_update_ammo_hud()


func _update_ammo_hud() -> void:
	var state := Vector3i(_ammo, 1 if _reloading else 0, ceili(_reload_remaining * 10.0))
	if state != _ammo_display:
		_ammo_display = state
		_hud.set_ammo(_ammo, _reloading, _reload_remaining)
	if is_instance_valid(_stage_one):
		_hud.set_ammo_reserve(int(_stage_one.get_ammo_reserve(_weapon_id)))


func _active_gun() -> SimpleGun:
	return _view_gun if _camera.get_first_person_blend() >= 0.55 else _gun


func _update_viewmodels() -> void:
	var first_person: bool = _camera.get_first_person_blend() >= 0.55
	_player.mannequin.visible = _player.flight_state != "ship" and (_alive or _downed or _player.is_lifecycle_playing()) and not first_person
	_player.mannequin.rotation.z = -1.15 if _downed else 0.0
	var action_busy := is_instance_valid(_stage_one) and bool(_stage_one.is_busy())
	if is_instance_valid(_stage_one):
		if not WeaponCatalog.is_valid(str(_stage_one.get_selected_item_id())):
			action_busy = true
	var world_visible: bool = _terminal_result.is_empty() and _player.flight_state == "ground" and _alive and not _downed and not first_person and _active_emote.is_empty() and not action_busy
	var view_visible: bool = _terminal_result.is_empty() and _player.flight_state == "ground" and _alive and not _downed and first_person and _active_emote.is_empty() and not action_busy
	if _gun.visible != world_visible:
		if world_visible:
			_gun.sync_locomotion_from(_view_gun)
		_gun.set_enabled(world_visible)
	if _view_gun.visible != view_visible:
		if view_visible:
			_view_gun.sync_locomotion_from(_gun)
		_view_gun.set_enabled(view_visible)


func _set_aim(enabled: bool) -> void:
	if _camera.is_aiming() != enabled:
		_camera.set_aiming(enabled)
		_gun.set_aiming(enabled)
		_view_gun.set_aiming(enabled)


func _toggle_view() -> void:
	if _alive and not _downed:
		if not _active_emote.is_empty():
			# Uma escolha manual parte da câmera que está visível no momento.
			_emote_restore_first_person = _camera.is_first_person()
			stop_emote()
		_camera.toggle_perspective()


func _on_perspective_changed(first_person: bool) -> void:
	_controls.set_first_person_display(first_person)
	_player._capture_heading()


func _unhandled_input(event: InputEvent) -> void:
	if _controls.input_blocked:
		return
	if event.is_action_pressed("toggle_view"):
		_toggle_view()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_6:
		if is_instance_valid(_stage_one):
			_stage_one.select_slot(event.physical_keycode - KEY_1)
			get_viewport().set_input_as_handled()
			return
		var order: Array = _hud.get_inventory_order()
		select_weapon(str(order[event.physical_keycode - KEY_1]))
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("melee"):
		request_melee()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if is_instance_valid(_stage_one):
			var slots: Array = _stage_one.get_slots()
			var selected := int(_stage_one.get_selected_slot()) if _stage_one.has_method("get_selected_slot") else 0
			var step := 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
			for index in range(1, slots.size() + 1):
				var destination := posmod(selected + index * step, slots.size())
				if not (slots[destination] as Dictionary).is_empty():
					_stage_one.select_slot(destination)
					break
			get_viewport().set_input_as_handled()
			return
		var order: Array = _hud.get_inventory_order()
		var step: int = 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
		select_weapon(str(order[posmod(order.find(_weapon_id) + step, order.size())]))
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("reload"):
		request_reload()
		get_viewport().set_input_as_handled()


func _reset_weapon() -> void:
	_magazines = WeaponCatalog.default_magazines()
	_ammo = int(_stats().capacity)
	_equipment_pending = false
	_equip_request_revision = Session.local_equip_revision
	_melee_queued = false
	_reloading = false
	_reload_remaining = 0.0
	_reload_pending = false
	_reload_sound_delay = -1.0
	_reload_request_id = -1
	_pending_shots.clear()
	_controls.clear_aim()
	_gun.stop_sounds()
	_view_gun.stop_sounds()
	_gun.reset_locomotion()
	_view_gun.reset_locomotion()
	_gun.set_reload_progress(0.0)
	_view_gun.set_reload_progress(0.0)
	_set_aim(false)
	if is_instance_valid(_effects):
		_effects.clear()


func _on_snapshot(_packet: PackedInt32Array) -> void:
	if not Session.is_in_room():
		return
	var states: Dictionary = Session.last_states
	for id in _remotes.keys():
		if not states.has(id):
			_remotes[id].queue_free()
			_remotes.erase(id)
	for id in states.keys():
		var state: Dictionary = states[id]
		if int(id) == Session.peer_id:
			var respawn: bool = _generation != int(state.generation)
			# 0.1.7: o estado do servidor está sempre atrasado em um RTT. Puxar o
			# jogador quando divergia 1,3 m causava teletransportes constantes com
			# lag. Agora só respawn, correção explícita (_on_position_corrected) ou
			# uma divergência absurda (rede de segurança) reposicionam o jogador.
			if (respawn or _player.global_position.distance_to(state.position) > SAFETY_RESYNC_DISTANCE) and _player.flight_state not in ["ship","fall","glide"] and not _player.is_flight_landing_settling():
				_player.stop()
				_player.global_position = state.position
				if respawn:
					_player.reset_stance()
					# A troca enviada antes da morte pode ter sido recusada pelo servidor.
					# A nova geração usa a arma realmente equipada, sem emitir outro pedido.
					var authoritative_id: String = str(state.get("weapon_id", _weapon_id))
					if WeaponCatalog.is_valid(authoritative_id) and authoritative_id != _weapon_id:
						_weapon_id = authoritative_id
						_weapon_stats = WeaponCatalog.get_weapon(_weapon_id)
						_gun.set_weapon(_weapon_id)
						_view_gun.set_weapon(_weapon_id)
						_camera.set_weapon_aim_fov(float(_stats().aim_fov_fp), float(_stats().aim_fov_tp))
						_hud.set_selected_weapon(_weapon_id)
						_hud.set_weapon_name(str(_stats().name))
					_reset_weapon()
					_controls.reset_input()
					_camera.configure(_player, _terrain)
			_generation = int(state.generation)
			var was_alive := _alive
			_alive = bool(state.alive)
			_downed = bool(state.get("downed", false))
			_downed_remaining = float(state.get("downed_remaining", 0))
			_revive_remaining = float(state.get("revive_remaining", 0))
			if was_alive != _alive:
				lifecycle_changed.emit(get_match_stats())
				if _alive:
					_spectating_peer = 0
					_camera.configure(_player, _terrain)
			_player.set_physics_process(_alive)
			_player.contact_shadow.visible = _alive and _player.flight_state == "ground"
			if not _alive:
				_reset_weapon()
				_ammo = 0
				_gun.stop_sounds()
				_view_gun.stop_sounds()
				_set_aim(false)
				_player.stop()
				_controls.reset_input()
			var previous_vitals := _solo_health + _shield
			_solo_health = int(state.health)
			_shield = int(state.get("shield", _shield))
			if _alive and _solo_health + _shield < previous_vitals:
				_point_untracked_damage()
			_hud.set_vitals(_solo_health, _shield, _alive)
			_update_viewmodels()
			_update_ammo_hud()
		else:
			if not _remotes.has(id):
				var remote: RemotePlayer = RemoteScene.instantiate()
				remote.peer_id = int(id)
				add_child(remote)
				remote.set_terrain(_terrain)
				_remotes[id] = remote
			_remotes[id].set_life_metadata(bool(state.get("downed", false)))
			# Em voo, somente o snapshot BR com velocidade/timestamp controla a réplica.
			# Misturar o pacote genérico quantizado fazia o alvo recuar a cada chegada.
			if not _remotes[id].has_flight_snapshot_owner():
				_remotes[id].set_snapshot(state.position, float(state.yaw), int(state.motion), int(state.health), bool(state.alive), int(state.generation))
			_remotes[id].set_equipment(str(state.get("weapon_id", "rifle")), float(state.get("pitch", 0.0)), bool(state.get("aiming", false)))
			_remotes[id].set_cosmetics(Session.player_profiles.get(id, {}))
	_hud.configure_room(Session.room_code, states.size())
	if is_authority_spectating(): _apply_pvp_observation()


func _on_room_updated(code: String, count: int) -> void:
	_hud.configure_room(code, count)


func _on_shot(event: Dictionary) -> void:
	if is_instance_valid(_world_audio): _world_audio.play_shot(event)
	var shooter: int = int(event.get("shooter", 0))
	var weapon: String = str(event.get("weapon_id", "rifle"))
	if _remotes.has(shooter):
		_remotes[shooter].set_equipment(weapon, _remotes[shooter].aim_pitch, _remotes[shooter].aiming)
		if bool(event.get("melee", false)):
			if bool(event.get("heavy", false)):
				_remotes[shooter].play_melee(KnifeMotion.HEAVY_IMPACT, KnifeMotion.HEAVY)
			else:
				_remotes[shooter].play_melee(KnifeMotion.IMPACT, int(event.get("seq", 0)) % KnifeMotion.VARIANTS)
		else:
			_remotes[shooter].play_shot()
	_point_shot_direction(event, shooter)
	if shooter == local_actor_id():
		var dealt_damage: bool = int(event.get("damage", 0)) > 0
		for result in event.get("hits", []):
			if result is Dictionary and int(result.get("damage", 0)) > 0:
				dealt_damage = true
		if dealt_damage:
			var kind := "normal"
			for result in event.get("hits", []):
				if not result is Dictionary: continue
				if int(result.get("shield_damage", 0)) > 0 and kind != "elimination": kind = "shield"
				if bool(result.get("killed", false)): kind = "elimination"
			confirm_enemy_hit(kind)
			for result in event.get("hits", []):
				if result is Dictionary and int(result.get("damage", 0)) > 0:
					var target := int(result.get("target", 0))
					var at: Vector3 = Session.last_states.get(target, {}).get("position", event.end)
					# Facada pelas costas aparece como golpe crítico, igual a um tiro na cabeça.
					_feedback.emit_damage(at + Vector3.UP * 1.85, int(result.damage), bool(result.get("headshot", false)) or bool(event.get("backstab", false)), "shield" if int(result.get("shield_damage", 0)) > 0 else "normal")
			if bool(event.get("melee", false)):
				var point: Variant = event.end
				for hit in event.get("zombie_hits", []):
					if hit is Dictionary and int(hit.get("damage", 0)) > 0:
						point = hit.get("position", point)
						break
				confirm_melee_impact(event.origin, point, "knife:%d:%d" % [shooter, int(event.get("seq", 0))])
		return
	if bool(event.get("melee", false)):
		_effects.play_melee(event.origin, event.end, int(event.get("damage", 0)) > 0, "knife:%d:%d" % [shooter, int(event.get("seq", 0))])
	else:
		_effects.play_shot(event.origin, event.end, weapon, bool(event.get("hit", int(event.get("damage", 0)) > 0)), event.get("normal", Vector3.UP))


func _trace(origin: Vector3, end: Vector3) -> void:
	_effects.play_shot(origin, end, _weapon_id, false)


func leave_to_lobby() -> void:
	if _leaving:
		return
	_leaving = true
	Session.leave_room("Você saiu da sala.")
	get_tree().paused = false
	get_tree().set_meta("omega_return_tab", "online")
	get_tree().call_deferred("change_scene_to_file", "res://scenes/launcher.tscn")


## 0.1.9: queda de conexão no meio da partida mostra o aviso e o jogo tenta voltar sozinho.
func _on_connection_status(message: String) -> void:
	if not is_instance_valid(_hud) or not _hud.has_method("set_reconnect_notice"): return
	if Session.has_method("is_resuming") and Session.is_resuming():
		_hud.set_reconnect_notice(message)
	elif message.begins_with("Conexão restabelecida"):
		_hud.set_reconnect_notice(message, 3.0)


func _on_room_left(reason: String) -> void:
	if _leaving:
		return
	_leaving = true
	get_tree().set_meta("online_notice", reason)
	get_tree().paused = false
	get_tree().set_meta("omega_return_tab", "online")
	get_tree().call_deferred("change_scene_to_file", "res://scenes/launcher.tscn")


func request_respawn() -> void:
	if Session.game_mode == "battle_royale" or not _terminal_result.is_empty(): return
	var limit := Rewards012.respawn_limit(Session.game_mode)
	if not Session.is_in_room() and limit >= 0 and _respawns_used >= limit: return
	if _alive or _downed:
		return
	if Session.is_in_room():
		Session.request_respawn()
		return
	if _solo_respawn_left > 0.0:
		return
	_respawns_used += 1
	_solo_health = 100
	_shield = 0
	_solo_protection = 1.5
	_alive = true
	if is_instance_valid(_stage_one):
		_stage_one.reset_player()
	_spectating_peer = 0
	_player.stop()
	_player.global_position = _terrain.get_spawn_position()
	_player.reset_stance()
	_player.set_physics_process(true)
	_player.contact_shadow.show()
	_controls.reset_input()
	_reset_weapon()
	_camera.configure(_player, _terrain)
	_camera.set_first_person(false)
	_player.set_flight_state("ground")
	_controls.set_input_blocked(false)
	_update_viewmodels()
	_hud.set_vitals(100, 0)
	_player.play_lifecycle("spawn")
	_feedback.emit_lifecycle(_player.global_position, "spawn")
	_feedback.play_cue("spawn", _player.global_position)
	lifecycle_changed.emit(get_match_stats())
	match_stats_changed.emit(get_match_stats())


func request_revive(peer: int = 0) -> void:
	if not Session.is_in_room() or not _alive:
		return
	if peer <= 0:
		var closest := 3.01
		for id in Session.last_states:
			var state: Dictionary = Session.last_states[id]
			if bool(state.get("downed", false)):
				var distance := _player.global_position.distance_to(state.position)
				if distance < closest:
					closest = distance
					peer = int(id)
	if peer > 0:
		Session.request_revive(peer)


func is_authority_spectating() -> bool:
	return Session.game_mode == "pvp" and bool(_pvp_spectator_state.get("active",false))


func _on_stage_spectator_state(data: Dictionary) -> void:
	if Session.game_mode != "pvp": return
	var raw: Variant = data.get("spectator", {})
	var observed: Dictionary = raw if raw is Dictionary else {}
	if not bool(observed.get("active", false)):
		if not _pvp_spectator_state.is_empty():
			_pvp_spectator_state.clear()
			_spectating_peer = 0
			var host := get_parent()
			var ui: Node = host.get("match_ui") if is_instance_valid(host) else null
			if is_instance_valid(ui):
				ui.set_spectator_state({"active":false})
				ui.minimap.set_observer_target(_player)
				ui.compass.set_observer_target(_player)
			if _alive and _terminal_result.is_empty() and is_instance_valid(_camera):
				_camera.configure(_player, _terrain)
				_hud.show()
		return
	var actor := int(observed.get("peer_id", 0))
	if actor <= 0 or actor == local_actor_id(): return
	_pvp_spectator_state = observed.duplicate(true)
	_pvp_spectator_state.phase = "spectating"
	_pvp_spectator_state.can_replay = false
	_apply_pvp_observation()


func _apply_pvp_observation() -> void:
	if not is_authority_spectating() or not _terminal_result.is_empty(): return
	var actor := int(_pvp_spectator_state.get("peer_id", 0))
	var remote: Node3D = _remotes.get(actor)
	if not is_instance_valid(remote): return # Retry on the next movement snapshot.
	_spectating_peer = actor
	if is_instance_valid(_controls):
		_controls.reset_input()
		_controls.set_input_blocked(true)
		_controls.hide()
	if is_instance_valid(_camera) and _camera.get_spectator_target() != remote:
		_camera.set_first_person(false)
		_camera.set_spectator_target(remote)
	var host := get_parent()
	var ui: Node = host.get("match_ui") if is_instance_valid(host) else null
	if is_instance_valid(ui):
		ui.minimap.set_observer_target(remote)
		ui.compass.set_observer_target(remote)
		ui.set_spectator_state(_pvp_spectator_state)


func spectate_next(direction: int = 1) -> void:
	if is_authority_spectating(): return
	if _alive or Session.game_mode != "pvp" or not Session.is_in_room():
		return
	var available: Array = []
	var preferred: Array = []
	var squad := Session.get_squad_members()
	var allied_ids: Array = []
	for member in squad: allied_ids.append(int(member.id))
	for id in _remotes:
		if bool(_remotes[id].alive):
			available.append(int(id))
			if int(id) in allied_ids: preferred.append(int(id))
	if not preferred.is_empty(): available = preferred
	available.sort()
	if available.is_empty():
		_spectating_peer = 0
		_camera.set_spectator_target(null)
		return
	var index := available.find(_spectating_peer)
	_spectating_peer = int(available[posmod(index + (1 if direction >= 0 else -1), available.size())])
	_camera.set_spectator_target(_remotes[_spectating_peer])
	lifecycle_changed.emit(get_match_stats())


func get_match_stats() -> Dictionary:
	var limit := Rewards012.respawn_limit(Session.game_mode)
	var remaining := maxi(0,limit-_respawns_used) if limit >= 0 else -1
	var available := Session.game_mode != "battle_royale" and _terminal_result.is_empty() and (limit < 0 or _respawns_used < limit)
	if Session.is_in_room():
		var state: Dictionary = Session.last_states.get(Session.peer_id,{})
		remaining = int(state.get("respawns_left",remaining))
		available = Session.game_mode != "battle_royale" and _terminal_result.is_empty() and bool(state.get("can_respawn",true))
	var own: Dictionary = Session.player_profiles.get(Session.peer_id, {}) if Session.is_in_room() else {}
	return {"mode":Session.game_mode, "can_respawn":available, "respawns_remaining":remaining,
		"defeated":not _alive and not available, "placement":int(_terminal_result.get("placement",0)),
		"kill_xp_credited":_solo_xp, "kills": int(own.get("kills", _solo_kills)), "zombie_kills": int(own.get("zombie_kills", _solo_zombie_kills)),
		"xp": Profile009.get_xp(), "match_xp": int(own.get("xp", _solo_xp)), "level": Profile009.get_level(),
		"alive": _alive, "downed": _downed, "downed_remaining": _downed_remaining, "revive_remaining": _revive_remaining,
		"health": _solo_health, "shield": _shield,
		"respawn_remaining": snappedf(float(Session.last_states.get(Session.peer_id, {}).get("respawn_remaining", _solo_respawn_left)), 0.1),
		"spectating": _spectating_peer, "spectating_nick": str(Session.player_profiles.get(_spectating_peer, {}).get("nick", ""))}


func record_zombie_kill(_event: Dictionary) -> void:
	if Session.is_in_room():
		return
	_solo_zombie_kills += 1
	_solo_xp += 25
	Profile009.add_xp(25)
	match_stats_changed.emit(get_match_stats())


func set_cosmetics(profile: Dictionary) -> void:
	if not is_instance_valid(_player):
		return
	var skin := str(profile.get("skin", "mr_shadow"))
	var wrap := str(profile.get("wrap", "classic"))
	var melee := str(profile.get("melee", "classic"))
	_player.apply_cosmetics(skin, wrap, melee, str(profile.get("glider_color", "violet")))
	_gun.set_cosmetics(wrap, melee)
	_view_gun.set_cosmetics(wrap, melee)
	_gun.set_skin(skin)
	_view_gun.set_skin(skin)
	if Session.is_in_room(): Session.set_local_profile(profile)


func play_emote(id: String) -> void:
	if not _terminal_result.is_empty() or _player.flight_state in ["ship","fall","glide"]: return
	if id.is_empty():
		stop_emote()
		return
	if not _alive or _downed or _reloading:
		return
	_cancel_item_action()
	if not _player.play_emote(id):
		return
	_controls.cancel_auto_run()
	if _active_emote.is_empty():
		_emote_restore_first_person = _camera.is_first_person()
	_active_emote = id
	_controls.clear_aim()
	_set_aim(false)
	_camera.set_first_person(false)
	_gun.set_enabled(false)
	_view_gun.set_enabled(false)
	if Session.is_in_room(): Session.send_emote(id)


func stop_emote() -> void:
	if _active_emote.is_empty():
		return
	_active_emote = ""
	_player.stop_emote()
	_camera.set_first_person(_emote_restore_first_person)
	_emote_restore_first_person = false
	if Session.is_in_room(): Session.send_emote("")
	if is_instance_valid(_gun):
		_update_viewmodels()


func _on_social_updated(_data: Dictionary) -> void:
	for id in _remotes:
		_remotes[id].set_cosmetics(Session.player_profiles.get(id, {}))
	match_stats_changed.emit(get_match_stats())


func _on_feed_event(data: Dictionary) -> void:
	var kind := str(data.get("kind", ""))
	if kind not in ["kill", "spawn", "downed", "revive"]: return
	var id := int(data.get("victim_id",data.get("target",0)))
	if id <= 0: return
	var receipt := str(data.get("event_id", ""))
	if receipt.is_empty(): receipt = "%s:%d:%s:%s" % [kind,id,data.get("generation",0),data.get("timestamp",data.get("at",0))]
	if _seen_life_events.has(receipt): return
	_seen_life_events[receipt] = true
	if _seen_life_events.size() > 256: _seen_life_events.erase(_seen_life_events.keys()[0])
	var at := Vector3.INF
	var raw: Variant = data.get("position")
	if raw is Vector3: at = raw
	elif raw is Array and raw.size() == 3: at = Vector3(float(raw[0]),float(raw[1]),float(raw[2]))
	if not at.is_finite(): at = Session.last_states.get(id,{}).get("position",Vector3.INF)
	if not at.is_finite():
		for actor in _battle_snapshot.get("participants",[]):
			if int(actor.get("id",0)) == id:
				var point: Array = actor.get("position",[])
				if point.size() == 3: at = Vector3(float(point[0]),float(point[1]),float(point[2]))
				break
	# Never substitute the local player's position for a remote victim.
	if not at.is_finite(): return
	if id == local_actor_id() and not Session.is_in_room(): return # Solo death already emitted once.
	_feedback.emit_lifecycle(at, "death" if kind == "kill" else kind)
	_feedback.play_cue("death" if kind == "kill" else kind, at)
	if id == local_actor_id():
		if kind in ["kill","spawn"]:
			_player.play_action("death" if kind == "kill" else "land",0.8)
			_player.play_lifecycle("death" if kind == "kill" else "spawn")
		stop_emote()


func _on_marker_received(_data: Dictionary) -> void:
	if is_instance_valid(_feedback): _feedback.play_cue("marker")


func handle_stage_event(event: Dictionary) -> void:
	if is_instance_valid(_world_audio): _world_audio.play_stage_event(event)
	var kind := str(event.get("kind", ""))
	var actor := int(event.get("player", event.get("owner", 0)))
	if kind == "damage" and actor == local_actor_id() and int(event.get("damage", 0)) > 0:
		confirm_enemy_hit("elimination" if bool(event.get("killed", false)) else ("shield" if int(event.get("shield_damage", 0)) > 0 else "normal"))
	if actor == local_actor_id(): return
	var remote: Node3D = _remotes.get(actor)
	if not is_instance_valid(remote):
		var flight: Node = get_parent().get("flight")
		if is_instance_valid(flight) and flight.has_method("get_actor"): remote = flight.get_actor(actor)
	if not is_instance_valid(remote): return
	if kind == "consume_started":
		remote.play_action(str(event.get("item", "mini_shield")), float(event.get("duration", 2.0)))
	elif kind == "grenade_thrown":
		remote.play_action("grenade", 0.65)
	elif kind in ["action_cancelled", "consume_completed"]:
		remote.stop_action()


func _record_magazine() -> void:
	if is_instance_valid(_stage_one) and _stage_one.has_method("record_magazine") and not Session.is_in_room():
		_stage_one.record_magazine(_weapon_id, _ammo)


func _ensure_current_weapon_slot() -> bool:
	if not is_instance_valid(_stage_one):
		return true
	var slots: Array = _stage_one.get_slots()
	var selected := int(_stage_one.get_selected_slot())
	if selected >= 0 and selected < slots.size() and str(slots[selected].get("id", "")) == _weapon_id:
		return true
	for index in slots.size():
		if str(slots[index].get("id", "")) == _weapon_id:
			return bool(_stage_one.select_slot(index))
	return false


func _cancel_item_action() -> void:
	if is_instance_valid(_stage_one) and _stage_one.is_busy():
		_stage_one.cancel_action()


## Feeds the HUD direction indicator from a shot event (presentation only).
func _point_shot_direction(event: Dictionary, shooter: int) -> void:
	if not is_instance_valid(_direction) or shooter == local_actor_id() or not event.get("origin") is Vector3:
		return
	var hit_me := int(event.get("target", 0)) == local_actor_id() and int(event.get("damage", 0)) > 0
	for result in event.get("hits", []):
		if result is Dictionary and int(result.get("target", 0)) == local_actor_id() and int(result.get("damage", 0)) > 0:
			hit_me = true
	if hit_me:
		_threat_msec = Time.get_ticks_msec()
		_direction.push_damage(event.origin)
	elif not bool(event.get("melee", false)):
		_direction.push_sound(event.origin)


## Damage that arrived without a shot event (zombies, explosions): point to the
## closest zombie when one is in reach; otherwise there is no meaningful side.
func _point_untracked_damage() -> void:
	if not is_instance_valid(_direction) or not is_instance_valid(_player):
		return
	if Time.get_ticks_msec() - _threat_msec < 500:
		return
	var best := Vector3.INF
	var best_distance := 6.0
	for at in get_zombie_positions():
		var distance := at.distance_to(_player.global_position)
		if distance < best_distance:
			best_distance = distance
			best = at
	if best.is_finite():
		_direction.push_damage(best)


func get_zombie_positions() -> Array[Vector3]:
	var result: Array[Vector3] = []
	var world := get_parent().get_node_or_null("ZombieWorld")
	if world == null or not world.has_method("get_snapshot"):
		return result
	for enemy in world.get_snapshot().get("enemies", []):
		if not enemy is Dictionary or not bool(enemy.get("alive", true)) or int(enemy.get("hp", 1)) <= 0:
			continue
		var raw: Variant = enemy.get("position")
		var point := Vector3.INF
		if raw is Vector3: point = raw
		elif raw is Array and raw.size() == 3: point = Vector3(float(raw[0]), float(raw[1]), float(raw[2]))
		if point.is_finite(): result.append(point)
	return result


func _physics_process(delta: float) -> void:
	_tick_knife_contact(delta)
	_target_clock += delta
	if _target_clock < 0.08 or not is_instance_valid(_hud) or not is_instance_valid(_player):
		return
	_target_clock = 0.0
	_hud.set_hostile_target(_has_hostile_target() if _alive else false)


## 0.1.9: assistência de mira configurável (0 desliga); não move a câmera.
func assisted_direction(origin: Vector3, direction: Vector3, max_range: float, strength: float) -> Vector3:
	if strength <= 0.01: return direction
	return CombatAssist019.assisted_direction(origin, direction, max_range, strength, aim_assist_targets(), _line_of_sight)


func _line_of_sight(origin: Vector3, point: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(origin, point, 1, [_player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func aim_assist_targets() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for at in get_zombie_positions():
		result.append(at + Vector3.UP * 1.0)
	if Session.game_mode not in ["pvp", "battle_royale"] and not is_instance_valid(_battle):
		return result
	var me := local_actor_id()
	var own_squad := int(Session.player_profiles.get(Session.peer_id, {}).get("squad_id", me))
	var seen := {}
	for actor in _battle_snapshot.get("participants", []):
		if actor is Dictionary and int(actor.get("id", 0)) == me:
			own_squad = int(actor.get("squad_id", own_squad))
	for actor in _battle_snapshot.get("participants", []):
		if not actor is Dictionary: continue
		var id := int(actor.get("id", 0))
		seen[id] = true
		if id == me or not bool(actor.get("alive", true)) or int(actor.get("squad_id", id)) == own_squad: continue
		if str(actor.get("flight_state", "ground")) != "ground": continue
		var point: Array = actor.get("position", [])
		if point.size() == 3: result.append(Vector3(float(point[0]), float(point[1]), float(point[2])) + Vector3.UP * 1.1)
	for id in _remotes:
		if seen.has(int(id)) or not is_instance_valid(_remotes[id]) or not bool(_remotes[id].alive): continue
		if int(Session.player_profiles.get(int(id), {}).get("squad_id", int(id))) == own_squad: continue
		result.append(_remotes[id].global_position + Vector3.UP * 1.1)
	return result


func _has_hostile_target() -> bool:
	var origin := _camera.camera.global_position
	var direction := -_camera.camera.global_basis.z.normalized()
	var distance := float(_stats().range)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * distance, 5, [_player.get_rid()])
	var collision := get_world_3d().direct_space_state.intersect_ray(query)
	if not collision.is_empty():
		distance = origin.distance_to(collision.position)
		var collider: Object = collision.collider
		var peer := int(collider.get_meta("peer_id", 0)) if collider != null else 0
		if peer > 0 and Session.game_mode in ["pvp","battle_royale"]:
			var own_squad := int(Session.player_profiles.get(Session.peer_id, {}).get("squad_id", local_actor_id()))
			var target_squad := int(Session.player_profiles.get(peer, {}).get("squad_id", peer))
			if own_squad != target_squad: return true
	for at in get_zombie_positions():
		var hit := RoomRegistry.ray_capsule(origin, direction, at, 0.31, 1.34)
		if hit >= 0.0 and hit <= distance + 0.002:
			return true
	return false


func local_actor_id() -> int:
	return Session.peer_id if Session.is_in_room() else (2 if is_instance_valid(_battle) else 1)


func bind_battle(controller: Node) -> void:
	_battle = controller
	_solo_protection = 0.0
	_solo_health = 100
	_shield = 0
	_ammo = 0
	_magazines.clear()
	_hud.set_unarmed(true)


func sync_owned_weapon() -> void:
	if not is_instance_valid(_stage_one) or not is_instance_valid(_hud): return
	var selected := str(_stage_one.get_selected_item_id())
	var unarmed := not WeaponCatalog.is_valid(selected)
	_hud.set_unarmed(unarmed)
	if not unarmed and selected != _weapon_id: select_weapon(selected)
	elif not unarmed and is_instance_valid(_battle) and _battle.registry != null:
		if str(_battle.registry.get_state(2).get("weapon_id","")) != selected: _battle.equip_weapon(selected)


func apply_battle_snapshot(data: Dictionary) -> void:
	_battle_snapshot = data
	for entry in data.get("participants",[]):
		if int(entry.get("id",0)) != local_actor_id(): continue
		_solo_kills = int(entry.get("kills",_solo_kills))
		apply_stage_vitals(int(entry.get("health",100)), int(entry.get("shield",0)))
		break
	if is_instance_valid(_battle):
		var state: Dictionary = _battle.registry.get_state(2)
		var equipped := str(state.get("weapon_id", ""))
		if equipped == _weapon_id:
			_ammo = int(state.get("ammo",0))
			_reloading = float(state.get("reload_until",0)) > float(_battle.elapsed)
			_reload_remaining = maxf(0.0,float(state.get("reload_until",0))-float(_battle.elapsed)) if _reloading else 0.0
			_update_ammo_hud()
	match_stats_changed.emit(get_match_stats())


func eliminate_local(reason: String = "ocean") -> void:
	if not _alive or not _terminal_result.is_empty(): return
	if Session.is_in_room(): return # A autoridade valida o contato do movimento recebido.
	if is_instance_valid(_battle):
		_battle.eliminate_local(reason)
		return
	_solo_protection = 0.0
	if is_instance_valid(_stage_one) and _stage_one.authority != null:
		var state: Dictionary = _stage_one._local_player_state
		state.health = 0
		state.shield = 0
		state.alive = false
		_stage_one.publish_external_state()
	apply_stage_vitals(0,0)


func set_match_finished(result: Dictionary) -> void:
	if not _terminal_result.is_empty(): return
	_terminal_result = result.duplicate(true)
	_cancel_item_action()
	stop_emote()
	_controls.reset_input()
	_controls.set_input_blocked(true)
	_set_aim(false)
	_reloading = false
	_player.set_input_blocked(true) if _player.has_method("set_input_blocked") else _controls.set_input_blocked(true)
	_update_viewmodels()
	match_stats_changed.emit(get_match_stats())


# --- 0.1.7 Rebirth: rede ---
const MOVE_SEND_INTERVAL := 0.05
const SAFETY_RESYNC_DISTANCE := 25.0
var _quality_clock := 0.0


func _on_poses(poses: Dictionary) -> void:
	for id in poses:
		if int(id) == Session.peer_id or not _remotes.has(id):
			continue
		var remote: Node = _remotes[id]
		if is_instance_valid(remote) and remote.has_method("push_pose") and not remote.has_flight_snapshot_owner():
			remote.push_pose(poses[id])


func _on_position_corrected(at: Vector3, generation: int) -> void:
	# Correção explícita do anfitrião: movimento recusado pela validação.
	if generation != _generation or not _alive or _player.flight_state in ["ship", "fall", "glide"] or _player.is_flight_landing_settling():
		return
	if _player.global_position.distance_to(at) < 0.75:
		return
	_player.stop()
	_player.global_position = at
