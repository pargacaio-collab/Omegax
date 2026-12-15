extends SceneTree
## Três processos ENet reais: nave, ações, loot, equipes, eliminação e recompensa.
const Profile = preload("res://scripts/profile_009.gd")
const Items = preload("res://scripts/item_catalog_011.gd")
class FlatTerrain:
	extends Node3D
	func get_height(_x: float, _z: float) -> float: return 0.0
class EmptyForest:
	extends Node3D
	var _scales := PackedFloat32Array()
	func get_tree_positions() -> PackedVector3Array: return PackedVector3Array()
var role := "host"
var port := 29212
var session: Node
var checks := 0
var failures := 0
var commands: Dictionary = {}
var markers: Array = []
var results := 0
var terrain: Node3D
var forest: Node3D
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1;push_error(role+": "+label)
func wait_for(callback: Callable, timeout := 12.0) -> bool:
	var until := Time.get_ticks_msec()+int(timeout*1000)
	while Time.get_ticks_msec()<until:
		if bool(callback.call()): return true
		await create_timer(.03).timeout
	return false
func participant() -> Dictionary:
	for entry in session.get_battle_state().get("participants",[]):
		if int(entry.id) == int(session.peer_id): return entry
	return {}
func profile_id(nick: String) -> int:
	for entry in session.get_player_profiles():
		if str(entry.nick) == nick: return int(entry.id)
	return 0
func request(type: String, data: Dictionary = {}) -> void:
	var action := data.duplicate();action.type = type;session.request_stage_action(action)
func command(value: String) -> void:
	await create_timer(.25).timeout;session.send_chat(value)
func run() -> void:
	var args := OS.get_cmdline_user_args();if args.size()>0: role=args[0]
	if args.size()>1: port=int(args[1])
	session=root.get_node("Session");session.set_game_mode("battle_royale")
	session.set_battle_options({"difficulty":"normal","bot_count":0,"max_players":4})
	session.set_local_profile({"nick":"Battle_"+role,"profile_id":"battle_qa_"+role,"skin":"kuro" if role=="host" else "maino" if role=="alpha" else "martin","emote":"shuffle_011"})
	session.chat_message_received.connect(func(data: Dictionary): commands[str(data.text)] = true)
	session.marker_received.connect(func(data: Dictionary): markers.append(data.duplicate(true)))
	session.match_result_received.connect(func(_data: Dictionary): results += 1)
	session.squad_invite_received.connect(func(data: Dictionary):
		if role=="alpha": session.respond_squad_invite(int(data.id),true))
	var error: int = session.host_direct(port) if role=="host" else session.connect_direct("127.0.0.1",port)
	check(error==OK,"transporte ENet real iniciou")
	if error!=OK: finish();return
	if role=="host": await host_run()
	elif role=="alpha": await alpha_run()
	else: await bravo_run()
	finish()
func host_run() -> void:
	terrain=FlatTerrain.new();forest=EmptyForest.new();root.add_child(terrain);root.add_child(forest)
	session.configure_direct_world(terrain,forest);session.configure_stage_world(1212,[Vector3(0,0,-4)])
	var backend: Node = session._direct
	# O cenário plano sem floresta não pode gerar figueiras por fallback.
	# Esta bancada verifica transporte das seis posições já validadas do mapa;
	# world_layout_012_test cobre terreno, bioma e obstáculos reais.
	var canonical: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://server_backend/world.json"))
	backend._environment.configure(terrain.get_height, Callable(), Callable(), canonical.figs)
	check(await wait_for(func():return session.get_player_profiles().size()==3),"três processos reais estão no lobby")
	var alpha := profile_id("Battle_alpha");var bravo := profile_id("Battle_bravo")
	session.invite_squad(alpha);check(await wait_for(func():return session.get_squad_members().size()==2),"equipe é aceita antes de iniciar")
	session.start_match();check(await wait_for(func():return session.match_running and backend._battle!=null),"início autoritativo cria BR")
	backend._battle._flight_started_at=backend._now()+.1;backend._battle.config.jump_countdown=.1;backend._battle.config.ship_speed=200.0;backend._battle.route.speed=200.0
	check(await wait_for(func():return not participant().is_empty() and float(participant().position[1])>100),"posição da nave acima100m chega ao cliente")
	await create_timer(1.3).timeout
	session.send_marker(Vector3(16,99,14));await command("AIR")
	check(await wait_for(func():return commands.has("AIR_OK")),"cliente confirmou salto, direção e planador")
	var aa := int(backend._peer_to_actor[alpha]);var ba := int(backend._peer_to_actor[bravo]);var own := int(backend._peer_to_actor[1])
	for actor in [own,aa,ba]:
		backend._battle.actors[actor].flight_state="ground";backend._rules.get_state(actor).protected_until=0
	backend._rules.get_state(own).position=Vector3(5,.05,0);backend._rules.get_state(aa).position=Vector3(0,.05,-2);backend._rules.get_state(ba).position=Vector3(0,.05,-8)
	backend._rules.get_state(ba).health=10;backend._rules.get_state(ba).shield=25
	backend._broadcast_battle();backend._broadcast_snapshot(true);backend._broadcast_stage(true)
	await command("LOOT")
	check(await wait_for(func():return commands.has("LOOT_OK")),"baú e arma coletados com autoridade pelo cliente")
	await command("FIRE")
	check(await wait_for(func():return not session.get_match_result().is_empty()),"última equipe recebe resultado real")
	check(session.get_match_result().won and int(session.get_match_result().xp)>=4000,"vitória entrega recompensa confirmada de4000XP oumais")
	var first_match_id: String = str(backend._battle.match_id);await create_timer(.6).timeout
	check(str(backend._battle.match_id)==first_match_id and backend._rules.match_finished,"pedido de replay de convidado não reinicia outros jogadores")
	check(markers.size()==1,"criador recebe sua marcação")
	await command("DONE");await create_timer(.4).timeout
