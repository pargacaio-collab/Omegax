extends SceneTree
## Cliente real WebSocket sem renderização, comandado pelo teste Python local.

var state_path := ""
var command_path := ""
var role := "create"
var code := ""
var status := "connecting"
var reason := ""
var serial := -1
var shots_left := 0
var target := 0
var sequence := 0
var shot_clock := 0.0
var write_clock := 0.0
var session: Node
var started := false


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--state="): state_path = arg.trim_prefix("--state=")
		elif arg.begins_with("--command="): command_path = arg.trim_prefix("--command=")
		elif arg.begins_with("--role="): role = arg.trim_prefix("--role=")
		elif arg.begins_with("--room="): code = arg.trim_prefix("--room=")
	session = root.get_node("Session")
	# 0.1.8: o servidor exige nick válido (3-20) desde a 0.0.9; cada processo usa um perfil QA único.
	var qa_nick := ("Qa_" + role + "_" + str(OS.get_process_id() % 100000)).left(20)
	session.set_local_profile({"nick": qa_nick, "profile_id": "qa_ws_" + str(OS.get_process_id()), "skin": "maino"})
	session.room_joined.connect(func(_code: String): status = "joined")
	session.room_left.connect(func(message: String): status = "left"; reason = message)
	session.match_started.connect(func(): started = true)
	var error: Error = session.connect_and_create() if role == "create" else (session.connect_public() if role == "public" else session.connect_and_join(code))
	if error != OK:
		status = "error"
		reason = error_string(error)


func _process(delta: float) -> bool:
	if session == null:
		return false
	# 0.1.8: barreira de carregamento — sem cena, o cliente confirma o mapa como o loading_overlay real.
	session.notify_world_ready()
	write_clock += delta
	shot_clock -= delta
	if shots_left > 0 and shot_clock <= 0.0 and session.last_states.has(target) and session.last_states.has(session.peer_id):
		var from: Vector3 = session.last_states[session.peer_id].position
		var to: Vector3 = session.last_states[target].position
		sequence += 1
		session.send_shot((to - from).normalized(), sequence)
		shots_left -= 1
		shot_clock = 0.42
	if write_clock < 0.05:
		return false
	write_clock = 0.0
	if FileAccess.file_exists(command_path):
		var command = JSON.parse_string(FileAccess.get_file_as_string(command_path))
		if command is Dictionary and int(command.get("serial", -1)) != serial:
			serial = int(command.serial)
			if command.op == "shoot":
				target = int(command.target)
				shots_left = int(command.shots)
			elif command.op == "start":
				session.start_match()
			elif command.op == "respawn":
				session.request_respawn()
			elif command.op == "leave":
				session.leave_room("Teste de saída")
	var players: Dictionary = {}
	for id in session.last_states.keys():
		var data: Dictionary = session.last_states[id]
		players[str(id)] = {"health": data.health, "alive": data.alive, "generation": data.generation}
	var file := FileAccess.open(state_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"status": status, "reason": reason, "code": session.room_code,
				"id": session.peer_id, "count": session.player_count, "started": started, "loading": session.is_loading_match(), "players": players}))
	return false
