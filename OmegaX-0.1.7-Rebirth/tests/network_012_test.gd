extends SceneTree
const Direct = preload("res://network/direct_peer.gd")
const Items = preload("res://scripts/item_catalog_011.gd")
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
	if not ok: failures += 1;push_error(label)
func fixture(mode: String, options: Dictionary = {}) -> void:
	if is_instance_valid(host): host.stop();host.free()
	host = HostFixture.new();host.local_profile = {"nick": "Host012", "skin": "kuro"};host.game_mode = mode;host.battle_options = options
	root.add_child(host);host.set_process(false);host.active = true;host.host_mode = true;host._initialize_host_rules()
	host.configure_world(terrain, forest);host.configure_stage_world(12, [Vector3(3,0,3),Vector3(35,0,35)])
	# The flat fixture has no forest canopy from which to select a production layout.
	host._environment.configure(terrain.get_height, host._battle_safe, host._blocked_distance)
func join(id: int, nick: String, skin: String) -> void:
	host._hello_profiles[id] = {"nick": nick, "skin": skin};host._complete_hello(id)
func send(peer: int, message: Dictionary) -> void:
	host.clock += .1;host._receive_action(peer,message)
	if str(message.get("type", "")) == "start_match": finish_loading()

## 0.1.6+: depois de start_match, cada cliente confirma o mundo carregado.
func finish_loading() -> void:
	if not host._loading_active: return
	for peer_id in host._peer_to_actor.keys():
		host._receive_action(int(peer_id), {"type": "world_ready", "load_token": host._match_id})
func count_messages(peer: int, type: String) -> int:
	var count := 0
	for message in host.messages.get(peer, []):
		if str(message.get("type", "")) == type: count += 1
	return count
