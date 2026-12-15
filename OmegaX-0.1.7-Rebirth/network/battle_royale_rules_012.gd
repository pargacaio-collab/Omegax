class_name BattleRoyaleRules012
extends RefCounted
## Autoridade da partida. Compartilha jogadores, armas e itens com os registros
## existentes; bots nunca inventam dano, munição, loot ou vitórias.

const Knife = preload("res://scripts/knife_combat_021.gd")
const Impulse = preload("res://scripts/impulse_grenade_019.gd")
const Weapons = preload("res://scripts/weapon_catalog.gd")
const Cosmetics = preload("res://scripts/cosmetic_catalog.gd")
const Items = preload("res://scripts/item_catalog_011.gd")
const Storm = preload("res://network/storm_rules_012.gd")
const BotNames = preload("res://scripts/bot_nicknames_012.gd")
const FlightMotion = preload("res://scripts/flight_motion_012.gd")
const Coast = preload("res://scripts/coastline_012.gd")
const BOT_ID_START := 100001
const MAX_BOTS := 25
const MAX_ACTORS := 32
const DIFFICULTIES := {
	"easy": {"reaction": 1.10, "spread": 0.024, "range": 55.0, "speed": 3.7, "turn_speed": 2.2, "fov": 110.0, "range_scale": 0.75},
	"normal": {"reaction": 0.70, "spread": 0.016, "range": 75.0, "speed": 4.6, "turn_speed": 3.1, "fov": 120.0, "range_scale": 1.0},
	"hard": {"reaction": 0.42, "spread": 0.010, "range": 100.0, "speed": 5.2, "turn_speed": 4.2, "fov": 130.0, "range_scale": 1.22}}
const BOT_WEAPON_RANGE := {"melee": 2.1, "rifle": 48.0, "smg": 26.0, "shotgun": 16.0, "sniper": 80.0, "heavy": 38.0,
	"dmr": 62.0, "tactical_shotgun": 15.0, "compact_smg": 22.0}
## 0.1.9: distância em que cada arma é mais forte. O bot avança atirando quando
## está longe demais e recua (sniper/fuzil) quando o inimigo encosta.
const BOT_PREFERRED_DISTANCE := {"melee": 1.6, "shotgun": 7.0, "smg": 12.0, "heavy": 20.0, "rifle": 28.0, "sniper": 55.0,
	"dmr": 38.0, "tactical_shotgun": 6.0, "compact_smg": 10.0}

var config := {"intro_seconds": 3.0, "jump_countdown": 5.0, "ship_speed": 14.0,
	"ship_altitude": 110.0, "ship_departure_distance": 2600.0, "fall_gravity": 10.0, "fall_speed": 18.0,
	"glide_speed": 3.0, "horizontal_accel":14.0,"glide_brake":18.0, "fall_horizontal": 10.0, "glide_horizontal": 16.0,
	"auto_glide_height": 30.0, "retract_height": 40.0, "bot_think_interval": 0.25, "bot_grenade_chance": 0.06}
var match_id := ""
var phase := "idle"
var actors: Dictionary = {}
var result: Dictionary = {}
var route: Dictionary = {}
var difficulty := "normal"
var registry: RefCounted
var stage: RefCounted
var room_code := ""
var _callbacks: Dictionary = {}
var _random := RandomNumberGenerator.new()
var _started_at := 0.0
var _flight_started_at := 0.0
var _now := 0.0
var _seed := 0
var _events: Array = []
var _sequence := 0
var _elimination_order: Array = []
var _height_cache: Dictionary = {}
var _safe_cache: Dictionary = {}
var _initial_factions := 0
var _navigation := AStar3D.new()
var _navigation_points: Array[Vector3] = []
var _navigation_built := false
var navigation_loaded_from_cache := false
var navigation_queries := 0
var _navigation_tick := -1
var _navigation_links: Dictionary = {}
const NavigationEndpoint015 = preload("res://scripts/navigation_endpoint_015.gd")
const NAVIGATION_BUDGET_USEC := 2000
const NAVIGATION_MAX_SAMPLES := 192
var _navigation_jobs: Dictionary = {}
var _navigation_queue: Array[int] = []
var _navigation_cursor := 0
var navigation_work_usec := 0
var navigation_work_samples := 0
var navigation_max_wait := 0.0
var navigation_jobs_finished := 0
var _perception_cells: Dictionary = {}
var _perception_tick := -1
var _perception_active := false
const NavigationCache015 = preload("res://scripts/navigation_cache_015.gd")
var storm: RefCounted = Storm.new()
var _used_nicks: Dictionary = {}
var _spectator_targets: Dictionary = {}


func configure(player_registry: RefCounted, item_authority: RefCounted, code: String,
		seed_value: int, selected_difficulty: String = "normal", callbacks: Dictionary = {}) -> void:
	registry = player_registry
	stage = item_authority
	registry.inventory_eliminated = stage.on_player_eliminated
	room_code = code
	_seed = seed_value
	_random.seed = seed_value
	difficulty = selected_difficulty if DIFFICULTIES.has(selected_difficulty) else "normal"
	_callbacks = callbacks.duplicate()
	storm.configure(seed_value, _height, _safe, "battle_royale", callbacks.get("storm_config", {}))
	actors.clear()
	_spectator_targets.clear()
	result.clear()
	phase = "idle"
	_height_cache.clear()
	_safe_cache.clear()
	_navigation_built = false
	navigation_loaded_from_cache = false
	navigation_queries = 0
	_navigation_tick = -1
	_navigation_links.clear()
	_navigation_jobs.clear()
	_navigation_queue.clear()
	_navigation_cursor = 0
	_perception_cells.clear()
	_perception_tick = -1
	_navigation.clear()
	_navigation_points.clear()
	if not registry.ammo_take.is_valid(): registry.ammo_take = _take_ammo
	if not registry.ammo_available.is_valid(): registry.ammo_available = _ammo_available
	# Installing a matching baked graph needs only static terrain data. Do this
	# while loading; a cache miss must still wait for registered physics bodies.
	if str(_callbacks.get("navigation_cache_id", "")) == NavigationCache015.MAP_ID: _build_navigation(true)


func start(now: float, human_ids: Array = [], bot_count: int = MAX_BOTS) -> void:
	if registry == null or stage == null or not registry.rooms.has(room_code) or not is_finite(now):
		return
	# A new domain instance is normally used on replay; never re-add old bots.
	for id in actors:
		if bool(actors[id].bot):
			registry.leave_room(int(id))
			stage.remove_player(int(id))
	actors.clear()
	_spectator_targets.clear()
	_navigation_jobs.clear()
	_navigation_queue.clear()
	_navigation_cursor = 0
	_navigation_tick = -1
	navigation_max_wait = 0.0
	navigation_jobs_finished = 0
	_events.clear()
	_elimination_order.clear()
	result.clear()
	_started_at = now
	_flight_started_at = now + float(config.intro_seconds)
	_now = now
	_sequence = 0
	_used_nicks.clear()
	for human in human_ids:
		_used_nicks[str(registry.get_state(int(human)).get("nick", "Jogador")).to_lower()] = true
	storm.configure(_seed, _height, _safe, "battle_royale", _callbacks.get("storm_config", {}))
	storm.start(now)
	match_id = "br_%d_%d_%d" % [_seed, roundi(now * 1000), _random.randi()]
	stage.begin_elimination_match(match_id)
	phase = "intro"
	registry.manual_respawn = true
	registry.friendly_fire = true
	if "game_mode" in registry: registry.game_mode = "battle_royale"
	if "permanent_elimination" in registry: registry.permanent_elimination = true
	if "match_finished" in registry: registry.match_finished = false
	if human_ids.is_empty():
		for id in registry.rooms[room_code].members:
			if int(id) < BOT_ID_START: human_ids.append(int(id))
	for id in human_ids:
		_used_nicks[str(registry.get_state(int(id)).get("nick", "Jogador")).to_lower()] = true
		if not registry.get_state(int(id)).is_empty(): _add_actor(int(id), false, now)
	var count := mini(clampi(bot_count, 0, MAX_BOTS), MAX_ACTORS - actors.size())
	for index in count:
		var id := BOT_ID_START + index
		if registry.get_state(id).is_empty():
			var joined: Dictionary = registry.join_room(id, room_code, now)
			if not bool(joined.get("ok", false)): continue
		_add_actor(id, true, now)
	var teams := {}
	for id in actors: teams[int(registry.get_state(int(id)).get("squad_id", id))] = true
	_initial_factions = teams.size()
	_make_route()
	for id in actors:
		actors[id].landing = _landing_point(int(id))
		_set_position(int(id), route.start)
	_events.append({"kind": "battle_started", "match_id": match_id, "total": actors.size()})


func _add_actor(id: int, is_bot: bool, now: float) -> void:
	var state: Dictionary = registry.get_state(id)
	state.health = 100
	state.shield = 0
	state.alive = true
	state.downed = false
	state.reload_until = 0.0
	state.reload_weapon = ""
	state.weapon_id = ""
	state.ammo = 0
	state.protected_until = now
	state.respawn_at = INF
	state.kills = 0
	state.next_attack_at = 0.0
	state.knocked_by = 0
	state.elimination_reason = ""
	for key in state.magazines: state.magazines[key] = 0
	stage.ensure_player(id, state)
	var inventory: RefCounted = stage.inventories[id]
	inventory.reset_empty()
	var skin := str(state.get("skin", "mr_shadow"))
	if is_bot: skin = str(Cosmetics.SKINS[posmod(id - BOT_ID_START + _seed, Cosmetics.SKINS.size())].id)
	var nick := BotNames.generate(_random, _used_nicks) if is_bot else str(state.get("nick", "Jogador"))
	state.nick = nick
	state.skin = skin
	var glider_color := str(state.get("glider_color", "violet"))
	if is_bot: glider_color = str(Cosmetics.GLIDER_COLORS[posmod(id + _seed, Cosmetics.GLIDER_COLORS.size())].id)
	state.glider_color = glider_color
	actors[id] = {"id": id, "bot": is_bot, "skin": skin, "glider_color": glider_color, "nick": nick,
		"flight_state": "ship", "velocity": Vector3.ZERO, "steer": Vector2.ZERO, "ground_fall": false,
		"landing": Vector3.ZERO, "jump_fraction": _random.randf_range(0.12, 0.84),
		"next_think": now + float((id % 25)) * 0.01, "target": 0, "target_seen_at": -100.0,
		"goal": Vector3.ZERO, "goal_id": 0, "goal_kind": "", "stuck": 0.0,
		"ai_state": "land", "personality": ["aggressive", "defensive", "explorer", "long_range"][posmod(id + _seed, 4)],
		"cover_goal": Vector3.INF, "cover_until": 0.0, "next_cover_at": 0.0,
		"heard_position": Vector3.INF, "heard_at": -100.0, "heard_events": {}, "next_footstep_hear": 0.0,
		"last_seen": Vector3.INF, "last_seen_at": -100.0, "patrol_index": id % 25, "patrol_distance": INF, "patrol_progress": now, "last_patrol_index": -1,
		"resource_progress": -100.0, "resource_distance": INF, "rejected_goals": {}, "nav_path": PackedVector3Array(), "nav_goal": Vector3.INF, "nav_until": 0.0, "nav_failed": 0.0,
		"move_intent": false, "move_target": Vector3.ZERO, "move_scale": 1.0, "move_face_target": true, "move_reason": "",
		"path_progress_at": now, "path_progress_point": state.position, "path_progress_distance": INF, "path_index": 0, "patrol_goal": Vector3.INF, "goal_locked_until": 0.0,
		"last_position": state.position, "avoid_sign": 1.0 if id % 2 == 0 else -1.0,
		"kills": 0, "placement": 0, "eliminated_at": 0.0, "elimination_reason": "", "recorded_dead": false,
		"killer_id": 0, "killer_nick": "", "elimination_id": "", "elimination_position": Vector3.ZERO}
	stage.revision += 1


