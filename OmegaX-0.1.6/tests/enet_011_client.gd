extends SceneTree
## Três processos reais: autoridade de itens, escudo, relógio e marcações ENet.
const Items = preload("res://scripts/item_catalog_011.gd")
class FlatTerrain:
	extends Node3D
	func get_height(_x: float, _z: float) -> float: return 0.0
class EmptyForest:
	extends Node3D
	var _scales := PackedFloat32Array()
	func get_tree_positions() -> PackedVector3Array: return PackedVector3Array()
var role := "host"
var port := 29211
var session: Node
var checks := 0
var failures := 0
var commands: Dictionary = {}
var events: Array = []
var markers: Array = []
var saw_projectile := false
var saw_explosion := false
var saw_shield_hit := false
var terrain: Node3D
var forest: Node3D
func _initialize() -> void: call_deferred("run")
func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(role + ": " + label)
func wait_for(callback: Callable, timeout := 12.0) -> bool:
	var until := Time.get_ticks_msec() + int(timeout * 1000)
	while Time.get_ticks_msec() < until:
		if bool(callback.call()): return true
		await create_timer(.03).timeout
	return false
func state() -> Dictionary: return session.get_stage_state()
func profile_id(nick: String) -> int:
	for profile in session.get_player_profiles():
		if str(profile.nick) == nick: return int(profile.id)
	return 0
func request(type: String, data: Dictionary = {}) -> void:
	var action := data.duplicate();action.type = type;session.request_stage_action(action)
func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1: role = args[0]
	if args.size() >= 2: port = int(args[1])
	session = root.get_node("Session")
	session.set_game_mode("explore")
	session.set_local_profile({"nick": "Stage_" + role, "profile_id": "stage_qa_" + role, "skin": "kuro" if role == "host" else "maino", "emote": "shuffle_011"})
	session.chat_message_received.connect(func(data: Dictionary): commands[str(data.text)] = true)
	session.marker_received.connect(func(data: Dictionary): markers.append(data.duplicate(true)))
	session.squad_invite_received.connect(func(data: Dictionary):
		if role == "alpha": session.respond_squad_invite(int(data.id), true))
	session.stage_state_received.connect(func(data: Dictionary):
		if not (data.get("grenades", []) as Array).is_empty(): saw_projectile = true)
	session.stage_event_received.connect(func(data: Dictionary):
		events.append(data.duplicate(true))
		if str(data.get("kind", "")) == "explosion": saw_explosion = true)
	session.shot_received.connect(func(event: Dictionary):
		for hit in event.get("hits", []):
			if int(hit.get("shield_damage", 0)) > 0 and int(hit.get("health_damage", 0)) == 0: saw_shield_hit = true)
	if role == "bravo": await create_timer(3.2).timeout
	var error: int = session.host_direct(port) if role == "host" else session.connect_direct("127.0.0.1", port)
	check(error == OK, "conexão ENet real inicia")
	if error != OK: finish();return
	if role == "host":
		await host_run()
	elif role == "alpha":
		await alpha_run()
	else:
		await bravo_run()
	finish()
func command(text: String) -> void:
	await create_timer(.8).timeout
	session.send_chat(text)
