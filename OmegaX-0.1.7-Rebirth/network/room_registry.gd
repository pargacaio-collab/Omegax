class_name RoomRegistry
extends RefCounted
## Regras do servidor. Nenhum cliente informa vida, vítimas ou dano.

const Knife = preload("res://scripts/knife_combat_021.gd")
const Impulse = preload("res://scripts/impulse_grenade_019.gd")
const Catalog = preload("res://scripts/weapon_catalog.gd")
const PUBLIC_CODE := "PUBLIC"
const MAX_PLAYERS := 32
const MAX_HEALTH := 100
const DAMAGE := 25
const FIRE_INTERVAL := 0.35
const MAGAZINE_SIZE := 30
const RELOAD_TIME := 1.6
const RESPAWN_DELAY := 3.0
const MAX_RANGE := 80.0
const MAX_MOVE_SPEED := 8.2
const MOVE_POSITION_TOLERANCE := 0.30
const MOVE_BUDGET_CAP := 4.0
const MAX_HEIGHT_ABOVE_GROUND := 30.0
const STRIDE := 10
const ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const SPAWNS := [Vector2(0, 0), Vector2(-6, -6), Vector2(6, -6), Vector2(-6, 6), Vector2(6, 6), Vector2(0, 11)]

var rooms: Dictionary = {}
var peer_rooms: Dictionary = {}
var _height_at: Callable
var _world_block: Callable
var _npc_block: Callable
var map_half_extent := 288.0
var allow_ocean_travel := false
var friendly_fire := true
var manual_respawn := false
var game_mode := "explore"
var respawn_limit := -1
var permanent_elimination := false
var match_finished := false
var life_events: Array = []
var ammo_take: Callable
var ammo_available: Callable
var inventory_eliminated: Callable
var inventory_respawned: Callable
var _life_serial := 0
const DOWNED_TIME := 30.0
const REVIVE_TIME := 4.0


func configure(height_at: Callable, world_block: Callable = Callable()) -> void:
	_height_at = height_at
	_world_block = world_block


func set_npc_block(callback: Callable) -> void:
	_npc_block = callback


func damage_player(id: int, amount: int, now: float, attacker: int = 0) -> Dictionary:
	var state: Dictionary = get_state(id)
	if match_finished or state.is_empty() or not bool(state.alive) or amount <= 0 or amount > 200 or not is_finite(now):
		return {"target": id, "damage": 0, "killed": false}
	if attacker != 0 and attacker != id and (_allied(attacker, id) or (not friendly_fire and game_mode != "pvp")):
		return {"target": id, "damage": 0, "killed": false}
	return _damage(id, amount, now, attacker)


func damage_health(id: int, amount: int, now: float, reason: String = "storm") -> Dictionary:
	## Environment HP damage intentionally bypasses shields and spawn immunity.
	var state := get_state(id)
	if match_finished or state.is_empty() or not bool(state.get("alive", false)) or amount <= 0 or amount > 200 or not is_finite(now):
		return {"target": id, "damage": 0, "health_damage": 0, "shield_damage": 0, "killed": false, "reason": reason}
	return _damage(id, amount, now, 0, true, reason)


func create_room(id: int, now: float) -> Dictionary:
	if id <= 1 or peer_rooms.has(id):
		return {"ok": false, "error": "Você já está em uma sala."}
	var code := ""
	for attempt in 64:
		code = ""
		for value in Crypto.new().generate_random_bytes(6):
			code += ALPHABET[int(value) % ALPHABET.length()]
		if not rooms.has(code):
			break
	if rooms.has(code):
		return {"ok": false, "error": "Tente criar a sala novamente."}
	rooms[code] = {"owner": id, "members": {}}
	return join_room(id, code, now)