func _make_route() -> void:
	var angle := _random.randf() * TAU
	var direction := Vector3(cos(angle), 0, sin(angle))
	var side := Vector3(-direction.z, 0, direction.x)
	var offset := side * _random.randf_range(-72.0, 72.0)
	var altitude := float(config.ship_altitude)
	for index in 15:
		var point := offset + direction * lerpf(-250, 250, float(index) / 14.0)
		altitude = maxf(altitude, _height(point.x, point.z) + 65.0)
	var from := offset - direction * 355.0
	var to := offset + direction * 355.0
	from.y = altitude
	to.y = altitude
	# The last automatic exit lies above accessible land, before the water.
	# Departure of the empty ship is independent from passenger transport.
	var drop_progress := 0.65
	for sample in range(185,100,-1):
		var progress := float(sample)/200.0
		var point := from.lerp(to,progress)
		# 0.2.1: o salto real cai até um passo depois; o ponto à frente também é terra.
		var ahead := from.lerp(to,progress+0.005)
		if Coast.contains(point.x,point.z,18.0) and Coast.contains(ahead.x,ahead.z,18.0) and _safe(point.x,point.z):
			drop_progress=progress
			break
	route = {"start": from, "end": to, "altitude": altitude, "speed": float(config.ship_speed),
		"position": from, "progress": 0.0, "distance":0.0,"started_at":_flight_started_at,
		"drop_progress":drop_progress,"drop_position":from.lerp(to,drop_progress),
		"departure_distance":float(config.ship_departure_distance),"ship_visible":true,
		"jump_enabled": false, "countdown": float(config.intro_seconds) + float(config.jump_countdown)}


func action(id: int, request: Dictionary, now: float) -> Dictionary:
	if phase in ["idle", "finished"] or not actors.has(id) or not bool(registry.get_state(id).get("alive", false)):
		return {"ok": false, "error": "Participante indisponível.", "events": []}
	var actor: Dictionary = actors[id]
	var kind := str(request.get("type", ""))
	if kind == "jump":
		if str(actor.flight_state) != "ship" or not bool(route.get("jump_enabled", false)):
			return {"ok": false, "error": "Salto ainda indisponível.", "events": []}
		_jump(id, now)
	elif kind == "steer":
		var direction: Variant = request.get("direction", [])
		if not direction is Array or direction.size() != 2 or not _number(direction[0]) or not _number(direction[1]):
			return {"ok": false, "error": "Direção inválida.", "events": []}
		var vector := Vector2(float(direction[0]), float(direction[1]))
		if not vector.is_finite() or vector.length_squared() > 1.05:
			return {"ok": false, "error": "Direção inválida.", "events": []}
		actor.steer = vector.limit_length()
	elif kind == "glider":
		if str(actor.flight_state) not in ["fall", "glide"]:
			return {"ok": false, "error": "Planador somente durante a queda.", "events": []}
		var enable := bool(request.get("enabled", true))
		var at: Vector3 = registry.get_state(id).position
		if not enable and at.y - _height(at.x, at.z) < float(config.retract_height):
			return {"ok": false, "error": "Altura insuficiente para recolher.", "events": []}
		actor.flight_state = "glide" if enable else "fall"
		_events.append({"kind": "glider_changed", "player": id, "enabled": enable})
	elif kind == "land":
		if str(actor.flight_state) == "ground": return {"ok":true,"events":[]}
		if not _confirm_landing(id,request.get("position",null)):
			return {"ok":false,"error":"Pouso ainda não confirmado pela colisão.","events":[]}
	else:
		return {"ok": false, "error": "Ação desconhecida.", "events": []}
	return {"ok": true, "events": []}


func _confirm_landing(id: int, raw: Variant) -> bool:
	var actor: Dictionary = actors[id]
	if str(actor.flight_state) not in ["fall","glide"]: return false
	if not (raw is Vector3 or (raw is Array and raw.size()==3 and raw.all(_number))): return false
	var point: Vector3 = raw if raw is Vector3 else Vector3(float(raw[0]),float(raw[1]),float(raw[2]))
	var at: Vector3 = registry.get_state(id).position
	if not point.is_finite() or point.distance_to(at)>8.0 or Vector2(point.x-at.x,point.z-at.z).length()>4.0 or point.y>at.y+1.0 or _touches_ocean(point): return false
	var support := _height(point.x,point.z)
	# A reported collision can be on a roof/rock above the terrain. Validate the
	# actual support and the route to it; never trust a client's airborne point.
	var from: Vector3 = point+Vector3.UP*0.8
	var to: Vector3 = point-Vector3.UP*0.35
	var distance := _blocked_distance(from,to)
	if distance<from.distance_to(to)-0.01: support=maxf(support,from.y-distance)
	if absf(point.y-support)>0.25 or not _segment_clear(at+Vector3.UP*0.8,point+Vector3.UP*0.8): return false
	actor.flight_state="ground"
	actor.ground_fall=false
	actor.velocity=Vector3.ZERO
	point.y=support+0.05
	_set_position(id,point)
	_events.append({"kind":"landed","player":id,"position":_array(point)})
	return true


## include_bots=false: o mundo avança, mas os bots ficam para step_bots() (0.2.1),
## que reparte o trabalho deles em vários quadros e evita picos de processador.
func step(delta: float, now: float, include_bots := true) -> Array:
	if phase == "idle" or not is_finite(delta) or not is_finite(now) or delta < 0:
		return []
	_now = now
	_height_cache.clear()
	_safe_cache.clear()
	if phase == "finished":
		var final_events := _events
		_events = []
		return final_events
	var dt := minf(delta, 0.25)
	_prepare_perception()
	_tick_storm(dt, now)
	if phase == "finished":
		var final_events := _events
		_events = []
		return final_events
	if now >= _flight_started_at:
		if phase == "intro": phase = "transport"
		var length := (route.start as Vector3).distance_to(route.end)
		var distance := maxf(0.0,(now-_flight_started_at)*float(config.ship_speed))
		var direction := ((route.end as Vector3)-(route.start as Vector3)).normalized()
		route.distance = distance
		route.started_at = _flight_started_at
		route.progress = clampf(distance/maxf(1.0,length),0.0,1.0)
		route.position = (route.start as Vector3)+direction*distance
		route.ship_visible = distance < length+float(route.departure_distance)
		route.jump_enabled = now >= _flight_started_at + float(config.jump_countdown)
		route.countdown = maxf(0, _flight_started_at + float(config.jump_countdown) - now)
		if float(route.progress) >= float(route.drop_progress): phase = "active"
	else:
		route.countdown = _flight_started_at + float(config.jump_countdown) - now
	for id in actors:
		var state: Dictionary = registry.get_state(int(id))
		if state.is_empty():
			if not bool(actors[id].recorded_dead): _record_elimination(int(id), "disconnected", now)
			continue
		if not bool(state.alive):
			if not bool(actors[id].recorded_dead): _record_elimination(int(id), str(state.get("elimination_reason", "combat")) if not str(state.get("elimination_reason", "")).is_empty() else "combat", now)
			continue
		var actor: Dictionary = actors[id]
		actor.last_position = state.position
		if str(actor.flight_state) == "ship":
			_set_position(int(id), route.position)
			if float(route.progress) >= float(route.drop_progress):
				_jump(int(id),now,true)
			elif bool(route.jump_enabled) and bool(actor.bot) and float(route.progress) >= float(actor.jump_fraction):
				_jump(int(id), now)
		elif bool(actor.get("ground_fall", false)):
			_tick_short_bot_fall(int(id), dt, now)
		elif str(actor.flight_state) in ["fall", "glide"]:
			_tick_flight(int(id), dt, now)
		elif bool(actor.bot):
			if include_bots: _tick_bot(int(id), dt, now)
		if _touches_ocean(state.position) and str(actor.flight_state) != "ship":
			eliminate(int(id), "ocean", now)
	_perception_active = false
	_check_victory(now)
	var events := _events
	_events = []
	return events


## 0.2.1: avança só a fatia `slice` (de `slices`) dos bots no chão, com o mesmo
## dt e instante do passo do mundo. Cada bot entra em exatamente uma fatia.
func step_bots(slice: int, slices: int, delta: float, now: float) -> Array:
	if phase in ["idle", "finished"] or not is_finite(delta) or not is_finite(now) or delta < 0 or slices < 1:
		return []
	_now = now
	# Alturas/áreas seguras do mesmo passo valem para todas as fatias (step() limpa).
	_prepare_perception()
	var dt := minf(delta, 0.25)
	var index := 0
	for id in actors:
		var actor: Dictionary = actors[id]
		if not bool(actor.bot): continue
		index += 1
		if (index - 1) % slices != slice: continue
		var state: Dictionary = registry.get_state(int(id))
		if state.is_empty() or not bool(state.alive): continue
		if str(actor.flight_state) in ["ship", "fall", "glide"] or bool(actor.get("ground_fall", false)): continue
		_tick_bot(int(id), dt, now)
	_perception_active = false
	var events := _events
	_events = []
	return events


func _tick_storm(dt: float, now: float) -> void:
	var players := {}
	for id in actors:
		players[id] = registry.get_state(int(id))
	var damages: Array = storm.step(dt, now, players, actors)
	# Resolve the weakest health first; equal health resolves from the farthest
	# edge inward. Stop immediately on a winner, including a shared final tick.
	damages.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var one: Dictionary = registry.get_state(int(a.target))
		var two: Dictionary = registry.get_state(int(b.target))
		if int(one.get("health", 0)) != int(two.get("health", 0)):
			return int(one.get("health", 0)) < int(two.get("health", 0))
		var p: Vector3 = one.get("position", Vector3.ZERO)
		var q: Vector3 = two.get("position", Vector3.ZERO)
		return Vector2(p.x, p.z).distance_squared_to(storm.center) > Vector2(q.x, q.z).distance_squared_to(storm.center))
	for damage in damages:
		if phase == "finished": break
		var id := int(damage.target)
		var hit: Dictionary = registry.damage_health(id, int(damage.damage), now, "storm")
		if int(hit.get("damage", 0)) <= 0: continue
		hit.merge(damage, false)
		hit.kind = "storm_damage"
		_events.append(hit)
		if not bool(registry.get_state(id).get("alive", false)):
			_record_elimination(id, "storm", now)
			_check_victory(now)


func _jump(id: int, now: float, automatic := false) -> void:
	var actor: Dictionary = actors[id]
	actor.flight_state = "fall"
	actor.velocity = Vector3(0, -1.0, 0)
	actor.ground_fall = false
	# Both manual and automatic exits originate at the ship at command time.
	# drop_position is the safe trigger threshold, not a historical spawn point.
	# A 10 Hz tick can already have travelled past it when auto-eject runs.
	var direction := ((route.end as Vector3) - (route.start as Vector3)).normalized()
	var point: Vector3 = (route.start as Vector3) + direction * maxf(0.0, now - _flight_started_at) * float(config.ship_speed)
	_set_position(id,point)
	_events.append({"kind": "jumped", "player": id, "position": _array(point), "at": now,"automatic":automatic})


func _tick_flight(id: int, dt: float, now: float) -> void:
	var actor: Dictionary = actors[id]
	var state: Dictionary = registry.get_state(id)
	var at: Vector3 = state.position
	var floor_y := _height(at.x, at.z)
	if str(actor.flight_state) == "fall" and at.y - floor_y <= float(config.auto_glide_height):
		actor.flight_state = "glide"
		_events.append({"kind": "glider_changed", "player": id, "enabled": true, "automatic": true})
	var steer: Vector2 = actor.steer
	if bool(actor.bot):
		var target: Vector3 = actor.landing
		# Reduz a aproximação do pouso; normalizar toda distância fazia o bot
		# ultrapassar o ponto e inverter a direção de um snapshot para o outro.
		steer = (Vector2(target.x - at.x, target.z - at.z)/8.0).limit_length()
		if at.y - floor_y < 65.0: actor.flight_state = "glide"
	var gliding := str(actor.flight_state) == "glide"
	var velocity := FlightMotion.advance(actor.velocity,steer,gliding,dt,{"fall_max":config.fall_speed,"glide_descend":config.glide_speed,
		"fall_horizontal":config.fall_horizontal,"glide_horizontal":config.glide_horizontal,"gravity":config.fall_gravity,
		"horizontal_accel":config.horizontal_accel,"glide_brake":config.glide_brake})
	var next := at + ((actor.velocity as Vector3) + velocity) * (0.5 * dt)
	if absf(next.x) > 355.0 or absf(next.z) > 355.0:
		next.x = clampf(next.x, -355, 355)
		next.z = clampf(next.z, -355, 355)
	var next_floor := _height(next.x, next.z)
	# Probe the feet through the full swept descent: roofs and stone ledges are
	# valid physical landings even when the terrain height lies much lower.
	if velocity.y < 0.0:
		var probe_from := at + Vector3.UP * 0.12
		var probe_to := next + Vector3.UP * 0.12
		var distance := probe_from.distance_to(probe_to)
		var block := _blocked_distance(probe_from, probe_to)
		if distance > 0.001 and block < distance - 0.001:
			var hit := probe_from.lerp(probe_to, clampf(block / distance, 0, 1))
			next_floor = maxf(next_floor, hit.y)
	if not _segment_clear(at + Vector3.UP * 0.7, next + Vector3.UP * 0.7):
		next.x = at.x
		next.z = at.z
		velocity.x = 0
		velocity.z = 0
	if next.y <= next_floor + 0.05:
		next.y = next_floor + 0.05
		velocity = Vector3.ZERO
		actor.flight_state = "ground"
		_events.append({"kind": "landed", "player": id, "position": _array(next)})
	actor.velocity = velocity
	if steer.length_squared() > 0.001: state.yaw = atan2(-steer.x, -steer.y)
	_set_position(id, next)
	state.motion = 3 if str(actor.flight_state) == "fall" else 0


