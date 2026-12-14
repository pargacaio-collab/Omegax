class_name ZombieRules
extends RefCounted
## Simulação limitada e autoritativa. Não cria nós, física ou partículas por quadro.

const Catalog = preload("res://scripts/weapon_catalog.gd")
const Rooms = preload("res://network/room_registry.gd")
const Layout = preload("res://scripts/world_layout.gd")
# 0.2.0: horda corrompida da Floresta Corrompida (só no Battle Royale). Mesmos
# números de server_backend/zombies009.mjs.
const CORRUPTED_ALIVE := 7
const CORRUPTED_TOTAL := 18
const CORRUPTED_RESPAWN := 22.0
const CORRUPTED_HP := 110
const CORRUPTED_DAMAGE := 9
const CORRUPTED_SPEED := 2.35
const CORRUPTED_AGGRO := 22.0
const CORRUPTED_LEASH_MARGIN := 12.0
const MAX_ENEMIES := 18
const AMBIENT_COUNT := 8
const WAVE_PAUSE := 7.0
const SPAWN_INTERVAL := 0.65
const ATTACK_RANGE := 1.55
const ATTACK_INTERVAL := 1.15
const DEFAULT_MAX_WAVES := 10
const DEFAULT_SPAWNS := [Vector3(-62, 0, -42), Vector3(64, 0, 48), Vector3(-106, 0, 98),
		Vector3(112, 0, -66), Vector3(18, 0, 80), Vector3(-28, 0, -90), Vector3(140, 0, 120), Vector3(-145, 0, -100)]

var mode := "explore"
var enemies: Dictionary = {}
var wave := 0
var kills := 0
var max_waves := DEFAULT_MAX_WAVES
var wave_pause := WAVE_PAUSE
var waves_completed := 0
var completed := false
var phase := "preparing"
var _events: Array = []
var _height_at: Callable
var _spawn_validator: Callable
var _world_block: Callable
var _spawn_points: Array = []
var _next_id := 1
var _spawn_serial := 0
var _countdown := 3.0
var _pending_spawn := 0
var _spawn_clock := 0.0
var _ambient_clock := 0.0
var _started := false
var _last_now := 0.0
var _corrupted_clock := 0.0
var corrupted_spawned := 0


func configure(height_at: Callable, world_block: Callable = Callable(), spawn_points: Array = [], spawn_validator: Callable = Callable()) -> void:
	_height_at = height_at
	_spawn_validator = spawn_validator
	_world_block = world_block
	_spawn_points.clear()
	for value in spawn_points:
		var point: Vector3 = _vector(value)
		if point.is_finite() and absf(point.x) < 280.0 and absf(point.z) < 280.0:
			_spawn_points.append(point)
	if _spawn_points.is_empty():
		_spawn_points = DEFAULT_SPAWNS.duplicate()


func set_mode(requested: String) -> void:
	mode = requested if requested in ["explore", "zombies", "pvp", "battle_royale"] else "explore"
	reset()


func reset() -> void:
	enemies.clear()
	_next_id = 1
	_spawn_serial = 0
	wave = 0
	kills = 0
	waves_completed = 0
	completed = false
	phase = "preparing"
	_events.clear()
	_countdown = 3.0
	_pending_spawn = 0
	_spawn_clock = 0.0
	_ambient_clock = 0.0
	_started = false
	_last_now = 0.0
	_corrupted_clock = 0.0
	corrupted_spawned = 0