func join_room(id: int, requested: String, now: float) -> Dictionary:
	var code := requested.strip_edges().to_upper()
	if id <= 1 or peer_rooms.has(id):
		return {"ok": false, "error": "Você já está em uma sala."}
	if code.length() != 6 or not rooms.has(code):
		return {"ok": false, "error": "Sala não encontrada. Confira o código."}
	var members: Dictionary = rooms[code].members
	if members.size() >= MAX_PLAYERS:
		return {"ok": false, "error": "Sala cheia: máximo de 32 jogadores."}
	var slot := 0
	var used: Array = []
	for state in members.values():
		used.append(int(state.slot))
	while slot in used:
		slot += 1
	var position := _spawn(slot)
	members[id] = {"id": id, "slot": slot, "position": position, "yaw": 0.0, "motion": 0,
			"health": MAX_HEALTH, "shield": 0, "respawns_used": 0, "damage_revision": 0, "alive": true, "generation": 0, "last_move": now,
			"last_shot": -100.0, "next_attack_at": 0.0, "last_seq": -1, "respawn_at": 0.0, "protected_until": now + 1.5,
			"ammo": MAGAZINE_SIZE, "reload_until": 0.0, "weapon_id": "rifle",
			"magazines": Catalog.default_magazines(), "reload_weapon": "", "last_melee": -100.0, "squad_id": id, "downed": false,
			"downed_until": 0.0, "revive_by": 0, "revive_at": 0.0, "knocked_by": 0, "kills": 0}
	peer_rooms[id] = code
	return {"ok": true, "code": code, "spawn": position}


func leave_room(id: int) -> Dictionary:
	var code := get_room_code(id)
	if code.is_empty():
		return {"code": "", "members": PackedInt32Array(), "closed": true}
	peer_rooms.erase(id)
	var members: Dictionary = rooms[code].members
	members.erase(id)
	var remaining := PackedInt32Array(members.keys())
	if members.is_empty() and code != PUBLIC_CODE:
		rooms.erase(code)
	elif not members.is_empty() and int(rooms[code].owner) == id:
		rooms[code].owner = int(remaining[0])
	return {"code": code, "members": remaining, "closed": members.is_empty()}


func get_room_code(id: int) -> String:
	return str(peer_rooms.get(id, ""))


func members_for(id: int) -> PackedInt32Array:
	var code := get_room_code(id)
	return PackedInt32Array(rooms[code].members.keys()) if rooms.has(code) else PackedInt32Array()


func get_state(id: int) -> Dictionary:
	var code := get_room_code(id)
	return rooms[code].members.get(id, {}) if rooms.has(code) else {}


func movement(id: int, position: Vector3, yaw: float, motion: int, generation: int, now: float) -> bool:
	var state := get_state(id)
	if match_finished or state.is_empty() or not state.alive or generation != int(state.generation):
		return false
	if not position.is_finite() or not is_finite(yaw) or motion < 0 or motion > 7:
		return false
	if absf(position.x) > map_half_extent - 1.0 or absf(position.z) > map_half_extent - 1.0:
		return false
	var ground: float = float(_height_at.call(position.x, position.z)) if _height_at.is_valid() else 0.0
	var elapsed: float = clampf(now - float(state.last_move), 0.0, 1.0)
	# 0.1.7: orçamento de deslocamento acumulado. Pacotes UDP chegam agrupados;
	# medir cada um pelo intervalo de chegada recusava movimentos legítimos e
	# o cliente era puxado de volta (teletransporte). O orçamento cresce com o
	# tempo real na velocidade máxima, com teto de MOVE_BUDGET_CAP metros.
	var move_speed: float = 12.0 if motion == 7 else MAX_MOVE_SPEED
	var budget_cap := MOVE_BUDGET_CAP
	# 0.1.9: lançado por Granada de Impulso, validada aqui mesmo na autoridade.
	if now < float(state.get("impulse_until", -1.0)):
		move_speed = Impulse.GRACE_SPEED
		budget_cap = Impulse.GRACE_SPEED * 0.5
	var budget: float = minf(float(state.get("move_budget", MOVE_BUDGET_CAP)) + elapsed * move_speed, budget_cap)
	state.last_move = now
	state.move_budget = budget
	var beyond_shore := allow_ocean_travel and maxf(absf(position.x), absf(position.z)) >= 287.0
	if beyond_shore:
		var vertical := position.y - float(state.position.y)
		if vertical > elapsed * 12.0 + 1.5 or vertical < -elapsed * 65.0 - 3.0: return false
	# 0,6 m cobre o erro de amostragem em encostas sem permitir atravessar o chão.
	elif position.y < ground - 0.6 or position.y > ground + MAX_HEIGHT_ABOVE_GROUND:
		return false
	# Horizontal: correr rápido cabe no limite sem tratar queda/rampa como teleporte.
	# A altura continua limitada acima; o servidor tolera quantização e um passo de física.
	var delta_xz := Vector2(position.x - state.position.x, position.z - state.position.z)
	var travelled := delta_xz.length()
	if travelled > budget + MOVE_POSITION_TOLERANCE:
		return false
	state.move_budget = maxf(0.0, budget - travelled)
	state.position = position
	state.yaw = wrapf(yaw, -PI, PI)
	state.motion = motion
	return true


