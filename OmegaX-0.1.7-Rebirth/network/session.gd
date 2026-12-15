extends Node
## Fachada de rede: serviço público WebSocket TLS ou conexão direta ENet por IP/VPN.
## A entrada na sala depende da confirmação recebida do serviço.

## Revisão do protocolo do serviço online (WebSocket); salas IP/LAN usam DirectPeer.VERSION.
const ONLINE_PROTOCOL := "0.1.6-r2"

signal connection_status(message: String)
signal room_joined(code: String)
signal room_updated(code: String, count: int)
signal room_left(reason: String)
signal snapshot_received(data: PackedInt32Array)
signal shot_received(event: Dictionary)
signal weapon_state_received(ammo: int, reloading: bool, remaining: float)
signal reload_acknowledged(request_id: int, ammo: int, reloading: bool, remaining: float)
signal lan_servers_changed(servers: Array)
signal lan_diagnostic(message: String)
signal game_mode_changed(mode: String)
signal zombie_snapshot_received(snapshot: Dictionary)
signal zombie_event_received(event: Dictionary)
signal chat_message_received(data: Dictionary)
signal feed_event(data: Dictionary)
signal marker_received(data: Dictionary)
signal social_updated(data: Dictionary)
signal squad_invite_received(data: Dictionary)
signal cosmetics_updated(data: Dictionary)
signal match_started
signal stage_state_received(state: Dictionary)
signal stage_event_received(event: Dictionary)
signal world_state_received(data: Dictionary)
signal battle_state_received(data: Dictionary)
signal match_result_received(data: Dictionary)
signal pvp_options_changed(options: Dictionary)
signal pvp_state_received(data: Dictionary)
signal match_clock_updated(clock: Dictionary)
## 0.1.7: poses binárias (20 Hz) e correção explícita do jogador local.
signal poses_received(poses: Dictionary)
signal position_corrected(position: Vector3, generation: int)
var _stage_state: Dictionary = {}
var _match_clock: Dictionary = {}
var _clock_received_at := 0.0
var _active_markers: Dictionary = {}
var _room_revision := 0
var match_running := false
var room_owner := 1

const Profile009 = preload("res://scripts/profile_009.gd")
var local_profile: Dictionary = {}
var player_profiles: Dictionary = {}
var chat_history: Array = []
var feed_history: Array = []
var last_invites: Array = []
var _awarded_room_xp := 0

const NetworkGuard = preload("res://network/android_network_guard.gd")
const Rules = preload("res://network/room_registry.gd")
const Catalog = preload("res://scripts/weapon_catalog.gd")
const PvpRules = preload("res://network/pvp_rules_012.gd")
const SERVICE_PATH := "res://network/service.cfg"
const MAX_PACKET_BYTES := 65536
const MAX_ASSEMBLED_BYTES := 2 * 1024 * 1024
var _chunk_id := 0
var _chunk_total := 0
var _chunk_next := 0
var _chunk_since := 0.0
var _chunk_data := PackedByteArray()
const CONNECT_TIMEOUT := 90.0
const SILENCE_TIMEOUT := 15.0
var _network_loading := false
var _match_load_token := ""
var _world_ready_sent := false
const INITIAL_RETRY_DELAYS := [0.8, 1.6, 3.0, 6.0, 10.0]
# 0.1.9: volta automática para a partida depois de uma queda de conexão.
const RESUME_RETRY_DELAYS := [0.5, 1.0, 2.0, 3.0, 4.0, 5.0]
var _resume_token := ""
var _resume_grace := 60.0
var _resuming := false
var _resume_deadline := 0.0
var _resume_attempts := 0
var room_code := ""
var player_count := 0
var peer_id := 0
var local_generation := 0
var local_weapon_generation := 0
var local_weapon_sequence := -1
var local_weapon_id := "rifle"
var local_equip_revision := 0
var local_magazines: Dictionary = Catalog.default_magazines()
var local_ammo := 30
var local_reserves: Dictionary = {}
var local_reloading := false
var local_reload_remaining := 0.0
var is_server_mode := false
var last_states: Dictionary = {}
const PoseCodec = preload("res://network/pose_codec_017.gd")
var pose_stream_active := false
var _last_pose_sequence := -1
var _server_offset := 0.0
var _server_offset_known := false
var _pose_jitter := 0.0
var _move_sequence := 0
var _ws_ping_sent_at := -1.0
var _ws_rtt_ms := -1
var _battle_full_time := -INF
var _last_battle_motion := -1
var service_url := ""
var _socket: WebSocketPeer
var _pending_action := ""
var _pending_code := ""
var _hello_sent := false
var _started := 0.0
var _last_received := 0.0
var _heartbeat := 0.0
var _reload_request_serial := 0
var _equip_request_serial := 0
var _closing := false
var _initial_connecting := false
var _retry_at := -1.0
var _retry_count := 0
var _direct: Node
var _connection_mode := "online"
var _remote_stance_supported := false
var host_port: int = 7000
var _lan: Node
var _lan_name := "Sala local"
var game_mode := "explore"
var _battle_options: Dictionary = {"difficulty": "normal", "bot_count": 0, "max_players": 32}
var _pvp_options: Dictionary = PvpRules.clean_options({})
var _pvp_state: Dictionary = {}
var _world_state: Dictionary = {}
var _battle_state: Dictionary = {}
var _match_result: Dictionary = {}
var last_zombie_snapshot: Dictionary = {}
var _last_network_error: int = OK


func set_game_mode(mode: String) -> void:
	if mode not in ["explore", "zombies", "pvp", "battle_royale"] or is_in_room():
		return
	if game_mode != mode:
		game_mode = mode
		game_mode_changed.emit(game_mode)


func _adopt_game_mode(mode: String) -> void:
	var clean := mode if mode in ["explore", "zombies", "pvp", "battle_royale"] else "explore"
	if game_mode != clean:
		game_mode = clean
		game_mode_changed.emit(game_mode)


func _network_ready() -> bool:
	var result: Dictionary = NetworkGuard.prepare_local_network()
	if not bool(result.ok):
		_last_network_error = ERR_UNAUTHORIZED
		connection_status.emit(str(result.message))
		lan_diagnostic.emit(str(result.message))
		return false
	return true


func connection_error_message(error: int) -> String:
	return NetworkGuard.socket_failure("Não foi possível iniciar a conexão", error)


func network_diagnostics() -> String:
	return NetworkGuard.diagnostic_report(_last_network_error)


func _sync_discovery_lock() -> void:
	if is_instance_valid(_lan) and (bool(_lan.get("browsing")) or bool(_lan.get("advertising"))):
		NetworkGuard.acquire_discovery_lock()
	else:
		NetworkGuard.release_discovery_lock()


func _prepare_direct_mode(backend: Node) -> void:
	if backend.has_method("configure_zombies"):
		backend.set("game_mode", game_mode)
	backend.set("local_profile", _outgoing_profile())
	if "battle_options" in backend:
		backend.set("battle_options", _battle_options.duplicate(true))
	if "pvp_options" in backend:
		backend.set("pvp_options", _pvp_options.duplicate(true))


func configure_zombies(mode: String, spawn_points: Array, height_override: Callable = Callable(), spawn_validator: Callable = Callable()) -> void:
	if is_direct_host() and _direct.has_method("configure_zombies"):
		_direct.configure_zombies(mode, spawn_points, height_override, spawn_validator)


func configure_stage_world(seed_value: int, positions: Array) -> void:
	if is_direct_host() and _direct.has_method("configure_stage_world"):
		_direct.configure_stage_world(seed_value, positions)


func request_stage_action(action: Dictionary) -> bool:
	if not is_in_room() or action.is_empty() or action.size() > 8:
		return false
	_send({"type": "stage_action", "action": action.duplicate(true)})
	return true


## 0.1.9: o próprio cliente informa o dano da sua queda (só pode ferir a si mesmo).
func report_fall_damage(amount: int) -> bool:
	if not is_in_room() or amount <= 0:
		return false
	_send({"type": "fall_damage", "amount": clampi(amount, 1, 100)})
	return true