func alpha_run() -> void:
	check(await wait_for(func():return session.is_in_room() and session.match_running),"cliente recebeu início da partida")
	await create_timer(.2).timeout
	check(await wait_for(func():return session.local_weapon_id=="" and session.get_stage_state().inventory.all(func(slot: Dictionary):return slot.is_empty()),2),"começa desarmado sem itens falsos")
	check(await wait_for(func():return commands.has("AIR")),"fase aérea recebida")
	check(markers.size()==1 and (markers[0].position as Vector3).distance_to(Vector3(16,.05,14))<.01,"marcador real durante nave foi compartilhado com aliado")
	session.send_battle_action({"type":"jump"});check(await wait_for(func():return participant().get("flight_state","")=="fall"),"salto enviado pelo toque mudou estado na autoridade")
	session.send_battle_action({"type":"steer","direction":[1,0]});session.send_battle_action({"type":"glider","enabled":true})
	check(await wait_for(func():return participant().get("flight_state","")=="glide"),"planador confirmado pela autoridade")
	var before := float(session.get_match_clock().get("elapsed",0));await create_timer(.4).timeout
	check(float(session.get_match_clock().get("elapsed",0))>before,"relógio compartilhado segue durante menus/controle aéreo")
	check(session.get_world_state().get("figs",[]).size()==6,"ambiente é sincronizado pelo transporte")
	session.send_chat("AIR_OK");check(await wait_for(func():return commands.has("LOOT")),"fase de loot recebida")
	var chests: Array = session.get_stage_state().get("chests",[]);check(chests.size()==1,"ponto de baú válido está no snapshot")
	request("open_chest",{"id":int(chests[0].id)})
	check(await wait_for(func():return not session.get_stage_state().get("drops",[]).is_empty()),"baú aberto cria loot confirmado")
	var weapon_drop := 0
	for drop in session.get_stage_state().get("drops",[]):
		if Items.is_weapon(str(drop.item)): weapon_drop=int(drop.id);break
	await create_timer(.4).timeout
	request("pickup",{"id":weapon_drop,"slot":0});check(await wait_for(func():return session.local_weapon_id!="" and session.local_ammo>0),"arma real foi coletada e equipada")
	session.send_chat("LOOT_OK");check(await wait_for(func():return commands.has("FIRE")),"fase de combate recebida")
	for index in 8:
		if not session.get_match_result().is_empty(): break
		session.send_shot(Vector3.FORWARD,index+1);await create_timer(.8).timeout
	check(await wait_for(func():return not session.get_match_result().is_empty()),"combate real encerra partida")
	var result: Dictionary = session.get_match_result()
	check(result.won and int(result.kills)==1,"resultado contém vitória e eliminação validadas")
	check(int(result.rewards.already_credited_xp)==100,"XP de kill não é duplicado no resultado")
	var xp := Profile.get_xp();var applied := Profile.award_match_result(result);var duplicate := Profile.award_match_result(result)
	check(applied.applied and not duplicate.applied and Profile.get_xp()==xp+int(result.xp),"recompensa é persistida uma vez por match_id")
	check(await wait_for(func():return commands.has("DONE")),"fluxo final respondeu")
	check(results==1,"resultado não foi enviado repetidamente")
func bravo_run() -> void:
	check(await wait_for(func():return session.is_in_room() and session.match_running),"adversário recebeu início")
	check(await wait_for(func():return commands.has("AIR")),"nave continua para adversário")
	check(markers.is_empty(),"marcadores inimigos não vazam")
	check(await wait_for(func():return not session.get_match_result().is_empty(),45),"eliminado recebe resultado próprio")
	var result: Dictionary = session.get_match_result();check(not result.won and int(result.placement)==3,"colocação e derrota são consistentes")
	session.request_respawn();session.request_play_again();await create_timer(.5).timeout
	check(not bool(session.last_states.get(session.peer_id,{}).get("alive",true)),"respawn inválido não ressuscita noBR")
	check(not bool(session.last_states.get(session.peer_id,{}).get("can_respawn",true)),"interface recebe proibição de renascer")
	check(await wait_for(func():return commands.has("DONE")),"sala permanece encerrada sem reset indevido")
func finish() -> void:
	var result := {"role":role,"checks":checks,"failures":failures,"markers":markers.size(),"results":results}
	var path := OS.get_environment("OMEGA_ENET_TEST_OUTPUT");if path.is_empty():path="/tmp/omega012-enet-"+role+".json"
	var file := FileAccess.open(path,FileAccess.WRITE);file.store_string(JSON.stringify(result));file.close();print("ENET012 ",JSON.stringify(result))
	session.leave_room();if is_instance_valid(terrain):terrain.queue_free()
	if is_instance_valid(forest):forest.queue_free()
	await create_timer(.2).timeout;quit(1 if failures else 0)