func validate_motion(id: int, point: Vector3, now: float) -> bool:
	if not actors.has(id) or not point.is_finite() or not is_finite(now): return false
	var state: Dictionary = registry.get_state(id)
	if state.is_empty() or not bool(state.alive) or phase == "finished": return false
	if str(actors[id].flight_state) == "ground": return true
	# Input steering advances the server. Movement packets are only a bounded
	# prediction check and can never teleport the ship or grant a higher altitude.
	return point.distance_to(state.position) <= 14.0


func is_airborne(id: int) -> bool:
	return actors.has(id) and str(actors[id].flight_state) in ["ship", "fall", "glide"]


func can_attack(id: int) -> bool:
	return phase not in ["idle", "intro", "finished"] and actors.has(id) and str(actors[id].flight_state) == "ground" and bool(registry.get_state(id).get("alive", false))


func eliminate(id: int, reason: String, now: float, attacker: int = 0) -> bool:
	var state: Dictionary = registry.get_state(id)
	if phase == "finished" or bool(registry.get("match_finished")): return false
	if state.is_empty() or not bool(state.get("alive", false)) or not actors.has(id): return false
	if registry.has_method("eliminate_player"):
		registry.eliminate_player(id, now, attacker, reason)
	else:
		state.health = 0
		state.shield = 0
		state.alive = false
		registry.life_events.append({"kind": "kill", "target": id, "shooter": attacker, "reason": reason})
	state.downed = false
	state.respawn_at = INF
	state.reload_until = 0.0
	_record_elimination(id, reason, now)
	return true


func _record_elimination(id: int, reason: String, now: float) -> void:
	if not actors.has(id) or bool(actors[id].recorded_dead): return
	var actor: Dictionary = actors[id]
	actor.recorded_dead = true
	actor.flight_state = "eliminated"
	actor.velocity = Vector3.ZERO
	actor.eliminated_at = now
	actor.elimination_reason = reason
	actor.elimination_id = "%s:%d" % [match_id, id]
	var current_state: Dictionary = registry.get_state(id)
	actor.elimination_position = current_state.get("position", actor.last_position)
	actor.killer_id = int(current_state.get("knocked_by", 0))
	actor.killer_nick = str(actors.get(int(actor.killer_id), {}).get("nick", ""))
	_elimination_order.append(id)
	actor.placement = actors.size() - _elimination_order.size() + 1
	var state: Dictionary = registry.get_state(id)
	if not state.is_empty():
		state.downed = false
		state.respawn_at = INF
		for event in stage.on_player_eliminated(id, int(state.get("generation", 0)), now, str(actor.elimination_id)):
			_events.append({"kind": "stage_event", "data": event})
	var killer := int(state.get("knocked_by", 0))
	if killer != id and actors.has(killer): actors[killer].kills = int(actors[killer].kills) + 1
	_events.append({"kind": "battle_eliminated", "player": id, "placement": actor.placement, "reason": reason, "match_id": match_id, "killer_id": actor.killer_id, "killer_nick": actor.killer_nick, "elimination_id": actor.elimination_id, "elimination_position": _array(actor.elimination_position), "eliminated_at": now, "eliminated": true, "global_finished": false})


func _check_victory(now: float) -> void:
	if actors.size() < 2 or _initial_factions < 2 or phase == "finished": return
	var alive_ids: Array = []
	var squads := {}
	for id in actors:
		var state: Dictionary = registry.get_state(int(id))
		if not state.is_empty() and bool(state.get("alive", false)):
			alive_ids.append(int(id))
			squads[int(state.get("squad_id", id))] = true
	if alive_ids.size() > 1 and squads.size() > 1: return
	phase = "finished"
	storm.stop(now)
	for id in alive_ids: actors[id].placement = 1
	result = {"match_id": match_id, "mode": "battle_royale", "finished": true, "global_finished": true,
		"winner_ids": alive_ids, "survival_seconds": maxf(0, now - _started_at), "total": actors.size(),
		"reason": "last_survivor" if alive_ids.size() == 1 else ("last_team" if not alive_ids.is_empty() else "no_survivors")}
	if "match_finished" in registry: registry.match_finished = true
	_events.append({"kind": "match_finished", "result": result.duplicate(true)})


func result_for(id: int) -> Dictionary:
	if not actors.has(id): return {}
	var actor: Dictionary = actors[id]
	var data := result.duplicate(true)
	var eliminated := bool(actor.recorded_dead)
	if data.is_empty():
		data = {"match_id": match_id, "mode": "battle_royale", "finished": eliminated, "total": actors.size(), "winner_ids": [], "reason": actor.elimination_reason}
	data.global_finished = phase == "finished"
	data.eliminated = eliminated
	data.killer_id = int(actor.killer_id)
	data.killer_nick = str(actor.killer_nick)
	data.elimination_id = str(actor.elimination_id)
	data.elimination_position = _array(actor.elimination_position)
	data.eliminated_at = float(actor.eliminated_at)
	data.victory = id in data.get("winner_ids", [])
	data.won = data.victory
	data.placement = int(actor.placement)
	data.kills = int(actor.kills)
	data.survival_seconds = maxf(0, (float(actor.eliminated_at) if eliminated else _now) - _started_at)
	return data


func _spectator_inventory(viewer: int, now: float) -> Dictionary:
	# Alive clients never receive opponents' private inventory. The authority,
	# rather than a client request, resolves the observed elimination chain.
	if viewer <= 0 or not actors.has(viewer) or phase == "finished" or bool(registry.get_state(viewer).get("alive", false)):
		_spectator_targets.erase(viewer)
		return {}
	var next := int(_spectator_targets.get(viewer, viewer))
	var seen: Dictionary = {}
	while next > 0 and not seen.has(next):
		seen[next] = true
		if next != viewer and actors.has(next) and bool(registry.get_state(next).get("alive", false)): break
		var killer := int(actors.get(next, {}).get("killer_id", 0))
		next = killer if killer > 0 else int(registry.get_state(next).get("knocked_by", 0))
	if next <= 0 or seen.has(next) and not bool(registry.get_state(next).get("alive", false)):
		next = 0
		var ids: Array = actors.keys()
		ids.sort()
		for id in ids:
			if int(id) != viewer and bool(registry.get_state(int(id)).get("alive", false)):
				next = int(id)
				break
	if next <= 0 or not stage.inventories.has(next): return {}
	_spectator_targets[viewer] = next
	var inventory: RefCounted = stage.inventories[next]
	var state: Dictionary = registry.get_state(next)
	var slots: Array = inventory.snapshot()
	var selected := clampi(int(inventory.selected), 0, slots.size() - 1)
	var current: Dictionary = slots[selected]
	var magazine := int(current.get("magazine", 0))
	if str(current.get("id", "")) == str(state.get("weapon_id", "")):
		magazine = int(state.get("ammo", magazine))
		if not current.is_empty(): current.magazine = magazine
	var reload_remaining := maxf(0.0, float(state.get("reload_until", 0.0)) - now)
	var action: Dictionary = stage.actions.get(next, {}).duplicate(true)
	if not action.is_empty():
		action.remaining = maxf(0.0, float(action.get("started", now)) + float(action.get("duration", 0.0)) - now)
		action.erase("position")
		action.erase("damage_revision")
	return {"actor_id": next, "inventory": {"slots": slots, "selected": selected, "reserves": inventory.reserves.duplicate(true)},
		"ammo": magazine, "reloading": reload_remaining > 0.0, "reload_remaining": reload_remaining, "action": action}


func snapshot(now: float = 0.0, viewer: int = 0) -> Dictionary:
	var participants: Array = []
	for id in actors:
		var actor: Dictionary = actors[id]
		var state: Dictionary = registry.get_state(int(id))
		participants.append({"id": int(id), "position": _array(state.get("position", Vector3.ZERO)),
			"velocity": _array(actor.velocity), "flight_state": actor.flight_state, "skin": actor.skin, "glider_color": str(actor.get("glider_color", "violet")), "ground_fall": bool(actor.get("ground_fall", false)),
			"weapon_id": str(state.get("weapon_id", "")), "health": int(state.get("health", 0)), "shield": int(state.get("shield", 0)),
			"alive": bool(state.get("alive", false)), "motion": int(state.get("motion",0)), "yaw": float(state.get("yaw", 0)), "pitch": float(state.get("pitch", 0)),
			"bot": bool(actor.bot), "nick": actor.nick, "placement": int(actor.placement), "kills": int(actor.kills),
			"killer_id": int(actor.killer_id), "killer_nick": str(actor.killer_nick), "elimination_id": str(actor.elimination_id),
			"elimination_position": _array(actor.elimination_position), "eliminated_at": float(actor.eliminated_at),
			"eliminated": bool(actor.recorded_dead), "global_finished": phase == "finished"})
	var route_data := route.duplicate(true)
	for key in ["start", "end", "position", "drop_position"]:
		if route_data.get(key) is Vector3: route_data[key] = _array(route_data[key])
	var observed := _spectator_inventory(viewer, now if now > 0 else _now)
	return {"spectator_target": int(observed.get("actor_id", 0)), "spectator_inventory": observed,
		"match_id": match_id, "phase": phase, "alive": alive_count(), "total": actors.size(),
		"participants": participants, "route": route_data, "storm": storm.snapshot(now if now > 0 else _now), "global_finished": phase == "finished",
		"result": result_for(viewer) if viewer > 0 else result.duplicate(true), "server_time": now if now > 0 else _now,
		"flight_config": {"fall_max": config.fall_speed, "glide_descend": config.glide_speed, "fall_horizontal": config.fall_horizontal,
		"glide_horizontal": config.glide_horizontal, "auto_glide_height": config.auto_glide_height, "min_retract_height": config.retract_height, "gravity": config.fall_gravity,"horizontal_accel":config.horizontal_accel,"glide_brake":config.glide_brake}}


func alive_count() -> int:
	var count := 0
	for id in actors:
		if bool(registry.get_state(int(id)).get("alive", false)): count += 1
	return count


func _landing_point(id: int) -> Vector3:
	var chests: Array = stage.chests.values()
	if not chests.is_empty():
		for attempt in 30:
			var chest: Dictionary = chests[posmod((id - BOT_ID_START) * 7 + attempt * 11, chests.size())]
			var point: Vector3 = chest.position + Vector3(cos(float(id + attempt)), 0, sin(float(id + attempt))) * (6.0 + float(attempt % 4))
			if _safe(point.x, point.z):
				point.y = _height(point.x, point.z) + 0.05
				return point
	for attempt in 80:
		var point := Vector3(_random.randf_range(-220, 220), 0, _random.randf_range(-220, 220))
		if _safe(point.x, point.z):
			point.y = _height(point.x, point.z) + 0.05
			return point
	return Vector3(0, _height(0, 0) + 0.05, 0)


