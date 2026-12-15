extends SceneTree
## Fixture de rede real: três processos usam o mesmo Session/ENet do jogo.
class FlatTerrain:
	extends Node3D
	func get_height(_x: float, _z: float) -> float: return 0.0
class EmptyForest:
	extends Node3D
	var _scales := PackedFloat32Array()
	func get_tree_positions() -> PackedVector3Array: return PackedVector3Array()
var role := "host"
var port := 29219
var session: Node
var started := false
var marker_count := 0
var saw_emote := false
var saw_dead := false
var saw_downed := false
var saw_revive := false
var chat_count := 0
var feed_count := 0
var sent_shot := false
var wants_shot := false
var checks := 0
var failures := 0
var _terrain: Node3D
var _forest: Node3D
func _initialize() -> void: call_deferred("run")
func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(role + ": " + label)
func wait_for(callback: Callable, timeout := 12.0) -> bool:
	var until := Time.get_ticks_msec() + int(timeout * 1000)
	while Time.get_ticks_msec() < until:
		if bool(callback.call()): return true
		await create_timer(0.05).timeout
	return false
func profile_id(nick: String) -> int:
	for profile in session.get_player_profiles():
		if str(profile.nick) == nick: return int(profile.id)
	return 0
func state_for(id: int) -> Dictionary: return session.last_states.get(id, {})
func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1: role = args[0]
	if args.size() >= 2: port = int(args[1])
	session = root.get_node("Session")
	session.set_local_profile({"nick": "E2E_" + role, "profile_id": "test_" + role, "skin": "martin" if role == "alpha" else "mr_shadow", "wrap": "classic", "melee": "classic", "emote": "sync_011"})
	session.match_started.connect(func():
		started = true
		if role == "alpha": session.send_emote("fusion_011"))
	session.marker_received.connect(func(data: Dictionary):
		if (data.position as Vector3).distance_to(Vector3(10, 0, 10)) < 0.01: marker_count += 1)
	session.squad_invite_received.connect(func(data: Dictionary):
		if role == "alpha": session.respond_squad_invite(int(data.id), true))
	session.social_updated.connect(func(_data: Dictionary):
		for profile in session.get_player_profiles():
			if str(profile.nick) == "E2E_alpha" and str(profile.get("active_emote", "")) == "fusion_011": saw_emote = true)
	session.chat_message_received.connect(func(data: Dictionary):
		chat_count += 1
		if str(data.text) == "FIRE_NOW" and role == "alpha":
			wants_shot = true
			session.send_equip("sniper")
		if str(data.text) == "RESPAWN_NOW" and role == "bravo":
			check(saw_dead and not bool(state_for(session.peer_id).get("alive", true)), "não houve respawn automático após quatro segundos")
			session.request_respawn())
	session.feed_event.connect(func(_data: Dictionary): feed_count += 1)
	session.weapon_state_received.connect(func(_ammo: int, _reloading: bool, _remaining: float):
		if wants_shot and not sent_shot and str(session.local_weapon_id) == "sniper":
			sent_shot = true
			session.send_shot(Vector3(0, 0.03, -1).normalized(), 1))
	session.snapshot_received.connect(func(_packet: PackedInt32Array):
		var state := state_for(session.peer_id)
		if not state.is_empty():
			if not bool(state.alive) and not bool(state.get("downed", false)): saw_dead = true
			if bool(state.get("downed", false)): saw_downed = true
			if saw_downed and bool(state.alive) and int(state.health) == 35: saw_revive = true)
	var error: int = session.host_direct(port) if role == "host" else session.connect_direct("127.0.0.1", port)
	check(error == OK, "transporte real ENet iniciou")
	if error != OK: finish(); return
	if role == "host":
		await run_host()
	else:
		check(await wait_for(func(): return session.is_in_room()), "cliente recebeu confirmação de entrada no lobby")
		session.send_chat("READY_" + role)
		check(await wait_for(func(): return started), "início da partida chegou pelo protocolo real")
		check(await wait_for(func(): return saw_revive if role == "alpha" else int(state_for(session.peer_id).get("generation", 0)) >= 1, 20.0), "revive/respawn foi confirmado pela autoridade")
		check(saw_emote, "emote de outro jogador chegou pelo transporte")
		check(marker_count == (1 if role == "alpha" else 0), "marcador chegou somente à equipe aceita")
		check(feed_count >= 3 and chat_count >= 3, "chat e kill feed atravessaram a rede")
		await create_timer(0.5).timeout
	finish()
