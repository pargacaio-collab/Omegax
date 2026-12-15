class_name ZombieWorld
extends Node3D
## Solo simula a 10 Hz; em uma sala só apresenta a simulação do anfitrião.

signal match_finished(result: Dictionary)
signal wave_started(event: Dictionary)
signal wave_completed(event: Dictionary)
signal enemy_eliminated(event: Dictionary)

const RulesScript = preload("res://network/zombie_rules.gd")
const PresentationScript = preload("res://scripts/zombie_presentation.gd")
const Rewards = preload("res://scripts/match_rewards_012.gd")
const TICK_INTERVAL := 0.1
const MAX_STEPS_PER_FRAME := 3

var _terrain: Node3D
var _settlements: Node3D
var _player: Node3D
var _combat: Node
var _session: Node
var _presentation: Node3D
var _rules: RefCounted
var _online := false
var _configured := false
var _accumulator := 0.0
var _elapsed := 0.0
var _snapshot_sequence := 0
var _last_snapshot: Dictionary = {}
var _spawn_validator := Callable()
var _match_id := ""
var _result: Dictionary = {}
## 0.2.1: bots do Battle Royale solo também são alvo (e caçadores) da horda corrompida.
var _bot_targets := Callable()
var _bot_damage := Callable()


func _ready() -> void:
	set_process(false)


func _resolve_session() -> Node:
	return get_node_or_null("/root/Session")


func configure(terrain: Node3D, settlements: Node3D, player: Node3D, combat: Node, spawn_validator: Callable = Callable()) -> void:
	clear()
	_spawn_validator = spawn_validator
	_terrain = terrain
	_settlements = settlements
	_player = player
	_combat = combat
	_session = _resolve_session()
	if not is_instance_valid(_terrain) or not is_instance_valid(_player) or not is_instance_valid(_combat):
		return
	_online = _session != null and bool(_session.is_in_room())
	_presentation = PresentationScript.new()
	_presentation.name = "ZombiePresentation"
	add_child(_presentation)
	_presentation.configure(_terrain)
	_configured = true
	if _online:
		_connect_session_signal("zombie_snapshot_received", _on_remote_snapshot)
		_connect_session_signal("zombie_event_received", _on_remote_event)
		_connect_session_signal("room_left", _on_room_left)
		var cached: Variant = _session.get("last_zombie_snapshot")
		if cached is Dictionary and cached.get("enemies") is Array:
			_on_remote_snapshot(cached)
		# O host ENet também recebe snapshots. Não executar uma segunda IA aqui.
		set_process(false)
		return
	_rules = RulesScript.new()
	_match_id = "zombies_" + Crypto.new().generate_random_bytes(16).hex_encode()
	var points: Array = []
	if is_instance_valid(_settlements) and _settlements.has_method("get_zombie_spawn_points"):
		points = _settlements.get_zombie_spawn_points()
	_rules.configure(_height_at, _blocked_distance, points, _is_spawn_clear)
	var selected_mode := "explore"
	if _session != null:
		selected_mode = str(_session.get("game_mode"))
	_rules.set_mode(selected_mode if selected_mode in ["zombies", "pvp", "battle_royale"] else "explore")
	if _combat.has_signal("local_attack"):
		_combat.connect("local_attack", _on_local_attack)
	_rules.step(0.0, _players(), _elapsed)
	_publish_solo_snapshot()
	set_process(true)


func _connect_session_signal(label: String, callback: Callable) -> void:
	if _session != null and _session.has_signal(label) and not _session.is_connected(label, callback):
		_session.connect(label, callback)


func _disconnect_session_signal(label: String, callback: Callable) -> void:
	if is_instance_valid(_session) and _session.has_signal(label) and _session.is_connected(label, callback):
		_session.disconnect(label, callback)


