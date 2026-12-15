class_name BattleLocal012
extends Node
## Adaptador solo: a mesma autoridade de combate/loot da sala simula os 26 atores.
## Não usa sockets, não pausa o mundo e não concede resultados pelo cliente.
signal snapshot_changed(data: Dictionary)
signal shot_received(data: Dictionary)
signal stage_event(data: Dictionary)
signal match_finished(data: Dictionary)
signal feed_event(data: Dictionary)

const Rooms = preload("res://network/room_registry.gd")
const Battle = preload("res://network/battle_royale_rules_012.gd")
const Profile = preload("res://scripts/profile_009.gd")
const Rewards = preload("res://scripts/match_rewards_012.gd")
const Weapons = preload("res://scripts/weapon_catalog.gd")
const NavCache = preload("res://scripts/navigation_cache_015.gd")
const LOCAL_ACTOR := 2
const STEP := 0.1
var registry: RefCounted
var authority: RefCounted
var rules: RefCounted
var _world: Node3D
var _stage: Node
var _online: Node
var _code := ""
var elapsed := 0.0
var _accumulator := 0.0
var _result_sent := false
var _global_result_sent := false
var _configured := false


func configure(world: Node3D, stage_one: Node, online_world: Node) -> void:
	# Publish each 10 Hz sample after the matching 60 Hz CharacterBody move.
	process_physics_priority = 20
	_world = world
	_stage = stage_one
	_online = online_world
	registry = Rooms.new()
	registry.configure(_height, _blocked)
	var joined: Dictionary = registry.create_room(LOCAL_ACTOR,0.0)
	if not bool(joined.get("ok",false)):
		push_error("Não foi possível criar a autoridade local de Battle Royale.")
		return
	_code = str(joined.code)
	authority = stage_one.get("authority")
	if authority == null:
		push_error("Battle Royale precisa da autoridade de itens já configurada.")
		return
	authority.remove_player(1)
	var state: Dictionary = registry.get_state(LOCAL_ACTOR)
	state.skin = Profile.get_selected("skin")
	state.nick = Profile.get_nick()
	authority.ensure_player(LOCAL_ACTOR,state)
	_stage.bind_external_battle(self,registry,authority,LOCAL_ACTOR)
	var callbacks := {"height":_height,"blocked":_blocked,"safe":_safe,"ocean":_ocean,"navigation_cache_id":NavCache.MAP_ID}
	if world.has_method("get_bot_navigation_points"):
		callbacks.nav_points = world.get_bot_navigation_points()
	if world.has_method("is_bot_navigation_blocked"):
		callbacks.nav_exclude = world.is_bot_navigation_blocked
	var terrain: Node = world.get("terrain")
	if is_instance_valid(terrain) and terrain.has_method("get_mountain_routes"):
		var points: Array = callbacks.get("nav_points", []).duplicate()
		for path in terrain.get_mountain_routes():
			for point in path: points.append(point)
		callbacks.nav_points = points
	rules = Battle.new()
	rules.configure(registry,authority,_code,int(authority.match_seed),str(world.get_tree().get_meta("br_difficulty",world.get_tree().get_meta("battle_difficulty","normal"))),callbacks)
	rules.start(0.0,[LOCAL_ACTOR],25)
	_configured = true
	elapsed = 0
	_accumulator = 0
	_result_sent = false
	_global_result_sent = false
	_publish()
	set_process(false)
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	_advance_authority(delta)


# Kept callable for deterministic replay tools; production runs on physics.
func _process(delta: float) -> void:
	_advance_authority(delta)


## 0.2.1: os bots são divididos em BOT_SLICES grupos; um grupo por quadro de física,
## e a atualização da tela ganha um quadro só para ela. Cada bot continua
## pensando/andando uma vez a cada STEP (0,1 s), mas o trabalho não cai todo no
## mesmo quadro (era a origem das travadinhas periódicas).
# 0.2.7: 4 fatias de bots + estado do inventário/itens + tela = 6 quadros de física
# por passo (0,1 s). Antes o inventário/itens e a tela caíam no MESMO quadro, o
# mais pesado da partida (~4 ms no PC, ~20 ms num celular fraco, 10x por segundo).
const BOT_SLICES := 4
const STAGE_MARK := -2
const PUBLISH_MARK := -1
var _bot_pending: Array = []
var _bot_step_time := 0.0


