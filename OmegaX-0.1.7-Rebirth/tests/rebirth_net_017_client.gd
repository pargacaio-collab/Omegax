extends SceneTree
## Omega X 0.1.7 Rebirth — teste real de rede com dois processos ENet e o mundo
## completo (main.tscn). O convidado anda em círculo por controles reais; medimos:
##  - teletransportes do jogador local (saltos > 1,5 m em um quadro);
##  - correções enviadas pelo anfitrião (movimentos recusados);
##  - suavidade da réplica remota no anfitrião (saltos por quadro);
##  - atraso médio entre a réplica e a posição real reportada;
##  - recepção do fluxo binário de poses e banda recebida.
## Uso: godot --headless --script res://tests/rebirth_net_017_client.gd -- <host|guest> <porta> <modo> <saida.json> [porta_destino]
const Profile = preload("res://scripts/profile_009.gd")
var role := "host"
var port := 29400
var target_port := 29400
var mode := "explore"
var output := "user://net017.json"
var session: Node
var world: Node3D
var checks := 0
var failures := 0
var metrics: Dictionary = {}
var _bytes_received := 0
var _poses := 0
var _corrections := 0
var _battle_motion := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(role + ": " + label)


func wait_for(callback: Callable, timeout := 20.0) -> bool:
	var until := Time.get_ticks_msec() + int(timeout * 1000)
	while Time.get_ticks_msec() < until:
		if bool(callback.call()):
			return true
		await process_frame
	return false