func grant_impulse(id: int, now: float) -> void:
	var state := get_state(id)
	if not state.is_empty() and bool(state.get("alive", false)):
		state.impulse_until = now + Impulse.GRACE_SECONDS


func public_room(id: int, now: float) -> Dictionary:
	if not rooms.has(PUBLIC_CODE):
		rooms[PUBLIC_CODE] = {"owner": 0, "members": {}}
	return join_room(id, PUBLIC_CODE, now)


func equip(id: int, weapon_id: String, now: float) -> bool:
	var state := get_state(id)
	if match_finished or state.is_empty() or not state.alive or not Catalog.is_valid(weapon_id):
		return false
	_finish_reload(state, now)
	if str(state.weapon_id) == weapon_id:
		return true
	state.magazines[str(state.weapon_id)] = int(state.ammo)
	state.reload_until = 0.0
	state.reload_weapon = ""
	state.weapon_id = weapon_id
	state.ammo = int(state.magazines[weapon_id])
	# next_attack_at permanece global: trocar armas não permite ignorar a cadência anterior.
	return true


func request_reload(id: int, now: float) -> bool:
	var state := get_state(id)
	if match_finished or state.is_empty() or not state.alive or str(state.weapon_id) == "melee":
		return false
	_finish_reload(state, now)
	var weapon: Dictionary = Catalog.get_weapon(str(state.weapon_id))
	if int(state.ammo) >= int(weapon.capacity) or float(state.reload_until) > 0.0:
		return false
	if ammo_available.is_valid() and int(ammo_available.call(id, str(state.weapon_id))) <= 0:
		return false
	state.reload_until = now + float(weapon.reload_time)
	state.reload_weapon = str(state.weapon_id)
	return true


func shoot(id: int, direction: Vector3, sequence: int, now: float) -> Dictionary:
	var shooter := get_state(id)
	if match_finished or shooter.is_empty() or not shooter.alive or not direction.is_finite() or not is_finite(now):
		return {"ok": false, "reason": "invalid"}
	if direction.length() < 0.8 or direction.length() > 1.2 or sequence <= int(shooter.last_seq):
		return {"ok": false, "reason": "invalid"}
	if str(shooter.weapon_id) == "melee":
		return melee(id, direction, sequence, now)
	shooter.last_seq = sequence
	_finish_reload(shooter, now)
	if float(shooter.reload_until) > 0.0:
		return {"ok": false, "reason": "reloading"}
	if int(shooter.ammo) <= 0:
		request_reload(id, now)
		return {"ok": false, "reason": "empty"}
	var weapon: Dictionary = Catalog.get_weapon(str(shooter.weapon_id))
	if now < float(shooter.next_attack_at):
		return {"ok": false, "reason": "cooldown"}
	shooter.last_shot = now
	shooter.next_attack_at = now + float(weapon.interval)
	shooter.protected_until = 0.0
	shooter.ammo = int(shooter.ammo) - 1
	shooter.magazines[str(shooter.weapon_id)] = int(shooter.ammo)
	if int(shooter.ammo) == 0:
		request_reload(id, now)
	direction = direction.normalized()
	var origin: Vector3 = shooter.position + Vector3.UP * (0.85 if _crouched(shooter) else 1.35)
	var event := {"ok": true, "shooter": id, "target": 0, "health": 0, "damage": 0,
			"killed": false, "origin": origin, "end": origin + direction * float(weapon.range), "seq": sequence,
			"weapon_id": str(shooter.weapon_id), "hits": [], "melee": false}
	var total_damage: Dictionary = {}
	var headshots: Dictionary = {}
	var hit_positions: Dictionary = {}
	var first_distance := float(weapon.range)
	for pellet in int(weapon.pellets):
		var ray: Vector3 = _spread_direction(direction, float(weapon.spread), pellet, int(weapon.pellets), sequence)
		var hit: Dictionary = _trace(id, origin, ray, float(weapon.range), float(weapon.get("hit_radius_bonus", 0.0)))
		if float(hit.distance) < first_distance:
			first_distance = float(hit.distance)
			event.end = origin + ray * float(hit.distance)
		if int(hit.target) != 0:
			var hit_position: Vector3 = origin + ray * float(hit.distance)
			var victim := get_state(int(hit.target))
			var headshot := hit_position.y - (victim.position as Vector3).y > (0.95 if _crouched(victim) else 1.40)
			var multiplier := float(weapon.get("headshot_multiplier", 2.0)) if headshot else 1.0
			total_damage[int(hit.target)] = int(total_damage.get(int(hit.target), 0)) + maxi(1, roundi(float(Catalog.damage_at_distance(str(shooter.weapon_id), float(hit.distance))) * multiplier))
			headshots[int(hit.target)] = bool(headshots.get(int(hit.target), false)) or headshot
			hit_positions[int(hit.target)] = hit_position
	for target in total_damage:
		var result: Dictionary = _damage(int(target), int(total_damage[target]), now, id)
		result.headshot = bool(headshots.get(target, false))
		if bool(result.get("killed", false)) and not life_events.is_empty():
			var elimination: Dictionary = life_events.back()
			if str(elimination.get("kind", "")) == "kill" and int(elimination.get("target", 0)) == int(target):
				elimination.headshot = bool(result.headshot)
		var hit_position: Vector3 = hit_positions[target]
		result.position = [hit_position.x, hit_position.y, hit_position.z]
		event.hits.append(result)
		if int(event.target) == 0:
			event.target = int(target)
			event.health = int(result.health)
			event.damage = int(result.damage)
			event.killed = bool(result.killed)
	return event