func _tick_bot(id: int, dt: float, now: float) -> void:
	var actor: Dictionary = actors[id]
	var state: Dictionary = registry.get_state(id)
	if (state.position as Vector3).y-_height(state.position.x,state.position.z)>1.5:
		# Roof support is a separate locomotion layer; a loot/cover decision
		# on the floor must never drag the feet through the ceiling.
		_move_bot(id,actor.get("move_target",state.position),dt)
		return
	# Decisions may be staggered; locomotion may not. The old brain tick wrote
	# a full 0.3s displacement at once and held the bot still between decisions.
	if now >= float(actor.next_think):
		# Keep the bot's phase when a 0.25s brain lands on a 0.1s tick.
		# Resetting from `now` bunches all 25 brains into recurring bursts.
		var interval := float(config.bot_think_interval)
		actor.next_think = now + interval - fposmod(now - float(actor.next_think), interval)
		actor.move_intent = false
		actor.move_scale = 1.0
		actor.move_face_target = true
		_think_bot(id, dt, now)
	if bool(actor.move_intent) and not stage.actions.has(id):
		var aim_yaw := float(state.yaw)
		_move_bot(id, actor.move_target, dt * float(actor.move_scale))
		if not bool(actor.move_face_target): state.yaw = aim_yaw
	else:
		actor.velocity = Vector3.ZERO
		state.motion = 0


func _set_bot_move_goal(id: int, target: Vector3, _dt: float) -> void:
	var actor: Dictionary = actors[id]
	actor.move_intent = target.is_finite()
	actor.move_target = target
	actor.move_scale = 1.0


func _think_bot(id: int, dt: float, now: float) -> void:
	var actor: Dictionary = actors[id]
	var state: Dictionary = registry.get_state(id)
	var elapsed := maxf(dt, float(config.bot_think_interval))
	registry._finish_reload(state, now)
	_sync_bot_magazine(id)
	var escape: Dictionary = storm.guidance(state.position, now)
	if not escape.is_empty():
		if stage.actions.has(id): _forward_stage(stage.action(id, {"type": "cancel_use"}, now))
		actor.ai_state = "storm"
		actor.cover_until = 0.0
		_set_bot_move_goal(id, escape.target, elapsed)
		return
	_listen_bot(id, now)
	var inventory: RefCounted = stage.inventories[id]
	var weapon := _choose_weapon(id)
	# Perception is independent of the held weapon: a bot with a shotgun can
	# see a distant enemy, but still has to close its genuine weapon range.
	var hostile := _nearest_hostile(id, float(DIFFICULTIES[difficulty].range))
	var threat_distance := float(hostile.get("distance", INF))
	if stage.actions.has(id):
		if threat_distance <= 18.0:
			_forward_stage(stage.action(id, {"type": "cancel_use"}, now))
		else:
			actor.ai_state = "heal"
			return
	if not hostile.is_empty():
		var seen_id := int(hostile.id)
		if int(actor.target) != seen_id:
			actor.target = seen_id
			actor.target_seen_at = now
		actor.last_seen = registry.get_state(seen_id).position
		actor.last_seen_at = now
		weapon = _choose_weapon(id)
	else:
		actor.target = 0
	var reloading := float(state.reload_until) > now
	if not weapon.is_empty() and weapon != "melee" and int(state.ammo) <= 0 and _ammo_available(id, weapon) > 0:
		if not reloading and registry.request_reload(id, now):
			_events.append({"kind": "bot_reload", "player": id})
		reloading = float(state.reload_until) > now
	# A cover destination survives loss of sight and decision ticks. Repeatedly
	# choosing a new point relative to the moving bot used to cause wall shuffles.
	var retreat_health := 55 if str(actor.personality) == "defensive" else (28 if str(actor.personality) == "aggressive" else 40)
	if not hostile.is_empty() and (int(state.health) < retreat_health or reloading) and now >= float(actor.next_cover_at):
		var cover := _cover_point(id, actor.last_seen)
		actor.next_cover_at = now + 8.0
		if cover.is_finite():
			actor.cover_goal = cover
			actor.cover_until = now + 4.5
	if now < float(actor.cover_until) and (actor.cover_goal as Vector3).is_finite():
		actor.ai_state = "cover"
		if (state.position as Vector3).distance_to(actor.cover_goal) > 1.1:
			_set_bot_move_goal(id, actor.cover_goal, elapsed)
			return
		if threat_distance > 18.0 and _try_bot_heal(id, now): return
		if hostile.is_empty():
			_aim_bot(id, actor.last_seen + Vector3.UP, elapsed)
			return
	if threat_distance > 28.0 and _try_bot_heal(id, now): return
	if not hostile.is_empty() and not weapon.is_empty():
		var target_id := int(hostile.id)
		var target_state: Dictionary = registry.get_state(target_id)
		var offset: Vector3 = target_state.position - state.position
		actor.ai_state = "combat"
		_aim_bot(id, target_state.position + Vector3.UP * 1.02, elapsed)
		var range_limit := _bot_range(weapon)
		# An unarmed or depleted bot can seek supplies instead of charging a
		# firearm with a melee tool across an entire settlement.
		if weapon != "melee" or threat_distance < 5.0 or str(actor.personality) == "aggressive":
			if threat_distance < range_limit and now - float(actor.target_seen_at) >= float(DIFFICULTIES[difficulty].reaction):
				if not reloading:
					_fire_bot(id, target_id, now)
					if inventory.find_item("grenade") >= 0 and threat_distance > 9.0 and threat_distance < 26.0 and _random.randf() < float(config.bot_grenade_chance):
						var direction := (offset + Vector3.UP * 3.0).normalized()
						_forward_stage(stage.action(id, {"type": "throw_grenade", "item": "grenade", "direction": _array(direction)}, now))
				# Esquiva em zigue-zague: o lado da esquiva troca em ritmo irregular.
				# (campo próprio: avoid_sign continua fixo para os desvios de navegação)
				if now >= float(actor.get("next_strafe_flip", 0.0)):
					actor.strafe_sign = -float(actor.get("strafe_sign", actor.avoid_sign))
					actor.next_strafe_flip = now + _random.randf_range(0.7, 1.8)
				var target_weak := int(target_state.get("health", 100)) + int(target_state.get("shield", 0)) < 60
				var bot_healthy := int(state.health) + int(state.shield) >= 80
				var move_dir := combat_move_direction(offset, weapon, str(actor.personality), float(actor.get("strafe_sign", actor.avoid_sign)), target_weak and bot_healthy)
				_set_bot_move_goal(id, (state.position as Vector3) + move_dir * 3.0, elapsed)
				actor.move_face_target = false
				actor.move_scale = 0.55
				return
			_set_bot_move_goal(id, target_state.position, elapsed)
			return
	# 0.2.1: sem inimigo à vista, o bot enfrenta zumbis corrompidos próximos.
	if hostile.is_empty() and not weapon.is_empty() and _engage_zombie(id, weapon, reloading, elapsed, now): return
	var resource := _resource_goal(id)
	var hearing: Vector3 = actor.heard_position
	if not weapon.is_empty() and weapon != "melee" and hearing.is_finite() and now - float(actor.heard_at) < 6.0 and (resource.is_empty() or float(resource.get("priority", 0.0)) < 90.0):
		actor.ai_state = "investigate"
		if (state.position as Vector3).distance_to(hearing) > 2.0:
			_set_bot_move_goal(id, hearing, elapsed)
			_aim_bot(id, hearing + Vector3.UP, elapsed)
			return
		actor.heard_at = -100.0
	if not resource.is_empty():
		actor.ai_state = "loot"
		var distance: float = (state.position as Vector3).distance_to(resource.position)
		if int(actor.goal_id) != int(resource.id) or str(actor.goal_kind) != str(resource.kind):
			actor.resource_distance = INF
			actor.resource_progress = now
			actor.goal_locked_until = now + 6.0
		actor.goal = resource.position
		actor.goal_id = int(resource.id)
		actor.goal_kind = resource.kind
		if distance < float(actor.resource_distance) - 0.5:
			actor.resource_distance = distance
			actor.resource_progress = now
		elif now - float(actor.resource_progress) > 20.0:
			actor.rejected_goals["%s:%s" % [resource.kind, resource.id]] = now + 90.0
			actor.goal_id = 0
			actor.nav_path = PackedVector3Array()
			return
		if distance < 2.7 and stage._in_range(id, resource.position, int(resource.id) if resource.kind == "chest" else 0):
			var request := {"type": "pickup" if resource.kind == "drop" else "open_chest", "id": int(resource.id)}
			if resource.kind == "drop" and int(resource.get("slot", -1)) >= 0:
				request.slot = int(resource.slot)
				# The shared inventory fills vacant slots before applying a swap.
				# Drop through the same authority first when replacing a gun while
				# space remains, so upgrades do not accumulate a third firearm.
				var has_space := false
				for stack in inventory.slots:
					if stack.is_empty(): has_space = true; break
				if has_space:
					var dropped: Dictionary = stage.action(id, {"type": "drop", "slot": int(request.slot)}, now)
					if not bool(dropped.get("ok", false)):
						actor.rejected_goals["drop:%s" % resource.id] = now + 30.0
						return
					_forward_stage(dropped)
			var response: Dictionary = stage.action(id, request, now)
			if bool(response.get("ok", false)):
				_forward_stage(response)
				# Swapping a selected empty gun must not copy the old magazine
				# back over the real replacement on the next authority tick.
				if resource.kind == "drop":
					var selected := int(inventory.selected)
					var stack: Dictionary = inventory.slots[selected]
					var picked_weapon := str(stack.get("id", ""))
					if Weapons.is_valid(picked_weapon):
						registry.equip(id, picked_weapon, now)
						state.ammo = int(stack.get("magazine", 0))
						state.magazines[picked_weapon] = int(state.ammo)
						if int(request.get("slot", -1)) == selected:
							state.reload_until = 0.0
							state.reload_weapon = ""
					_choose_weapon(id)
				actor.goal_id = 0
			else:
				actor.rejected_goals["%s:%s" % [resource.kind, resource.id]] = now + 30.0
		else:
			_set_bot_move_goal(id, resource.position, elapsed)
		return
	# Only visible sightings and heard sounds provide search destinations.
	var memory: Vector3 = actor.last_seen
	if memory.is_finite() and now - float(actor.last_seen_at) < 12.0 and (state.position as Vector3).distance_to(memory) > 1.5:
		actor.ai_state = "search"
		_set_bot_move_goal(id, memory, elapsed)
	else:
		actor.ai_state = "patrol"
		var goal: Vector3 = actor.patrol_goal
		var at: Vector3 = state.position
		if not goal.is_finite() or at.distance_to(goal) < 2.0 or not _patrol_in_safe_circle(goal) or now - float(actor.patrol_progress) > 18.0:
			goal = _select_patrol_goal(id)
			actor.patrol_goal = goal
			actor.patrol_progress = now
			actor.patrol_distance = INF
		if goal.is_finite():
			var remaining: float = at.distance_to(goal)
			if remaining < float(actor.patrol_distance) - 0.4:
				actor.patrol_distance = remaining
				actor.patrol_progress = now
			_set_bot_move_goal(id, goal, elapsed)


func _try_bot_heal(id: int, now: float) -> bool:
	var inventory: RefCounted = stage.inventories[id]
	var state: Dictionary = registry.get_state(id)
	# Small shields are used before a large one, respecting their real 50 cap.
	for item in ["medkit", "mini_shield", "big_shield"]:
		var slot: int = inventory.find_item(item)
		if slot < 0: continue
		if item == "medkit" and int(state.health) >= 65: continue
		if not Items.can_use(item, int(state.health), int(state.shield)): continue
		var used: Dictionary = stage.action(id, {"type": "use", "slot": slot}, now)
		if bool(used.get("ok", false)):
			actors[id].ai_state = "heal"
			_forward_stage(used)
			return true
	return false