func step(delta: float, players: Dictionary, now: float) -> Array:
	var attacks: Array = []
	if mode == "battle_royale" and is_finite(delta) and delta >= 0.0 and is_finite(now):
		return _step_corrupted(minf(delta, 0.25), players, now)
	if mode in ["pvp", "battle_royale"] or completed or phase == "defeat" or not is_finite(delta) or delta < 0.0 or not is_finite(now):
		return attacks
	delta = minf(delta, 0.25)
	_last_now = now
	for id in enemies.keys():
		if not bool(enemies[id].alive) and now >= float(enemies[id].remove_at):
			enemies.erase(id)
	var targets := _valid_players(players)
	if not _started:
		_started = true
		if mode == "explore":
			for index in AMBIENT_COUNT:
				_spawn(_ambient_spawn(index), now, index)
			# 0.2.1: a horda corrompida também mora na floresta no modo livre.
			for index in CORRUPTED_ALIVE:
				_spawn_corrupted(index, now)
	if targets.is_empty():
		return attacks
	if mode == "zombies":
		_tick_wave(delta, targets, now)
	else:
		_ambient_clock += delta
		if _ambient_clock >= 20.0 and alive_count(0) < AMBIENT_COUNT:
			_ambient_clock = 0.0
			_spawn(_ambient_spawn(_next_id), now, _next_id)
	for id in enemies.keys():
		var enemy: Dictionary = enemies[id]
		if not bool(enemy.alive) or bool(enemy.get("corrupted", false)):
			continue
		var target: Dictionary = _nearest(enemy.position, targets)
		if target.is_empty():
			continue
		var to_target: Vector3 = target.position - (enemy.position as Vector3)
		to_target.y = 0.0
		var distance: float = to_target.length()
		if mode == "explore" and distance > 26.0:
			enemy.state = 0
			continue
		if distance > 0.001:
			enemy.yaw = atan2(-to_target.x, -to_target.z)
		if distance <= ATTACK_RANGE:
			enemy.state = 2
			if now >= float(enemy.next_attack) and _clear(enemy.position + Vector3.UP * 0.8, target.position + Vector3.UP * 0.8):
				enemy.next_attack = now + ATTACK_INTERVAL
				attacks.append({"target": int(target.id), "damage": int(enemy.damage), "zombie_id": int(id), "origin": enemy.position})
			continue
		enemy.state = 1
		var direction: Vector3 = to_target / maxf(distance, 0.001)
		_move(enemy, direction, float(enemy.speed) * delta)
	if mode == "explore":
		_tick_horde(delta, targets, now, attacks)
	return attacks


## Battle Royale: horda pequena que vive na Floresta Corrompida. Só persegue quem
## chega perto (sem sair da floresta) e depois volta para casa.
func _step_corrupted(delta: float, players: Dictionary, now: float) -> Array:
	var attacks: Array = []
	_last_now = now
	for id in enemies.keys():
		if not bool(enemies[id].alive) and now >= float(enemies[id].remove_at):
			enemies.erase(id)
	var targets := _valid_players(players)
	if targets.is_empty():
		return attacks
	if not _started:
		_started = true
		for index in CORRUPTED_ALIVE:
			_spawn_corrupted(index, now)
	_tick_horde(delta, targets, now, attacks)
	return attacks


## A horda da floresta (Battle Royale e modo livre): reposição e perseguição.
func _tick_horde(delta: float, targets: Array, now: float, attacks: Array) -> void:
	_corrupted_clock += delta
	if _corrupted_clock >= CORRUPTED_RESPAWN and alive_count(1) < CORRUPTED_ALIVE and corrupted_spawned < CORRUPTED_TOTAL:
		_corrupted_clock = 0.0
		_spawn_corrupted(corrupted_spawned, now)
	var center := Layout.corrupted_center()
	var leash := Layout.CORRUPTED_ZONE_RADIUS + CORRUPTED_LEASH_MARGIN
	for id in enemies.keys():
		var enemy: Dictionary = enemies[id]
		if not bool(enemy.alive) or not bool(enemy.get("corrupted", false)):
			continue
		var target: Dictionary = {}
		var best := INF
		for player in targets:
			var at: Vector3 = player.position
			var flat := Vector2(at.x - enemy.position.x, at.z - enemy.position.z).length()
			# Quem está no avião/planando (bem acima) ou fora da floresta não é alvo.
			if flat > CORRUPTED_AGGRO or absf(at.y - float(enemy.position.y)) > 6.0:
				continue
			if Vector2(at.x, at.z).distance_to(center) > leash:
				continue
			if flat < best:
				best = flat
				target = player
		var goal: Vector3 = target.position if not target.is_empty() else enemy.home
		var to_goal: Vector3 = goal - (enemy.position as Vector3)
		to_goal.y = 0.0
		var distance := to_goal.length()
		if target.is_empty() and distance < 2.0:
			enemy.state = 0
			continue
		if distance > 0.001:
			enemy.yaw = atan2(-to_goal.x, -to_goal.z)
		if not target.is_empty() and distance <= ATTACK_RANGE:
			enemy.state = 2
			if now >= float(enemy.next_attack) and _clear(enemy.position + Vector3.UP * 0.8, target.position + Vector3.UP * 0.8):
				enemy.next_attack = now + ATTACK_INTERVAL
				attacks.append({"target": int(target.id), "damage": int(enemy.damage), "zombie_id": int(id), "origin": enemy.position, "corrupted": true})
			continue
		enemy.state = 1
		_move(enemy, to_goal / maxf(distance, 0.001), float(enemy.speed) * (1.0 if not target.is_empty() else 0.5) * delta)


