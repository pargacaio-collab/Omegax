class_name BattleSpectator012
extends Node
## Observa apenas réplicas reais e metadados confirmados pela autoridade.
const EventAudio015 = preload("res://scripts/event_audio_014.gd")
const DEATH_SECONDS := 1.05
const CHAIN_SECONDS := 0.85
var active := false
var target_id := 0
var history: Array[int] = []
var result: Dictionary = {}
var _world: Node3D
var _session: Node
var _combat: Node
var _actors: Dictionary = {}
var _eliminations: Dictionary = {}
var _pending_id := 0
var _delay := 0.0
var _refresh := 0.0
var _observed_death := 0
var _alive := 0
var _finished := false
var _match_id := ""
var _server_time := -INF
var _authoritative_target := 0

func configure(world: Node3D, session: Node, combat: Node) -> void:
	_world = world
	_session = session
	_combat = combat
	set_process(true)

func begin(data: Dictionary) -> void:
	if _session.game_mode != "battle_royale" or active or _finished: return
	active = true
	result = data.duplicate(true)
	_pending_id = int(data.get("killer_id",0))
	_delay = DEATH_SECONDS
	_combat.stop_emote()
	_world.controls.reset_input()
	_world.controls.set_input_blocked(true)
	_world.controls.hide()
	if is_instance_valid(_combat._hud) and _combat._hud.has_method("set_spectator_state"): _combat._hud.set_spectator_state({"active":true,"peer_id":0,"phase":"death"})
	_world.camera_rig.set_first_person(false)
	if _world.camera_rig.has_method("set_transport_target"):
		_world.camera_rig.set_transport_target(null,false)
	_publish()

func apply_snapshot(data: Dictionary) -> void:
	var match_id := str(data.get("match_id",_match_id))
	if not _match_id.is_empty() and match_id != _match_id: return
	_match_id = match_id
	var stamp := float(data.get("server_time",_server_time))
	# A late packet cannot resurrect an observed victim or reopen a final result.
	if stamp < _server_time or _finished: return
	_server_time = stamp
	_actors.clear()
	_alive = int(data.get("alive",0))
	for actor in data.get("participants",[]):
		if not actor is Dictionary: continue
		var id := int(actor.get("id",0))
		if id <= 0: continue
		# 0.2.7: cópia rasa; só campos de primeiro nível são alterados aqui.
		var copy: Dictionary = actor.duplicate()
		if _eliminations.has(id):
			copy.alive = false
			if int(copy.get("killer_id",0)) > 0:
				_eliminations[id].killer_id = int(copy.killer_id)
			copy.merge(_eliminations[id],true)
		elif not bool(copy.get("alive",false)):
			_eliminations[id] = {"alive":false,"killer_id":int(copy.get("killer_id",0)),
				"elimination_id":str(copy.get("elimination_id","")),"nick":str(copy.get("nick",""))}
		_actors[id] = copy
	_authoritative_target = int(data.get("spectator_target",0))
	var inventory_state: Dictionary = data.get("spectator_inventory", {}) if data.get("spectator_inventory", {}) is Dictionary else {}
	var inventory_actor := int(inventory_state.get("actor_id",0))
	if inventory_actor > 0 and inventory_actor == _authoritative_target and _actors.has(inventory_actor):
		for key in ["inventory","ammo","reloading","reload_remaining","action"]:
			if inventory_state.has(key): _actors[inventory_actor][key] = inventory_state[key]
	if str(data.get("phase","")) == "finished" or bool(data.get("global_finished",false)):
		_finished = true
		finish()

func _process(delta: float) -> void:
	if not active: return
	_delay = maxf(0.0,_delay-delta)
	if target_id > 0 and not _valid(target_id) and _observed_death != target_id:
		_observed_death = target_id
		_pending_id = int(_actors.get(target_id,_eliminations.get(target_id,{})).get("killer_id",0))
		_delay = CHAIN_SECONDS
	if _delay <= 0.0 and (target_id == 0 or _observed_death == target_id or not is_instance_valid(_actor_node(target_id))):
		_select_target()
	_refresh += delta
	if _refresh >= 0.1:
		_refresh = 0.0
		_publish()

func _chain_target(start: int) -> int:
	var seen: Dictionary = {}
	var next := start
	while next > 0 and not seen.has(next):
		seen[next] = true
		if _valid(next): return next
		var actor: Dictionary = _actors.get(next,_eliminations.get(next,{}))
		if actor.is_empty(): break
		next = int(actor.get("killer_id",0))
	return 0

