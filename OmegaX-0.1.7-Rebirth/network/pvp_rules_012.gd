class_name PvpRules012
extends RefCounted
## Human-only elimination match. Team IDs are authoritative and separate from squads.

var options: Dictionary = clean_options({})
var teams: Dictionary = {}
var active := false
var finished := false
var winner_team := 0
var started_at := 0.0
var eliminated_at: Dictionary = {}
var _kills: Dictionary = {}
var _rules: RefCounted
var _mapping: Dictionary = {}


static func clean_options(supplied: Dictionary) -> Dictionary:
	var mode := str(supplied.get("team_mode", "ffa"))
	return {"max_players": clampi(int(supplied.get("max_players", 32)), 2, 32),
		"team_mode": mode if mode in ["ffa", "auto", "manual"] else "ffa",
		"team_count": clampi(int(supplied.get("team_count", 2)), 2, 16),
		"assignments": supplied.get("assignments", {}).duplicate(true) if supplied.get("assignments", {}) is Dictionary else {}}


static func resolve(supplied: Dictionary, peers: Array) -> Dictionary:
	var config := clean_options(supplied)
	var members := peers.duplicate()
	members.sort()
	if members.size() < 2 or members.size() > int(config.max_players):
		return {"ok": false, "error": "PVP exige de 2 até a capacidade configurada de jogadores humanos."}
	var result := {}
	var mode := str(config.team_mode)
	if mode != "ffa" and int(config.team_count) > members.size():
		return {"ok": false, "error": "Cada equipe precisa de pelo menos um jogador humano."}
	if mode == "manual":
		for raw_id in config.assignments:
			var id := int(raw_id)
			if str(id) != str(raw_id) or id not in members or result.has(id):
				return {"ok": false, "error": "Atribuição duplicada ou jogador inválido na equipe."}
			var team := int(config.assignments[raw_id])
			if team < 1 or team > int(config.team_count):
				return {"ok": false, "error": "Equipe inválida. Escolha uma equipe configurada."}
			result[id] = team
		if result.size() != members.size():
			return {"ok": false, "error": "Atribua uma equipe a todos os jogadores antes de iniciar."}
	else:
		for index in members.size():
			result[int(members[index])] = index + 1 if mode == "ffa" else index % int(config.team_count) + 1
	var populated := {}
	for team in result.values(): populated[int(team)] = true
	if populated.size() < 2 or (mode != "ffa" and populated.size() != int(config.team_count)):
		return {"ok": false, "error": "Todas as equipes configuradas precisam de jogadores adversários."}
	return {"ok": true, "teams": result}


func start(registry: RefCounted, mapping: Dictionary, supplied: Dictionary, now: float, height: Callable, safe: Callable) -> Dictionary:
	var resolved := resolve(supplied, mapping.keys())
	if not bool(resolved.get("ok", false)): return resolved
	options = clean_options(supplied)
	teams = resolved.teams
	_rules = registry
	_mapping = mapping.duplicate()
	var placed := {}
	var groups := {}
	for peer in teams:
		var team := int(teams[peer])
		if not groups.has(team): groups[team] = []
		groups[team].append(int(peer))
	var team_ids := groups.keys()
	team_ids.sort()
	for index in team_ids.size():
		var team := int(team_ids[index])
		var angle := TAU * float(index) / float(team_ids.size()) + 0.3
		var anchor := Vector2(cos(angle), sin(angle)) * 174.0
		for member_index in groups[team].size():
			var peer := int(groups[team][member_index])
			var point := _spawn_point(anchor, member_index, team, placed, height, safe)
			if not point.is_finite():
				return {"ok": false, "error": "Não foi possível encontrar pontos de início seguros para todas as equipes."}
			placed[peer] = {"position": point, "team": team}
	for peer in teams:
		var actor := int(mapping[peer])
		var state: Dictionary = registry.get_state(actor)
		state.position = placed[peer].position
		state.squad_id = 1000000 + int(teams[peer])
		state.team_id = int(teams[peer])
		state.alive = true
		state.health = 100
		state.shield = 0
		state.downed = false
		state.generation = int(state.generation) + 1
		state.last_move = now
		state.protected_until = now + 2.0
	registry.permanent_elimination = true
	registry.respawn_limit = 0
	registry.friendly_fire = false
	active = true
	finished = false
	winner_team = 0
	started_at = now
	eliminated_at.clear()
	_kills.clear()
	return {"ok": true}