func melee(id: int, direction: Vector3, sequence: int, now: float, heavy: bool = false) -> Dictionary:
	var shooter := get_state(id)
	if match_finished or shooter.is_empty() or not shooter.alive or not direction.is_finite() or not is_finite(now):
		return {"ok": false, "reason": "invalid"}
	if direction.length() < 0.8 or direction.length() > 1.2 or sequence <= int(shooter.last_seq):
		return {"ok": false, "reason": "invalid"}
	shooter.last_seq = sequence
	# 0.2.1: golpe rápido (combo) ou forte; o intervalo de cada um vale para o próximo golpe.
	if now < float(shooter.next_attack_at):
		return {"ok": false, "reason": "cooldown"}
	var combo := not heavy and now < float(shooter.get("knife_combo_until", -1.0))
	shooter.last_melee = now
	shooter.last_shot = now
	shooter.next_attack_at = now + Knife.interval(heavy)
	shooter.knife_combo_until = -1.0 if heavy else now + Knife.COMBO_WINDOW
	shooter.protected_until = 0.0
	var origin: Vector3 = shooter.position + Vector3.UP * (0.70 if _crouched(shooter) else 1.05)
	direction = direction.normalized()
	var target := 0
	var closest := Knife.reach(heavy)
	for other in members_for(id):
		if other == id or _allied(id, other) or (not friendly_fire and game_mode != "pvp") :
			continue
		var candidate := get_state(other)
		if not candidate.alive:
			continue
		var offset: Vector3 = candidate.position + Vector3.UP * (0.70 if _crouched(candidate) else 1.05) - origin
		var distance := offset.length()
		if distance <= 0.0001 or distance > closest or direction.dot(offset / distance) < 0.60:
			continue
		if _world_block.is_valid() and float(_world_block.call(origin, origin + offset)) < distance - 0.10:
			continue
		if _npc_block.is_valid() and float(_npc_block.call(origin, origin + offset)) < distance - 0.10:
			continue
		closest = distance
		target = other
	var event := {"ok": true, "shooter": id, "target": target, "health": 0, "damage": 0,
			"killed": false, "origin": origin, "end": origin + direction * closest, "seq": sequence,
			"weapon_id": "melee", "hits": [], "melee": true, "heavy": heavy, "backstab": false}
	if target != 0:
		var victim := get_state(target)
		var backstab := Knife.is_backstab(shooter.position, victim.position, float(victim.get("yaw", 0.0)))
		var result: Dictionary = _damage(target, Knife.damage(heavy, backstab, combo), now, id)
		event.hits.append(result)
		event.health = int(result.health)
		event.damage = int(result.damage)
		event.killed = bool(result.killed)
		event.backstab = backstab
	return event


