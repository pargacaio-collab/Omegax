extends SceneTree
## Real ENet host + two clients: host options, teams, friendly fire and results.
class FlatTerrain:
	extends Node3D
	func get_height(_x: float, _z: float) -> float: return 0.0
class EmptyForest:
	extends Node3D
	var _scales := PackedFloat32Array()
	func get_tree_positions() -> PackedVector3Array: return PackedVector3Array()
var role := "host"
var port := 29213
var session: Node
var checks := 0
var failures := 0
var commands: Dictionary = {}
var results := 0
var terrain: Node3D
var forest: Node3D
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; push_error(role+": "+label)
func wait_for(callback: Callable, timeout := 12.0) -> bool:
	var until := Time.get_ticks_msec()+int(timeout*1000)
	while Time.get_ticks_msec()<until:
		if bool(callback.call()): return true
		await create_timer(.03).timeout
	return false
func profile_id(nick: String) -> int:
	for entry in session.get_player_profiles():
		if str(entry.nick) == nick: return int(entry.id)
	return 0
func run() -> void:
	var args := OS.get_cmdline_user_args();if args.size()>0: role=args[0]
	if args.size()>1: port=int(args[1])
	session=root.get_node("Session");session.set_game_mode("pvp")
	session.set_pvp_options({"max_players":3,"team_mode":"manual","team_count":2})
	session.set_local_profile({"nick":"Pvp_"+role,"profile_id":"pvp_qa_"+role})
	session.chat_message_received.connect(func(data: Dictionary): commands[str(data.text)] = true)
	session.match_result_received.connect(func(_data: Dictionary): results += 1)
	var error: int = session.host_direct(port) if role=="host" else session.connect_direct("127.0.0.1",port)
	check(error==OK,"real ENet transport starts")
	if error!=OK: finish();return
	if role=="host": await host_run()
	elif role=="alpha": await alpha_run()
	else: await bravo_run()
	finish()
func host_run() -> void:
	terrain=FlatTerrain.new();forest=EmptyForest.new();root.add_child(terrain);root.add_child(forest)
	session.configure_direct_world(terrain,forest);session.configure_stage_world(1213,[Vector3(0,0,-4)])
	var backend: Node = session._direct
	check(await wait_for(func():return session.get_player_profiles().size()==3),"three real processes join PVP")
	var alpha := profile_id("Pvp_alpha");var bravo := profile_id("Pvp_bravo")
	session.start_match();await create_timer(.2).timeout
	check(not session.match_running,"unassigned manual match is rejected")
	session.assign_pvp_team(1,1);session.assign_pvp_team(alpha,1);session.assign_pvp_team(bravo,2)
	await create_timer(.3).timeout;session.start_match()
	check(await wait_for(func():return session.match_running and backend._pvp!=null),"host assignments start human PVP")
	check(backend._battle==null,"PVP creates no BR storm or bots")
	var aa := int(backend._peer_to_actor[alpha]);var ba := int(backend._peer_to_actor[bravo]);var own := int(backend._peer_to_actor[1])
	for actor in [own,aa,ba]: backend._rules.get_state(actor).protected_until=0
	backend._rules.get_state(own).position=Vector3(5,.05,0);backend._rules.get_state(aa).position=Vector3(0,.05,-2);backend._rules.get_state(ba).position=Vector3(0,.05,-8)
	backend._rules.get_state(ba).health=15;backend._broadcast_snapshot(true)
	await create_timer(.3).timeout;session.send_chat("FIRE")
	check(await wait_for(func():return session.get_match_result().get("global_finished",false)),"real client gun hit ends opposing team")
	check(session.get_match_result().won and int(session.get_match_result().xp)>=500,"host teammate receives team victory reward")
	check(int(backend._rules.get_state(own).health)==100,"team damage remains disabled")
	await create_timer(.85).timeout;session.send_chat("DONE");await create_timer(.4).timeout
func alpha_run() -> void:
	check(await wait_for(func():return session.is_in_room()),"client joins actual ENet PVP")
	check(int(session.get_pvp_options().max_players)==3 and session.get_pvp_options().team_mode=="manual","host PVP options synchronize")
	check(not session.assign_pvp_team(session.peer_id,2),"guest cannot override host assignment")
	check(await wait_for(func():return commands.has("FIRE")),"host confirms combat positions")
	check(session.get_squad_members().size()==2,"manual team IDs synchronize as allies")
	for index in 8:
		if not session.get_match_result().is_empty(): break
		session.send_shot(Vector3.FORWARD,index+1);await create_timer(.4).timeout
	check(await wait_for(func():return session.get_match_result().get("global_finished",false)),"client receives final team result")
	check(session.get_match_result().won and int(session.get_match_result().kills)==1,"authoritative kill credited to firing client")
	check(int(session.get_match_result().rewards.already_credited_xp)==100,"kill XP is credited exactly once")
	check(await wait_for(func():return commands.has("DONE")),"room continues through result acknowledgment")
	check(results==1,"PVP final result is delivered once")
func bravo_run() -> void:
	check(await wait_for(func():return session.is_in_room() and session.match_running),"opponent receives PVP start")
	check(await wait_for(func():return session.get_match_result().get("global_finished",false)),"eliminated opponent receives final result")
	check(not session.get_match_result().won,"opponent receives defeat")
	session.request_respawn();await create_timer(.3).timeout
	check(not bool(session.last_states.get(session.peer_id,{}).get("alive",true)),"PVP respawn request remains rejected")
	check(await wait_for(func():return commands.has("DONE")),"result does not close room unexpectedly")
func finish() -> void:
	var result := {"role":role,"checks":checks,"failures":failures,"results":results}
	var path := OS.get_environment("OMEGA_ENET_TEST_OUTPUT");if path.is_empty():path="/tmp/omega012-enet-pvp-"+role+".json"
	var file := FileAccess.open(path,FileAccess.WRITE);file.store_string(JSON.stringify(result));file.close();print("ENET_PVP012 ",JSON.stringify(result))
	session.leave_room();if is_instance_valid(terrain):terrain.queue_free()
	if is_instance_valid(forest):forest.queue_free()
	await create_timer(.2).timeout;quit(1 if failures else 0)