func _select_target() -> void:
	if not active or _finished: return
	# The killer may already have died while the death animation was playing.
	# Resolve the whole chain before considering an unrelated living fallback.
	var wanted := _authoritative_target if _valid(_authoritative_target) else (_pending_id if _pending_id > 0 else target_id)
	if target_id == 0 and wanted <= 0:
		wanted = int(result.get("killer_id",0))
		if wanted <= 0: wanted = int(_actors.get(_combat.local_actor_id(),{}).get("killer_id",0))
	var next := _chain_target(wanted)
	if next <= 0:
		var ids: Array = _actors.keys()
		ids.sort()
		for id in ids:
			if _valid(int(id)) and is_instance_valid(_actor_node(int(id))):
				next = int(id)
				break
	if next <= 0: return
	var actor: Node3D = _actor_node(next)
	# Keep the intended target while replication catches up; retry next frame.
	if not is_instance_valid(actor): return
	var changed: bool = target_id != next or _world.camera_rig.get_spectator_target() != actor
	target_id = next
	_pending_id = 0
	_observed_death = 0
	if changed:
		EventAudio015.play_ui(self, &"spectator_switch")
		history.append(next)
		_world.camera_rig.set_spectator_target(actor)
	var ui: Node = _world.get("match_ui")
	if is_instance_valid(ui):
		ui.minimap.set_observer_target(actor)
		ui.compass.set_observer_target(actor)
	var storm: Node = _world.get("storm_presentation")
	if is_instance_valid(storm): storm.set_observer_target(actor)
	_combat._spectating_peer = next
	_publish()

func _valid(id: int) -> bool:
	return id > 0 and id != _combat.local_actor_id() and _actors.has(id) and bool(_actors[id].get("alive",false))

func _actor_node(id: int) -> Node3D:
	var flight: Node = _world.get("flight")
	if is_instance_valid(flight) and flight.has_method("get_actor"):
		var actor: Node3D = flight.get_actor(id)
		if is_instance_valid(actor): return actor
	if is_instance_valid(flight) and is_instance_valid(flight.get("battle_actors")):
		var bots: Dictionary = flight.battle_actors.actors
		if bots.has(id) and is_instance_valid(bots[id]): return bots[id]
	var remote: Node3D = _combat._remotes.get(id)
	return remote if is_instance_valid(remote) else null

func _publish() -> void:
	if not is_instance_valid(_world) or not is_instance_valid(_world.get("match_ui")): return
	var observed: Dictionary = _actors.get(target_id,{})
	var dying := target_id == 0 and _delay > 0.0
	var killer := str(result.get("killer_nick", "")).strip_edges()
	if killer.is_empty(): killer = str({"storm":"Tempestade","ocean":"Oceano","disconnected":"Desconexão","fall":"Queda","zombie":"Zumbi corrompido"}.get(str(result.get("reason",result.get("elimination_reason",""))),"Ambiente"))
	var info := {"active":active,"phase":"death" if dying else "spectating","transition":_delay>0.0,
		"peer_id":target_id,"nick":str(observed.get("nick","")),"killer":killer,
		"killer_nick":killer,"health":int(observed.get("health",0)),"kills":int(observed.get("kills",0)),
		"shield":int(observed.get("shield",0)),"weapon_id":str(observed.get("weapon_id","")),
		"alive":_alive,"placement":int(result.get("placement",0)),"xp":int(result.get("receipt",{}).get("xp",result.get("xp",0))),
		"can_replay":not _session.is_in_room(),
		"inventory":observed.get("inventory",{}),"ammo":int(observed.get("ammo",0)),
		"reloading":bool(observed.get("reloading",false)),"reload_remaining":float(observed.get("reload_remaining",0)),
		"action":observed.get("action",{})}
	_world.match_ui.set_spectator_state(info)

func finish() -> void:
	var was_active := active
	active = false
	_finished = true
	_pending_id = 0
	_delay = 0.0
	_observed_death = 0
	if not is_instance_valid(_world): return
	if was_active and is_instance_valid(_world.get("camera_rig")):
		_world.camera_rig.clear_spectator(true)
	if is_instance_valid(_combat): _combat._spectating_peer = 0
	if is_instance_valid(_world.get("match_ui")):
		_world.match_ui.set_spectator_state({"active":false})