func _advance_authority(delta: float) -> void:
	if not _configured or rules == null or rules.phase == "finished": return
	_accumulator += minf(delta,0.25)
	var count := 0
	while _accumulator + 0.000001 >= STEP and count < 3 and rules.phase != "finished":
		_accumulator = maxf(0.0, _accumulator - STEP)
		# Se o celular atrasou, termina os bots do passo anterior antes do próximo.
		_flush_bot_slices()
		elapsed += STEP
		count += 1
		if not rules.is_airborne(LOCAL_ACTOR) and bool(registry.get_state(LOCAL_ACTOR).get("alive",false)):
			# Solo movement already collided through the existing CharacterBody3D.
			var player: Node3D = _world.get("player")
			if is_instance_valid(player): authority.set_position(LOCAL_ACTOR,player.global_position)
		registry.tick(elapsed)
		for event in authority.step(STEP,elapsed): _stage_event(event)
		_rule_events(rules.step(STEP,elapsed,false))
		_bot_step_time = elapsed
		_bot_pending = range(BOT_SLICES)
		_bot_pending.append(STAGE_MARK)
		_bot_pending.append(PUBLISH_MARK)
		# Fim de partida (vitória pela tempestade etc.) aparece na hora.
		if rules.phase == "finished": _publish()
	if not _bot_pending.is_empty() and rules.phase != "finished":
		var slice := int(_bot_pending.pop_front())
		# A tela recebe o estado uma vez por passo, depois que todos os bots andaram.
		if slice == PUBLISH_MARK: _publish(false)
		elif slice == STAGE_MARK: _publish_stage(true)
		else:
			_rule_events(rules.step_bots(slice, BOT_SLICES, STEP, _bot_step_time))
			if rules.phase == "finished": _publish()


func _flush_bot_slices() -> void:
	while not _bot_pending.is_empty() and rules.phase != "finished":
		var slice := int(_bot_pending.pop_front())
		if slice == PUBLISH_MARK: _publish(false)
		elif slice == STAGE_MARK: _publish_stage(true)
		else: _rule_events(rules.step_bots(slice, BOT_SLICES, STEP, _bot_step_time))


func _rule_events(events: Array) -> void:
	for event in events:
		match str(event.get("kind","")):
			"bot_shot": shot_received.emit(event)
			"stage_event": _stage_event(event.get("data",{}))
			"bot_reload": stage_event.emit({"kind":"reload_started","player":event.get("player",0)})
			"storm_damage": stage_event.emit(event)


func send_battle_action(request: Dictionary) -> bool:
	if not _configured: return false
	return bool(rules.action(LOCAL_ACTOR,request,elapsed).get("ok",false))


func stage_action(request: Dictionary) -> bool:
	if not _configured or str(rules.phase)=="finished" or not bool(registry.get_state(LOCAL_ACTOR).get("alive",false)): return false
	var kind := str(request.get("type",""))
	if kind not in ["move","select","cancel_use"] and not rules.can_attack(LOCAL_ACTOR): return false
	_sync_magazine(LOCAL_ACTOR)
	var response: Dictionary = authority.action(LOCAL_ACTOR,request,elapsed)
	if not bool(response.get("ok",false)): return false
	for event in response.get("events",[]): _stage_event(event)
	_publish()
	return true


func equip_weapon(id: String) -> bool:
	if not _configured: return false
	var inventory: RefCounted = authority.inventories[LOCAL_ACTOR]
	var slot: int = inventory.find_item(id)
	if slot < 0 or not bool(registry.get_state(LOCAL_ACTOR).get("alive",false)): return false
	_sync_magazine(LOCAL_ACTOR)
	var selected := int(inventory.selected)
	if selected < 0 or selected >= inventory.slots.size() or str(inventory.slots[selected].get("id","")) != id:
		inventory.selected = slot
	else: slot = selected
	if not registry.equip(LOCAL_ACTOR,id,elapsed): return false
	var state: Dictionary = registry.get_state(LOCAL_ACTOR)
	state.ammo = int(inventory.slots[slot].get("magazine",0))
	state.magazines[id] = int(state.ammo)
	_publish()
	return true


func request_reload() -> bool:
	if not _configured or not rules.can_attack(LOCAL_ACTOR): return false
	_cancel_priority()
	var accepted: bool = registry.request_reload(LOCAL_ACTOR,elapsed)
	_publish()
	return accepted


func attack(direction: Vector3, sequence: int, melee := false, heavy := false) -> Dictionary:
	if not _configured or not rules.can_attack(LOCAL_ACTOR): return {"ok":false}
	var state: Dictionary = registry.get_state(LOCAL_ACTOR)
	var inventory: RefCounted = authority.inventories[LOCAL_ACTOR]
	var selected := int(inventory.selected)
	if selected < 0 or selected >= inventory.slots.size() or str(inventory.slots[selected].get("id","")) != str(state.weapon_id): return {"ok":false}
	_cancel_priority()
	var result: Dictionary = registry.melee(LOCAL_ACTOR,direction,sequence,elapsed,heavy) if melee else registry.shoot(LOCAL_ACTOR,direction,sequence,elapsed)
	_sync_magazine(LOCAL_ACTOR)
	if bool(result.get("ok",false)): shot_received.emit(result)
	_publish()
	return result


