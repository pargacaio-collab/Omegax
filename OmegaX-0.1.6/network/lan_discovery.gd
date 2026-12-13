class_name LANDiscovery
extends Node
## Descoberta UDP local. Consulta broadcast + resposta unicast; sem serviço externo.
## Não lê SSID nem conecta o aparelho a outra rede: usa as interfaces já conectadas.

signal servers_changed(servers: Array)
signal diagnostic(message: String)

const APP_MAGIC := "omega_x_lan"
const VERSION := "0.1.6-r2"
const DISCOVERY_PORT := 7001
const REFRESH_INTERVAL := 1.0
const SERVER_TTL := 4.5
const MAX_PACKET_BYTES := 1024
const MAX_SERVERS := 32
const UNICAST_PER_SECOND := 32.0
const SCAN_REST_INTERVAL := 8.0

var max_capacity := 32
var browsing := false
var advertising := false
var _browser: PacketPeerUDP
var _announcer: PacketPeerUDP
var _servers: Dictionary = {}
var _query_clock := 0.0
var _announce_clock := 0.0
var _scan_clock := 0.0
var _scan_targets: Array = []
var _scan_index := 0
var _scan_resume_at := -1.0
var _broadcasts: Array = []
var _server_id := ""
var _server_port := 7000
var _server_name := "Omega X local"
var _player_count := 1
var _response_times: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


func _exit_tree() -> void:
	stop_browsing()
	stop_advertising()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func local_addresses() -> Array:
	var result: Array = []
	# A API fornece endereços/IPs e nomes de interface, não o SSID ou a máscara.
	for item in IP.get_local_interfaces():
		for value in item.get("addresses", []):
			var address := str(value)
			if _usable_ipv4(address) and not result.has(address):
				result.append(address)
	if result.is_empty():
		for value in IP.get_local_addresses():
			var address := str(value)
			if _usable_ipv4(address) and not result.has(address):
				result.append(address)
	result.sort_custom(func(a: String, b: String): return _address_score(a) > _address_score(b))
	return result


static func _usable_ipv4(address: String) -> bool:
	return address.is_valid_ip_address() and ":" not in address and not address.begins_with("127.") \
			and not address.begins_with("169.254.") and address != "0.0.0.0"


static func _address_score(address: String) -> int:
	if address.begins_with("192.168."):
		return 3
	if address.begins_with("10."):
		return 2
	var parts: PackedStringArray = address.split(".")
	if parts.size() == 4 and int(parts[0]) == 172 and int(parts[1]) >= 16 and int(parts[1]) <= 31:
		return 2
	return 1


func _network_targets() -> void:
	_broadcasts = ["255.255.255.255"]
	_scan_targets.clear()
	_scan_index = 0
	_scan_resume_at = -1.0
	var networks: Array = []
	for value in local_addresses():
		var address := str(value)
		var pieces: PackedStringArray = address.split(".")
		var prefix: String = pieces[0] + "." + pieces[1] + "." + pieces[2] + "."
		if not _broadcasts.has(prefix + "255"):
			_broadcasts.append(prefix + "255")
		# Uma única rede privada preferida, com passagens espaçadas.
		# Complementa roteadores que filtram broadcast, sem varrer endereços públicos.
		if _address_score(address) > 1 and networks.is_empty():
			networks.append(prefix)
			for suffix in range(1, 255):
				var candidate := prefix + str(suffix)
				if candidate != address:
					_scan_targets.append(candidate)


func start_browsing() -> Error:
	if browsing:
		refresh()
		return OK
	_browser = PacketPeerUDP.new()
	# Porta efêmera: vários clientes no mesmo computador também podem procurar.
	var error: Error = _browser.bind(0, "0.0.0.0", 65536)
	if error != OK:
		_browser = null
		diagnostic.emit("Não foi possível procurar salas na rede local: %s." % error_string(error))
		return error
	_browser.set_broadcast_enabled(true)
	browsing = true
	_servers.clear()
	_network_targets()
	_query_clock = REFRESH_INTERVAL
	_scan_clock = 0.0
	set_process(true)
	servers_changed.emit([])
	if local_addresses().is_empty():
		diagnostic.emit("Não encontrei um IP IPv4 local. Confira o Wi-Fi e toque Atualizar.")
	else:
		diagnostic.emit("Procurando salas no Wi-Fi/rede local…")
	return OK