static func _crouched(state: Dictionary) -> bool:
	return int(state.get("motion", 0)) in [5, 6, 7]


func _trace(id: int, origin: Vector3, direction: Vector3, max_range: float, hit_radius_bonus: float = 0.0) -> Dictionary:
	var closest := max_range
	if _world_block.is_valid():
		closest = clampf(float(_world_block.call(origin, origin + direction * max_range)), 0.0, max_range)
	if _npc_block.is_valid():
		closest = minf(closest, clampf(float(_npc_block.call(origin, origin + direction * max_range)), 0.0, max_range))
	var target := 0
	for other in members_for(id):
		if other == id or _allied(id, other) or (not friendly_fire and game_mode != "pvp") :
			continue
		var candidate := get_state(other)
		if not candidate.alive:
			continue
		var distance := ray_capsule(origin, direction, candidate.position, 0.33 + hit_radius_bonus, 0.85 if _crouched(candidate) else 1.50)
		if distance >= 0.0 and distance < closest:
			closest = distance
			target = other
	return {"target": target, "distance": closest}


func _allied(a: int, b: int) -> bool:
	var one := get_state(a)
	var two := get_state(b)
	return not one.is_empty() and not two.is_empty() and int(one.get("squad_id", a)) == int(two.get("squad_id", b))


func _can_be_downed(target: int) -> bool:
	for other in members_for(target):
		if other != target and _allied(target, other) and bool(get_state(other).alive):
			return true
	return false


func _damage(target: int, amount: int, now: float, attacker: int = 0, health_only: bool = false, reason: String = "weapon") -> Dictionary:
	if match_finished:
		var frozen := get_state(target)
		return {"target": target, "health": int(frozen.get("health", 0)), "shield": int(frozen.get("shield", 0)), "damage": 0, "shield_damage": 0, "health_damage": 0, "shield_broken": false, "hit_kind": "normal", "killed": false, "downed": false}
	var victim := get_state(target)
	var actual := 0
	var killed := false
	var downed := false
	var shield_damage := 0
	var health_damage := 0
	if not victim.is_empty() and bool(victim.alive) and (health_only or now >= float(victim.protected_until)):
		shield_damage = 0 if health_only else mini(clampi(int(victim.get("shield", 0)), 0, 100), amount)
		victim.shield = maxi(0, int(victim.get("shield", 0)) - shield_damage)
		health_damage = mini(int(victim.health), maxi(0, amount - shield_damage))
		actual = shield_damage + health_damage
		victim.health = maxi(0, int(victim.health) - health_damage)
		if actual > 0:
			victim.damage_revision = int(victim.get("damage_revision", 0)) + 1
		if victim.health == 0:
			victim.alive = false
			victim.motion = 0
			victim.respawn_at = now + RESPAWN_DELAY
			victim.reload_until = 0.0
			victim.reload_weapon = ""
			victim.knocked_by = attacker
			downed = manual_respawn and not permanent_elimination and _can_be_downed(target)
			victim.downed = downed
			victim.downed_until = now + DOWNED_TIME if downed else 0.0
			killed = not downed
			victim.elimination_reason = reason
			life_events.append(_life_event("downed" if downed else "kill", target, attacker, reason, now))
	var at: Vector3 = victim.get("position", Vector3.ZERO)
	return {"target": target, "victim_id": target, "shooter": attacker, "killer_id": attacker, "reason": reason,
		"position": [at.x, at.y, at.z], "health": int(victim.get("health", 0)), "shield": int(victim.get("shield", 0)),
		"damage": actual, "shield_damage": shield_damage, "health_damage": health_damage,
		"shield_broken": shield_damage > 0 and int(victim.get("shield", 0)) == 0,
		"hit_kind": "elimination" if killed else ("shield" if shield_damage > 0 else "normal"), "killed": killed, "downed": downed}


func request_revive(rescuer: int, target: int, now: float) -> bool:
	var one := get_state(rescuer)
	var two := get_state(target)
	if one.is_empty() or two.is_empty() or not bool(one.alive) or not bool(two.get("downed", false)) or not _allied(rescuer, target):
		return false
	if (one.position as Vector3).distance_to(two.position) > 3.0 or now >= float(two.downed_until):
		return false
	if int(two.get("revive_by", 0)) == rescuer and float(two.get("revive_at", 0)) > now:
		return true
	if int(two.get("revive_by", 0)) != 0 and float(two.get("revive_at", 0)) > now:
		return false
	two.revive_by = rescuer
	two.revive_at = now + REVIVE_TIME
	return true