func _cancel_priority() -> void:
	var response: Dictionary = authority.action(LOCAL_ACTOR,{"type":"cancel_use"},elapsed)
	for event in response.get("events",[]): _stage_event(event)


func _sync_magazine(id: int) -> void:
	if not authority.inventories.has(id): return
	var inventory: RefCounted = authority.inventories[id]
	var state: Dictionary = registry.get_state(id)
	var selected := int(inventory.selected)
	if Weapons.is_valid(str(state.get("weapon_id",""))) and selected >= 0 and selected < inventory.slots.size() and str(inventory.slots[selected].get("id","")) == str(state.get("weapon_id","")):
		inventory.slots[selected].magazine = int(state.get("ammo",0))


func _stage_event(event: Dictionary) -> void:
	if str(event.get("kind","")) == "explosion" and float(event.get("impulse",0.0)) > 0.0:
		rules.apply_impulse(_vector(event.get("position",[])),float(event.get("radius",6.0)),float(event.get("impulse",17.0)))
	elif str(event.get("kind","")) == "explosion":
		var at := _vector(event.get("position",[]))
		var radius := float(event.get("radius",7.5))
		var maximum := int(event.get("damage",100))
		var source_actor := int(event.get("owner",0))
		for id in rules.actors:
			var state: Dictionary = registry.get_state(int(id))
			if not bool(state.get("alive",false)): continue
			if int(id)!=source_actor and registry._allied(int(id),source_actor): continue
			var target: Vector3 = state.position + Vector3.UP*0.85
			var distance := at.distance_to(target)
			if distance >= radius or _blocked(at+Vector3.UP*0.12,target) < at.distance_to(target)-0.2: continue
			var hit: Dictionary = registry.damage_player(int(id),maxi(1,roundi(maximum*(1.0-distance/radius))),elapsed,source_actor)
			if int(hit.get("damage",0)) > 0:
				hit.kind="damage"
				hit.owner=source_actor
				stage_event.emit(hit)
	stage_event.emit(event)


## Ações do jogador (pegar, usar, trocar, recarregar) publicam tudo na hora.
## O ciclo de 0,1 s publica o inventário/itens e a tela em quadros separados.
func _publish(include_stage := true) -> void:
	if not _configured: return
	# Confirm elimination feedback before a winning snapshot opens the terminal
	# result HUD. This also covers immediate shots, grenades and environment hits.
	_drain_life_events()
	# The bridge owns Stage.step; StageOne only receives this authoritative state.
	if include_stage: _stage.publish_external_state()
	var snapshot := get_snapshot()
	snapshot_changed.emit(snapshot)
	var final_result := get_result()
	var global_done := str(rules.phase) == "finished"
	final_result.global_finished = global_done
	if bool(final_result.get("finished",false)) and (not _result_sent or (global_done and not _global_result_sent)):
		_result_sent=true
		_global_result_sent = global_done
		match_finished.emit(final_result)


func _publish_stage(periodic: bool) -> void:
	if not _configured: return
	_drain_life_events()
	_stage.publish_external_state(periodic)


func _drain_life_events() -> void:
	for event in registry.life_events:
		var victim := int(event.get("victim_id",event.get("target",0)))
		var shooter := int(event.get("killer_id",event.get("shooter",0)))
		var data: Dictionary=event.duplicate(true)
		data.victim_id=victim
		data.attacker_id=shooter
		data.killer_id=shooter
		data.confirmed = str(data.get("kind", "")) == "kill"
		data.match_id = rules.match_id
		data.total_kills = int(registry.get_state(shooter).get("kills", 0))
		data.event_id = "%s:%s:%s" % [rules.match_id, event.get("event_id",event.get("kind","")),victim]
		if not data.has("position"):
			var at: Vector3 = registry.get_state(victim).get("position",Vector3.INF)
			if at.is_finite(): data.position = [at.x,at.y,at.z]
		data.victim=str(rules.actors.get(victim,{}).get("nick","Jogador"))
		data.attacker=str(rules.actors.get(shooter,{}).get("nick","Ambiente"))
		feed_event.emit(data)
	registry.life_events.clear()