func host_run() -> void:
	terrain = FlatTerrain.new();forest = EmptyForest.new();root.add_child(terrain);root.add_child(forest)
	session.configure_direct_world(terrain, forest)
	var positions: Array = []
	for _index in 9: positions.append(Vector3.INF)
	positions.append(Vector3(0, 0, -2))
	session.configure_stage_world(291, positions)
	var backend: Node = session._direct
	backend._zombies.set_mode("pvp") # Mapa de teste vazio: nenhuma IA interfere no protocolo.
	check(await wait_for(func(): return session.get_player_profiles().size() >= 2), "segundo processo entrou no lobby")
	session.start_match()
	check(await wait_for(func(): return session.match_running), "partida iniciou pela autoridade")
	check(await wait_for(func(): return session.get_player_profiles().size() == 3), "terceiro processo entrou na partida em andamento")
	var alpha := profile_id("Stage_alpha");var bravo := profile_id("Stage_bravo")
	check(alpha > 0 and bravo > 0, "identidades são fornecidas pelo transporte")
	var aa := int(backend._peer_to_actor[alpha]);var ba := int(backend._peer_to_actor[bravo])
	var a: Dictionary = backend._rules.get_state(aa);var b: Dictionary = backend._rules.get_state(ba)
	var inventory: RefCounted = backend._stage.inventories[aa]
	inventory.slots[2] = Items.make_stack("mini_shield", 3);inventory.slots[3] = Items.make_stack("grenade", 2)
	inventory.slots[4] = Items.make_stack("rifle");inventory.slots[4].magazine = 9
	a.position = Vector3(0, .05, 0);a.ammo = 5;a.magazines.rifle = 5;a.protected_until = 0.0
	b.position = Vector3(0, .05, -6);b.shield = 100;b.protected_until = 0.0
	backend._broadcast_snapshot(true);backend._broadcast_stage(true)
	session.invite_squad(alpha)
	check(await wait_for(func(): return session.get_squad_members().size() == 2), "convite aceito forma equipe real")
	session.send_marker(Vector3(10, 99, 10));await create_timer(.5).timeout
	session.send_marker(Vector3(12, -99, 9));await create_timer(.5).timeout
	session.cancel_marker();await create_timer(.25).timeout
	await command("USE_CANCEL")
	check(await wait_for(func(): return commands.has("CANCEL_OK")), "cliente confirma interrupção sem consumir item")
	await command("USE_FULL")
	check(await wait_for(func(): return commands.has("USE_OK")), "consumo completo replica resultado confirmado")
	check(int(a.shield) == 25 and int(a.health) == 100, "referência da autoridade mantém vida e escudo reais")
	await command("COMBAT")
	check(await wait_for(func(): return commands.has("COMBAT_OK")), "cliente testa dois carregadores independentes com acerto real")
	check(int(b.health) == 100 and int(b.shield) == 75, "tiro do cliente é absorvido pelo escudo no anfitrião")
	await command("CHEST")
	check(await wait_for(func(): return commands.has("CHEST_OK")), "baú e coleta passam pelo transporte")
	check(bool(backend._stage.chests[10].opened), "baú permanece aberto na autoridade")
	await command("GRENADE")
	check(await wait_for(func(): return saw_projectile), "granada física é replicada aos participantes")
	check(await wait_for(func(): return commands.has("GRENADE_OK")), "detonação após fusível é replicada sem objetos restantes")
	await command("DONE")
	await create_timer(.5).timeout