func get_stage_state() -> Dictionary:
	return _stage_state.duplicate(true)


func get_active_markers() -> Array:
	return _active_markers.values().duplicate(true)


func _receive_marker(data: Dictionary) -> void:
	var clean := data.duplicate(true)
	var marker_peer_id := int(clean.get("peer_id", 0))
	if bool(clean.get("cancelled", false)):
		_active_markers.erase(marker_peer_id)
		marker_received.emit(clean)
		return
	clean.position = _vector(clean.get("position", []), Vector3.INF)
	if (clean.position as Vector3).is_finite():
		var previous: Dictionary = _active_markers.get(marker_peer_id, {})
		var unchanged: bool = previous.get("position", Vector3.INF) == clean.position and str(previous.get("nick", "")) == str(clean.get("nick", ""))
		_active_markers[marker_peer_id] = clean
		if not unchanged:
			marker_received.emit(clean)


func _receive_marker_state(markers: Array) -> void:
	if not is_in_room(): return
	# Atualizar o conjunto antes de emitir sinais. Um receptor pode sair da sala
	# e limpar marcadores enquanto esta mensagem ainda está sendo processada.
	var revision := _room_revision
	var code := room_code
	var previous := _active_markers.duplicate(true)
	var next: Dictionary = {}
	for raw in markers:
		if not raw is Dictionary: continue
		var marker_peer_id := int(raw.get("peer_id",0))
		if marker_peer_id <= 0 or bool(raw.get("cancelled",false)): continue
		var clean: Dictionary = raw.duplicate(true)
		var point := _vector(clean.get("position",[]),Vector3.INF)
		if not point.is_finite(): continue
		clean.position = point
		next[marker_peer_id] = clean
	_active_markers = next
	var events: Array[Dictionary] = []
	for marker_peer_id in next.keys():
		var before: Dictionary = previous.get(marker_peer_id,{})
		var after: Dictionary = next[marker_peer_id]
		if before.get("position",Vector3.INF) != after.position or str(before.get("nick","")) != str(after.get("nick","")):
			events.append(after.duplicate(true))
	for marker_peer_id in previous.keys():
		if not next.has(marker_peer_id): events.append({"peer_id":marker_peer_id,"cancelled":true})
	for event in events:
		if revision != _room_revision or room_code != code or not is_in_room(): return
		var marker_peer_id := int(event.peer_id)
		# Outro sinal pode receber uma versão mais recente de um marcador.
		if bool(event.get("cancelled",false)):
			if _active_markers.has(marker_peer_id): continue
		elif _active_markers.get(marker_peer_id,{}) != event: continue
		marker_received.emit(event)


func _same_room(revision: int, code: String) -> bool:
	return revision == _room_revision and room_code == code and is_in_room()


func get_match_clock() -> Dictionary:
	if _match_clock.is_empty():
		return {}
	var result := _match_clock.duplicate(true)
	if bool(result.get("started", false)):
		result.elapsed = float(result.get("elapsed", 0.0)) + maxf(0.0, _now() - _clock_received_at)
	if bool(result.get("started", false)) and bool(result.get("cycle_enabled", true)):
		result.hours = fposmod(float(result.hours) + maxf(0.0, _now() - _clock_received_at) * 24.0 / float(result.cycle_seconds), 24.0)
	return result


func _apply_match_clock(data: Dictionary) -> void:
	var hours := float(data.get("hours", NAN))
	var duration := float(data.get("cycle_seconds", NAN))
	if not is_finite(hours) or not is_finite(duration) or duration < 60.0 or duration > 86400.0:
		return
	_match_clock = data.duplicate(true)
	_match_clock.hours = fposmod(hours, 24.0)
	_match_clock.cycle_seconds = duration
	_clock_received_at = _now()
	match_clock_updated.emit(get_match_clock())



func _ensure_lan_backend() -> Node:
	if not is_instance_valid(_lan):
		var source: Script = load("res://network/lan_discovery.gd")
		_lan = source.new()
		_lan.name = "LocalDiscovery"
		_lan.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_lan)
		_lan.servers_changed.connect(_on_lan_servers)
		_lan.diagnostic.connect(_on_lan_diagnostic)
	return _lan


func _on_lan_servers(servers: Array) -> void:
	lan_servers_changed.emit(servers)


func _on_lan_diagnostic(message: String) -> void:
	lan_diagnostic.emit(message)


func start_lan_browser() -> Error:
	if not _network_ready():
		return ERR_UNAUTHORIZED
	var error: Error = _ensure_lan_backend().start_browsing()
	_last_network_error = error
	_sync_discovery_lock()
	return error


func stop_lan_browser() -> void:
	if is_instance_valid(_lan):
		_lan.stop_browsing()
	_sync_discovery_lock()


func refresh_lan_servers() -> void:
	_ensure_lan_backend().refresh()


func get_lan_servers() -> Array:
	return _ensure_lan_backend().get_servers()


func get_lan_addresses() -> Array:
	return _ensure_lan_backend().local_addresses()


func host_lan(server_name: String = "Sala local") -> Error:
	if not _network_ready():
		return ERR_UNAUTHORIZED
	leave_room()
	_connection_mode = "lan"
	_lan_name = server_name.strip_edges().left(40)
	if _lan_name.is_empty():
		_lan_name = "Sala local"
	var backend: Node = _ensure_direct_backend()
	_prepare_direct_mode(backend)
	var result: Error = ERR_CANT_CREATE
	# 7001 pertence à descoberta, não ao ENet. Escolher outra porta se ocupada.
	for port in [7000, 7002, 7003, 7004, 7005, 7006, 7007, 7008, 7009, 7010]:
		result = backend.host_game(port)
		if result == OK:
			host_port = port
			break
	if result != OK:
		_last_network_error = result
		_close_client(NetworkGuard.socket_failure("Não foi possível criar um servidor local", result))
		return result
	_ensure_lan_backend().set("max_capacity", int(_pvp_options.max_players) if game_mode == "pvp" else (int(_battle_options.get("max_players", 32)) if game_mode == "battle_royale" else Rules.MAX_PLAYERS))
	var advertised: Error = _ensure_lan_backend().start_advertising(host_port, _lan_name, 1)
	if advertised != OK:
		_last_network_error = advertised
		_close_client(NetworkGuard.socket_failure("Não foi possível anunciar a sala na porta UDP 7001", advertised))
		return advertised
	_last_network_error = OK
	_sync_discovery_lock()
	connection_status.emit("Servidor local criado. Preparando o mapa…")
	return OK


func connect_lan(address: String, port: int) -> Error:
	var clean := address.strip_edges()
	if not clean.is_valid_ip_address() or port < 1 or port > 65535:
		return ERR_INVALID_PARAMETER
	if not _network_ready():
		return ERR_UNAUTHORIZED
	leave_room()
	_connection_mode = "lan"
	host_port = port
	connection_status.emit("Entrando no servidor da rede local…")
	var error: Error = _ensure_direct_backend().join_game(clean, port)
	_last_network_error = error
	if error != OK:
		_close_client(NetworkGuard.socket_failure("Não foi possível entrar no servidor local", error))
	return error



func _ensure_direct_backend() -> Node:
	if not is_instance_valid(_direct):
		var source: Script = load("res://network/direct_peer.gd")
		_direct = source.new()
		_direct.name = "DirectNetwork"
		_direct.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_direct)
		_direct.set("local_profile", _outgoing_profile())
		_direct.message_received.connect(_on_direct_message)
		_direct.transport_failed.connect(_on_direct_failure)
	return _direct


func host_direct(port: int = 7000) -> Error:
	if port < 1 or port > 65535:
		return ERR_INVALID_PARAMETER
	if not _network_ready():
		return ERR_UNAUTHORIZED
	leave_room()
	_connection_mode = "direct"
	host_port = port
	connection_status.emit("Abrindo sala neste aparelho…")
	var backend: Node = _ensure_direct_backend()
	_prepare_direct_mode(backend)
	var error: Error = backend.host_game(port)
	_last_network_error = error
	if error != OK:
		_close_client(NetworkGuard.socket_failure("Não foi possível hospedar nesta porta", error))
	return error