func stop_browsing() -> void:
	browsing = false
	if _browser != null:
		_browser.close()
		_browser = null
	_servers.clear()
	_scan_targets.clear()
	_scan_index = 0
	_scan_clock = 0.0
	_scan_resume_at = -1.0
	set_process(advertising)


func start_advertising(port: int, server_name: String, count: int = 1) -> Error:
	if port < 1 or port > 65535:
		return ERR_INVALID_PARAMETER
	stop_advertising()
	_announcer = PacketPeerUDP.new()
	var error: Error = _announcer.bind(DISCOVERY_PORT, "0.0.0.0", 65536)
	if error != OK:
		_announcer = null
		diagnostic.emit("A sala abriu, mas a descoberta local não conseguiu usar a porta 7001: %s." % error_string(error))
		return error
	_announcer.set_broadcast_enabled(true)
	_server_id = Crypto.new().generate_random_bytes(8).hex_encode()
	_server_port = port
	_server_name = server_name.strip_edges().left(40)
	if _server_name.is_empty():
		_server_name = "Omega X local"
	_player_count = clampi(count, 1, 32)
	_response_times.clear()
	_network_targets()
	advertising = true
	_announce_clock = REFRESH_INTERVAL
	set_process(true)
	return OK


func update_player_count(count: int) -> void:
	_player_count = clampi(count, 0, 32)


func stop_advertising() -> void:
	advertising = false
	if _announcer != null:
		_announcer.close()
		_announcer = null
	_response_times.clear()
	set_process(browsing)


func refresh() -> void:
	if not browsing:
		return
	_network_targets()
	_query_clock = REFRESH_INTERVAL
	_scan_clock = 0.0
	_expire_servers(_now())


func get_servers() -> Array:
	var result: Array = []
	for value in _servers.values():
		var server: Dictionary = value.duplicate()
		server.erase("seen")
		result.append(server)
	result.sort_custom(func(a: Dictionary, b: Dictionary): return str(a.name) < str(b.name))
	return result


func _query() -> Dictionary:
	return {"app": APP_MAGIC, "version": VERSION, "type": "query"}


func _announcement() -> Dictionary:
	return {"app": APP_MAGIC, "version": VERSION, "type": "room", "id": _server_id,
			"port": _server_port, "name": _server_name, "players": _player_count, "max": max_capacity}


func _send(socket: PacketPeerUDP, address: String, port: int, message: Dictionary) -> void:
	if socket != null and socket.set_dest_address(address, port) == OK:
		socket.put_packet(JSON.stringify(message).to_utf8_buffer())


func _decode(packet: PackedByteArray) -> Dictionary:
	if packet.size() > MAX_PACKET_BYTES or packet.is_empty():
		return {}
	var parser := JSON.new()
	if parser.parse(packet.get_string_from_utf8()) != OK or not parser.data is Dictionary:
		return {}
	var data: Dictionary = parser.data
	if data.size() > 10 or str(data.get("app", "")) != APP_MAGIC or str(data.get("version", "")) != VERSION:
		return {}
	return data


func _accept_room(data: Dictionary, source_ip: String, now: float) -> bool:
	if str(data.get("type", "")) != "room" or not _usable_ipv4(source_ip):
		return false
	if str(data.get("app", "")) != APP_MAGIC or str(data.get("version", "")) != VERSION:
		return false
	if not data.get("id") is String or not data.get("name", "Omega X local") is String:
		return false
	for field in ["port", "players", "max"]:
		var value: Variant = data.get(field)
		if not (value is int or value is float) or not is_finite(float(value)) or float(value) != floorf(float(value)):
			return false
	var id := str(data.get("id", ""))
	var port: int = int(data.get("port", 0))
	var count: int = int(data.get("players", -1))
	if id.length() != 16 or not id.is_valid_hex_number(false) or port < 1 or port > 65535 \
			or count < 1 or count > int(data.get("max", 0)) or int(data.get("max", 0)) not in [2, 32] or id == _server_id:
		return false
	var key := source_ip + ":" + str(port)
	if not _servers.has(key) and _servers.size() >= MAX_SERVERS:
		return false
	var room_name := str(data.get("name", "Omega X local")).replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges().left(40)
	var previous: Dictionary = _servers.get(key, {})
	var changed: bool = previous.is_empty() or previous.get("id") != id or previous.get("name") != room_name or int(previous.get("players", -1)) != count
	# O endereço anunciado nunca substitui o IP real de origem do datagrama.
	_servers[key] = {"id": id, "name": room_name, "ip": source_ip, "port": port,
			"players": count, "count": count, "max": int(data.get("max", 32)), "max_players": int(data.get("max", 32)), "version": VERSION, "seen": now}
	if changed:
		servers_changed.emit(get_servers())
	return true