func _spawn_point(anchor: Vector2, member_index: int, team: int, placed: Dictionary, height: Callable, safe: Callable) -> Vector3:
	for attempt in 400:
		var angle := float(attempt + member_index * 19) * 2.399963
		var radius := 4.0 + sqrt(float(attempt + member_index * 3)) * 2.0
		var xz := anchor + Vector2(cos(angle), sin(angle)) * radius
		if absf(xz.x) > 255.0 or absf(xz.y) > 255.0: continue
		if safe.is_valid() and not bool(safe.call(xz.x, xz.y)): continue
		var point := Vector3(xz.x, float(height.call(xz.x, xz.y)) + 0.05 if height.is_valid() else 0.05, xz.y)
		if not point.is_finite(): continue
		var clear := true
		for existing in placed.values():
			var distance := Vector2(point.x - existing.position.x, point.z - existing.position.z).length()
			if distance < (3.0 if int(existing.team) == team else 24.0): clear = false; break
		if clear: return point
	return Vector3.INF


func step(now: float) -> bool:
	if not active or finished: return false
	var survivors := {}
	for peer in teams:
		var state: Dictionary = _rules.get_state(int(_mapping.get(peer, 0)))
		if not state.is_empty(): _kills[peer] = int(state.get("kills", 0))
		if bool(state.get("alive", false)):
			survivors[int(teams[peer])] = true
		elif not eliminated_at.has(peer):
			eliminated_at[peer] = now
	if survivors.size() > 1: return false
	finished = true
	winner_team = int(survivors.keys()[0]) if survivors.size() == 1 else 0
	_rules.match_finished = true
	return true


func remove(peer: int, now: float) -> void:
	if not active or finished or not teams.has(peer): return
	var state: Dictionary = _rules.get_state(int(_mapping.get(peer, 0)))
	_kills[peer] = int(state.get("kills", 0))
	_rules.eliminate_player(int(_mapping.get(peer, 0)), now, 0, "disconnect")
	if not eliminated_at.has(peer): eliminated_at[peer] = now


func snapshot(now: float) -> Dictionary:
	var members := []
	for peer in teams:
		var state: Dictionary = _rules.get_state(int(_mapping.get(peer, 0))) if _rules != null else {}
		members.append({"id": int(peer), "team_id": int(teams[peer]), "alive": bool(state.get("alive", false)), "kills": int(state.get("kills", _kills.get(peer, 0)))})
	return {"phase": "finished" if finished else ("active" if active else "waiting"), "team_mode": options.team_mode,
		"team_count": options.team_count, "participants": members, "winner_team": winner_team, "server_time": now}


func result_for(peer: int, now: float) -> Dictionary:
	if not teams.has(peer): return {}
	var state: Dictionary = _rules.get_state(int(_mapping.get(peer, 0)))
	var team := int(teams[peer])
	var total_kills := 0
	for member in teams:
		if int(teams[member]) == team:
			total_kills += int(_rules.get_state(int(_mapping.get(member, 0))).get("kills", _kills.get(member, 0)))
	return {"team_id": team, "team_mode": options.team_mode, "team_kills": total_kills, "kills": int(state.get("kills", _kills.get(peer, 0))),
		"won": finished and winner_team == team, "placement": 1 if finished and winner_team == team else 0,
		"finished": true, "global_finished": finished, "survival_seconds": maxf(0.0, float(eliminated_at.get(peer, now)) - started_at)}


func team_alive(peer: int) -> bool:
	if not teams.has(peer): return false
	for member in teams:
		if int(teams[member]) == int(teams[peer]) and bool(_rules.get_state(int(_mapping.get(member, 0))).get("alive", false)):
			return true
	return false