func connect_direct(address: String, port: int = 7000) -> Error:
	var clean := address.strip_edges()
	if not clean.is_valid_ip_address() or port < 1 or port > 65535:
		return ERR_INVALID_PARAMETER
	if not _network_ready():
		return ERR_UNAUTHORIZED
	leave_room()
	_connection_mode = "direct"
	host_port = port
	connection_status.emit("Conectando ao IP da VPN…")
	var error: Error = _ensure_direct_backend().join_game(clean, port)
	_last_network_error = error
	if error != OK:
		_close_client(NetworkGuard.socket_failure("Não foi possível iniciar a conexão por IP", error))
	return error


func supports_stance_hitboxes() -> bool:
	return not is_in_room() or _connection_mode in ["direct", "lan"] or _remote_stance_supported


func get_connection_mode() -> String:
	return _connection_mode


func is_direct_host() -> bool:
	return _connection_mode in ["direct", "lan"] and is_instance_valid(_direct) and bool(_direct.active) and bool(_direct.host_mode)


func configure_direct_world(terrain: Node3D, forest: Node3D) -> void:
	if _connection_mode in ["direct", "lan"] and is_instance_valid(_direct) and bool(_direct.active):
		_direct.configure_world(terrain, forest)


func release_direct_world() -> void:
	# O host sempre sai junto da cena; não manter referências ao mapa liberado.
	if _connection_mode in ["direct", "lan"] and is_instance_valid(_direct) and _direct.has_method("release_world"):
		_direct.release_world()


func _on_direct_message(message: Dictionary) -> void:
	if _connection_mode in ["direct", "lan"] and is_instance_valid(_direct) and bool(_direct.active):
		_handle_message(message)


func _on_direct_failure(reason: String) -> void:
	if _connection_mode in ["direct", "lan"]:
		_close_client(reason)



func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_service()


func _load_service() -> void:
	var config := ConfigFile.new()
	if config.load(SERVICE_PATH) == OK:
		service_url = str(config.get_value("service", "url", "")).strip_edges()
	# Apenas automação/desenvolvimento; não existe campo de endereço no jogo.
	var environment_url: String = OS.get_environment("OMEGA_WS_URL").strip_edges()
	if not environment_url.is_empty():
		service_url = environment_url
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--service-url="):
			service_url = argument.trim_prefix("--service-url=")


func has_online_service() -> bool:
	return service_url.begins_with("wss://") or (OS.has_feature("editor") and service_url.begins_with("ws://127.0.0.1"))


func service_status() -> String:
	if not has_online_service():
		return "O serviço online não está configurado nesta instalação. O modo solo está disponível."
	return "Conexão automática · PVP de 2 a 32 jogadores, livre ou em equipes."


func connect_and_create() -> Error:
	return _connect("create", "")


func connect_and_join(code: String) -> Error:
	var clean := code.strip_edges().to_upper()
	if clean.length() != 6:
		return ERR_INVALID_PARAMETER
	for character in clean:
		if not ((character >= "A" and character <= "Z") or (character >= "0" and character <= "9")):
			return ERR_INVALID_PARAMETER
	return _connect("join", clean)


func connect_public() -> Error:
	return _connect("public", "")


func _connect(action: String, code: String) -> Error:
	if not _network_ready():
		return ERR_UNAUTHORIZED
	if not has_online_service():
		connection_status.emit(service_status())
		return ERR_UNCONFIGURED
	if not _valid_service_url():
		return ERR_INVALID_PARAMETER
	leave_room()
	_pending_action = action
	_pending_code = code
	_started = _now()
	_initial_connecting = true
	connection_status.emit("Conectando ao serviço Omega X…")
	return _start_attempt()


func _valid_service_url() -> bool:
	# connect_to_url faz a validação completa; rejeitar configuração vazia/malformada
	# antes de agendar tentativas evita esperar 90 s por um endereço inválido.
	var authority: String = service_url.get_slice("://", 1).get_slice("/", 0).get_slice("?", 0).get_slice("#", 0)
	return not authority.is_empty() and not "@" in authority and not " " in service_url \
			and not "\n" in service_url and not "\t" in service_url


func _open_connection() -> Error:
	# Relógio e abertura são métodos pequenos para os testes não criarem sockets.
	_socket = WebSocketPeer.new()
	_socket.inbound_buffer_size = MAX_ASSEMBLED_BYTES * 2
	_socket.outbound_buffer_size = 32768
	_socket.max_queued_packets = 128
	return _socket.connect_to_url(service_url)


func _start_attempt() -> Error:
	_retry_at = -1.0
	_hello_sent = false
	_last_received = _now()
	_heartbeat = 0.0
	var error: Error = _open_connection()
	_last_network_error = error
	if error == OK:
		return OK
	_dispose_socket()
	if error in [ERR_INVALID_PARAMETER, ERR_INVALID_DATA, ERR_UNCONFIGURED]:
		_initial_connecting = false
		_pending_action = ""
		_pending_code = ""
		return error
	_connection_failed("Não foi possível acessar o serviço online.")
	# A operação continua em andamento; o lobby mantém Cancelar disponível.
	return OK


func _dispose_socket() -> void:
	if _socket != null:
		_socket.close(1000, "Leaving")
		_socket = null


func _connection_failed(reason: String) -> void:
	if _can_resume():
		_begin_resume()
		return
	if not _initial_connecting or is_in_room():
		_close_client(reason)
		return
	_dispose_socket()
	if _now() - _started >= CONNECT_TIMEOUT:
		_close_client("O serviço demorou para responder. Tente novamente em alguns instantes.")
		return
	var delay: float = float(INITIAL_RETRY_DELAYS[mini(_retry_count, INITIAL_RETRY_DELAYS.size() - 1)])
	_retry_count += 1
	_retry_at = minf(_now() + delay, _started + CONNECT_TIMEOUT)
	_hello_sent = false
	connection_status.emit("O servidor pode estar iniciando. Tentando novamente em %d s…" % ceili(_retry_at - _now()))


## Só partidas online já iniciadas; sair pelo menu nunca tenta voltar.
func _can_resume() -> bool:
	return _connection_mode == "online" and is_in_room() and match_running and not _resume_token.is_empty() \
			and not _closing and _match_result.is_empty()


func is_resuming() -> bool:
	return _resuming


func _begin_resume() -> void:
	_dispose_socket()
	_reset_chunks()
	if not _resuming:
		_resuming = true
		_resume_attempts = 0
		# Margem de 5 s para o servidor ainda ter a vaga guardada quando chegarmos.
		_resume_deadline = _now() + maxf(5.0, _resume_grace - 5.0)
	if _now() >= _resume_deadline:
		_resuming = false
		_close_client("Não foi possível voltar para a partida. Confira sua conexão.")
		return
	var delay: float = float(RESUME_RETRY_DELAYS[mini(_resume_attempts, RESUME_RETRY_DELAYS.size() - 1)])
	_resume_attempts += 1
	_retry_at = minf(_now() + delay, _resume_deadline)
	_hello_sent = false
	connection_status.emit("Conexão perdida. Reconectando à partida… (%d s)" % maxi(0, ceili(_resume_deadline - _now())))


func is_in_room() -> bool:
	return not room_code.is_empty()


func leave_room(reason: String = "") -> void:
	_resume_token = ""
	_resuming = false
	if _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_send({"type": "leave"})
	_close_client(reason, false)


