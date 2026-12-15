extends SceneTree
const Direct = preload("res://network/direct_peer.gd")
const Pvp = preload("res://network/pvp_rules_012.gd")
const Rules = preload("res://network/room_registry.gd")
class Terrain:
	extends Node3D
	func get_height(_x: float, _z: float) -> float: return 0.0
class Forest:
	extends Node3D
	var _scales := PackedFloat32Array()
	func get_tree_positions() -> PackedVector3Array: return PackedVector3Array()
class HostFixture:
	extends "res://network/direct_peer.gd"
	var clock := 100.0
	var messages: Dictionary = {}
	func _now() -> float: return clock
	func _send_to_peer(id: int, data: Dictionary, _reliable: bool) -> void:
		if not messages.has(id): messages[id] = []
		messages[id].append(data.duplicate(true))
	func _disconnect_peer(_id: int) -> void: pass
var checks := 0
var failures := 0
var host: HostFixture
var terrain: Terrain
var forest: Forest
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; push_error(label)
func fixture(options: Dictionary) -> void:
	if is_instance_valid(host): host.stop();host.free()
	host = HostFixture.new();host.local_profile = {"nick": "Host012"};host.game_mode = "pvp";host.pvp_options = Pvp.clean_options(options)
	root.add_child(host);host.set_process(false);host.active = true;host.host_mode = true;host._initialize_host_rules()
	host.configure_world(terrain, forest);host.configure_stage_world(12, [Vector3.ZERO])
func join(id: int) -> void:
	host._hello_profiles[id] = {"nick": "Human_%d" % id};host._complete_hello(id)
func send(peer: int, message: Dictionary) -> void:
	host.clock += .1;host._receive_action(peer,message)
	if str(message.get("type", "")) == "start_match": finish_loading()

## 0.1.6+: depois de start_match, cada cliente confirma o mundo carregado.
func finish_loading() -> void:
	if not host._loading_active: return
	for peer_id in host._peer_to_actor.keys():
		host._receive_action(int(peer_id), {"type": "world_ready", "load_token": host._match_id})
func run() -> void:
	terrain = Terrain.new();forest = Forest.new();root.add_child(terrain);root.add_child(forest)
	fixture({"max_players": 32, "team_mode": "auto", "team_count": 16})
	for id in range(2,33): join(id)
	check(host._peer_to_actor.size()==32,"PVP admits32 human registrations including host")
	join(33);check(host._peer_to_actor.size()==32,"PVP rejects33rd human")
	send(2,{"type":"pvp_options","options":{"max_players":2}})
	check(int(host.pvp_options.max_players)==32,"Client cannot change host options")
	send(1,{"type":"start_match"})
	check(host.match_started and host._pvp != null,"32 players start16 populated teams")
	check(host._battle == null and host._zombies.snapshot().get("zombies",[]).is_empty(),"PVP has noBR or zombies")
	var groups := {};var positions := []
	for peer in host._peer_to_actor:
		var state: Dictionary = host._rules.get_state(int(host._peer_to_actor[peer]))
		groups[int(state.team_id)] = true
		for earlier in positions:
			if int(earlier.team)!=int(state.team_id): check((state.position as Vector3).distance_to(earlier.position)>=24,"Enemy spawns separated24m")
		positions.append({"position":state.position,"team":state.team_id})
	check(groups.size()==16,"All16 configured teams populated")
	var actor := int(host._peer_to_actor[1]);var ally := int(host._peer_to_actor[17]);var enemy := int(host._peer_to_actor[2])
	var one: Dictionary = host._rules.get_state(actor);var two: Dictionary = host._rules.get_state(ally);var foe: Dictionary = host._rules.get_state(enemy)
	one.position=Vector3.ZERO;two.position=Vector3(0,0,-4);foe.position=Vector3(0,0,-8)
	one.protected_until=0;two.protected_until=0;foe.protected_until=0
	check(host._rules._allied(actor,ally) and not host._rules._allied(actor,enemy),"Auto teams are authoritative")
	check(int(host._rules.damage_player(ally,50,host.clock,actor).damage)==0,"Friendly direct damage blocked")
	var shot: Dictionary=host._rules.shoot(actor,Vector3.FORWARD,1,host.clock)
	check(bool(shot.ok) and int(shot.target)==enemy and int(foe.health)<100 and int(two.health)==100,"Friendly-fire-off allows enemy gun damage")
	check(not host._rules.request_respawn(enemy,host.clock+60),"PVP cannot respawn")
	for peer in host._peer_to_actor:
		if int(host._pvp.teams[peer]) != 1: host._rules.eliminate_player(int(host._peer_to_actor[peer]),host.clock,actor,"test")
	host._flush_life_events();host._step_pvp()
	check(bool(host._rules.match_finished) and host._results[1].won and host._results[17].won,"Last surviving team wins for all members")
	check(not host._results[2].won,"Opposing eliminated team loses")
	fixture({"max_players":4,"team_mode":"manual","team_count":2})
	join(2);join(3);join(4);send(1,{"type":"start_match"})
	check(not host.match_started,"Manual start rejects unassigned humans")
	for peer in [1,2,3,4]: send(1,{"type":"pvp_assign","target":peer,"team_id":1 if peer<3 else 2})
	send(1,{"type":"start_match"});check(host.match_started,"Manual teams start after valid host assignment")
	host._peer_disconnected(3);host._peer_disconnected(4)
	check(host._results[1].won and host._results[2].won,"Leaving final opposing team resolves victory")
	check(not Pvp.resolve({"team_mode":"manual","team_count":2,"assignments":{1:1,"1":2,2:2}},[1,2]).ok,"Duplicate integer/string assignment aliases rejected")
	check(not Pvp.resolve({"team_mode":"manual","team_count":2,"assignments":{1:1,2:3}},[1,2]).ok,"Invalid team rejected")
	check(not Pvp.resolve({"team_mode":"auto","team_count":16},[1,2]).ok,"More teams than humans rejected")
	var registry := Rules.new();registry.public_room(2,0);var victim:Dictionary=registry.get_state(2);victim.shield=100;victim.protected_until=999
	var damage:Dictionary=registry.damage_health(2,10,1)
	check(int(victim.health)==90 and int(victim.shield)==100 and int(damage.health_damage)==10,"Storm ignores spawn immunity and shields")
	registry.damage_health(2,100,2);registry.damage_health(2,100,3)
	check(registry.life_events.size()==1 and int(registry.life_events[0].victim_id)==2 and registry.life_events[0].has("position"),"Storm death emits one victim-position event")
	print("PvpNetwork012: ",checks-failures,"/",checks," checks passed")
	host.stop();host.free();terrain.free();forest.free();quit(1 if failures else 0)