func _spawn_corrupted(index: int, now: float) -> bool:
	var angle := float(index) * 2.399963
	var radius := 9.0 + float(posmod(index * 11, 27))
	var center := Layout.corrupted_center()
	var point := Vector3(center.x + cos(angle) * radius, 0.0, center.y + sin(angle) * radius)
	if not _spawn(point, now, index):
		return false
	var enemy: Dictionary = enemies[_next_id - 1]
	enemy.corrupted = true
	enemy.hp = CORRUPTED_HP
	enemy.max_hp = CORRUPTED_HP
	enemy.speed = CORRUPTED_SPEED
	enemy.damage = CORRUPTED_DAMAGE
	enemy.home = enemy.position
	corrupted_spawned += 1
	return true


func _tick_wave(delta: float, players: Array, now: float) -> void:
	if _pending_spawn == 0 and alive_count() == 0:
		if wave > waves_completed:
			waves_completed = wave
			_events.append({"kind": "wave_completed", "wave": wave, "max_waves": max_waves, "final_wave": wave >= max_waves, "now": now})
			if wave >= max_waves:
				completed = true
				phase = "completed"
				_countdown = 0.0
				_events.append({"kind": "match_finished", "mode": "zombies", "won": true, "waves_completed": waves_completed, "now": now})
				return
		phase = "intermission"
		_countdown = maxf(0.0, _countdown - delta)
		if _countdown <= 0.0:
			wave += 1
			phase = "wave"
			_pending_spawn = mini(48, 6 + wave * 2 + maxi(0, players.size() - 1) * 2)
			_spawn_clock = SPAWN_INTERVAL
			_countdown = wave_pause
			_events.append({"kind": "wave_started", "wave": wave, "max_waves": max_waves, "total": _pending_spawn, "final_wave": wave == max_waves, "now": now})
	if _pending_spawn <= 0:
		return
	_spawn_clock += delta
	if _spawn_clock >= SPAWN_INTERVAL and enemies.size() < MAX_ENEMIES:
		_spawn_clock = 0.0
		var center: Vector3 = players[(_next_id - 1) % players.size()].position
		_spawn_serial += 1
		var phase: float = float(posmod(_next_id * 137 + wave * 47 + _spawn_serial * 97, 360)) * PI / 180.0
		var distance: float = 20.0 + float(_next_id % 8)
		var point := center + Vector3(cos(phase), 0.0, sin(phase)) * distance
		point.x = clampf(point.x, -236.0, 236.0)
		point.z = clampf(point.z, -236.0, 236.0)
		if _spawn(point, now, _next_id):
			_pending_spawn -= 1


func _ambient_spawn(index: int) -> Vector3:
	var points: Array = _spawn_points if not _spawn_points.is_empty() else DEFAULT_SPAWNS
	var point: Vector3 = points[posmod(index * 137, points.size())]
	var phase := float(posmod(index * 137, 360)) * PI / 180.0
	return point + Vector3(cos(phase), 0.0, sin(phase)) * 3.0


func _spawn(at: Vector3, now: float, variant: int) -> bool:
	if enemies.size() >= MAX_ENEMIES or not at.is_finite():
		return false
	var height := INF
	var found := false
	for attempt in 33:
		var point := at
		if attempt > 0:
			var angle := float(attempt) * 2.399963
			point += Vector3(cos(angle), 0, sin(angle)) * (2.5 + sqrt(float(attempt)) * 1.7)
		if absf(point.x) > 280 or absf(point.z) > 280:
			continue
		if _spawn_validator.is_valid() and not bool(_spawn_validator.call(point.x, point.z)):
			continue
		height = _height(point.x, point.z)
		if is_finite(height):
			at = point
			found = true
			break
	if not found:
		return false
	at.y = height + 0.02
	var id: int = _next_id
	_next_id += 1
	var hp: int = mini(180, 60 + maxi(0, wave - 1) * 8)
	enemies[id] = {"id": id, "position": at, "yaw": 0.0, "hp": hp, "max_hp": hp, "alive": true,
			"state": 0, "speed": minf(2.9, 1.5 + float(wave) * 0.08), "damage": clampi(2 + wave, 3, 12),
			"next_attack": now + 0.7, "remove_at": 0.0, "variant": posmod(variant, 3)}
	return true


func _height(x: float, z: float) -> float:
	return float(_height_at.call(x, z)) if _height_at.is_valid() else 0.0


func _valid_players(players: Dictionary) -> Array:
	var result: Array = []
	for key in players:
		if not players[key] is Dictionary:
			continue
		var state: Dictionary = players[key]
		var at: Vector3 = _vector(state.get("position", Vector3.INF))
		if int(key) > 0 and bool(state.get("alive", true)) and at.is_finite():
			result.append({"id": int(key), "position": at})
	return result