func _close_client(reason: String, emit_notice: bool = true) -> void:
	_reset_chunks()
	if _closing:
		return
	_closing = true
	_room_revision += 1
	var had_connection: bool = _socket != null or is_in_room() or _initial_connecting or (_connection_mode in ["direct", "lan"] and is_instance_valid(_direct) and bool(_direct.active))
	if is_instance_valid(_direct):
		_direct.stop()
	_connection_mode = "online"
	stop_lan_browser()
	if is_instance_valid(_lan):
		_lan.stop_advertising()
	_sync_discovery_lock()
	last_zombie_snapshot.clear()
	_stage_state.clear()
	_world_state.clear()
	_pvp_state.clear()
	_battle_state.clear()
	_match_result.clear()
	_match_clock.clear()
	_active_markers.clear()
	_dispose_socket()
	room_code = ""
	match_running = false
	_network_loading = false
	_match_load_token = ""
	_world_ready_sent = false
	player_count = 0
	peer_id = 0
	local_generation = 0
	local_weapon_generation = 0
	local_weapon_sequence = -1
	local_weapon_id = "rifle"
	_remote_stance_supported = false
	local_equip_revision = 0
	local_magazines = Catalog.default_magazines()
	local_ammo = 30
	local_reserves.clear()
	local_reloading = false
	local_reload_remaining = 0.0
	_reload_request_serial = 0
	_equip_request_serial = 0
	last_states.clear()
	pose_stream_active = false
	_last_pose_sequence = -1
	_server_offset_known = false
	_pose_jitter = 0.0
	_ws_ping_sent_at = -1.0
	_ws_rtt_ms = -1
	_battle_full_time = -INF
	_last_battle_motion = -1
	player_profiles.clear()
	last_invites.clear()
	_awarded_room_xp = 0
	social_updated.emit({"profiles": [], "invites": []})
	_pending_action = ""
	_pending_code = ""
	_hello_sent = false
	_initial_connecting = false
	_retry_at = -1.0
	_retry_count = 0
	_resume_token = ""
	_resuming = false
	_resume_attempts = 0
	_closing = false
	if emit_notice or had_connection:
		room_left.emit(reason)
	if not reason.is_empty():
		connection_status.emit(reason)


func _process(delta: float) -> void:
	if _chunk_id > 0 and _now() - _chunk_since > 5.0:
		_close_client("A sincronização de itens expirou.")
		return
	if local_reloading:
		local_reload_remaining = maxf(0.0, local_reload_remaining - delta)
	if _initial_connecting and _now() - _started >= CONNECT_TIMEOUT:
		_close_client("O serviço demorou para responder. Tente novamente em alguns instantes.")
		return
	if _retry_at >= 0.0 and _now() >= _retry_at:
		var error: Error = _start_attempt()
		if error != OK:
			_close_client("Não foi possível iniciar a conexão: %s." % error_string(error))
			return
	if _socket == null:
		return
	_socket.poll()
	var state: int = _socket.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN:
		if not _hello_sent:
			_hello_sent = true
			if _resuming:
				# Só o código da sala e o código secreto de volta: o servidor devolve o mesmo jogador.
				_send({"type": "hello", "action": "resume", "code": room_code, "resume_token": _resume_token, "version": ONLINE_PROTOCOL})
				connection_status.emit("Reconectado. Voltando para a partida…")
			else: _send({"type": "hello", "action": _pending_action, "code": _pending_code, "version": ONLINE_PROTOCOL, "profile": _outgoing_profile(), "game_mode": game_mode, "battle_options": _battle_options.duplicate(true), "pvp_options": _pvp_options.duplicate(true)})
			if not _resuming: connection_status.emit("Conectado. Preparando sala…")
		# Limite por quadro protege contra um backend defeituoso/inundação.
		var budget := 24
		while _socket != null and _socket.get_available_packet_count() > 0 and budget > 0:
			budget -= 1
			var packet: PackedByteArray = _socket.get_packet()
			if packet.size() > MAX_PACKET_BYTES:
				_close_client("Resposta online inválida.")
				return
			var decoded: Variant = JSON.parse_string(packet.get_string_from_utf8())
			if decoded is Dictionary:
				_last_received = _now()
				_handle_message(decoded)
		if _socket == null:
			return
		_heartbeat += delta
		if _heartbeat >= 2.0:
			_heartbeat = 0.0
			_ws_ping_sent_at = _now()
			_send({"type": "ping"})
		if _now() - _last_received > (190.0 if _network_loading else SILENCE_TIMEOUT):
			_connection_failed("Conexão perdida. Entre na sala novamente.")
	elif state == WebSocketPeer.STATE_CLOSING:
		_connection_failed("Conexão encerrada. Entre na sala novamente.")
	elif state == WebSocketPeer.STATE_CLOSED:
		_connection_failed("Não foi possível acessar o serviço online. Confira sua conexão e tente novamente.")


func _send(message: Dictionary) -> void:
	if _connection_mode in ["direct", "lan"] and is_instance_valid(_direct) and bool(_direct.active):
		_direct.send_action(message)
		return
	if _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_socket.send_text(JSON.stringify(message))


func send_movement(position: Vector3, yaw: float, motion: int, generation: int, pitch: float = 0.0, aiming: bool = false) -> void:
	if is_in_room() and position.is_finite() and is_finite(yaw) and is_finite(pitch):
		_send({"type": "move", "p": [snappedf(position.x, .01), snappedf(position.y, .01), snappedf(position.z, .01)],
			"yaw": snappedf(yaw, .001), "motion": (2 if motion == 4 else (1 if motion == 5 else (0 if motion == 6 else motion))) if _connection_mode == "online" else motion, "locomotion": motion, "generation": generation,
			"pitch": snappedf(pitch, .001), "aiming": aiming, "seq": _next_move_sequence()})


func send_equip(weapon_id: String) -> int:
	if not is_in_room() or not Catalog.is_valid(weapon_id):
		return -1
	_equip_request_serial += 1
	_send({"type": "equip", "weapon_id": weapon_id, "revision": _equip_request_serial})
	return _equip_request_serial


func send_shot(direction: Vector3, sequence: int) -> void:
	_send_attack("shot", direction, sequence)


func send_melee(direction: Vector3, sequence: int, heavy := false) -> void:
	_send_attack("melee", direction, sequence, heavy)


func _send_attack(kind: String, direction: Vector3, sequence: int, heavy := false) -> void:
	if is_in_room() and direction.is_finite() and direction.length_squared() > .5:
		var message := {"type": kind, "direction": [direction.x, direction.y, direction.z],
			"sequence": sequence, "generation": local_generation}
		# 0.2.1: campo opcional; servidores antigos ignoram e tratam como golpe rápido.
		if heavy: message.heavy = true
		_send(message)


func send_reload() -> int:
	if not is_in_room():
		return -1
	_reload_request_serial += 1
	_send({"type": "reload", "request_id": _reload_request_serial, "generation": local_generation})
	return _reload_request_serial


## 0.1.7: contagem de mensagens por tipo (central de diagnóstico).
var net_message_counts: Dictionary = {}
var net_message_bytes: Dictionary = {}
var net_measure_bytes := false