func _process(delta: float) -> void:
	if not _configured or _online or _rules == null or not is_instance_valid(_player) or not is_instance_valid(_combat):
		return
	if not is_finite(delta) or delta <= 0.0:
		return
	_accumulator += minf(delta, 0.25)
	var steps := 0
	while _accumulator >= TICK_INTERVAL and steps < MAX_STEPS_PER_FRAME:
		_accumulator -= TICK_INTERVAL
		_elapsed += TICK_INTERVAL
		steps += 1
		var attacks: Array = _rules.step(TICK_INTERVAL, _players(), _elapsed)
		for event in attacks:
			if not event is Dictionary or int(event.get("damage", 0)) <= 0:
				continue
			if int(event.get("target", 0)) == 1:
				_combat.apply_enemy_damage(int(event.damage))
			elif _bot_damage.is_valid():
				_bot_damage.call(int(event.target), int(event.damage))
		_consume_rule_events()
	if steps > 0:
		_publish_solo_snapshot()


func _players() -> Dictionary:
	if not is_instance_valid(_player) or not is_instance_valid(_combat):
		return {}
	var players := {1: {"position": _player.global_position, "alive": bool(_combat.is_local_alive())}}
	if _bot_targets.is_valid():
		var bots: Variant = _bot_targets.call()
		if bots is Dictionary:
			for id in bots:
				if int(id) != 1: players[int(id)] = bots[id]
	return players


func bind_bot_targets(targets: Callable, damage: Callable) -> void:
	_bot_targets = targets
	_bot_damage = damage


## Zumbis corrompidos vivos que um bot pode enxergar e atacar.
func corrupted_targets() -> Array:
	var result: Array = []
	if _online or not _configured or _rules == null or str(_rules.mode) != "battle_royale":
		return result
	for id in _rules.enemies:
		var enemy: Dictionary = _rules.enemies[id]
		if bool(enemy.get("alive", false)) and bool(enemy.get("corrupted", false)):
			result.append({"id": int(id), "position": enemy.position})
	return result


## Um bot atirou (ou golpeou) na direção de um zumbi: mesma regra de dano do jogador.
func bot_attack(owner: int, weapon_id: String, origin: Vector3, direction: Vector3, sequence: int,
		max_distance: float, melee: bool) -> Array:
	if _online or not _configured or _rules == null or not is_finite(max_distance) or max_distance <= 0.0:
		return []
	var hits: Array = _rules.melee(origin, direction, sequence, _elapsed, max_distance) if melee \
			else _rules.shoot(origin, direction, weapon_id, sequence, _elapsed, max_distance)
	for event in hits:
		if not event is Dictionary or int(event.get("damage", 0)) <= 0:
			continue
		if is_instance_valid(_presentation): _presentation.play_event(event)
		if bool(event.get("killed", false)):
			var eliminated: Dictionary = event.duplicate(true)
			eliminated.owner = owner
			_emit_enemy_eliminated(eliminated)
	if not hits.is_empty():
		_publish_solo_snapshot()
	return hits


func _height_at(x: float, z: float) -> float:
	if is_instance_valid(_settlements) and _settlements.has_method("get_walkable_height"):
		return float(_settlements.get_walkable_height(x, z))
	if is_instance_valid(_terrain) and _terrain.has_method("get_height"):
		return float(_terrain.get_height(x, z))
	return 0.0


func _is_spawn_clear(x: float, z: float) -> bool:
	if not is_finite(x) or not is_finite(z):
		return false
	if _spawn_validator.is_valid() and not bool(_spawn_validator.call(x, z)):
		return false
	if is_instance_valid(_settlements) and _settlements.has_method("is_spawn_clear"):
		return bool(_settlements.call("is_spawn_clear", x, z))
	if is_instance_valid(_terrain):
		if _terrain.has_method("is_water") and bool(_terrain.call("is_water", x, z)):
			return false
		if _terrain.has_method("get_normal") and Vector3(_terrain.call("get_normal", x, z)).y < 0.72:
			return false
	if not is_inside_tree():
		return true
	var height := _height_at(x, z)
	var shape := CapsuleShape3D.new()
	shape.radius = 0.40
	shape.height = 1.80
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, Vector3(x, height + 0.96, z))
	query.collision_mask = 1
	query.collide_with_areas = false
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _blocked_distance(origin: Vector3, end: Vector3) -> float:
	var length: float = origin.distance_to(end)
	if length < 0.0001 or not is_inside_tree() or not origin.is_finite() or not end.is_finite():
		return 0.0
	var query := PhysicsRayQueryParameters3D.create(origin, end, 1)
	var collision: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	return origin.distance_to(collision.position) if not collision.is_empty() else length