func _listen_bot(id: int, now: float) -> void:
	var actor: Dictionary = actors[id]
	var state: Dictionary = registry.get_state(id)
	var nearest := INF
	var heard := Vector3.INF
	for other in _perception_candidates(state.position, 70.0):
		if int(other) == id or str(actors[other].flight_state) != "ground": continue
		var source: Dictionary = registry.get_state(int(other))
		if not bool(source.get("alive", false)) or int(source.get("squad_id", other)) == int(state.get("squad_id", id)): continue
		var shot := float(source.get("last_shot", -100.0))
		var fresh_shot := now - shot >= 0.0 and now - shot < 1.5 and shot > float(actor.heard_events.get(other, -100.0))
		var footsteps := int(source.get("motion", 0)) == 2 and now - float(source.get("last_move", -100.0)) < 0.5 and now >= float(actor.next_footstep_hear)
		if not fresh_shot and not footsteps: continue
		var range_limit := (12.0 if str(source.get("weapon_id", "")) == "melee" else 70.0) if fresh_shot else 12.0
		var distance: float = (state.position as Vector3).distance_to(source.position)
		if distance > range_limit or distance >= nearest: continue
		if not _segment_clear((state.position as Vector3) + Vector3.UP, (source.position as Vector3) + Vector3.UP): range_limit *= 0.55
		if distance > range_limit: continue
		nearest = distance
		# Sound carries an approximate position at emission, never an enemy ID
		# or a position updated by a hidden stationary target.
		var point: Vector3 = source.position
		point.x = snappedf(point.x, 4.0)
		point.z = snappedf(point.z, 4.0)
		point.y = _height(point.x, point.z) + 0.05
		heard = point
		if fresh_shot: actor.heard_events[other] = shot
		if footsteps: actor.next_footstep_hear = now + 1.0
	if heard.is_finite():
		actor.heard_position = heard
		actor.heard_at = now


func _choose_weapon(id: int) -> String:
	var inventory: RefCounted = stage.inventories[id]
	var state: Dictionary = registry.get_state(id)
	var best := ""
	var best_slot := -1
	var score := -INF
	for index in inventory.slots.size():
		var stack: Dictionary = inventory.slots[index]
		var weapon := str(stack.get("id", ""))
		if not Weapons.is_valid(weapon) or weapon == "melee": continue
		var available := int(stack.get("magazine", 0)) + int(inventory.reserves.get(_ammo_kind(weapon), 0))
		if available <= 0: continue
		var value := _bot_stack_value(id, stack)
		var remembered: Vector3 = actors[id].last_seen
		if remembered.is_finite() and _now - float(actors[id].last_seen_at) < 4.0:
			var distance: float = (state.position as Vector3).distance_to(remembered)
			if distance > _bot_range(weapon): value *= 0.25
			value += float(Weapons.damage_at_distance(weapon, distance)) * 0.25
		if str(state.weapon_id) == weapon: value += 5.0
		if value > score:
			best = weapon
			best_slot = index
			score = value
	if best_slot < 0:
		best_slot = inventory.find_item("melee")
		if best_slot < 0: return ""
		best = "melee"
	if str(state.weapon_id) != best or int(inventory.selected) != best_slot:
		_sync_bot_magazine(id)
		inventory.selected = best_slot
		registry.equip(id, best, _now)
		state.ammo = int(inventory.slots[best_slot].get("magazine", 0))
		state.magazines[best] = int(state.ammo)
	return best


func _bot_range(weapon: String) -> float:
	return minf(float(DIFFICULTIES[difficulty].range), float(BOT_WEAPON_RANGE.get(weapon, 40.0)) * float(DIFFICULTIES[difficulty].range_scale))


func _aim_bot(id: int, destination: Vector3, dt: float) -> void:
	var state: Dictionary = registry.get_state(id)
	var offset: Vector3 = destination - (state.position as Vector3) - Vector3.UP * 1.35
	var desired_yaw := atan2(-offset.x, -offset.z)
	var desired_pitch := atan2(offset.y, maxf(0.001, Vector2(offset.x, offset.z).length()))
	var turn := clampf(float(DIFFICULTIES[difficulty].turn_speed) * dt, 0.0, 1.0)
	state.yaw = lerp_angle(float(state.yaw), desired_yaw, turn)
	state.pitch = lerpf(float(state.get("pitch", 0.0)), desired_pitch, turn)


func _fire_bot(id: int, target: int, now: float) -> void:
	var state: Dictionary = registry.get_state(id)
	var victim: Dictionary = registry.get_state(target)
	var origin: Vector3 = state.position + Vector3.UP * 1.35
	var destination: Vector3 = victim.position + Vector3.UP * 1.02
	if not _segment_clear(origin, destination): return
	var distance := origin.distance_to(destination)
	if distance > _bot_range(str(state.weapon_id)): return
	var yaw := float(state.get("yaw", 0.0))
	var pitch := float(state.get("pitch", 0.0))
	var direction := Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
	# Wait for a real turn rather than snapping a ray onto a newly seen target.
	if direction.dot((destination - origin).normalized()) < cos(deg_to_rad(7.0)): return
	var spread := float(DIFFICULTIES[difficulty].spread) * (0.65 + distance / 45.0)
	# 0.1.9: os primeiros tiros num alvo novo erram mais (como um jogador ajustando a
	# mira) e um alvo correndo é mais difícil; nunca mais preciso que o perfil base.
	var on_target := now - float(actors[id].get("target_seen_at", now)) - float(DIFFICULTIES[difficulty].reaction)
	spread *= accuracy_scale(on_target, int(victim.get("motion", 0)) == 2)
	var side := Vector3(direction.z, 0, -direction.x).normalized()
	direction = (direction + side * _random.randf_range(-spread, spread) + Vector3.UP * _random.randf_range(-spread, spread) * 0.65).normalized()
	_sequence += 1
	# 0.2.1: bot com faca usa o golpe forte quando pega o alvo de costas.
	var heavy_knife := str(state.weapon_id) == "melee" and Knife.is_backstab(state.position, victim.position, float(victim.get("yaw", 0.0)))
	var fired: Dictionary = registry.melee(id, direction, _sequence, now, heavy_knife) if str(state.weapon_id) == "melee" else registry.shoot(id, direction, _sequence, now)
	_sync_bot_magazine(id)
	if bool(fired.get("ok", false)):
		fired.kind = "bot_shot"
		_events.append(fired)


## Direção de movimento em combate (unitária, no plano). offset = alvo - bot.
static func combat_move_direction(offset: Vector3, weapon: String, personality: String, side_sign: float, push_weak: bool) -> Vector3:
	var flat := Vector3(offset.x, 0.0, offset.z)
	var distance := flat.length()
	if distance < 0.01: return Vector3.ZERO
	var toward := flat / distance
	var side := Vector3(-toward.z, 0.0, toward.x) * side_sign
	var preferred := float(BOT_PREFERRED_DISTANCE.get(weapon, 20.0))
	if personality == "aggressive": preferred *= 0.8
	elif personality in ["defensive", "long_range"]: preferred *= 1.15
	if push_weak: preferred = minf(preferred, 6.0)
	var approach := 0.0
	if distance > preferred * 1.3: approach = 0.75
	elif distance < preferred * 0.6 and weapon in ["rifle", "sniper", "heavy", "dmr"]: approach = -0.7
	return (side + toward * approach).normalized()


## Multiplicador do espalhamento do tiro do bot: 1,5 no primeiro tiro, 1,0 após ~1,4 s
## mirando o mesmo alvo; +25% se o alvo está correndo.
static func accuracy_scale(seconds_on_target: float, target_running: bool) -> float:
	var warm := lerpf(1.5, 1.0, clampf(seconds_on_target / 1.4, 0.0, 1.0))
	return warm * (1.25 if target_running else 1.0)


## 0.2.1: bots x zumbis corrompidos. Os callbacks vêm de quem roda os zumbis:
## "zombie_targets" -> Array[{id, position}] e
## "zombie_hit" -> (bot, arma, origem, direção, sequência, alcance, faca) -> Array.
const BOT_ZOMBIE_RANGE := 24.0
var bot_zombie_shots := 0


func _nearest_zombie(id: int) -> Dictionary:
	var source: Callable = _callbacks.get("zombie_targets", Callable())
	if not source.is_valid(): return {}
	var state: Dictionary = registry.get_state(id)
	var at: Vector3 = state.position
	var best := BOT_ZOMBIE_RANGE
	var result := {}
	for zombie in source.call():
		if not zombie is Dictionary: continue
		var point: Vector3 = zombie.get("position", Vector3.INF)
		if not point.is_finite() or absf(point.y - at.y) > 5.0: continue
		var distance := at.distance_to(point)
		if distance >= best: continue
		if not _segment_clear(at + Vector3.UP * 1.1, point + Vector3.UP * 1.0): continue
		best = distance
		result = {"id": int(zombie.get("id", 0)), "position": point, "distance": distance}
	return result


func _engage_zombie(id: int, weapon: String, reloading: bool, dt: float, now: float) -> bool:
	var zombie := _nearest_zombie(id)
	if zombie.is_empty(): return false
	var actor: Dictionary = actors[id]
	var state: Dictionary = registry.get_state(id)
	var at: Vector3 = state.position
	var point: Vector3 = zombie.position
	var distance := float(zombie.distance)
	actor.ai_state = "zombie"
	_aim_bot(id, point + Vector3.UP * 1.0, dt)
	var reach := 1.8 if weapon == "melee" else minf(_bot_range(weapon), BOT_ZOMBIE_RANGE)
	if distance > reach:
		_set_bot_move_goal(id, point, dt)
		return true
	if not reloading: _fire_bot_zombie(id, point, distance, now)
	# Zumbi bate de perto: quem tem arma de fogo recua andando de costas.
	if weapon != "melee" and distance < 6.0:
		var away := at - point
		away.y = 0.0
		if away.length_squared() > 0.01:
			_set_bot_move_goal(id, at + away.normalized() * 3.0, dt)
			actor.move_face_target = false
			actor.move_scale = 0.6
	return true


func _fire_bot_zombie(id: int, point: Vector3, distance: float, now: float) -> void:
	var hit: Callable = _callbacks.get("zombie_hit", Callable())
	if not hit.is_valid(): return
	var state: Dictionary = registry.get_state(id)
	var origin: Vector3 = (state.position as Vector3) + Vector3.UP * 1.35
	var destination := point + Vector3.UP * 1.0
	var yaw := float(state.get("yaw", 0.0))
	var pitch := float(state.get("pitch", 0.0))
	var direction := Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
	if direction.dot((destination - origin).normalized()) < cos(deg_to_rad(9.0)): return
	var spread := float(DIFFICULTIES[difficulty].spread) * (0.65 + distance / 45.0)
	var side := Vector3(direction.z, 0, -direction.x).normalized()
	direction = (direction + side * _random.randf_range(-spread, spread) + Vector3.UP * _random.randf_range(-spread, spread) * 0.65).normalized()
	_sequence += 1
	var weapon := str(state.weapon_id)
	var melee := weapon == "melee"
	var fired: Dictionary = registry.melee(id, direction, _sequence, now) if melee else registry.shoot(id, direction, _sequence, now)
	_sync_bot_magazine(id)
	if not bool(fired.get("ok", false)): return
	# O tiro só segue até onde o mundo (ou um jogador) o parou.
	var limit: float = (fired.origin as Vector3).distance_to(fired.end) + 0.05 if not melee else 2.25
	var hits: Array = hit.call(id, weapon, fired.origin, direction, _sequence, limit, melee)
	bot_zombie_shots += 1
	fired.kind = "bot_shot"
	fired.zombie_hits = hits
	_events.append(fired)


## Bots em terra e vivos, para a horda corrompida escolher alvo.
func zombie_target_players() -> Dictionary:
	var result := {}
	for id in actors:
		if not bool(actors[id].get("bot", false)) or str(actors[id].get("flight_state", "")) != "ground": continue
		var state: Dictionary = registry.get_state(int(id))
		if state.is_empty() or not bool(state.get("alive", false)): continue
		result[int(id)] = {"position": state.position, "alive": true}
	return result


func damage_from_zombie(id: int, amount: int, now: float) -> Dictionary:
	if not actors.has(id) or amount <= 0: return {}
	if registry.match_finished or now < float(registry.get_state(id).get("protected_until", 0.0)): return {}
	return registry._damage(id, mini(amount, 200), now, 0, false, "zombie")


func _sync_bot_magazine(id: int) -> void:
	var inventory: RefCounted = stage.inventories[id]
	var selected := int(inventory.selected)
	var state: Dictionary = registry.get_state(id)
	if Weapons.is_valid(str(state.get("weapon_id",""))) and selected >= 0 and selected < inventory.slots.size() and str(inventory.slots[selected].get("id", "")) == str(state.weapon_id):
		inventory.slots[selected].magazine = int(state.ammo)