func _handle_message(message: Dictionary) -> void:
	var message_type := str(message.get("type", ""))
	net_message_counts[message_type] = int(net_message_counts.get(message_type, 0)) + 1
	if net_measure_bytes:
		net_message_bytes[message_type] = int(net_message_bytes.get(message_type, 0)) + var_to_bytes(message).size()
	if str(message.get("type","")) == "message_chunk":
		var assembled := _receive_chunk(message)
		if not assembled.is_empty(): _handle_message(assembled)
		return
	match str(message.get("type", "")):
		"joined":
			if _resuming and bool(message.get("resumed", false)):
				_apply_resumed(message)
				return
			_resume_token = str(message.get("resume_token", ""))
			_resume_grace = clampf(float(message.get("resume_grace", 60.0)), 10.0, 300.0)
			if _initial_connecting and _connection_mode == "online" and (not bool(message.get("features_012", false)) or str(message.get("version", "")) != ONLINE_PROTOCOL):
				_close_client("O servidor online ainda precisa receber a atualização 0.1.6. Use Rede local ou IP / VPN enquanto o serviço é atualizado.")
				return
			_awarded_room_xp = 0
			_world_state.clear()
			_battle_state.clear()
			_match_result.clear()
			var code: String = str(message.get("room_code", ""))
			var id: int = int(message.get("peer_id", 0))
			if code.is_empty() or id <= 0:
				return
			var pre_join_revision := _room_revision
			_adopt_game_mode(str(message.get("game_mode", game_mode)))
			if pre_join_revision != _room_revision: return
			if message.get("zombie_snapshot") is Dictionary:
				last_zombie_snapshot = message.zombie_snapshot.duplicate(true)
			peer_id = id
			if message.get("clock") is Dictionary:
				_apply_match_clock(message.clock)
				if pre_join_revision != _room_revision: return
			room_owner = int(message.get("owner", 1))
			if message.get("battle_options") is Dictionary:
				var options: Dictionary = message.battle_options
				_battle_options = {"difficulty":str(options.get("difficulty", "normal")), "bot_count":clampi(int(options.get("bot_count", 0)), 0, 25), "max_players":clampi(int(options.get("max_players", 32)), 2, 32)}
			_remote_stance_supported = bool(message.get("locomotion_006", false))
			room_code = code
			_room_revision += 1
			var joined_revision := _room_revision
			_pending_action = ""
			_pending_code = ""
			_initial_connecting = false
			_retry_at = -1.0
			_retry_count = 0
			player_count = clampi(int(message.get("count", 1)), 1, Rules.MAX_PLAYERS)
			if message.get("states") is Array:
				_apply_states(message.states)
				if not _same_room(joined_revision,code): return
			if message.get("weapon") is Dictionary:
				_apply_weapon(message.weapon)
				if not _same_room(joined_revision,code): return
			if message.get("social") is Dictionary:
				_apply_social(message.social)
				if not _same_room(joined_revision,code): return
			if message.get("world") is Dictionary: _receive_world_state(message.world)
			if not _same_room(joined_revision,code): return
			if message.get("battle") is Dictionary: _receive_battle_state(message.battle)
			if not _same_room(joined_revision,code): return
			if message.get("pvp_options") is Dictionary: _receive_pvp_options(message.pvp_options)
			if not _same_room(joined_revision,code): return
			if message.get("pvp") is Dictionary: _receive_pvp_state(message.pvp)
			if not _same_room(joined_revision,code): return
			if message.get("result") is Dictionary: _receive_match_result(message.result)
			if not _same_room(joined_revision,code): return
			room_joined.emit(room_code)
			if not _same_room(joined_revision,code): return
			room_updated.emit(room_code, player_count)
			if not _same_room(joined_revision,code): return
			if message.get("stage") is Dictionary:
				_stage_state = message.stage.duplicate(true)
				stage_state_received.emit(get_stage_state())
				if not _same_room(joined_revision,code): return
			if message.get("markers") is Array:
				_receive_marker_state(message.markers)
				if not _same_room(joined_revision,code): return
			if bool(message.get("match_started", false)):
				match_running = true
				match_started.emit()
		"pose":
			if is_in_room() and message.get("bytes") is PackedByteArray:
				_apply_poses(message.bytes)
		"correction":
			if is_in_room():
				var corrected := _vector(message.get("position", []), Vector3.INF)
				if corrected.is_finite():
					position_corrected.emit(corrected, int(message.get("generation", -1)))
		"pong":
			if _ws_ping_sent_at > 0.0:
				_ws_rtt_ms = int((_now() - _ws_ping_sent_at) * 1000.0)
				_ws_ping_sent_at = -1.0
		"snapshot":
			if not is_in_room():
				return
			if message.has("owner") and last_states.has(int(message.owner)):
				room_owner = int(message.owner)
			if message.get("states") is Array:
				_apply_states(message.states)
			if message.get("weapon") is Dictionary:
				_apply_weapon(message.weapon)
		"weapon":
			if is_in_room() and message.get("weapon") is Dictionary:
				_apply_weapon(message.weapon)
		"reload_ack":
			if is_in_room() and message.get("weapon") is Dictionary:
				if not _apply_weapon(message.weapon):
					return
				reload_acknowledged.emit(int(message.get("request_id", -1)), local_ammo, local_reloading, local_reload_remaining)
		"shot":
			if is_in_room() and message.get("event") is Dictionary:
				var event: Dictionary = message.event.duplicate()
				for key in ["origin", "end", "normal"]:
					event[key] = _vector(event.get(key, []), Vector3.UP if key == "normal" else Vector3.ZERO)
				shot_received.emit(event)
		"zombies":
			if is_in_room() and message.get("snapshot") is Dictionary:
				last_zombie_snapshot = message.snapshot.duplicate(true)
				zombie_snapshot_received.emit(last_zombie_snapshot)
		"zombie_event":
			if is_in_room() and message.get("event") is Dictionary:
				zombie_event_received.emit(message.event)
		"room_count":
			if is_in_room():
				player_count = clampi(int(message.get("count", player_count)), 0, Rules.MAX_PLAYERS)
				room_updated.emit(room_code, player_count)
		"match_start":
			if not str(message.get("load_token", "")).is_empty():
				_match_load_token = str(message.load_token)
				_network_loading = true
				_world_ready_sent = false
			if message.get("clock") is Dictionary:
				_apply_match_clock(message.clock)
			if is_in_room() and not match_running:
				match_running = true
				match_started.emit()
		"match_ready":
			if str(message.get("load_token", "")) == _match_load_token:
				_network_loading = false
				if message.get("clock") is Dictionary: _apply_match_clock(message.clock)
		"clock":
			if is_in_room() and message.get("data") is Dictionary:
				_apply_match_clock(message.data)
		"world_state":
			if is_in_room() and message.get("data") is Dictionary: _receive_world_state(message.data)
		"battle_state":
			if is_in_room() and message.get("data") is Dictionary: _receive_battle_state(message.data)
		"battle_motion":
			if is_in_room() and message.get("bytes") is PackedByteArray: _receive_battle_motion(message.bytes)
		"pvp_options":
			if is_in_room() and message.get("data") is Dictionary: _receive_pvp_options(message.data)
		"pvp_state":
			if is_in_room() and message.get("data") is Dictionary: _receive_pvp_state(message.data)
		"match_result":
			if is_in_room() and message.get("data") is Dictionary: _receive_match_result(message.data)
		"stage_state":
			if is_in_room() and message.get("data") is Dictionary:
				_stage_state = message.data.duplicate(true)
				stage_state_received.emit(get_stage_state())
		"stage_event":
			if is_in_room() and message.get("data") is Dictionary:
				stage_event_received.emit(message.data.duplicate(true))
		"social":
			if is_in_room() and message.get("data") is Dictionary:
				_apply_social(message.data)
		"chat":
			if is_in_room() and message.get("data") is Dictionary:
				var data: Dictionary = message.data.duplicate(true)
				chat_history.append(data)
				if chat_history.size() > 50: chat_history.pop_front()
				chat_message_received.emit(data)
		"feed":
			if is_in_room() and message.get("data") is Dictionary:
				var data: Dictionary = message.data.duplicate(true)
				feed_history.append(data)
				if feed_history.size() > 32: feed_history.pop_front()
				feed_event.emit(data)
		"marker":
			if is_in_room() and message.get("data") is Dictionary:
				_receive_marker(message.data)
		"marker_state":
			if is_in_room() and message.get("data") is Array:
				_receive_marker_state(message.data)
		"squad_invite":
			if is_in_room() and message.get("data") is Dictionary:
				squad_invite_received.emit(message.data.duplicate(true))
		"resume_failed":
			_resuming = false
			_close_client(str(message.get("message", "A partida terminou ou o tempo para voltar acabou.")))
		"error":
			_close_client(str(message.get("message", "Não foi possível entrar nesta sala.")))