func _publish_solo_snapshot() -> void:
	if _rules == null:
		return
	var data: Dictionary = _rules.snapshot()
	_snapshot_sequence += 1
	data.sequence = _snapshot_sequence
	_apply_snapshot(data)


func _apply_snapshot(data: Dictionary) -> void:
	if not _configured or not is_instance_valid(_presentation) or not data.get("enemies") is Array:
		return
	if data.has("sequence") and int(data.sequence) <= int(_last_snapshot.get("sequence", -1)):
		return
	# Enemies and counters must describe the same snapshot, including older hosts
	# whose `remaining` field described only the spawn queue.
	var state := data.duplicate(true)
	var alive := 0
	for enemy in state.enemies:
		if enemy is Dictionary and bool(enemy.get("alive", true)):
			alive += 1
	state.alive = alive
	if str(state.get("mode", "explore")) == "zombies":
		state.pending_spawn = maxi(0, int(state.get("pending_spawn", state.get("remaining", 0))))
		state.remaining = alive + int(state.pending_spawn)
		if int(state.remaining) > 0:
			state.countdown = 0.0
			state.completed = false
	_last_snapshot = state
	_presentation.apply_snapshot(state)
	if is_instance_valid(_combat):
		_combat.set_zombie_status(state)


func _on_remote_snapshot(data: Dictionary) -> void:
	if _online and _configured:
		_apply_snapshot(data)


func _on_remote_event(event: Dictionary) -> void:
	if not _online or not _configured or not is_instance_valid(_presentation):
		return
	var visual_event := event.duplicate()
	visual_event.display_damage = _session != null and int(event.get("shooter", 0)) == int(_session.peer_id)
	_presentation.play_event(visual_event)
	if int(event.get("damage", 0)) > 0 and _session != null \
			and int(event.get("shooter", 0)) == int(_session.peer_id) and is_instance_valid(_combat):
		_combat.confirm_enemy_hit("elimination" if bool(event.get("killed", false)) else "normal")


func _on_local_attack(weapon_id: String, origin: Vector3, direction: Vector3, sequence: int,
		max_distance: float, melee: bool) -> void:
	if _online or not _configured or _rules == null or not is_instance_valid(_combat) \
			or not _combat.is_local_alive() or not is_finite(max_distance) or max_distance <= 0.0:
		return
	var hits: Array = _rules.melee(origin, direction, sequence, _elapsed, max_distance) if melee \
			else _rules.shoot(origin, direction, weapon_id, sequence, _elapsed, max_distance)
	var damaged := false
	var eliminated := false
	for event in hits:
		if not event is Dictionary or int(event.get("damage", 0)) <= 0:
			continue
		damaged = true
		if melee:
			_combat.confirm_melee_impact(origin, event.get("position", origin + direction * minf(max_distance, 1.25)), "knife:z:%d:%d" % [sequence, int(event.get("id", 0))])
		_presentation.play_event(event)
		if bool(event.get("killed", false)):
			eliminated = true
			if _combat.has_method("record_zombie_kill"):
				_combat.call("record_zombie_kill", event)
			_emit_enemy_eliminated(event)
	if damaged:
		_combat.confirm_enemy_hit("elimination" if eliminated else "normal")
		_publish_solo_snapshot()


func _on_room_left(_reason: String) -> void:
	clear()


func apply_explosion(origin: Vector3, radius: float, maximum_damage: int, owner: int = 1) -> void:
	# A rede calcula o dano no anfitrião. Este caminho pertence apenas ao solo.
	if _online or not _configured or _rules == null:
		return
	var events: Array = _rules.radial_damage(origin, radius, maximum_damage, _elapsed)
	var killed := false
	for event in events:
		_presentation.play_event(event)
		if bool(event.get("killed", false)):
			killed = true
			if owner == 1:
				_combat.record_zombie_kill(event)
			var eliminated: Dictionary = event.duplicate(true)
			eliminated.owner = owner
			_emit_enemy_eliminated(eliminated)
	if owner == 1 and not events.is_empty():
		_combat.confirm_enemy_hit("elimination" if killed else "normal")
	if not events.is_empty(): _publish_solo_snapshot()