func _nearest(at: Vector3, players: Array) -> Dictionary:
	var result: Dictionary = {}
	var best := INF
	for player in players:
		var distance: float = at.distance_squared_to(player.position)
		if distance < best:
			best = distance
			result = player
	return result


func _clear(origin: Vector3, end: Vector3) -> bool:
	return not _world_block.is_valid() or float(_world_block.call(origin, end)) >= origin.distance_to(end) - 0.10


func _move(enemy: Dictionary, direction: Vector3, distance: float) -> void:
	if distance <= 0.0:
		return
	var at: Vector3 = enemy.position
	var next: Vector3 = at + direction * distance
	var origin := at + Vector3.UP * 0.65
	var end := next + Vector3.UP * 0.65 + direction * 0.40
	if not _clear(origin, end):
		# Desvio lateral determinístico para atravessar passagens, sem malha de navegação.
		var side := Vector3(-direction.z, 0.0, direction.x)
		if int(enemy.id) % 2 == 0:
			side = -side
		next = at + side * distance
		if not _clear(origin, next + Vector3.UP * 0.65 + side * 0.4):
			return
	var height: float = _height(next.x, next.z)
	if not is_finite(height) or height - at.y > 1.1 or at.y - height > 3.0:
		return
	next.y = height + 0.02
	if absf(next.x) <= 240.0 and absf(next.z) <= 240.0:
		enemy.position = next


func shoot(origin: Vector3, direction: Vector3, weapon_id: String, sequence: int, now: float, max_distance: float = INF) -> Array:
	if not origin.is_finite() or not direction.is_finite() or not is_finite(now) or direction.length() < 0.8 or direction.length() > 1.2 \
			or not Catalog.is_valid(weapon_id) or weapon_id == "melee" or sequence < 0 or is_nan(max_distance) or max_distance <= 0.0:
		return []
	var weapon: Dictionary = Catalog.get_weapon(weapon_id)
	var damages: Dictionary = {}
	var points: Dictionary = {}
	var headshots: Dictionary = {}
	direction = direction.normalized()
	for pellet in int(weapon.pellets):
		var ray: Vector3 = Rooms._spread_direction(direction, float(weapon.spread), pellet, int(weapon.pellets), sequence)
		var limit: float = minf(float(weapon.range), max_distance)
		if _world_block.is_valid():
			limit = minf(limit, float(_world_block.call(origin, origin + ray * limit)))
		var hit: Dictionary = _ray_hit(origin, ray, limit, float(weapon.get("hit_radius_bonus", 0.0)))
		if hit.is_empty():
			continue
		var id: int = int(hit.id)
		var at: Vector3 = origin + ray * float(hit.distance)
		var headshot := at.y - (enemies[id].position as Vector3).y > 1.30
		var multiplier := float(weapon.get("headshot_multiplier", 2.0)) if headshot else 1.0
		damages[id] = int(damages.get(id, 0)) + maxi(1, roundi(float(Catalog.damage_at_distance(weapon_id, float(hit.distance))) * multiplier))
		points[id] = at
		headshots[id] = bool(headshots.get(id, false)) or headshot
	var hits := _damage_hits(damages, points, now)
	for result in hits:
		result.headshot = bool(headshots.get(int(result.id), false))
	return hits


func melee(origin: Vector3, direction: Vector3, sequence: int, now: float, max_distance: float = 2.25) -> Array:
	if not origin.is_finite() or not direction.is_finite() or direction.length() < 0.8 or direction.length() > 1.2 or sequence < 0 or not is_finite(now) or is_nan(max_distance) or max_distance <= 0.0:
		return []
	direction = direction.normalized()
	var closest: float = minf(2.25, max_distance)
	var target := 0
	for id in enemies:
		var enemy: Dictionary = enemies[id]
		if not bool(enemy.alive):
			continue
		var at: Vector3 = enemy.position + Vector3.UP * 0.85
		var offset := at - origin
		var distance: float = offset.length()
		if distance > 0.001 and distance <= closest and direction.dot(offset / distance) >= 0.55 and _clear(origin, at):
			closest = distance
			target = int(id)
	if target == 0:
		return []
	return _damage_hits({target: 40}, {target: enemies[target].position + Vector3.UP * 0.85}, now)