func run() -> void:
	terrain = Terrain.new();forest = Forest.new();root.add_child(terrain);root.add_child(forest)
	fixture("battle_royale", {"bot_count":0,"max_players":3,"difficulty":"normal"})
	send(1,{"type":"start_match"});check(not host.match_started,"Uma pessoa não pode receber vitória BR sem adversários.")
	join(20,"Ally012","maino");join(30,"Enemy012","martin");join(40,"Extra012","tuneco")
	check(not host._peer_to_actor.has(40),"Limite configurado de participantes é imposto na autoridade.")
	send(1,{"type":"squad_invite","target":20})
	var invitation: int = int(host._social.invites.keys()[0]);send(20,{"type":"squad_respond","invitation":invitation,"accept":true})
	send(1,{"type":"start_match"});check(host.match_started and host._battle != null,"BR online inicia com duas equipes reais.")
	var own := int(host._peer_to_actor[1]);var ally := int(host._peer_to_actor[20]);var enemy := int(host._peer_to_actor[30])
	check(host._battle.actors.size() == 3,"Participantes humanos usam registro compartilhado.")
	host._stage_snapshot(1)
	check(host._stage.inventories[own].slots.all(func(slot: Dictionary): return slot.is_empty()),"Snapshot de BR mantém slots vazios sem campos fantasma de carregador.")
	check(host._stage.inventories[own].reserves.values().all(func(amount: int): return amount == 0),"BR começa sem munição.")
	check(host._rules.get_state(own).health == 100 and host._rules.get_state(own).shield == 0,"BR começa com100HP e zero escudo.")
	var snap: Dictionary = host._battle_snapshot(1)
	check(snap.participants[0].id == 1 and snap.participants[0].skin == "kuro","Skin equipada e ID ENet são preservados.")
	check(float(snap.participants[0].position[1]) >= 100,"Nave preserva altitude de100m no protocolo.")
	var position: Vector3 = host._rules.get_state(own).position
	send(1,{"type":"move","p":[0,1000,0],"yaw":0.0,"pitch":0.0,"motion":0,"generation":0})
	check(host._rules.get_state(own).position == position,"Cliente não pode teleportar a nave.")
	send(1,{"type":"battle_action","action":{"type":"jump"}})
	check(str(host._battle.actors[own].flight_state) == "ship","Salto fica bloqueado durante contagem.")
	host.clock += 8.5;host._battle_events(host._battle.step(.1,host.clock));send(1,{"type":"battle_action","action":{"type":"jump"}})
	check(str(host._battle.actors[own].flight_state) == "fall","Botão de salto envia ação validada.")
	send(1,{"type":"battle_action","action":{"type":"glider","enabled":true}})
	check(str(host._battle.actors[own].flight_state) == "glide","Planador usa ação autoritativa.")
	send(1,{"type":"marker","position":[15,99,17]})
	check(count_messages(20,"marker") == 1 and count_messages(30,"marker") == 0,"Marcador de pouso chega somente à equipe.")
	send(1,{"type":"marker","cancelled":true,"position":[0,0,0]})
	check(count_messages(20,"marker") == 2,"Cancelamento de marcação é compartilhado.")
	join(50,"Late012","mr_shadow");check(not host._peer_to_actor.has(50),"Entrada em BR já iniciado é rejeitada explicitamente.")
	var old_clock := float(host._match_clock.snapshot(host.clock).hours);host.clock += 6;host._process(.1)
	check(float(host._match_clock.snapshot(host.clock).hours) != old_clock,"Relógio online continua sem pausa da interface.")
	for id in [own,ally,enemy]:
		host._battle.actors[id].flight_state = "ground";host._rules.get_state(id).position = Vector3(float(id),.05,0);host._rules.get_state(id).protected_until = 0
	host._rules.get_state(own).position = Vector3(0,.05,0)
	host._stage._spawn_drop(Items.make_stack("rifle"),Vector3(0,.16,-1),host.clock,Vector3(0,1,-1))
	host.clock += .4;send(1,{"type":"stage_action","action":{"type":"pickup","id":1,"slot":0}})
	check(str(host._rules.get_state(own).weapon_id)=="rifle" and int(host._rules.get_state(own).ammo)>0,"Primeiro loot preenche slot vazio e equipa carregador verdadeiro.")
	var before: int = count_messages(20,"match_result")
	host._battle.eliminate(ally,"ocean",host.clock);host._battle_events(host._battle.step(.1,host.clock))
	check(count_messages(20,"match_result") == before+1 and host._results[20].placement == 3,"Eliminação entrega resultado individual sem esperar fim global.")
	check(not host._rules.match_finished and not host._rules.request_respawn(ally,host.clock+60),"BR não renasce e outros participantes continuam.")
	host._rules.damage_player(enemy,100,host.clock,own);host._flush_life_events("rifle");host._battle_events(host._battle.step(.1,host.clock))
	check(host._results[1].won and host._results[1].xp >= 4000,"Último sobrevivente recebe vitória e XP elevado.")
	check(int(host._results[1].rewards.already_credited_xp) == 100,"XP de eliminações já pago não é duplicado.")
	check(bool(host._results[20].global_finished) and count_messages(20,"match_result") == before+2,"Eliminado recebe uma atualização final global para encerrar espectador.")
	check(host._results[20].xp == host._results[20].rewards.xp,"Atualização global preserva recompensa individual sem segunda concessão.")
	var health_after_win: int = int(host._rules.get_state(own).health)
	host._rules.damage_player(own,100,host.clock+1,enemy);host._rules._damage(own,100,host.clock+1,enemy);host._rules.eliminate_player(own,host.clock+1)
	check(bool(host._rules.get_state(own).alive) and int(host._rules.get_state(own).health)==health_after_win,"Granadas, fogo e oceano pendentes não eliminam vencedor após término.")
	var results := count_messages(1,"match_result");host._finish_battle_results();check(count_messages(1,"match_result") == results,"Resultado final é idempotente.")
	var match_id := str(host._battle.match_id);send(20,{"type":"play_again"});check(str(host._battle.match_id) == match_id,"Pedido de replay de cliente não reinicia sala dos demais.")
	fixture("zombies");send(1,{"type":"start_match"});own = int(host._peer_to_actor[1]);var state: Dictionary = host._rules.get_state(own)
	for attempt in 2:
		host._rules.eliminate_player(own,host.clock);host.clock += 4;check(host._rules.request_respawn(own,host.clock),"Renascer permitido dentro do orçamento zumbi.")
	host._rules.eliminate_player(own,host.clock);host.clock += 4;host._tick_zombies(.1,host.clock)
	check(not host._rules.request_respawn(own,host.clock),"Modo Zumbi limita a dois renascimentos.")
	check(host._results.has(1) and not host._results[1].won,"Última morte apresenta derrota real.")
	fixture("zombies");send(1,{"type":"start_match"});host._zombies.wave = 10;host._zombies.waves_completed = 9;host._zombies._pending_spawn = 0;host._tick_zombies(.1,host.clock)
	check(host._results.has(1) and host._results[1].won,"Onda final zerada encerra modo com vitória.")
	check(host._results[1].xp >= 1200 and host._zombies.completed,"Vitória zumbi entrega XP significativo e encerra spawns.")
	fixture("explore");send(1,{"type":"start_match"});own = int(host._peer_to_actor[1]);state = host._rules.get_state(own)
	state.position = Vector3(287,0,0);state.last_move = host.clock-.5
	check(host._rules.movement(own,Vector3(289,-2,0),0,1,int(state.generation),host.clock),"Autoridade permite caminhar/cair legalmente até oceano sem teleporte.")
	state.shield = 100;state.protected_until = host.clock+999;host._step_environment(.1,host.clock)
	check(not state.alive and int(state.shield) == 0,"Oceano elimina ignorando escudo e proteção de spawn.")
	host.clock += 4;check(host._rules.request_respawn(own,host.clock),"Exploração preserva renascimento legítimo.")
	var fig: Dictionary = host._environment.figs[1];state.position = fig.position;state.health = 50
	for tick in 5: host._step_environment(.1,host.clock+float(tick)*.1)
	check(int(state.health) == 51,"Figueira cura pela autoridade usando posição real.")
	host._world_events(host._environment.damage_radius(fig.position,4,100,host.clock));check(str(fig.state) == "burning","Explosão incendeia figueira real.")
	state.protected_until = 0;var hp := int(state.health);host._step_environment(.25,host.clock+.25);check(int(state.health) < hp,"Figueira incendiada interrompe cura e causa dano.")
	var joined: Dictionary = host._joined_message(1);check(joined.world.figs.size() == 6 and bool(joined.features_012),"Entrada sincroniza ambiente completo e capacidades012.")
	print("Network012: ",checks-failures,"/",checks," verificações aprovadas.")
	host.stop();host.queue_free();terrain.queue_free();forest.queue_free();await process_frame;quit(1 if failures else 0)