func get_snapshot() -> Dictionary:
	return _last_snapshot.duplicate(true)


func get_alive_count() -> int:
	return int(_last_snapshot.get("alive", 0))


func get_match_id() -> String:
	return _match_id


func get_match_result() -> Dictionary:
	return _result.duplicate(true)


func finish_attempt(won: bool = false) -> Dictionary:
	if _online or _rules == null or str(_rules.mode) != "zombies":
		return {}
	if not _result.is_empty():
		return _result.duplicate(true)
	if won and not bool(_rules.completed):
		return {}
	var stats: Dictionary = _combat.get_match_stats() if _combat != null and _combat.has_method("get_match_stats") else {}
	var count := int(stats.get("zombie_kills", _rules.kills))
	var performance := {"duration": _elapsed, "kills": count, "zombie_kills": count,
		"waves_completed": int(_rules.waves_completed), "kill_xp_credited": count * Rewards.ZOMBIE_KILL_XP}
	var reward := Rewards.calculate("zombies", performance, won)
	if not won and _rules.has_method("finish_defeat"):
		_rules.finish_defeat()
	_result = {"match_id": _match_id, "mode": "zombies", "won": won, "finished": true,
		"status": "victory" if won else "defeat", "placement": 1 if won else 0, "duration": _elapsed,
		"kills": count, "zombie_kills": count, "wave": int(_rules.wave), "max_waves": int(_rules.max_waves),
		"waves_completed": int(_rules.waves_completed), "stats": performance, "xp": int(reward.xp), "rewards": reward}
	set_process(false)
	match_finished.emit(_result.duplicate(true))
	return _result.duplicate(true)


func _consume_rule_events() -> void:
	if _rules == null or not _rules.has_method("take_events"):
		return
	for event in _rules.take_events():
		match str(event.get("kind", "")):
			"wave_started":
				wave_started.emit(event.duplicate(true))
			"wave_completed":
				var data: Dictionary = event.duplicate(true)
				data.match_id = _match_id
				data.resources = {} if bool(data.get("final_wave", false)) else Rewards.resources_for_wave(int(data.wave))
				wave_completed.emit(data)
			"match_finished":
				finish_attempt(true)


func _emit_enemy_eliminated(event: Dictionary) -> void:
	var data := event.duplicate(true)
	data.match_id = _match_id
	data.wave = int(_rules.wave)
	enemy_eliminated.emit(data)


func clear() -> void:
	set_process(false)
	_configured = false
	_disconnect_session_signal("zombie_snapshot_received", _on_remote_snapshot)
	_disconnect_session_signal("zombie_event_received", _on_remote_event)
	_disconnect_session_signal("room_left", _on_room_left)
	if is_instance_valid(_combat) and _combat.has_signal("local_attack") and _combat.is_connected("local_attack", _on_local_attack):
		_combat.disconnect("local_attack", _on_local_attack)
	if is_instance_valid(_presentation):
		_presentation.clear()
		remove_child(_presentation)
		_presentation.queue_free()
	_presentation = null
	_rules = null
	_last_snapshot.clear()
	_accumulator = 0.0
	_elapsed = 0.0
	_snapshot_sequence = 0
	_spawn_validator = Callable()
	_match_id = ""
	_result.clear()


func _exit_tree() -> void:
	# Os filhos são liberados pelo próprio Node; não removê-los durante a saída.
	set_process(false)
	_configured = false
	_disconnect_session_signal("zombie_snapshot_received", _on_remote_snapshot)
	_disconnect_session_signal("zombie_event_received", _on_remote_event)
	_disconnect_session_signal("room_left", _on_room_left)
	if is_instance_valid(_combat) and _combat.has_signal("local_attack") and _combat.is_connected("local_attack", _on_local_attack):
		_combat.disconnect("local_attack", _on_local_attack)
	_rules = null