## Volta para a mesma partida: atualiza o estado sem recarregar mapa nem tela.
func _apply_resumed(message: Dictionary) -> void:
	if str(message.get("room_code", "")) != room_code or int(message.get("peer_id", 0)) != peer_id:
		_resuming = false
		_close_client("Não foi possível voltar para a partida.")
		return
	_resuming = false
	_resume_attempts = 0
	_retry_at = -1.0
	_resume_token = str(message.get("resume_token", _resume_token))
	_last_received = _now()
	var code := room_code
	var revision := _room_revision
	if message.get("clock") is Dictionary: _apply_match_clock(message.clock)
	room_owner = int(message.get("owner", room_owner))
	player_count = clampi(int(message.get("count", player_count)), 1, Rules.MAX_PLAYERS)
	if message.get("states") is Array: _apply_states(message.states)
	if message.get("weapon") is Dictionary: _apply_weapon(message.weapon)
	if message.get("social") is Dictionary: _apply_social(message.social)
	if message.get("world") is Dictionary: _receive_world_state(message.world)
	if message.get("battle") is Dictionary: _receive_battle_state(message.battle)
	if message.get("pvp") is Dictionary: _receive_pvp_state(message.pvp)
	if not _same_room(revision, code): return
	if message.get("stage") is Dictionary:
		_stage_state = message.stage.duplicate(true)
		stage_state_received.emit(get_stage_state())
	if message.get("markers") is Array: _receive_marker_state(message.markers)
	if message.get("result") is Dictionary and not (message.result as Dictionary).is_empty(): _receive_match_result(message.result)
	room_updated.emit(room_code, player_count)
	connection_status.emit("Conexão restabelecida. Você voltou para a partida.")


func _apply_states(states: Array) -> void:
	if states.size() > Rules.MAX_PLAYERS:
		return
	var next_states: Dictionary = {}
	for item in states:
		if not item is Dictionary:
			return
		var id: int = int(item.get("id", 0))
		if id <= 0 or next_states.has(id):
			return
		var position: Vector3 = _vector(item.get("position", []), Vector3.INF)
		var yaw: float = float(item.get("yaw", 0.0))
		var pitch: float = float(item.get("pitch", 0.0))
		if not position.is_finite() or not is_finite(yaw) or not is_finite(pitch):
			return
		next_states[id] = {"position": position, "yaw": yaw, "motion": clampi(int(item.get("motion", 0)), 0, 7),
			"health": clampi(int(item.get("health", 100)), 0, 100), "shield": clampi(int(item.get("shield", 0)), 0, 100), "alive": bool(item.get("alive", true)),
			"generation": int(item.get("generation", 0)), "respawns_left": int(item.get("respawns_left", -1)), "can_respawn": bool(item.get("can_respawn", true)), "respawn_remaining": maxf(0.0, float(item.get("respawn_remaining", 0))),
			"weapon_id": str(item.get("weapon_id", "rifle")), "pitch": pitch, "aiming": bool(item.get("aiming", false)),
			"downed": bool(item.get("downed", false)), "downed_remaining": maxf(0, float(item.get("downed_remaining", 0))),
			"revive_remaining": maxf(0, float(item.get("revive_remaining", 0))), "profile": item.get("profile", {})}
		if id == peer_id:
			local_generation = int(item.get("generation", 0))
		# O estado lento chega pelo canal confiável e pode ser mais antigo que a
		# última pose: preserva a pose mais recente na mesma geração.
		if pose_stream_active and last_states.has(id):
			var previous: Dictionary = last_states[id]
			if int(previous.get("generation", -1)) == int(next_states[id].generation) and previous.has("pose_at"):
				for key in ["position", "yaw", "pitch", "motion", "aiming", "pose_at"]:
					next_states[id][key] = previous[key]
	last_states = next_states
	player_count = last_states.size()
	if _connection_mode == "lan" and is_direct_host() and is_instance_valid(_lan):
		_lan.update_player_count(player_count)
	snapshot_received.emit(PackedInt32Array())
	room_updated.emit(room_code, player_count)


func _apply_weapon(weapon: Dictionary) -> bool:
	var generation: int = int(weapon.get("generation", 0))
	var revision: int = int(weapon.get("equip_revision", 0))
	var sequence: int = int(weapon.get("sequence", -1))
	if generation < maxi(local_weapon_generation, local_generation) or (generation == local_weapon_generation and revision < local_equip_revision):
		return false
	if generation == local_weapon_generation and revision == local_equip_revision and sequence < local_weapon_sequence:
		return false
	var id: String = str(weapon.get("weapon_id", "rifle"))
	if id.is_empty() and game_mode == "battle_royale":
		local_weapon_generation = generation
		local_equip_revision = revision
		local_weapon_sequence = sequence
		local_weapon_id = ""
		local_ammo = 0
		local_reloading = false
		local_reload_remaining = 0.0
		if weapon.get("reserves") is Dictionary: local_reserves = weapon.reserves.duplicate()
		weapon_state_received.emit(0, false, 0.0)
		return true
	if not Catalog.is_valid(id):
		return false
	var stats: Dictionary = Catalog.get_weapon(id)
	local_weapon_generation = generation
	local_equip_revision = revision
	_equip_request_serial = maxi(_equip_request_serial, revision)
	local_weapon_sequence = sequence
	local_weapon_id = id
	if weapon.get("reserves") is Dictionary:
		local_reserves = weapon.reserves.duplicate()
	local_ammo = clampi(int(weapon.get("ammo", 0)), 0, int(stats.capacity))
	local_reloading = bool(weapon.get("reloading", false))
	local_reload_remaining = clampf(float(weapon.get("remaining", 0)), 0.0, float(stats.reload_time)) if local_reloading else 0.0
	if weapon.get("magazines") is Dictionary:
		for key in Catalog.all_ids():
			local_magazines[key] = clampi(int(weapon.magazines.get(key, 0)), 0, int(Catalog.get_weapon(key).capacity))
	weapon_state_received.emit(local_ammo, local_reloading, local_reload_remaining)


	return true


func _vector(value: Variant, fallback: Vector3) -> Vector3:
	if value is Array and value.size() == 3 and (value[0] is float or value[0] is int) and (value[1] is float or value[1] is int) and (value[2] is float or value[2] is int):
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return fallback


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _exit_tree() -> void:
	_closing = true
	if is_instance_valid(_direct):
		_direct.stop()
	if is_instance_valid(_lan):
		_lan.stop_browsing()
		_lan.stop_advertising()
	NetworkGuard.release_discovery_lock()
	_dispose_socket()


func _outgoing_profile() -> Dictionary:
	if local_profile.is_empty():
		local_profile = Profile009.data().duplicate(true)
	var result: Dictionary = {}
	for key in ["profile_id", "nick", "skin", "wrap", "melee", "emote", "glider_color"]:
		result[key] = local_profile.get(key, "violet" if key == "glider_color" else "")
	# Display-only local progression; match XP remains authority-owned and starts at0.
	result.level = clampi(int(local_profile.get("level", Profile009.get_level())), 1, 100000)
	return result


func set_local_profile(value: Dictionary) -> void:
	local_profile = value.duplicate(true)
	if is_in_room():
		_send({"type": "profile", "profile": _outgoing_profile()})


func get_player_profiles() -> Array:
	return player_profiles.values().duplicate(true)


func get_squad_members() -> Array:
	var result: Array = []
	var own: Dictionary = player_profiles.get(peer_id, {})
	for profile in player_profiles.values():
		if int(profile.get("squad_id", -1)) == int(own.get("squad_id", peer_id)):
			result.append(profile.duplicate(true))
	return result


func send_chat(text: String) -> void:
	if is_in_room(): _send({"type": "chat", "text": text.left(180)})


func send_emote(id: String) -> void:
	if is_in_room(): _send({"type": "emote", "emote": id.left(40)})


func send_marker(at: Vector3) -> void:
	if is_in_room() and at.is_finite():
		_send({"type": "marker", "position": [at.x, at.y, at.z]})
	elif not is_in_room() and at.is_finite():
		var data := {"position": [at.x, at.y, at.z], "peer_id": 0, "squad_id": 0, "nick": Profile009.get_nick()}
		_receive_marker(data)