func _resource_goal(id: int) -> Dictionary:
	var state: Dictionary = registry.get_state(id)
	var inventory: RefCounted = stage.inventories[id]
	var actor: Dictionary = actors[id]
	var result := {}
	var retained := {}
	var best_score := -INF
	var ranged := 0
	var armed := false
	var low_ammo := false
	for stack in inventory.slots:
		var item := str(stack.get("id", ""))
		if not Weapons.is_valid(item) or item == "melee": continue
		ranged += 1
		var reserve := int(inventory.reserves.get(_ammo_kind(item), 0))
		if int(stack.get("magazine", 0)) + reserve > 0: armed = true
		if reserve < int(Weapons.WEAPONS[item].capacity): low_ammo = true
	var max_distance := (60.0 if str(actor.personality) == "explorer" else 40.0) if armed else 500.0
	var wants_chest: bool = not armed or ranged < 2 or low_ammo or int(state.shield) < 50 or (int(state.health) < 65 and inventory.find_item("medkit") < 0)
	var chest_range := (70.0 if str(actor.personality) == "explorer" else (35.0 if str(actor.personality) == "aggressive" else 55.0)) if armed else 500.0
	var locked := _now < float(actor.goal_locked_until)
	# A six-second goal lock already commits this decision to its retained
	# resource. Validate that real item first instead of re-ranking the map.
	if locked and str(actor.goal_kind) == "chest" and wants_chest and stage.chests.has(int(actor.goal_id)):
		var chest: Dictionary = stage.chests[int(actor.goal_id)]
		if not bool(chest.opened) and float(actor.rejected_goals.get("chest:%s" % chest.id, 0)) <= _now and (state.position as Vector3).distance_to(chest.position) <= chest_range and (not armed or _patrol_in_safe_circle(chest.position)):
			return {"kind": "chest", "id": int(chest.id), "position": chest.position, "priority": 105.0 if not armed else 24.0}
	var drop_ids: Array = stage.drops.keys()
	if locked and str(actor.goal_kind) == "drop" and stage.drops.has(int(actor.goal_id)):
		drop_ids.erase(int(actor.goal_id))
		drop_ids.push_front(int(actor.goal_id))
	for drop_id in drop_ids:
		var value: Dictionary = stage.drops[drop_id]
		if float(actor.rejected_goals.get("drop:%s" % value.id, 0)) > _now or _now - float(value.get("born", -1.0)) < 0.35: continue
		var item := str(value.item)
		var distance: float = (state.position as Vector3).distance_to(value.position)
		if distance > max_distance or (armed and not _patrol_in_safe_circle(value.position)): continue
		var priority := 0.0
		var slot := _bot_pickup_slot(id, value)
		if slot == -2: continue
		if Weapons.is_valid(item) and item != "melee":
			var available := int(value.get("magazine", 0)) + int(inventory.reserves.get(_ammo_kind(item), 0))
			if available <= 0: continue
			priority = (180.0 if not armed else 38.0) + _bot_stack_value(id, {"id": item, "magazine": int(value.get("magazine", 0)), "rarity": value.get("rarity", _item_rarity(item))}) * 0.45
		elif item == "melee":
			if inventory.find_item(item) < 0: priority = 25.0
		elif item.begins_with("ammo_"):
			var caliber := str(Items.ITEMS.get(item, {}).get("caliber", ""))
			for stack in inventory.slots:
				var held := str(stack.get("id", ""))
				if _ammo_kind(held) != caliber: continue
				var capacity := int(Weapons.WEAPONS[held].capacity)
				var reserve := int(inventory.reserves.get(caliber, 0))
				if reserve < capacity * 3:
					priority = maxf(priority, 125.0 if reserve + int(stack.get("magazine", 0)) < capacity else 72.0)
		elif item in ["mini_shield", "big_shield", "medkit", "grenade"]:
			var same: int = inventory.find_item(item)
			var wanted := 4 if item == "grenade" else (3 if item == "mini_shield" else 2)
			if same >= 0 and int(inventory.slots[same].get("count", 0)) >= wanted: continue
			priority = _bot_stack_value(id, {"id": item})
		if priority <= 0.0: continue
		var candidate := {"kind": "drop", "id": int(value.id), "position": value.position, "slot": slot, "priority": priority}
		var score := priority / (distance + 8.0)
		if str(actor.goal_kind) == "drop" and int(actor.goal_id) == int(value.id):
			if locked: return candidate
			retained = candidate
		if score > best_score: best_score = score; result = candidate
	if wants_chest:
		for chest_id in stage.chests:
			var value: Dictionary = stage.chests[chest_id]
			if bool(value.opened) or float(actor.rejected_goals.get("chest:%s" % value.id, 0)) > _now: continue
			var distance: float = (state.position as Vector3).distance_to(value.position)
			if distance > chest_range or (armed and not _patrol_in_safe_circle(value.position)): continue
			var priority := 105.0 if not armed else 24.0
			var candidate := {"kind": "chest", "id": int(value.id), "position": value.position, "priority": priority}
			var score := priority / (distance + 8.0)
			if str(actor.goal_kind) == "chest" and int(actor.goal_id) == int(value.id): retained = candidate
			if score > best_score: best_score = score; result = candidate
	return retained if not retained.is_empty() and _now < float(actor.goal_locked_until) else result


func _bot_stack_value(id: int, stack: Dictionary) -> float:
	var item := str(stack.get("id", ""))
	var inventory: RefCounted = stage.inventories[id]
	var state: Dictionary = registry.get_state(id)
	if Weapons.is_valid(item):
		if item == "melee": return 8.0
		var rarity := ["common", "uncommon", "rare", "epic", "legendary", "mythic"].find(str(stack.get("rarity", _item_rarity(item))))
		var available := int(stack.get("magazine", 0)) + int(inventory.reserves.get(_ammo_kind(item), 0))
		var value := float({"rifle": 46, "smg": 42, "shotgun": 40, "sniper": 40, "heavy": 44, "dmr": 45, "tactical_shotgun": 43, "compact_smg": 41}.get(item, 35)) + maxf(0, rarity) * 7.0
		value += 15.0 + minf(float(available), 60.0) * 0.2 if available > 0 else -28.0
		if str(actors[id].personality) == "aggressive" and item in ["smg", "shotgun", "compact_smg", "tactical_shotgun"]: value += 8.0
		if str(actors[id].personality) == "long_range" and item in ["sniper", "dmr"]: value += 8.0
		return value
	if item == "medkit": return 110.0 if int(state.health) < 65 else 38.0
	if item == "mini_shield": return 95.0 if int(state.shield) < 50 else 26.0
	if item == "big_shield": return 90.0 if int(state.shield) < 100 else 32.0
	if item == "grenade": return 42.0 if str(actors[id].personality) == "aggressive" else 30.0
	return 0.0


func _bot_pickup_slot(id: int, drop: Dictionary) -> int:
	# -1 accepts normal stacking/free slots; -2 rejects; nonnegative requests
	# the inventory authority's existing explicit full-inventory swap.
	var inventory: RefCounted = stage.inventories[id]
	var item := str(drop.get("item", ""))
	if item.begins_with("ammo_"): return -1
	var incoming := {"id": item, "magazine": int(drop.get("magazine", 0)), "rarity": drop.get("rarity", _item_rarity(item))}
	var same: int = inventory.find_item(item)
	if same >= 0:
		if Weapons.is_valid(item):
			return same if item != "melee" and int(inventory.slots[same].get("magazine", 0)) == 0 and int(drop.get("magazine", 0)) > 0 else -2
		if int(inventory.slots[same].get("count", 0)) < int(Items.ITEMS.get(item, {}).get("stack", 1)): return -1
		return -2
	var free := false
	var ranged := 0
	var weakest_weapon := -1
	var weakest_weapon_value := INF
	var weakest := -1
	var weakest_value := INF
	for index in inventory.slots.size():
		var stack: Dictionary = inventory.slots[index]
		if stack.is_empty(): free = true; continue
		var held := str(stack.get("id", ""))
		if held == "melee": continue
		var value := _bot_stack_value(id, stack)
		if Weapons.is_valid(held):
			ranged += 1
			if value < weakest_weapon_value: weakest_weapon = index; weakest_weapon_value = value
		if value < weakest_value: weakest = index; weakest_value = value
	var incoming_value := _bot_stack_value(id, incoming)
	if Weapons.is_valid(item) and item != "melee" and ranged >= 2:
		return weakest_weapon if incoming_value > weakest_weapon_value + 8.0 else -2
	if free: return -1
	if item == "melee": return -2
	# Keep the last usable firearm when adding supplies to a full backpack.
	if weakest >= 0 and Weapons.is_valid(str(inventory.slots[weakest].get("id", ""))) and ranged <= 1 and not Weapons.is_valid(item): return -2
	return weakest if weakest >= 0 and incoming_value > weakest_value + 12.0 else -2


func _nearest_hostile(id: int, max_distance: float, require_visibility: bool = true) -> Dictionary:
	var state: Dictionary = registry.get_state(id)
	var nearest := max_distance
	var result := {}
	var forward := Vector3(-sin(float(state.yaw)), 0, -cos(float(state.yaw)))
	var fov_cos := cos(deg_to_rad(float(DIFFICULTIES[difficulty].fov) * 0.5))
	for other in _perception_candidates(state.position, max_distance):
		if int(other) == id: continue
		var candidate: Dictionary = registry.get_state(int(other))
		if candidate.is_empty() or not bool(candidate.get("alive", false)) or str(actors[other].flight_state) != "ground": continue
		if int(candidate.get("squad_id", other)) == int(state.get("squad_id", id)): continue
		var distance: float = (state.position as Vector3).distance_to(candidate.position)
		if distance >= nearest: continue
		if require_visibility and distance > 6.0:
			var offset: Vector3 = candidate.position - state.position
			offset.y = 0.0
			if offset.length_squared() > 0.001 and forward.dot(offset.normalized()) < fov_cos: continue
		if require_visibility and not _segment_clear((state.position as Vector3) + Vector3.UP * 1.1, (candidate.position as Vector3) + Vector3.UP * 1.1): continue
		nearest = distance
		result = {"id": int(other), "distance": distance}
	return result