func alpha_run() -> void:
	check(await wait_for(func(): return session.is_in_room() and session.match_running), "entrada e início confirmados")
	check(await wait_for(func(): return commands.has("USE_CANCEL")), "orquestração real recebida")
	check((state().inventory as Array).size() == 6 and str(state().inventory[2].id) == "mini_shield", "inventário privado contém itens autorizados")
	check(markers.size() == 3 and bool(markers.back().get("cancelled", false)), "dois pontos e cancelamento chegaram somente ao aliado")
	check((markers[0].position as Vector3).distance_to(Vector3(10, .05, 10)) < .001, "marcador usa a superfície real")
	check(session.get_active_markers().is_empty(), "cancelamento limpa a marcação compartilhada")
	request("use", {"slot": 2});check(await wait_for(func(): return str(state().get("action", {}).get("item", "")) == "mini_shield"), "consumo começa na autoridade")
	await create_timer(.25).timeout;session.send_shot(Vector3.RIGHT, 1)
	check(await wait_for(func(): return (state().get("action", {}) as Dictionary).is_empty()), "disparo interrompe consumo mesmo sem cancel_use explícito")
	check(int(state().shield) == 0 and int(state().inventory[2].count) == 3, "interrupção não cura nem remove consumível")
	session.send_chat("CANCEL_OK")
	check(await wait_for(func(): return commands.has("USE_FULL")), "segunda fase recebida")
	request("use", {"slot": 2});check(await wait_for(func(): return int(state().get("shield", 0)) == 25), "mini aplica25 depois da conclusão real")
	check(int(state().inventory[2].count) == 2, "apenas uma unidade foi consumida")
	session.send_chat("USE_OK")
	check(await wait_for(func(): return commands.has("COMBAT")), "fase de combate recebida")
	request("select", {"slot": 4});check(await wait_for(func(): return session.local_ammo == 9), "segundo rifle equipa seu próprio carregador")
	session.send_shot(Vector3.FORWARD, 2)
	check(await wait_for(func(): return session.local_ammo == 8 and saw_shield_hit), "acerto confirmado informa dano de escudo e consome uma munição")
	request("select", {"slot": 1});check(await wait_for(func(): return session.local_ammo == 4), "primeiro rifle preserva quatro balas após a troca")
	check(int(state().inventory[4].magazine) == 8, "segundo slot mantém oito balas")
	session.send_chat("COMBAT_OK")
	check(await wait_for(func(): return commands.has("CHEST")), "fase de loot recebida")
	request("open_chest", {"id": 10});check(await wait_for(func(): return not (state().get("drops", []) as Array).is_empty()), "abrir baú cria itens reais no chão")
	var drop: Dictionary = state().drops[0];await create_timer(.4).timeout
	request("pickup", {"id": int(drop.id)});check(await wait_for(func(): return not (state().inventory[5] as Dictionary).is_empty()), "coleta validada preenche slot livre")
	session.send_chat("CHEST_OK")
	check(await wait_for(func(): return commands.has("GRENADE")), "fase de granada recebida")
	request("throw_grenade", {"direction": [0, .05, -1]})
	check(await wait_for(func(): return saw_projectile), "cliente recebe trajetória autorizada")
	check(await wait_for(func(): return saw_explosion and (state().get("grenades", []) as Array).is_empty(), 6), "granada detona e é removida depois de três segundos")
	check(int(state().inventory[3].count) == 1, "arremesso consome uma granada")
	session.send_chat("GRENADE_OK")
	check(await wait_for(func(): return commands.has("DONE")), "partida de teste finalizada")
func bravo_run() -> void:
	check(await wait_for(func(): return session.is_in_room() and session.match_running), "entrada tardia recebe partida iniciada")
	check(float(session.get_match_clock().get("elapsed", 0)) > 1.0, "relógio tardio contém tempo já transcorrido")
	var before := float(session.get_match_clock().hours)
	await create_timer(.5).timeout
	check(not is_equal_approx(float(session.get_match_clock().hours), before), "relógio local extrapola o horário compartilhado")
	check(await wait_for(func(): return saw_shield_hit), "adversário recebe acerto validado na rede")
	check(await wait_for(func(): return int(state().get("shield", 0)) == 75), "snapshot privado confirma escudo restante")
	check(int(state().health) == 100, "escudo protege os100HP")
	check((state().inventory as Array).all(func(slot: Dictionary): return str(slot.get("id", "")) not in ["mini_shield", "grenade"]), "inventário de outro jogador não é divulgado")
	check(await wait_for(func(): return commands.has("DONE"), 20), "detonação e fases de autoridade concluíram")
	check(markers.is_empty(), "marcadores da equipe adversária não vazam")
	check(saw_projectile and saw_explosion, "granada e detonação chegaram ao terceiro processo")
func finish() -> void:
	var result := {"role": role, "checks": checks, "failures": failures, "markers": markers.size(), "shield_hit": saw_shield_hit, "projectile": saw_projectile, "explosion": saw_explosion}
	var path := OS.get_environment("OMEGA_ENET_TEST_OUTPUT")
	if path.is_empty(): path = "/tmp/omega011-enet-" + role + ".json"
	var file := FileAccess.open(path, FileAccess.WRITE);file.store_string(JSON.stringify(result));file.close()
	print("ENET011 ", JSON.stringify(result));session.leave_room()
	if is_instance_valid(terrain): terrain.queue_free()
	if is_instance_valid(forest): forest.queue_free()
	await create_timer(.2).timeout
	quit(1 if failures else 0)