func cancel_marker() -> void:
	if is_in_room():
		_send({"type": "marker", "cancelled": true})
	else:
		_receive_marker({"peer_id": 0, "cancelled": true})


func invite_squad(target: int) -> void:
	if is_in_room(): _send({"type": "squad_invite", "target": target})


func respond_squad_invite(invitation: int, accept: bool) -> void:
	if is_in_room(): _send({"type": "squad_respond", "invitation": invitation, "accept": accept})


func request_respawn() -> void:
	if is_in_room(): _send({"type": "respawn"})


func request_revive(target: int) -> void:
	if is_in_room(): _send({"type": "revive", "target": target})


func add_friend(target: int) -> void:
	var profile: Dictionary = player_profiles.get(target, {})
	if not profile.is_empty():
		Profile009.add_friend(str(profile.get("profile_id", "")), str(profile.get("nick", "")))
		social_updated.emit({"profiles": get_player_profiles(), "invites": last_invites})


func get_friends() -> Array:
	var result: Array = Profile009.get_friends().duplicate(true)
	for friend in result:
		friend.online = false
		friend.peer_id = 0
		for profile in player_profiles.values():
			if str(profile.get("profile_id", "")) == str(friend.get("profile_id", "")):
				friend.online = true
				friend.peer_id = int(profile.id)
	return result


func _apply_social(data: Dictionary) -> void:
	var profiles: Variant = data.get("profiles", [])
	if not profiles is Array or profiles.size() > Rules.MAX_PLAYERS:
		return
	var next: Dictionary = {}
	for profile in profiles:
		if profile is Dictionary and int(profile.get("id", 0)) > 0:
			next[int(profile.id)] = profile.duplicate(true)
	player_profiles = next
	last_invites = data.get("invites", []).duplicate(true) if data.get("invites", []) is Array else []
	var own: Dictionary = player_profiles.get(peer_id, {})
	var confirmed_xp := int(own.get("xp", 0))
	if confirmed_xp > _awarded_room_xp:
		Profile009.add_xp(confirmed_xp - _awarded_room_xp)
		_awarded_room_xp = confirmed_xp
	social_updated.emit({"profiles": get_player_profiles(), "invites": last_invites})
	for profile in player_profiles.values(): cosmetics_updated.emit(profile)


func request_match_clock(control: Dictionary) -> bool:
	if not is_in_room() or peer_id != room_owner or game_mode not in ["explore", "zombies", "pvp"] or control.is_empty() or control.size() > 2:
		return false
	var clean: Dictionary = {}
	if control.has("hours"):
		if not (control.hours is float or control.hours is int) or not is_finite(float(control.hours)): return false
		clean.hours = fposmod(float(control.hours), 24.0)
	if control.has("cycle_enabled"):
		if not control.cycle_enabled is bool: return false
		clean.cycle_enabled = control.cycle_enabled
	if clean.is_empty(): return false
	_send({"type":"clock_control", "control":clean})
	return true


func notify_world_ready() -> void:
	if is_in_room() and _network_loading and not _world_ready_sent:
		_world_ready_sent = true
		_send({"type":"world_ready", "load_token":_match_load_token})


func is_loading_match() -> bool:
	return _network_loading


func start_match() -> void:
	if is_in_room(): _send({"type": "start_match"})


func get_battle_options() -> Dictionary:
	return _battle_options.duplicate(true)


func set_battle_options(options: Dictionary) -> void:
	if is_in_room(): return
	var difficulty := str(options.get("difficulty", "normal"))
	_battle_options = {"difficulty": difficulty if difficulty in ["easy", "normal", "hard"] else "normal", "bot_count": clampi(int(options.get("bot_count", 0)), 0, 25), "max_players": clampi(int(options.get("max_players", 32)), 2, 32)}


func send_battle_action(action: Dictionary) -> bool:
	if not is_in_room() or game_mode != "battle_royale" or action.size() > 6: return false
	_send({"type": "battle_action", "action": action.duplicate(true)})
	return true


func get_battle_state() -> Dictionary:
	return _battle_state.duplicate(true)


func get_match_result() -> Dictionary:
	return _match_result.duplicate(true)


func request_play_again() -> void:
	if is_in_room(): _send({"type": "play_again"})


func _receive_battle_state(data: Dictionary) -> void:
	if data.is_empty(): return
	# BR snapshots can move between reliable fragmentation and snapshot channels.
	# A late flight/death packet must never restore old life, HUD or target state.
	var current_match := str(_battle_state.get("match_id", ""))
	var incoming_match := str(data.get("match_id", ""))
	if not current_match.is_empty() and incoming_match != current_match: return
	if data.has("server_time"):
		var stamp := float(data.server_time)
		# 0.1.7: compara com o último estado COMPLETO; o movimento binário
		# (mais frequente) não pode fazer o estado lento confiável ser descartado.
		if not is_finite(stamp) or stamp < _battle_full_time: return
		_battle_full_time = stamp
	if str(_battle_state.get("phase", "")) == "finished" and str(data.get("phase", "")) != "finished": return
	var newer_motion := float(_battle_state.get("server_time", -INF)) > float(data.get("server_time", INF))
	var previous_motion: Dictionary = {}
	if newer_motion:
		for participant in _battle_state.get("participants", []):
			if participant is Dictionary: previous_motion[int(participant.get("id", 0))] = participant
	_battle_state = data.duplicate(true)
	if newer_motion:
		# Mantém a pose mais nova vinda do pacote binário.
		for participant in _battle_state.get("participants", []):
			var id := int(participant.get("id", 0))
			if previous_motion.has(id) and bool(previous_motion[id].get("alive", false)) == bool(participant.get("alive", false)):
				for key in ["position", "velocity", "yaw", "pitch", "motion"]:
					participant[key] = previous_motion[id].get(key, participant.get(key))
	for participant in data.get("participants", []):
		if participant is Dictionary and bool(participant.get("bot", false)):
			var id := int(participant.get("id", 0))
			if id <= 0: continue
			var skin := str(participant.get("skin", "mr_shadow"))
			if skin not in ["mr_shadow", "tuneco", "martin", "kuro", "maino"]: skin = "mr_shadow"
			player_profiles[id] = {"id": id, "nick": str(participant.get("nick", "Bot")), "skin": skin, "glider_color": preload("res://scripts/glider_palette_015.gd").canonical(str(participant.get("glider_color", "violet"))), "squad_id": int(participant.get("squad_id", id)), "bot": true}
	battle_state_received.emit(get_battle_state())


func _receive_match_result(data: Dictionary) -> void:
	var incoming_match := str(data.get("match_id", ""))
	if incoming_match.is_empty(): return
	var current_match := str(_battle_state.get("match_id", ""))
	if str(data.get("mode", game_mode)) == "battle_royale" and not current_match.is_empty() and incoming_match != current_match: return
	if str(_match_result.get("match_id", "")) == incoming_match:
		if bool(_match_result.get("global_finished", false)) and not bool(data.get("global_finished", false)): return
		if _match_result == data: return
	_match_result = data.duplicate(true)
	match_result_received.emit(get_match_result())


func get_world_state() -> Dictionary:
	return _world_state.duplicate(true)


func _receive_world_state(data: Dictionary) -> void:
	_world_state = data.duplicate(true)
	world_state_received.emit(get_world_state())


func set_pvp_options(options: Dictionary) -> void:
	if is_in_room():
		if game_mode == "pvp" and peer_id == room_owner and not match_running:
			_send({"type": "pvp_options", "options": PvpRules.clean_options(options)})
		return
	_pvp_options = PvpRules.clean_options(options)
	pvp_options_changed.emit(get_pvp_options())


func get_pvp_options() -> Dictionary:
	return _pvp_options.duplicate(true)