func _move_bot(id: int, target: Vector3, dt: float) -> void:
	_advance_navigation_jobs()
	var state: Dictionary = registry.get_state(id)
	var actor: Dictionary = actors[id]
	var at: Vector3 = state.position
	var direct_target := target
	var on_roof := at.y - _height(at.x,at.z) > 1.5
	if on_roof:
		var exit_point: Vector3 = actor.get("roof_exit_target", Vector3.INF)
		if not exit_point.is_finite() or Vector2(exit_point.x-at.x,exit_point.z-at.z).length()<0.6:
			exit_point = _roof_exit(at)
			actor.roof_exit_target = exit_point
		if exit_point.is_finite(): direct_target = exit_point
	else:
		actor.roof_exit_target = Vector3.INF
	if not on_roof and (not (actor.nav_path as PackedVector3Array).is_empty() or not _walking_clear(at, target)):
		# Keep an accepted path while traversing it. Recreating it every two
		# seconds can repeatedly add the last passed node behind the bot.
		if ((actor.nav_path as PackedVector3Array).is_empty() and _now>=float(actor.nav_until)) or (actor.nav_goal as Vector3).distance_to(target) > 3.0 or (float(actor.stuck)>1.0 and _now>=float(actor.nav_until)):
			_queue_navigation_path(id, at, target)
		var path: PackedVector3Array = actor.nav_path
		while not path.is_empty() and Vector2(at.x-path[0].x,at.z-path[0].z).length() < 0.30 and absf(at.y-path[0].y)<1.2:path.remove_at(0)
		actor.nav_path = path
		if not path.is_empty():
			direct_target = path[0]
			actor.nav_failed = 0.0
		else:
			if not _navigation_jobs.has(id): actor.nav_failed = float(actor.nav_failed) + dt
			if float(actor.nav_failed) > 4.0 and int(actor.goal_id) != 0:
				actor.rejected_goals["%s:%s" % [actor.goal_kind,actor.goal_id]] = _now + 180.0
				actor.goal_id = 0
				actor.nav_failed = 0.0
	var direction := Vector3(direct_target.x - at.x, 0, direct_target.z - at.z)
	if direction.length_squared() < 0.04: return
	direction = direction.normalized()
	var step_size := minf(float(DIFFICULTIES[difficulty].speed) * dt, Vector2(direct_target.x-at.x,direct_target.z-at.z).length())
	var moved := false
	# Bounded local navigation, with wider obstacle detours after getting stuck.
	# Every candidate is checked against terrain and the actual collision query.
	# 0.2.1: mesmo seguindo o mapa, o bot pode desviar um pouco de um canto ou poste.
	var angles: Array = [0.0,0.35,-0.35,0.7,-0.7] if not (actor.nav_path as PackedVector3Array).is_empty() else ([float(actor.get("detour_angle",0.0)),0.0] if _now<float(actor.get("detour_until",0.0)) else [0.0,0.52,1.04,1.57,2.1,-0.52,-1.04])
	for angle in angles:
		var candidate_dir := direction.rotated(Vector3.UP, float(angle) * float(actor.avoid_sign))
		var next := at + candidate_dir * step_size
		var height := _support_height(next.x,next.z,at.y) if on_roof else _height(next.x,next.z)
		if not _safe(next.x, next.z) or height - at.y > maxf(0.45, step_size * 0.9): continue
		var dropping := at.y-height>0.5
		if dropping:
			# Foundations, porches and roofs all need a physical descent. The old
			# ground branch snapped feet straight down to the lower floor query.
			next.y = at.y
		else: next.y = height + 0.05
		if not _walking_clear(at, next): continue
		if dropping:
			actor.flight_state = "fall"
			actor.ground_fall = true
			actor.velocity = Vector3(candidate_dir.x*minf(2.0,float(DIFFICULTIES[difficulty].speed)),-0.5,candidate_dir.z*minf(2.0,float(DIFFICULTIES[difficulty].speed)))
			actor.landing = Vector3(next.x,height+.05,next.z)
		state.position = next
		state.yaw = rotate_toward(float(state.yaw), atan2(-candidate_dir.x, -candidate_dir.z), 4.0 * dt)
		state.motion = 2
		state.last_move = _now
		if not bool(actor.get("ground_fall",false)): actor.velocity = (next - at) / maxf(dt, 0.001)
		if not is_zero_approx(float(angle)) and _now>=float(actor.get("detour_until",0.0)):
			actor.detour_angle = float(angle)
			actor.detour_until = _now+1.0
		moved = true
		break
	if moved:
		# Sideways wall shuffling is not progress. Replan on a net stall instead
		# of alternating left/right forever or clearing a goal every two seconds.
		var remaining: float = (state.position as Vector3).distance_to(direct_target)
		if (actor.path_progress_point as Vector3).distance_to(direct_target) > 2.0 or remaining < float(actor.path_progress_distance) - 0.25:
			actor.path_progress_point = direct_target
			actor.path_progress_distance = remaining
			actor.path_progress_at = _now
			actor.stuck = maxf(0.0, float(actor.stuck) - dt)
		elif _now - float(actor.path_progress_at) > 1.5:
			actor.stuck = float(actor.stuck) + dt
	else:
		actor.stuck = float(actor.stuck) + dt
		state.motion = 0
	if float(actor.stuck) > 2.0:
		# 0.2.1: preso indo para o próximo ponto do mapa = aquele trecho está bloqueado
		# (muro, parede, móvel). Ele sai do mapa e o próximo caminho contorna.
		var stuck_path: PackedVector3Array = actor.nav_path
		if not stuck_path.is_empty(): _block_navigation_edge(at, stuck_path[0])
		actor.nav_path = PackedVector3Array()
		actor.nav_until = _now
		actor.path_progress_at = _now
		actor.path_progress_distance = INF
		actor.stuck = 0.0


## 0.1.9: Granada de Impulso lança bots no chão como uma queda curta balística.
func apply_impulse(center: Vector3, radius: float, impulse: float) -> int:
	var pushed := 0
	if not center.is_finite(): return pushed
	for id in actors:
		var actor: Dictionary = actors[id]
		if not bool(actor.bot) or str(actor.flight_state) != "ground": continue
		var state: Dictionary = registry.get_state(int(id))
		if not bool(state.get("alive", false)) or bool(state.get("downed", false)): continue
		var body: Vector3 = (state.position as Vector3) + Vector3.UP * 0.9
		var distance := center.distance_to(body)
		if distance >= radius or _blocked_distance(center + Vector3.UP * 0.12, body) < distance - 0.25: continue
		var push := Impulse.push_for(center, body, radius, impulse)
		if push == Vector3.ZERO: continue
		actor.flight_state = "fall"
		actor.ground_fall = true
		actor.velocity = push
		actor.landing = state.position
		pushed += 1
	return pushed


func _tick_short_bot_fall(id: int, dt: float, now: float) -> void:
	var actor: Dictionary = actors[id]
	var state: Dictionary = registry.get_state(id)
	var at: Vector3 = state.position
	var before: Vector3 = actor.velocity
	var velocity := before
	velocity.y = maxf(-float(config.fall_speed),velocity.y-float(config.fall_gravity)*dt)
	var next := at+(before+velocity)*0.5*dt
	# A short fall is not a skydive. Keep its horizontal momentum without
	# deploying a glider or steering toward a stale landing destination.
	if not _walking_clear(at,Vector3(next.x,at.y,next.z)):
		next.x=at.x;next.z=at.z;velocity.x=0.0;velocity.z=0.0
	var floor_y := _height(next.x,next.z)
	var ray_from := at+Vector3.UP*.06
	var ray_to := next+Vector3.UP*.06
	var distance := ray_from.distance_to(ray_to)
	var hit := _blocked_distance(ray_from,ray_to)
	var landed := next.y <= floor_y+.05
	if hit<distance-.001 and distance>.001:
		var point := ray_from.lerp(ray_to,clampf(hit/distance,0.0,1.0))
		# Only a surface crossed by the swept feet can stop this descent.
		if point.y<=at.y+.08:
			floor_y=maxf(floor_y,point.y)
			landed=true
	if landed:
		next.y=minf(at.y,floor_y+.05)
		velocity=Vector3.ZERO
		actor.flight_state="ground"
		actor.ground_fall=false
		actor.roof_exit_target=Vector3.INF
		actor.move_intent=false
		actor.next_think=now
		_events.append({"kind":"landed","player":id,"position":_array(next)})
	actor.velocity=velocity
	state.position=next
	state.motion=0 if landed else 3
	state.last_move=now


func _height(x: float, z: float) -> float:
	var key := Vector2(x,z)
	if _perception_active and _height_cache.has(key): return float(_height_cache[key])
	var callback: Callable = _callbacks.get("height", Callable())
	if callback.is_valid():
		var height := float(callback.call(x, z))
		height = height if is_finite(height) else -20.0
		if _perception_active: _height_cache[key] = height
		return height
	return 0.0


func _safe(x: float, z: float) -> bool:
	if absf(x) > 270.0 or absf(z) > 270.0: return false
	var key := Vector2(x,z)
	if _perception_active and _safe_cache.has(key): return bool(_safe_cache[key])
	var callback: Callable = _callbacks.get("safe", Callable())
	if callback.is_valid():
		var safe := bool(callback.call(x, z))
		if _perception_active: _safe_cache[key] = safe
		return safe
	return true


func _touches_ocean(point: Vector3) -> bool:
	var callback: Callable = _callbacks.get("ocean", Callable())
	if callback.is_valid(): return bool(callback.call(point))
	return (absf(point.x) > 280.0 or absf(point.z) > 280.0) and point.y <= 0.2


func _segment_clear(from: Vector3, to: Vector3) -> bool:
	var callback: Callable = _callbacks.get("blocked", Callable())
	return not callback.is_valid() or float(callback.call(from, to)) >= from.distance_to(to) - 0.08


func _ammo_kind(weapon: String) -> String:
	return Items.ammo_for_weapon(weapon)


static func _array(point: Vector3) -> Array:
	return [point.x, point.y, point.z]


static func _number(value: Variant) -> bool:
	return value is int or value is float


func cleanup() -> void:
	# Registry ammunition hooks and storm queries bind this RefCounted domain.
	# Break those ownership cycles when leaving or replaying a match.
	if registry != null:
		if registry.ammo_take.is_valid() and registry.ammo_take.get_object() == self:
			registry.ammo_take = Callable()
		if registry.ammo_available.is_valid() and registry.ammo_available.get_object() == self:
			registry.ammo_available = Callable()
	for id in actors:
		if bool(actors[id].bot):
			registry.leave_room(int(id))
			stage.remove_player(int(id))
	actors.clear()
	_spectator_targets.clear()
	_navigation_jobs.clear()
	_navigation_queue.clear()
	_perception_cells.clear()
	storm.cleanup()
	_callbacks.clear()
	phase = "idle"
	result.clear()
	_events.clear()


func _set_position(id: int, point: Vector3) -> void:
	var state: Dictionary = registry.get_state(id)
	if state.is_empty() or not point.is_finite(): return
	state.position = point
	state.last_move = _now
	stage.set_position(id, point)


func _forward_stage(response: Dictionary) -> void:
	if not bool(response.get("ok", false)): return
	for event in response.get("events", []):
		_events.append({"kind": "stage_event", "data": event.duplicate(true)})


func _take_ammo(id: int, weapon: String, needed: int) -> int:
	return int(stage.take_ammo(id, weapon, needed))


func _ammo_available(id: int, weapon: String) -> int:
	if not stage.inventories.has(id): return 0
	return int(stage.inventories[id].reserves.get(Items.ammo_for_weapon(weapon), 0))


func _blocked_distance(from: Vector3, to: Vector3) -> float:
	var callback: Callable = _callbacks.get("blocked", Callable())
	return float(callback.call(from, to)) if callback.is_valid() else from.distance_to(to)


func has_opponents() -> bool:
	return _initial_factions >= 2


func _cover_point(id: int, enemy_at: Vector3) -> Vector3:
	var at: Vector3 = registry.get_state(id).position
	var best := Vector3.INF
	var best_score := -INF
	for radius in [5.0, 8.0]:
		for index in 12:
			var angle := float(index) * TAU / 12.0 + float(id % 5) * 0.3
			var point := at + Vector3(cos(angle), 0, sin(angle)) * float(radius)
			if not _safe(point.x, point.z) or not _patrol_in_safe_circle(point): continue
			point.y = _height(point.x, point.z) + 0.05
			if absf(point.y - at.y) > 2.5 or not _walking_clear(at, point): continue
			if _segment_clear(point + Vector3.UP * 1.1, enemy_at + Vector3.UP * 1.1): continue
			var score := point.distance_to(enemy_at) - float(radius) * 0.8
			if score > best_score: best_score = score; best = point
	return best


func _can_receive(inventory: RefCounted, item: String) -> bool:
	if item.begins_with("ammo_"): return true
	for slot in inventory.slots:
		if slot.is_empty(): return true
		if str(slot.get("id","")) == item:
			if int(slot.get("count",0)) < int(Items.get_item(item).get("stack",1)): return true
			if Weapons.is_valid(item) and int(slot.get("magazine",0)) == 0: return true
	return false


func _build_navigation(cache_only := false) -> void:
	_navigation_built = true
	_navigation.clear()
	_navigation_points.clear()
	for point in _callbacks.get("nav_points",[]):
		if point is Vector3 and point.is_finite():_navigation_points.append(Vector3(point.x,_height(point.x,point.z)+.05,point.z))
	# Public terrain waypoints connect isolated building door graphs without a
	# per-frame navmesh rebuild. Every edge is collision/grade tested once.
	if not _navigation_points.is_empty():
		# 0.2.1: pontos da malha dentro das construções novas ficam de fora.
		var excluded: Callable = _callbacks.get("nav_exclude", Callable())
		for x in range(-240,241,24):
			for z in range(-240,241,24):
				if excluded.is_valid() and bool(excluded.call(float(x),float(z))):continue
				if _safe(x,z):_navigation_points.append(Vector3(x,_height(x,z)+0.05,z))
	for index in _navigation_points.size():_navigation.add_point(index,_navigation_points[index])
	if str(_callbacks.get("navigation_cache_id", "")) == NavigationCache015.MAP_ID and NavigationCache015.install(_navigation, _navigation_points):
		navigation_loaded_from_cache = true
		return
	if cache_only:
		_navigation_built = false
		return
	for index in _navigation_points.size():
		var nearby: Array = []
		for other in _navigation_points.size():
			if other == index:continue
			var distance: float = _navigation_points[index].distance_squared_to(_navigation_points[other])
			if distance <= 120.0*120.0:nearby.append({"id":other,"distance":distance})
		nearby.sort_custom(func(a,b):return a.distance<b.distance)
		for value in nearby.slice(0,12):
			var other := int(value.id)
			if _navigation.are_points_connected(index,other):continue
			if _navigation_segment(_navigation_points[index],_navigation_points[other]):_navigation.connect_points(index,other)


