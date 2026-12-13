extends SceneTree
## Cliente do teste real de rede local. Não usar como teste unitário sem sockets.
## O cliente procura o anúncio real e conecta no IP recebido, sem endereço fixo.

var role := "browse"
var room_name := "Omega teste local"
var state_path := ""
var command_path := ""
var status := "starting"
var reason := ""
var last_serial := -1
var target := 0
var shots_left := 0
var shot_sequence := 0
var shot_clock := 0.0
var write_clock := 0.0
var elapsed := 0.0
var discovered: Array = []
var selected_server: Dictionary = {}
var session: Node
var host_world: Node


func _initialize() -> void:
	Engine.max_fps = 60
	call_deferred("run")


func run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--role="): role = argument.trim_prefix("--role=")
		elif argument.begins_with("--room-name="): room_name = argument.trim_prefix("--room-name=")
		elif argument.begins_with("--state="): state_path = argument.trim_prefix("--state=")
		elif argument.begins_with("--command="): command_path = argument.trim_prefix("--command=")
	session = root.get_node("Session")
	session.room_joined.connect(_joined)
	session.room_left.connect(_left)
	session.lan_servers_changed.connect(_servers_changed)
	status = "hosting" if role == "host" else "searching"
	var error: Error = session.host_lan(room_name) if role == "host" else session.start_lan_browser()
	if error != OK:
		status = "error"
		reason = error_string(error)


func _joined(_code: String) -> void:
	if role == "host":
		status = "loading_map"
		call_deferred("_load_host_world")
	else:
		status = "joined"


func _load_host_world() -> void:
	if not session.is_in_room():
		return
	host_world = load("res://scenes/main.tscn").instantiate()
	root.add_child(host_world)
	current_scene = host_world
	status = "joined"


func _left(message: String) -> void:
	status = "left"
	reason = message


func _servers_changed(servers: Array) -> void:
	discovered = servers.duplicate(true)
	if role != "browse" or status != "searching":
		return
	for item in servers:
		if item is Dictionary and str(item.get("name", "")) == room_name:
			selected_server = item.duplicate(true)
			status = "connecting"
			var error: Error = session.connect_lan(str(item.ip), int(item.port))
			if error != OK:
				status = "error"
				reason = error_string(error)
			return


func _process(delta: float) -> bool:
	if session == null:
		return false
	elapsed += delta
	if elapsed > 55.0:
		session.leave_room("Tempo do processo de teste esgotado.")
		quit(2)
		return false
	shot_clock -= delta
	if shots_left > 0 and shot_clock <= 0.0 and session.last_states.has(target) and session.last_states.has(session.peer_id):
		var origin: Vector3 = session.last_states[session.peer_id].position
		var endpoint: Vector3 = session.last_states[target].position
		shot_sequence += 1
		session.send_shot((endpoint - origin).normalized(), shot_sequence)
		shots_left -= 1
		shot_clock = 0.42
	write_clock += delta
	if write_clock < 0.05:
		return false
	write_clock = 0.0
	if not command_path.is_empty() and FileAccess.file_exists(command_path):
		var decoder := JSON.new()
		if decoder.parse(FileAccess.get_file_as_string(command_path)) == OK and decoder.data is Dictionary:
			var command: Dictionary = decoder.data
			if int(command.get("serial", -1)) != last_serial:
				last_serial = int(command.get("serial", -1))
				_execute(command)
	_write_state()
	return false


func _execute(command: Dictionary) -> void:
	match str(command.get("op", "")):
		"shoot":
			target = int(command.get("target", 0))
			shots_left = int(command.get("shots", 0))
		"move":
			if session.last_states.has(session.peer_id):
				var position: Vector3 = session.last_states[session.peer_id].position
				position.x += float(command.get("dx", 0.3))
				session.send_movement(position, 0.2, 1, session.local_generation, 0.1, false)
		"leave":
			session.leave_room("Saída solicitada pelo teste de rede local.")


func _write_state() -> void:
	var players: Dictionary = {}
	for id in session.last_states.keys():
		var actor: Dictionary = session.last_states[id]
		var point: Vector3 = actor.position
		players[str(id)] = {"health": actor.health, "alive": actor.alive, "generation": actor.generation,
			"position": [point.x, point.y, point.z], "motion": actor.motion}
	if state_path.is_empty():
		return
	var file := FileAccess.open(state_path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"status": status, "reason": reason, "id": session.peer_id,
			"count": session.player_count, "players": players, "ammo": session.local_ammo,
			"selected_server": selected_server, "discovered": discovered}))