func assign_pvp_team(target: int, team_id: int) -> bool:
	if target <= 0 or team_id < 1 or team_id > int(_pvp_options.team_count): return false
	if is_in_room():
		if game_mode != "pvp" or peer_id != room_owner or match_running or not last_states.has(target): return false
		_send({"type": "pvp_assign", "target": target, "team_id": team_id})
	else:
		_pvp_options.assignments[target] = team_id
		pvp_options_changed.emit(get_pvp_options())
	return true


func _receive_pvp_options(options: Dictionary) -> void:
	_pvp_options = PvpRules.clean_options(options)
	if _connection_mode == "lan" and is_direct_host() and is_instance_valid(_lan): _lan.set("max_capacity", int(_pvp_options.max_players))
	pvp_options_changed.emit(get_pvp_options())


func _receive_pvp_state(data: Dictionary) -> void:
	_pvp_state = data.duplicate(true)
	pvp_state_received.emit(get_pvp_state())


func get_pvp_state() -> Dictionary:
	return _pvp_state.duplicate(true)


func _reset_chunks() -> void:
	_chunk_id = 0
	_chunk_total = 0
	_chunk_next = 0
	_chunk_since = 0.0
	_chunk_data = PackedByteArray()


func _receive_chunk(message: Dictionary) -> Dictionary:
	for key in ["id","part","total"]:
		var value: Variant = message.get(key)
		if not (value is int or value is float) or not is_finite(float(value)) or float(value) != floor(float(value)):
			_close_client("Fragmento de sincronização inválido."); return {}
	var identity := int(message.id)
	var part := int(message.part)
	var total := int(message.total)
	var encoded: Variant = message.get("payload")
	if identity <= 0 or total < 1 or total > 64 or part < 0 or part >= total or not encoded is String or encoded.length() > 60000:
		_close_client("Fragmento de sincronização inválido."); return {}
	if part == 0 and _chunk_id == 0:
		_chunk_id = identity; _chunk_total = total; _chunk_since = _now()
	if identity != _chunk_id or total != _chunk_total or part != _chunk_next:
		_close_client("Ordem de sincronização inválida."); return {}
	var raw := Marshalls.base64_to_raw(encoded)
	if raw.is_empty() or _chunk_data.size() + raw.size() > MAX_ASSEMBLED_BYTES:
		_close_client("Sincronização excedeu o limite de memória."); return {}
	_chunk_since = _now() # Idle timeout; progress on a slow mobile link remains valid.
	_chunk_data.append_array(raw)
	_chunk_next += 1
	if _chunk_next < total: return {}
	var parsed: Variant = JSON.parse_string(_chunk_data.get_string_from_utf8())
	_reset_chunks()
	if not parsed is Dictionary or str(parsed.get("type","")) == "message_chunk":
		_close_client("Conteúdo de sincronização inválido."); return {}
	return parsed


# --- 0.1.7 Rebirth: fluxo de pose, relógio do servidor e qualidade da conexão ---

func _next_move_sequence() -> int:
	_move_sequence = (_move_sequence + 1) & 0xFFFF
	return _move_sequence


func _apply_poses(bytes: PackedByteArray) -> void:
	var decoded := PoseCodec.decode(bytes)
	if decoded.is_empty():
		return
	var sequence := int(decoded.sequence)
	if not PoseCodec.is_newer(sequence, _last_pose_sequence):
		return
	_last_pose_sequence = sequence
	var server_time := float(decoded.server_time)
	var now := _now()
	# Mapeia o relógio do servidor para o local pelo pacote menos atrasado.
	# O deslocamento decai devagar para acompanhar deriva de relógio e mudanças
	# de rota; o jitter é a média do atraso extra em relação a esse mínimo.
	var sample := server_time - now
	if not _server_offset_known or absf(sample - _server_offset) > 2.0:
		_server_offset = sample
		_server_offset_known = true
		_pose_jitter = 0.0
	elif sample > _server_offset:
		_server_offset = sample
	else:
		_server_offset -= 0.0005
		_pose_jitter = lerpf(_pose_jitter, _server_offset - sample, 0.1)
	pose_stream_active = true
	var poses: Dictionary = decoded.poses
	for id in poses:
		var pose: Dictionary = poses[id]
		pose["server_time"] = server_time
		if last_states.has(id):
			var state: Dictionary = last_states[id]
			if int(state.get("generation", -1)) & 0xFFFF == int(pose.generation):
				state.position = pose.position
				state.yaw = pose.yaw
				state.pitch = pose.pitch
				state.motion = pose.motion
				state.aiming = pose.aiming
				state["pose_at"] = server_time
	poses_received.emit(poses)


## Relógio do servidor estimado neste aparelho (segundos).
func estimated_server_time() -> float:
	return _now() + _server_offset


## Atraso de interpolação adaptativo: intervalo de envio + 2x jitter.
func interpolation_delay() -> float:
	return clampf(0.1 + _pose_jitter * 2.0, 0.1, 0.35)


## Ping/perda para o indicador de conexão. ping_ms < 0 = desconhecido.
func get_connection_quality() -> Dictionary:
	var stats := {"ping_ms": -1, "loss": 0.0, "host": false, "jitter_ms": int(_pose_jitter * 1000.0)}
	if _connection_mode in ["direct", "lan"] and is_instance_valid(_direct) and _direct.has_method("get_connection_stats"):
		stats.merge(_direct.get_connection_stats(), true)
	elif _ws_rtt_ms >= 0:
		stats.ping_ms = _ws_rtt_ms
	var ping := int(stats.ping_ms)
	stats["label"] = "Anfitrião" if bool(stats.host) else ("—" if ping < 0 else str(ping) + " ms")
	stats["quality"] = 3 if bool(stats.host) or (ping >= 0 and ping < 80 and float(stats.loss) < 0.02) else (2 if ping >= 0 and ping < 160 and float(stats.loss) < 0.06 else (1 if ping >= 0 else 0))
	return stats


func _receive_battle_motion(bytes: PackedByteArray) -> void:
	if _battle_state.is_empty():
		return
	var decoded := PoseCodec.decode_battle(bytes)
	if decoded.is_empty() or int(decoded.token) != PoseCodec.match_token(str(_battle_state.get("match_id", ""))):
		return
	if not PoseCodec.is_newer(int(decoded.sequence), _last_battle_motion):
		return
	_last_battle_motion = int(decoded.sequence)
	var stamp := float(decoded.server_time)
	if stamp < float(_battle_state.get("server_time", -INF)) or str(_battle_state.get("phase", "")) == "finished":
		return
	# Relógios derivados avançam localmente entre estados completos.
	var advance := maxf(0.0, stamp - float(_battle_state.get("server_time", stamp)))
	if _battle_state.get("route") is Dictionary and _battle_state.route.has("countdown"):
		_battle_state.route.countdown = maxf(0.0, float(_battle_state.route.countdown) - advance)
	if _battle_state.get("result") is Dictionary and _battle_state.result.has("survival_seconds") and not bool(_battle_state.result.get("eliminated", false)) and not bool(_battle_state.result.get("global_finished", false)):
		_battle_state.result.survival_seconds = float(_battle_state.result.survival_seconds) + advance
	_battle_state.server_time = stamp
	var entries: Dictionary = decoded.entries
	for participant in _battle_state.get("participants", []):
		if not participant is Dictionary: continue
		var id := int(participant.get("id", 0))
		if not entries.has(id): continue
		var entry: Dictionary = entries[id]
		# Vida/eliminação definitivas continuam no estado confiável: o pacote
		# não confiável nunca "ressuscita" um participante eliminado.
		if bool(participant.get("eliminated", false)) or (not bool(participant.get("alive", true)) and bool(entry.alive)):
			continue
		for key in entry:
			if key != "alive": participant[key] = entry[key]
	if _battle_state.get("storm") is Dictionary:
		var storm: Dictionary = _battle_state.storm
		storm.current_radius = float(decoded.storm_radius)
		storm.radius = float(decoded.storm_radius)
		storm.remaining = float(decoded.storm_remaining)
		storm.server_time = stamp
	battle_state_received.emit(get_battle_state())