func request_respawn(id: int, now: float) -> bool:
	var state := get_state(id)
	if match_finished or permanent_elimination or state.is_empty() or bool(state.alive) or bool(state.get("downed", false)) or now < float(state.respawn_at) or (respawn_limit >= 0 and int(state.get("respawns_used", 0)) >= respawn_limit):
		return false
	state.respawns_used = int(state.get("respawns_used", 0)) + 1
	_respawn_state(state, now)
	return true


func _respawn_state(state: Dictionary, now: float) -> void:
	state.alive = true
	state.downed = false
	state.downed_until = 0.0
	state.revive_by = 0
	state.revive_at = 0.0
	state.health = MAX_HEALTH
	state.shield = 0
	state.position = _spawn(int(state.slot))
	state.motion = 0
	state.generation = int(state.generation) + 1
	if inventory_respawned.is_valid(): inventory_respawned.call(int(state.id), int(state.generation), now)
	state.protected_until = now + 1.5
	state.last_move = now
	state.magazines = Catalog.default_magazines()
	state.ammo = int(state.magazines[str(state.weapon_id)])
	state.reload_until = 0.0
	state.reload_weapon = ""
	life_events.append({"kind": "spawn", "target": int(state.id), "shooter": 0})


static func _spread_direction(direction: Vector3, spread: float, pellet: int, pellets: int, sequence: int) -> Vector3:
	if spread <= 0.0:
		return direction
	var side: Vector3 = direction.cross(Vector3.UP)
	if side.length_squared() < 0.001:
		side = direction.cross(Vector3.RIGHT)
	side = side.normalized()
	var up: Vector3 = side.cross(direction).normalized()
	# Espalhamento determinístico definido pelo servidor, nunca raios escolhidos pelo cliente.
	var phase := float(posmod(sequence * 73 + pellet * 137, 360)) * PI / 180.0
	var radius := spread * (0.35 + 0.65 * sqrt(float(pellet + 1) / float(pellets)))
	return (direction + side * cos(phase) * radius + up * sin(phase) * radius).normalized()


func tick(now: float) -> PackedInt32Array:
	var respawned := PackedInt32Array()
	for id in peer_rooms.keys():
		var state := get_state(int(id))
		_finish_reload(state, now)
		if bool(state.get("downed", false)):
			var rescuer := get_state(int(state.get("revive_by", 0)))
			if not rescuer.is_empty() and bool(rescuer.alive) and _allied(int(id), int(rescuer.id)) \
					and (rescuer.position as Vector3).distance_to(state.position) <= 3.0:
				if now >= float(state.revive_at) and now < float(state.downed_until):
					state.alive = true
					state.health = 35
					state.downed = false
					state.revive_by = 0
					state.revive_at = 0.0
					state.protected_until = now + 1.0
					state.last_move = now
					life_events.append({"kind": "revive", "target": int(id), "shooter": int(rescuer.id)})
			else:
				state.revive_by = 0
				state.revive_at = 0.0
			if bool(state.downed) and now >= float(state.downed_until):
				state.downed = false
				state.respawn_at = now + RESPAWN_DELAY
				life_events.append(_life_event("kill", int(id), int(state.get("knocked_by", 0)), "bleedout", now))
		if not match_finished and not permanent_elimination and not manual_respawn and not state.alive and now >= float(state.respawn_at) and (respawn_limit < 0 or int(state.get("respawns_used", 0)) < respawn_limit):
			state.respawns_used = int(state.get("respawns_used", 0)) + 1
			_respawn_state(state, now)
			respawned.append(int(id))
	return respawned


func _finish_reload(state: Dictionary, now: float) -> void:
	if state.alive and float(state.reload_until) > 0.0 and now >= float(state.reload_until):
		var needed := int(Catalog.get_weapon(str(state.weapon_id)).capacity) - int(state.ammo)
		var supplied := clampi(int(ammo_take.call(int(state.id), str(state.weapon_id), needed)), 0, needed) if ammo_take.is_valid() else needed
		state.ammo = int(state.ammo) + supplied
		state.magazines[str(state.weapon_id)] = int(state.ammo)
		state.reload_until = 0.0
		state.reload_weapon = ""