func finish() -> void:
	metrics.role = role
	metrics.checks = checks
	metrics.failures = failures
	var file := FileAccess.open(output, FileAccess.WRITE)
	file.store_string(JSON.stringify(metrics, "  "))
	file.close()
	# O anfitrião espera o convidado terminar antes de fechar a sala.
	if role == "host": await create_timer(4.0).timeout
	if is_instance_valid(session): session.leave_room()
	await create_timer(0.3).timeout
	quit(1 if failures > 0 else 0)


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: role = args[0]
	if args.size() > 1: port = int(args[1])
	if args.size() > 2: mode = args[2]
	if args.size() > 3: output = args[3]
	target_port = int(args[4]) if args.size() > 4 else port
	if not Profile.has_nick(): Profile.create_nick("Net" + role.capitalize())
	session = root.get_node("Session")
	session.set_game_mode(mode)
	if mode == "battle_royale":
		session.set_battle_options({"difficulty": "normal", "bot_count": 20, "max_players": 4})
	session.set_local_profile({"nick": "Net" + role.capitalize(), "profile_id": "net017_" + role, "skin": "tuneco" if role == "host" else "martin"})
	# Compatível com 0.1.6 (sem estes sinais) para comparação antes/depois.
	if session.has_signal("poses_received"): session.poses_received.connect(func(_p): _poses += 1)
	else: session.snapshot_received.connect(func(_p): _poses += 1)
	if session.has_signal("position_corrected"): session.position_corrected.connect(func(_a, _g): _corrections += 1)
	session.battle_state_received.connect(func(_d): _battle_motion += 1)
	session.room_left.connect(func(reason): metrics["room_left"] = str(reason))
	if role == "host":
		check(session.host_direct(port) == OK, "anfitrião abre a porta")
		check(await wait_for(func(): return session.player_count >= 2, 30.0), "convidado entrou")
		await create_timer(1.0).timeout
		session.start_match()
	else:
		await create_timer(1.0).timeout
		check(session.connect_direct("127.0.0.1", target_port) == OK, "convidado conecta")
		check(await wait_for(func(): return session.is_in_room(), 30.0), "convidado está na sala")
	check(await wait_for(func(): return bool(session.match_running), 40.0), "partida iniciada")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	for _frame in 10: await process_frame
	session.notify_world_ready() # Mesmo ponto do loading_overlay_010 no jogo real.
	check(await wait_for(func(): return not session.is_loading_match(), 120.0), "barreira de carregamento liberada")
	await create_timer(2.0).timeout
	var player: Node3D = world.player
	if mode == "battle_royale":
		# BR: mede banda e chegada do movimento binário enquanto a nave voa.
		if "net_measure_bytes" in session:
			session.net_measure_bytes = true
			session.net_message_counts.clear()
			session.net_message_bytes.clear()
		var started_bytes := _network_bytes()
		var started := Time.get_ticks_msec()
		var motion_before := _battle_motion
		if role == "host" and OS.has_environment("OMEGA_NET_DIFF"):
			var first: Dictionary = session._direct._battle_snapshot(1)
			await create_timer(0.3).timeout
			var second: Dictionary = session._direct._battle_snapshot(1)
			_diff("", first, second)
		await create_timer(6.0).timeout
		var seconds := (Time.get_ticks_msec() - started) / 1000.0
		metrics.battle_updates_per_second = (_battle_motion - motion_before) / seconds
		metrics.bytes_per_second = (_network_bytes() - started_bytes) / seconds
		if "net_measure_bytes" in session:
			metrics.message_counts = session.net_message_counts.duplicate()
			metrics.message_bytes = session.net_message_bytes.duplicate()
		check(float(metrics.battle_updates_per_second) > 8.0, "estado BR chega com frequência (%.1f/s)" % metrics.battle_updates_per_second)
		var state: Dictionary = session.get_battle_state()
		metrics.participants = state.get("participants", []).size()
		check(int(metrics.participants) >= 22, "participantes BR presentes (%d)" % metrics.participants)
		await finish()
		return
	# Exploração: o convidado anda em círculo por 8 s com o controle real.
	var max_local_jump := 0.0
	var remote_jumps := 0
	var remote_max_step := 0.0
	var lag_samples: Array = []
	var previous_local := player.global_position
	var remote_previous := Vector3.INF
	var pose_count_start := _poses
	var started := Time.get_ticks_msec()
	var angle := 0.0
	while Time.get_ticks_msec() - started < 8000 and is_instance_valid(player) and session.is_in_room():
		var frame_delta := 1.0 / 60.0
		if role == "guest":
			angle += frame_delta * 0.9
			Input.action_press("move_forward")
			Input.action_press("sprint")
			Input.action_press("move_left" if fmod(angle, 4.0) < 2.0 else "move_right", 0.4)
			var step := player.global_position.distance_to(previous_local)
			max_local_jump = maxf(max_local_jump, step)
			previous_local = player.global_position
		else:
			var remotes: Dictionary = world.online_world._remotes if world.get("online_world") != null else {}
			for id in remotes:
				var replica: Node3D = remotes[id]
				if remote_previous.is_finite():
					var step := replica.global_position.distance_to(remote_previous)
					remote_max_step = maxf(remote_max_step, step)
					if step > 1.5: remote_jumps += 1
				remote_previous = replica.global_position
				var truth: Dictionary = session.last_states.get(id, {})
				if truth.has("position"):
					lag_samples.append(replica.global_position.distance_to(truth.position))
		await process_frame
	Input.action_release("move_forward")
	Input.action_release("sprint")
	check(session.is_in_room(), "continua na sala após o teste (%s)" % str(metrics.get("room_left", "")))
	Input.action_release("move_left")
	Input.action_release("move_right")
	var seconds := (Time.get_ticks_msec() - started) / 1000.0
	metrics.poses_per_second = (_poses - pose_count_start) / seconds
	metrics.corrections = _corrections
	metrics.ping = session.get_connection_quality() if session.has_method("get_connection_quality") else {"label": "n/d"}
	if role == "guest":
		metrics.max_local_jump_m = max_local_jump
		check(max_local_jump < 1.5, "jogador local sem teletransporte (maior passo %.2f m)" % max_local_jump)
		check(_corrections <= 2, "anfitrião quase não corrige movimento legítimo (%d)" % _corrections)
	else:
		metrics.remote_jumps = remote_jumps
		metrics.remote_max_step_m = remote_max_step
		var average := 0.0
		for sample in lag_samples: average += float(sample)
		metrics.remote_avg_offset_m = average / maxf(1.0, lag_samples.size())
		check(remote_jumps == 0, "réplica remota sem saltos (%d, maior passo %.2f m)" % [remote_jumps, remote_max_step])
	check(float(metrics.poses_per_second) > 12.0, "fluxo de poses recebido (%.1f/s)" % metrics.poses_per_second)
	await finish()


func _network_bytes() -> int:
	var peer := root.multiplayer.multiplayer_peer
	if peer is ENetMultiplayerPeer and peer.host != null:
		_bytes_received += int(peer.host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA))
	return _bytes_received


func _diff(path: String, a: Variant, b: Variant) -> void:
	if a is Dictionary and b is Dictionary:
		for key in a:
			if b.has(key): _diff(path + "/" + str(key), a[key], b[key])
	elif a is Array and b is Array and a.size() == b.size() and a.size() > 0 and (a[0] is Dictionary):
		for index in mini(a.size(), 2): _diff(path + "[" + str(index) + "]", a[index], b[index])
	elif var_to_str(a) != var_to_str(b):
		print("NETDIFF ", path, " ", str(a).left(60), " -> ", str(b).left(60))