func get_snapshot() -> Dictionary:
	var data: Dictionary = rules.snapshot(elapsed,LOCAL_ACTOR) if rules != null else {}
	if not data.is_empty(): data.result = get_result()
	return data


func get_result() -> Dictionary:
	var data: Dictionary = rules.result_for(LOCAL_ACTOR) if rules != null else {}
	if bool(data.get("finished",false)):
		data.rewards = Rewards.calculate("battle_royale",data,bool(data.get("won",false)))
		data.xp = int(data.rewards.xp)
	return data


func get_stage_state() -> Dictionary:
	return authority.snapshot(LOCAL_ACTOR) if authority != null else {}


func apply_damage(amount: int) -> Dictionary:
	if not _configured or rules.phase == "finished": return {"damage":0,"killed":false}
	var result: Dictionary = registry.damage_player(LOCAL_ACTOR,amount,elapsed)
	if int(result.get("damage",0)) > 0:
		result.kind = "damage"
		result.target = LOCAL_ACTOR
		stage_event.emit(result)
		_publish()
	return result


func apply_fall_damage(amount: int) -> Dictionary:
	if not _configured or rules.phase == "finished" or amount <= 0: return {"damage":0,"killed":false}
	var result: Dictionary = registry.damage_health(LOCAL_ACTOR,clampi(amount,1,100),elapsed,"fall")
	if int(result.get("damage",0)) > 0:
		result.kind = "damage"
		result.target = LOCAL_ACTOR
		stage_event.emit(result)
		_publish()
	return result


func eliminate_local(reason: String = "ocean") -> bool:
	return eliminate(LOCAL_ACTOR,reason)


func eliminate(actor: int, reason: String = "ocean", attacker := 0) -> bool:
	if rules == null: return false
	var accepted: bool=rules.eliminate(actor,reason,elapsed,attacker)
	if accepted: _publish()
	return accepted


## 0.2.1: liga a horda corrompida aos bots (eles se enxergam e se atacam).
func bind_zombies(zombies: Node) -> void:
	if rules == null or not is_instance_valid(zombies) or not zombies.has_method("bot_attack"): return
	rules._callbacks.zombie_targets = zombies.corrupted_targets
	rules._callbacks.zombie_hit = zombies.bot_attack
	zombies.bind_bot_targets(rules.zombie_target_players, _damage_bot_from_zombie)


func _damage_bot_from_zombie(id: int, amount: int) -> void:
	if not _configured or rules == null or rules.phase == "finished" or id == LOCAL_ACTOR: return
	# A vida/escudo novos seguem no próximo retrato; a eliminação passa pelas regras.
	rules.damage_from_zombie(id, amount, elapsed)


func _height(x: float,z: float) -> float:
	var settlements: Node = _world.get("settlements")
	if is_instance_valid(settlements): return float(settlements.get_walkable_height(x,z))
	return float(_world.get("terrain").get_height(x,z))


func _blocked(from: Vector3,to: Vector3) -> float:
	if not is_instance_valid(_world) or not _world.is_inside_tree(): return from.distance_to(to)
	var query:=PhysicsRayQueryParameters3D.create(from,to,1)
	query.collide_with_areas=false
	var hit: Dictionary=_world.get_world_3d().direct_space_state.intersect_ray(query)
	return from.distance_to(hit.position) if not hit.is_empty() else from.distance_to(to)


func _safe(x: float,z: float) -> bool:
	if absf(x)>267 or absf(z)>267: return false
	var terrain: Node=_world.get("terrain")
	# Shallow inland water is traversable; only the edge ocean is fatal.
	# Refusing all water here can imprison a legitimate river landing forever.
	if _ocean(Vector3(x,-2.0,z)): return false
	# Spawn exclusions reserve whole houses/porches for zombies; those regions
	# are valid walking space for BR. Actual swept collision rays reject walls.
	var ground: float = terrain.get_height(x,z)
	var floor_height := _height(x,z)
	return floor_height > ground + 0.04 or (terrain.get_normal(x,z) as Vector3).y >= 0.68


func _ocean(point: Vector3) -> bool:
	if _world.has_method("is_mortal_ocean"): return bool(_world.is_mortal_ocean(point))
	return (absf(point.x)>280 or absf(point.z)>280) and point.y<=0.2


static func _vector(value: Variant) -> Vector3:
	if value is Vector3: return value
	if value is Array and value.size()>=3: return Vector3(float(value[0]),float(value[1]),float(value[2]))
	return Vector3.ZERO


func cleanup() -> void:
	set_process(false)
	set_physics_process(false)
	_configured=false
	if rules!=null: rules.cleanup()


func _exit_tree() -> void:
	cleanup()