func equipment_snapshot(code: String) -> Dictionary:
	var equipment: Dictionary = {}
	if rooms.has(code):
		for state in rooms[code].members.values():
			equipment[int(state.id)] = str(state.weapon_id)
	return equipment


func snapshot(code: String, now: float) -> PackedInt32Array:
	var packet := PackedInt32Array()
	if not rooms.has(code):
		return packet
	for state in rooms[code].members.values():
		var at: Vector3 = state.position
		packet.append_array(PackedInt32Array([int(state.id), roundi(at.x * 100.0), roundi(at.y * 100.0),
				roundi(at.z * 100.0), roundi(float(state.yaw) * 1000.0), int(state.motion), int(state.health),
				1 if state.alive else 0, int(state.generation), maxi(0, ceili((float(state.respawn_at) - now) * 1000.0))]))
	return packet


func _spawn(slot: int) -> Vector3:
	var point: Vector2 = SPAWNS[slot % SPAWNS.size()]
	if slot >= SPAWNS.size():
		var angle := float(slot) * 2.399963
		point = Vector2(cos(angle), sin(angle)) * (15.0 + floorf(float(slot) / 6.0) * 5.0)
	var height: float = float(_height_at.call(point.x, point.y)) if _height_at.is_valid() else 0.0
	return Vector3(point.x, height + 0.05, point.y)


static func ray_capsule(origin: Vector3, direction: Vector3, feet: Vector3, radius: float, top: float) -> float:
	var nearest := INF
	var relative := origin - feet
	var a: float = direction.x * direction.x + direction.z * direction.z
	var b: float = 2.0 * (relative.x * direction.x + relative.z * direction.z)
	var c: float = relative.x * relative.x + relative.z * relative.z - radius * radius
	var discriminant: float = b * b - 4.0 * a * c
	if a > 0.00001 and discriminant >= 0.0:
		for distance in [(-b - sqrt(discriminant)) / (2.0 * a), (-b + sqrt(discriminant)) / (2.0 * a)]:
			var height: float = relative.y + float(distance) * direction.y
			if distance >= 0.0 and height >= radius and height <= top:
				nearest = minf(nearest, distance)
	for height in [radius, top]:
		var offset: Vector3 = origin - feet - Vector3.UP * float(height)
		var projection: float = offset.dot(direction)
		var delta: float = projection * projection - offset.length_squared() + radius * radius
		if delta >= 0.0:
			var distance: float = -projection - sqrt(delta)
			if distance >= 0.0:
				nearest = minf(nearest, distance)
	return -1.0 if is_inf(nearest) else nearest


func eliminate_player(id: int, now: float, attacker: int = 0, reason: String = "ocean") -> bool:
	var state := get_state(id)
	if match_finished or state.is_empty() or (not bool(state.get("alive", false)) and not bool(state.get("downed", false))):
		return false
	state.health = 0
	state.shield = 0
	state.alive = false
	state.downed = false
	state.motion = 0
	state.reload_until = 0.0
	state.reload_weapon = ""
	state.respawn_at = now + RESPAWN_DELAY
	state.damage_revision = int(state.get("damage_revision", 0)) + 1
	state.elimination_reason = reason
	state.knocked_by = attacker
	life_events.append(_life_event("kill", id, attacker, reason, now))
	return true


func respawns_left(id: int) -> int:
	if permanent_elimination or match_finished:
		return 0
	return maxi(0, respawn_limit - int(get_state(id).get("respawns_used", 0))) if respawn_limit >= 0 else -1


func _life_event(kind: String, target: int, attacker: int, reason: String = "", now: float = 0.0) -> Dictionary:
	_life_serial += 1
	var state := get_state(target)
	var at: Vector3 = state.get("position", Vector3.ZERO)
	if kind == "kill" and inventory_eliminated.is_valid():
		inventory_eliminated.call(target, int(state.get("generation", 0)), now, str(_life_serial))
	if kind == "kill" and attacker != 0 and attacker != target:
		var killer := get_state(attacker)
		if not killer.is_empty(): killer.kills = int(killer.get("kills", 0)) + 1
	return {"event_id": _life_serial, "kind": kind, "target": target, "victim_id": target,
		"shooter": attacker, "killer_id": attacker, "position": [at.x, at.y, at.z], "reason": reason}