func _expire_servers(now: float) -> void:
	var changed := false
	for key in _servers.keys():
		if now - float(_servers[key].seen) > SERVER_TTL:
			_servers.erase(key)
			changed = true
	if changed:
		servers_changed.emit(get_servers())


func _handle_query(data: Dictionary, source_ip: String, source_port: int, now: float) -> bool:
	if str(data.get("type", "")) != "query" or source_port < 1 or source_port > 65535 or not _usable_ipv4(source_ip):
		return false
	if str(data.get("app", "")) != APP_MAGIC or str(data.get("version", "")) != VERSION:
		return false
	var key := source_ip + ":" + str(source_port)
	if now - float(_response_times.get(key, -100.0)) < 0.4:
		return false
	if _response_times.size() >= 64 and not _response_times.has(key):
		return false
	_response_times[key] = now
	_send(_announcer, source_ip, source_port, _announcement())
	return true


func _advance_unicast_scan(delta: float, now: float) -> void:
	if not browsing or _scan_targets.is_empty():
		return
	if _scan_resume_at >= 0.0:
		if now < _scan_resume_at:
			return
		_scan_index = 0
		_scan_clock = 0.0
		_scan_resume_at = -1.0
	_scan_clock += maxf(delta, 0.0)
	var count: int = mini(8, floori(_scan_clock * UNICAST_PER_SECOND))
	for index in count:
		if _scan_index >= _scan_targets.size():
			break
		_send(_browser, str(_scan_targets[_scan_index]), DISCOVERY_PORT, _query())
		_scan_index += 1
		_scan_clock -= 1.0 / UNICAST_PER_SECOND
	if _scan_index >= _scan_targets.size():
		# Hosts abertos depois da primeira passagem também serão encontrados.
		# Durante a pausa, broadcasts de 1 Hz continuam, sem trabalho de varredura.
		_scan_clock = 0.0
		_scan_resume_at = now + SCAN_REST_INTERVAL


func _process(delta: float) -> void:
	var now: float = _now()
	if advertising:
		var budget := 24
		while _announcer != null and _announcer.get_available_packet_count() > 0 and budget > 0:
			budget -= 1
			var packet: PackedByteArray = _announcer.get_packet()
			_handle_query(_decode(packet), _announcer.get_packet_ip(), _announcer.get_packet_port(), now)
		_announce_clock += delta
		if _announce_clock >= REFRESH_INTERVAL:
			_announce_clock = 0.0
			for address in _broadcasts:
				_send(_announcer, str(address), DISCOVERY_PORT, _announcement())
		# Soltar entradas antigas mantém o limite de respostas útil após outros clientes saírem.
		for key in _response_times.keys():
			if now - float(_response_times[key]) > 5.0:
				_response_times.erase(key)
	if browsing:
		var budget := 32
		while _browser != null and _browser.get_available_packet_count() > 0 and budget > 0:
			budget -= 1
			var packet: PackedByteArray = _browser.get_packet()
			_accept_room(_decode(packet), _browser.get_packet_ip(), now)
		_query_clock += delta
		if _query_clock >= REFRESH_INTERVAL:
			_query_clock = 0.0
			for address in _broadcasts:
				_send(_browser, str(address), DISCOVERY_PORT, _query())
		_advance_unicast_scan(delta, now)
		_expire_servers(now)
	set_process(browsing or advertising)