## 0.2.1: desliga o trecho do mapa entre o ponto mais perto do bot e o alvo travado.
var blocked_navigation_edges := 0
func _block_navigation_edge(at: Vector3, next: Vector3) -> void:
	if _navigation_points.is_empty(): return
	var target := _navigation.get_closest_point(next)
	if target < 0 or _navigation_points.size() <= target or _navigation_points[target].distance_to(next) > 0.5: return
	var from := -1
	var best := INF
	for other in _navigation.get_point_connections(target):
		if other >= _navigation_points.size(): continue
		var distance: float = _navigation_points[other].distance_to(at)
		if distance < best: best = distance; from = other
	if from < 0 or best > 30.0: return
	if _navigation.are_points_connected(from, target) and not _walking_clear(at, next):
		_navigation.disconnect_points(from, target)
		_navigation_links.clear()
		blocked_navigation_edges += 1


func _walking_clear(from: Vector3, to: Vector3) -> bool:
	var direction := Vector3(to.x-from.x,0,to.z-from.z)
	if direction.length_squared() < 0.00001:return true
	var side := Vector3(-direction.z,0,direction.x).normalized()*0.28
	# Match the humanoid footprint, not a zero-width centre ray that accepts
	# a diagonal doorway cut through a jamb, partition or kitchen counter.
	for offset in [Vector3.ZERO,side,-side]:
		var origin: Vector3 = from + Vector3.UP * 0.7 + offset
		var destination: Vector3 = to + Vector3.UP * 0.7 + offset
		if _blocked_distance(origin, destination) < origin.distance_to(destination) - 0.005: return false
	return true


func _patrol_in_safe_circle(point: Vector3) -> bool:
	if storm.state in ["WAITING","FINISHED"]:return true
	var radius: float = maxf(0.0,float(storm.next_radius)-8.0)
	return Vector2(point.x,point.z).distance_to(storm.next_center)<=radius+0.1


func _select_patrol_goal(id: int) -> Vector3:
	var actor: Dictionary = actors[id]
	var at: Vector3 = registry.get_state(id).position
	var best := Vector3.INF
	var score := INF
	var turn := int(actor.patrol_index)
	actor.patrol_index = turn + 1
	for index in 25:
		var x: float = float(index%5-2)*108.0
		var z: float = float(floori(float(index)/5.0)-2)*108.0
		var point := Vector3(x,_height(x,z)+.05,z)
		var distance := at.distance_to(point)
		if distance<10.0 or not _safe(x,z) or not _patrol_in_safe_circle(point):continue
		var value := distance * (0.35 if str(actor.personality) == "explorer" else 1.0) + float(posmod(index*7+turn+id,25))*2.4
		if point.distance_to(actor.patrol_goal)<3.0:value+=80.0
		if value<score:score=value;best=point
	if not best.is_finite() and storm.state not in ["WAITING","FINISHED"]:
		var point: Vector2 = storm.next_center
		best = Vector3(point.x,_height(point.x,point.y)+.05,point.y)
	return best


func _navigation_segment(from: Vector3, to: Vector3) -> bool:
	# 0.2.1: nos dois sentidos. Um raio que nasce colado numa parede fina não a vê, e o
	# trecho do mapa era aceito num sentido e atravessava a parede no outro.
	if not _walking_clear(from, to) or not _walking_clear(to, from): return false
	# Validate the same grounded route that locomotion follows. A single
	# diagonal ray and sparse 8m grade checks accepted edges through windows
	# and off raised foundations, then replanned that impossible edge forever.
	var samples := maxi(1, ceili(Vector2(to.x - from.x, to.z - from.z).length() / 0.35))
	var previous := from
	for index in range(1, samples + 1):
		var point := from.lerp(to, float(index) / samples)
		if not _safe(point.x, point.z): return false
		point.y = _height(point.x, point.z) + 0.05
		var horizontal := Vector2(point.x - previous.x, point.z - previous.z).length()
		if absf(point.y - previous.y) > maxf(0.45, horizontal * 0.9): return false
		if not _walking_clear(previous, point) or not _walking_clear(point, previous): return false
		previous = point
	return true


func _find_navigation_path(from: Vector3,to: Vector3) -> PackedVector3Array:
	# Scene bodies are still entering the physics server during configure().
	# Build on the first grounded request so collision queries see actual walls.
	if not _navigation_built: _build_navigation()
	var count := _navigation_points.size()
	if count == 0:return PackedVector3Array()
	_navigation.add_point(count,from)
	_navigation.add_point(count+1,to)
	navigation_queries += 1
	for endpoint in [count,count+1]:
		var origin := from if endpoint==count else to
		var links: Array = _navigation_links.get(origin, [])
		if not _navigation_links.has(origin):
			var nearby: Array=[]
			for index in count:
				var distance: float=origin.distance_squared_to(_navigation_points[index])
				if distance < 130.0*130.0:nearby.append({"id":index,"distance":distance})
			nearby.sort_custom(func(a,b):return a.distance<b.distance)
			for candidate in nearby.slice(0,16):
				if _navigation_segment(origin,_navigation_points[int(candidate.id)]):links.append(int(candidate.id))
			if _navigation_links.size() >= 256:_navigation_links.erase(_navigation_links.keys()[0])
			_navigation_links[origin] = links
		for link in links:_navigation.connect_points(endpoint,int(link))
	var path := _navigation.get_point_path(count,count+1)
	_navigation.remove_point(count)
	_navigation.remove_point(count+1)
	if not path.is_empty():path.remove_at(0)
	return path


func _support_height(x:float,z:float,feet_y:float)->float:
	var base:=_height(x,z)
	var from:=Vector3(x,feet_y+.55,z)
	var to:=Vector3(x,minf(base-.25,feet_y-1.0),z)
	var total:=from.distance_to(to)
	var hit:=_blocked_distance(from,to)
	return maxf(base,from.y-hit) if hit<total-.001 else base


func _roof_exit(at:Vector3)->Vector3:
	for radius in [3.0,6.0,9.0,12.0]:
		for index in 12:
			var direction:=Vector3(cos(float(index)*TAU/12.0),0,sin(float(index)*TAU/12.0))
			var point:Vector3=at+direction*float(radius)
			if not _safe(point.x,point.z):continue
			if _support_height(point.x,point.z,at.y)>at.y-1.5:continue
			if _segment_clear(at+Vector3.UP*.7,point+Vector3.UP*.7):return point
	return Vector3.INF


func _prepare_perception()	-> void:
	# Build once for both hearing and sight; cells retain their Arrays between ticks.
	for cell in _perception_cells.values(): cell.clear()
	for id in actors:
		var state: Dictionary = registry.get_state(int(id))
		if not bool(state.get("alive", false)): continue
		var at: Vector3 = state.position
		var key := Vector2i(floori(at.x / 32.0), floori(at.z / 32.0))
		if not _perception_cells.has(key): _perception_cells[key] = []
		_perception_cells[key].append(int(id))
	_perception_tick = int(floor(_now * 10.0 + 0.0001))
	_perception_active = true


func _perception_candidates(at: Vector3, radius: float) -> Array:
	# Direct decision/test callers use live actor state. A cell includes one whole
	# authority displacement of margin, since earlier actors can already have moved.
	if not _perception_active or _perception_tick != int(floor(_now * 10.0 + 0.0001)): return actors.keys()
	var result: Array = []
	var low := Vector2i(floori((at.x-radius-2.0)/32.0), floori((at.z-radius-2.0)/32.0))
	var high := Vector2i(floori((at.x+radius+2.0)/32.0), floori((at.z+radius+2.0)/32.0))
	for x in range(low.x, high.x+1):
		for z in range(low.y, high.y+1):
			var key := Vector2i(x,z)
			if _perception_cells.has(key): result.append_array(_perception_cells[key])
	return result


func _queue_navigation_path(id: int, from: Vector3, to: Vector3) -> void:
	# One retained job per actor. A changing combat target cannot discard another
	# bot's work or restart its connector scan on every brain tick.
	if _navigation_jobs.has(id): return
	_navigation_jobs[id] = {"from": from, "to": to, "a": null, "b": null, "queued_at": _now}
	_navigation_queue.append(id)
	actors[id].nav_goal = to
	actors[id].nav_until = _now + 2.0


func _advance_navigation_jobs() -> void:
	var tick := int(floor(_now * 10.0 + 0.0001))
	if tick == _navigation_tick: return
	_navigation_tick = tick
	navigation_work_samples = 0
	navigation_work_usec = 0
	if _navigation_queue.is_empty(): return
	var begun := Time.get_ticks_usec()
	if not _navigation_built: _build_navigation()
	# The deterministic sample ceiling also bounds work on slower mobile CPUs.
	# Wall time prevents a terrain callback from consuming an entire render frame.
	while not _navigation_queue.is_empty() and navigation_work_samples < NAVIGATION_MAX_SAMPLES:
		if Time.get_ticks_usec()-begun >= NAVIGATION_BUDGET_USEC: break
		_navigation_cursor = posmod(_navigation_cursor, _navigation_queue.size())
		var id := _navigation_queue[_navigation_cursor]
		var job: Dictionary = _navigation_jobs[id]
		if not actors.has(id) or not bool(registry.get_state(id).get("alive", false)):
			_finish_navigation_job(id)
			continue
		if job.a == null:
			job.a = NavigationEndpoint015.new()
			job.a.configure(job.from, _navigation_points, _navigation_links.get(job.from, []), _height, _safe, _walking_clear)
		elif job.b == null:
			job.b = NavigationEndpoint015.new()
			job.b.configure(job.to, _navigation_points, _navigation_links.get(job.to, []), _height, _safe, _walking_clear)
		elif not bool(job.a.ready):
			job.a.advance()
		elif not bool(job.b.ready):
			job.b.advance()
		else:
			# The nearest valid connector normally reaches the connected island graph.
			# If a component is isolated, continue the exact same sixteen candidates.
			var path := _solve_navigation_links(job.from, job.to, job.a.links, job.b.links)
			if not path.is_empty() or (bool(job.a.exhausted) and bool(job.b.exhausted)):
				actors[id].nav_path = path
				actors[id].nav_goal = job.to
				actors[id].nav_until = _now + 2.0
				_cache_navigation_links(job.from, job.a.links)
				_cache_navigation_links(job.to, job.b.links)
				_finish_navigation_job(id)
				# An AStar solve is tiny; still allow only one route completion per tick.
				break
			job.a.search_more()
			job.b.search_more()
		navigation_work_samples += 1
		_navigation_cursor += 1
	navigation_work_usec = Time.get_ticks_usec()-begun


func _finish_navigation_job(id: int) -> void:
	if _navigation_jobs.has(id):
		navigation_max_wait = maxf(navigation_max_wait, _now-float(_navigation_jobs[id].queued_at))
		navigation_jobs_finished += 1
	_navigation_jobs.erase(id)
	var index := _navigation_queue.find(id)
	if index >= 0: _navigation_queue.remove_at(index)
	if not _navigation_queue.is_empty(): _navigation_cursor = posmod(_navigation_cursor, _navigation_queue.size())


func _cache_navigation_links(origin: Vector3, links: Array) -> void:
	if _navigation_links.size() >= 256 and not _navigation_links.has(origin):
		_navigation_links.erase(_navigation_links.keys()[0])
	_navigation_links[origin] = links.duplicate()


func _solve_navigation_links(from: Vector3, to: Vector3, from_links: Array, to_links: Array) -> PackedVector3Array:
	if from_links.is_empty() or to_links.is_empty(): return PackedVector3Array()
	var count := _navigation_points.size()
	_navigation.add_point(count, from)
	_navigation.add_point(count+1, to)
	for link in from_links: _navigation.connect_points(count, int(link))
	for link in to_links: _navigation.connect_points(count+1, int(link))
	navigation_queries += 1
	var path := _navigation.get_point_path(count, count+1)
	_navigation.remove_point(count)
	_navigation.remove_point(count+1)
	if not path.is_empty(): path.remove_at(0)
	return path


func _item_rarity(item: String) -> String:
	return str(Items.WEAPON_RARITIES.get(item, "common")) if Weapons.is_valid(item) else str(Items.ITEMS.get(item, {}).get("rarity", "common"))