func _ray_hit(origin: Vector3, direction: Vector3, distance: float, hit_radius_bonus: float = 0.0) -> Dictionary:
	var nearest: float = maxf(0.0, distance)
	var target := 0
	for id in enemies:
		var enemy: Dictionary = enemies[id]
		if not bool(enemy.alive):
			continue
		var hit: float = Rooms.ray_capsule(origin, direction, enemy.position, 0.31 + hit_radius_bonus, 1.34)
		if hit >= 0.0 and hit <= nearest + 0.002:
			nearest = hit
			target = int(id)
	return {"id": target, "distance": nearest} if target != 0 else {}


func raycast_distance(origin: Vector3, end: Vector3) -> float:
	var distance: float = origin.distance_to(end)
	if distance < 0.0001:
		return distance
	var hit: Dictionary = _ray_hit(origin, (end - origin) / distance, distance)
	return float(hit.distance) if not hit.is_empty() else distance


func radial_damage(origin: Vector3, radius: float, maximum_damage: int, now: float) -> Array:
	if not origin.is_finite() or not is_finite(radius) or radius <= 0.0 or maximum_damage <= 0:
		return []
	var damages := {}
	var points := {}
	for id in enemies:
		var enemy: Dictionary = enemies[id]
		if not bool(enemy.get("alive", false)):
			continue
		var at: Vector3 = enemy.position + Vector3.UP * 0.8
		var distance := origin.distance_to(at)
		if distance <= radius and _clear(origin, at):
			damages[id] = maxi(1, roundi(float(maximum_damage) * (1.0 - distance / radius)))
			points[id] = at
	return _damage_hits(damages, points, now)


func _damage_hits(damages: Dictionary, points: Dictionary, now: float) -> Array:
	var result: Array = []
	for id in damages:
		if not enemies.has(id) or not bool(enemies[id].alive):
			continue
		var enemy: Dictionary = enemies[id]
		var actual: int = mini(int(enemy.hp), int(damages[id]))
		enemy.hp = maxi(0, int(enemy.hp) - actual)
		var killed: bool = int(enemy.hp) == 0
		if killed:
			enemy.alive = false
			enemy.state = 3
			enemy.remove_at = now + 0.8
			kills += 1
		var at: Vector3 = points[id]
		result.append({"id": int(id), "zombie_id": int(id), "damage": actual, "hp": int(enemy.hp), "killed": killed,
				"position": [at.x, at.y, at.z], "normal": [0.0, 1.0, 0.0], "corrupted": bool(enemy.get("corrupted", false))})
	return result


## kind: -1 conta todos; 0 só os comuns; 1 só a horda corrompida.
func alive_count(kind: int = -1) -> int:
	var count := 0
	for enemy in enemies.values():
		if bool(enemy.alive) and (kind < 0 or int(bool(enemy.get("corrupted", false))) == kind):
			count += 1
	return count


func configure_waves(count: int = DEFAULT_MAX_WAVES, interval: float = WAVE_PAUSE) -> void:
	max_waves = clampi(count, 1, 50)
	wave_pause = clampf(interval, 0.0, 120.0) if is_finite(interval) else WAVE_PAUSE


func take_events() -> Array:
	var events := _events
	_events = []
	return events


func finish_defeat() -> void:
	if mode != "zombies" or completed or phase == "defeat":
		return
	phase = "defeat"
	_pending_spawn = 0
	_countdown = 0.0
	_events.clear()


func snapshot() -> Dictionary:
	var values: Array = []
	for enemy in enemies.values():
		var at: Vector3 = enemy.position
		values.append({"id": int(enemy.id), "position": [snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01)],
				"yaw": snappedf(float(enemy.yaw), 0.001), "hp": int(enemy.hp), "max_hp": int(enemy.max_hp),
				"alive": bool(enemy.alive), "state": int(enemy.state), "variant": int(enemy.variant),
				"corrupted": bool(enemy.get("corrupted", false))})
	# Remaining means enemies still to defeat, including the spawn queue. Keep the
	# queue separate so presentation never mistakes a drained queue for a cleared wave.
	var alive := alive_count()
	var remaining := alive + _pending_spawn if mode == "zombies" else _pending_spawn
	return {"enemies": values, "wave": wave, "alive": alive, "remaining": remaining, "pending_spawn": _pending_spawn,
			"countdown": snappedf(_countdown, 0.1) if not completed and phase != "defeat" and _pending_spawn == 0 and alive == 0 else 0.0,
			"mode": mode, "kills": kills, "max_waves": max_waves, "waves_completed": waves_completed,
			"completed": completed, "phase": phase}


static func _vector(value: Variant) -> Vector3:
	if value is Vector3:
		return value
	if value is Array and value.size() == 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return Vector3.INF