func run_host() -> void:
	check(await wait_for(func(): return session.get_player_profiles().size() == 3), "anfitrião e dois convidados estão no lobby antes de carregar o mapa")
	check(await wait_for(func(): return chat_count >= 2), "chat dos dois convidados funciona no lobby")
	var alpha := profile_id("E2E_alpha")
	var bravo := profile_id("E2E_bravo")
	check(alpha > 0 and bravo > 0, "identidades são autenticadas pela conexão")
	session.invite_squad(alpha)
	check(await wait_for(func(): return session.get_squad_members().size() == 2), "convite e aceite formam equipe real")
	session.send_marker(Vector3(10, 0, 10))
	session.start_match()
	_terrain = FlatTerrain.new()
	_forest = EmptyForest.new()
	root.add_child(_terrain)
	root.add_child(_forest)
	session.configure_direct_world(_terrain, _forest)
	check(await wait_for(func(): return started and saw_emote), "início e emote são replicados")
	var backend: Node = session._direct
	var rules: RefCounted = backend._rules
	var host_state: Dictionary = rules.get_state(int(backend._peer_to_actor[1]))
	var alpha_state: Dictionary = rules.get_state(int(backend._peer_to_actor[alpha]))
	var bravo_state: Dictionary = rules.get_state(int(backend._peer_to_actor[bravo]))
	host_state.position = Vector3(0.2, 0.05, 0)
	alpha_state.position = Vector3(0, 0.05, 0)
	bravo_state.position = Vector3(0, 0.05, -10)
	bravo_state.protected_until = 0.0
	backend._broadcast_snapshot(true)
	await create_timer(0.2).timeout
	session.send_chat("FIRE_NOW")
	check(await wait_for(func(): return not bool(bravo_state.alive)), "tiro real de cliente eliminou adversário pela autoridade")
	check(int(session.player_profiles.get(alpha, {}).get("kills", 0)) == 1, "kill e XP são confirmados pelo servidor")
	await create_timer(4.0).timeout
	check(not bool(bravo_state.alive), "tempo de respawn expirou sem ressuscitar automaticamente")
	session.send_chat("RESPAWN_NOW")
	check(await wait_for(func(): return bool(bravo_state.alive) and int(bravo_state.generation) == 1), "cliente só renasce após solicitar")
	alpha_state.protected_until = 0.0
	rules.damage_player(int(backend._peer_to_actor[alpha]), 100, backend._now())
	backend._flush_life_events()
	backend._broadcast_snapshot(true)
	check(bool(alpha_state.downed), "aliado foi derrubado com janela de resgate")
	session.request_revive(alpha)
	check(await wait_for(func(): return bool(alpha_state.alive) and int(alpha_state.health) == 35, 7.0), "aliado foi revivido após quatro segundos pela autoridade")
	await create_timer(1.0).timeout
func finish() -> void:
	var result := {"role": role, "checks": checks, "failures": failures, "markers": marker_count, "chat": chat_count, "feed": feed_count, "emote": saw_emote, "dead": saw_dead, "downed": saw_downed, "revived": saw_revive}
	var output_path := OS.get_environment("OMEGA_ENET_TEST_OUTPUT")
	if output_path.is_empty(): output_path = "/tmp/omega009-enet-" + role + ".json"
	var file := FileAccess.open(output_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(result))
	print("ENET009 ", JSON.stringify(result))
	session.leave_room()
	quit(1 if failures else 0)
