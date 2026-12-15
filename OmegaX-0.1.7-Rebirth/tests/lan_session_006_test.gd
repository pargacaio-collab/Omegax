extends SceneTree
## Exercises the real Session facade with fake transports; no UDP/HTTP sockets.

class FakeDirect:
	extends Node
	signal message_received(message: Dictionary)
	signal transport_failed(reason: String)
	var active := false
	var host_mode := false
	var default_host_error: Error = OK
	var join_error: Error = OK
	var port_errors: Dictionary = {}
	var host_calls: Array = []
	var join_calls: Array = []
	var actions: Array = []
	var stop_calls := 0

	func host_game(port: int) -> Error:
		host_calls.append(port)
		var error: Error = port_errors.get(port, default_host_error)
		active = error == OK
		host_mode = active
		return error

	func join_game(address: String, port: int) -> Error:
		join_calls.append([address, port])
		active = join_error == OK
		host_mode = false
		return join_error

	func stop() -> void:
		active = false
		host_mode = false
		stop_calls += 1

	func send_action(message: Dictionary) -> void:
		actions.append(message.duplicate(true))


class FakeDiscovery:
	extends Node
	signal servers_changed(servers: Array)
	signal diagnostic(message: String)
	var browsing := false
	var advertising := false
	var browse_error: Error = OK
	var advertise_error: Error = OK
	var starts := 0
	var stop_browse_calls := 0
	var stop_advert_calls := 0
	var refresh_calls := 0
	var adverts: Array = []
	var counts: Array = []
	var servers: Array = [{"address": "192.168.1.20", "port": 7002, "name": "Sala Wi-Fi", "players": 2}]
	var addresses: Array = ["192.168.1.10", "10.0.0.4"]

	func start_browsing() -> Error:
		starts += 1
		browsing = browse_error == OK
		return browse_error

	func stop_browsing() -> void:
		browsing = false
		stop_browse_calls += 1

	func start_advertising(port: int, server_name: String, count: int = 1) -> Error:
		adverts.append([port, server_name, count])
		advertising = advertise_error == OK
		return advertise_error

	func stop_advertising() -> void:
		advertising = false
		stop_advert_calls += 1

	func refresh() -> void:
		refresh_calls += 1

	func get_servers() -> Array:
		return servers.duplicate(true)

	func local_addresses() -> Array:
		return addresses.duplicate()

	func update_player_count(count: int) -> void:
		counts.append(count)


class CapturedSession:
	extends "res://network/session.gd"
	var packets: Array = []
	var opens := 0

	func _ready() -> void:
		set_process(false)

	func _open_connection() -> Error:
		opens += 1
		return OK

	func _send(message: Dictionary) -> void:
		packets.append(message.duplicate(true))


var session: Node
var direct: FakeDirect
var discovery: FakeDiscovery
var original_direct: Node
var original_lan: Node
var original_url: String
var checks := 0
var failures := 0
var server_lists: Array = []
var diagnostics: Array = []
var notices: Array = []


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func states(ids: Array, motion: int = 0) -> Array:
	var data: Array = []
	for id in ids:
		data.append({"id": id, "position": [0.0, 0.05, float(id)], "yaw": 0.0,
				"pitch": 0.0, "motion": motion, "generation": 0, "health": 100,
				"alive": true, "weapon_id": "rifle", "aiming": false})
	return data


func joined(peer: int, members: Array) -> void:
	direct.message_received.emit({"type": "joined", "room_code": "PUBLIC", "peer_id": peer,
			"count": members.size(), "states": states(members)})


func run() -> void:
	session = root.get_node("Session")
	session.leave_room()
	original_direct = session._direct
	original_lan = session._lan
	original_url = session.service_url
	direct = FakeDirect.new()
	discovery = FakeDiscovery.new()
	session.add_child(direct)
	session.add_child(discovery)
	session._direct = direct
	session._lan = discovery
	direct.message_received.connect(session._on_direct_message)
	direct.transport_failed.connect(session._on_direct_failure)
	discovery.servers_changed.connect(session._on_lan_servers)
	discovery.diagnostic.connect(session._on_lan_diagnostic)
	session.lan_servers_changed.connect(_on_servers)
	session.lan_diagnostic.connect(_on_diagnostic)
	session.room_left.connect(_on_left)
	_test_browser()
	_test_host_and_fallback()
	_test_failed_hosts()
	_test_join_and_packets()
	_test_cancel_and_isolation()
	_test_legacy_wire_and_online_switch()
	session.leave_room()
	session.lan_servers_changed.disconnect(_on_servers)
	session.lan_diagnostic.disconnect(_on_diagnostic)
	session.room_left.disconnect(_on_left)
	session._direct = original_direct
	session._lan = original_lan
	session.service_url = original_url
	direct.queue_free()
	discovery.queue_free()
	await process_frame
	print("Fachada LAN 0.0.6: ", checks - failures, "/", checks, " verificações aprovadas (sem sockets).")
	quit(1 if failures > 0 else 0)


func _on_servers(list: Array) -> void:
	server_lists.append(list)


func _on_diagnostic(message: String) -> void:
	diagnostics.append(message)


func _on_left(reason: String) -> void:
	notices.append(reason)


func _test_browser() -> void:
	check(session.start_lan_browser() == OK and discovery.browsing, "Abrir o navegador inicia descoberta sem abrir uma partida.")
	check(not session.is_in_room() and not direct.active, "Buscar servidores não inventa conexão ou anfitrião.")
	check(session.get_lan_addresses() == discovery.addresses, "IPs locais são retornados para o painel da rede local.")
	check(session.get_lan_servers() == discovery.servers, "Servidores disponíveis chegam à interface pela fachada.")
	var refreshes: int = discovery.refresh_calls
	session.refresh_lan_servers()
	check(discovery.refresh_calls == refreshes + 1, "Atualizar solicita uma nova busca ao backend da descoberta.")
	discovery.servers_changed.emit(discovery.servers)
	discovery.diagnostic.emit("Wi-Fi detectado: 192.168.1.10")
	check(server_lists.size() == 1 and server_lists[0] == discovery.servers, "Mudanças na lista são repassadas à interface.")
	check(diagnostics == ["Wi-Fi detectado: 192.168.1.10"], "O diagnóstico de rede chega sem ser confundido com uma sala conectada.")
	session.stop_lan_browser()
	check(not discovery.browsing and not session.is_in_room(), "Sair da busca encerra escuta sem criar ou sair de partida inexistente.")
	discovery.browse_error = ERR_CANT_CREATE
	check(session.start_lan_browser() == ERR_CANT_CREATE and not discovery.browsing,
			"Falha da escuta é devolvida à interface em vez de exibir busca ativa.")
	discovery.browse_error = OK


func _test_host_and_fallback() -> void:
	direct.host_calls.clear()
	discovery.adverts.clear()
	direct.port_errors[7000] = ERR_ALREADY_IN_USE
	check(session.host_lan("  Sala dos amigos  ") == OK, "Porta inicial ocupada não impede procurar outra porta para hospedar.")
	check(direct.host_calls.size() >= 2 and direct.host_calls[0] == 7000 and direct.host_calls[1] == 7002,
			"A alternativa usa7002 e não toma a porta7001 reservada à descoberta.")
	check(not direct.host_calls.has(7001), "A porta da descoberta nunca recebe o servidor de jogo.")
	check(session.host_port == 7002 and session.get_connection_mode() == "lan" and session.is_direct_host(),
			"A fachada registra a porta que realmente abriu e identifica o host LAN.")
	check(discovery.adverts == [[7002, "Sala dos amigos", 1]] and discovery.advertising,
			"O anúncio usa nome normalizado, porta aberta e uma vaga ocupada pelo anfitrião.")
	check(not session.is_in_room() and session.peer_id == 0, "Anunciar o host ainda aguarda a confirmação de entrada do transporte.")
	joined(1, [1])
	check(session.is_in_room() and session.peer_id == 1 and session.player_count == 1,
			"O anfitrião ENet1 pode entrar pelo contrato comum da Session.")
	check(discovery.counts.back() == 1, "O anúncio inclui a própria presença do anfitrião.")
	direct.message_received.emit({"type": "snapshot", "states": states([1, 11, 12])})
	check(session.player_count == 3 and discovery.counts.back() == 3,
			"Entradas recebidas por snapshot atualizam a lotação anunciada.")
	var stops: int = direct.stop_calls
	var advert_stops: int = discovery.stop_advert_calls
	session.start_lan_browser()
	session.stop_lan_browser()
	check(not discovery.browsing and discovery.advertising and direct.active,
			"O lobby pode encerrar só a busca enquanto o anfitrião continua anunciando a partida.")
	check(direct.stop_calls == stops and discovery.stop_advert_calls == advert_stops,
			"Fechar navegador não encerra o host nem o anúncio.")
	session.leave_room()
	direct.port_errors.clear()
	check(not discovery.advertising and not direct.active and not session.is_in_room(),
			"Sair da sala remove o anúncio e encerra o transporte.")
	check(session.host_lan("    ") == OK and discovery.adverts.back()[1] == "Sala local",
			"Nome vazio recebe um nome legível sem impedir hospedagem automática.")
	session.leave_room()
	check(session.host_lan("A".repeat(70)) == OK and str(discovery.adverts.back()[1]).length() == 40,
			"Nome anunciado tem tamanho limitado para não inflar pacotes da descoberta.")
	session.leave_room()


func _test_failed_hosts() -> void:
	direct.default_host_error = ERR_CANT_CREATE
	direct.host_calls.clear()
	var adverts: int = discovery.adverts.size()
	check(session.host_lan("Sala impossível") == ERR_CANT_CREATE, "Falha em todas as portas é relatada como falha de hospedagem.")
	check(direct.host_calls.size() > 1 and not direct.host_calls.has(7001), "A tentativa percorre alternativas sem usar a porta de descoberta.")
	check(discovery.adverts.size() == adverts and not discovery.advertising,
			"Nenhum anúncio é publicado quando nenhum servidor foi aberto.")
	check(not direct.active and session.get_connection_mode() == "online" and not session.is_in_room(),
			"Falha de bind não deixa um host ou uma sala fantasma.")
	direct.default_host_error = OK
	discovery.advertise_error = ERR_CANT_CREATE
	notices.clear()
	check(session.host_lan("Sem broadcast") == ERR_CANT_CREATE, "Falha ao anunciar encerra a criação da sala local.")
	check(not direct.active and not discovery.advertising and session.get_connection_mode() == "online",
			"Um servidor não descobrível é desmontado após falha da descoberta.")
	joined(1, [1])
	check(not session.is_in_room() and session.peer_id == 0, "Resposta de entrada atrasada após falha não cria uma partida fantasma.")
	check(notices.size() == 1, "A falha do anúncio produz um aviso final único.")
	discovery.advertise_error = OK


func _test_join_and_packets() -> void:
	var joins: int = direct.join_calls.size()
	for endpoint in [["", 7000], ["example.invalid", 7000], ["192.168.1.2:7000", 7000], ["192.168.1.2", 0], ["192.168.1.2", 65536]]:
		check(session.connect_lan(str(endpoint[0]), int(endpoint[1])) == ERR_INVALID_PARAMETER,
				"Entrada inválida é rejeitada antes de conectar ao servidor descoberto.")
	check(direct.join_calls.size() == joins, "Dados inválidos do endpoint não abrem transporte.")
	var adverts: int = discovery.adverts.size()
	var counts: int = discovery.counts.size()
	check(session.connect_lan(" 192.168.1.20 ", 7002) == OK and direct.join_calls.back() == ["192.168.1.20", 7002],
			"Tocar num servidor usa seu IP e porta descobertos pelo backend ENet.")
	check(session.get_connection_mode() == "lan" and not session.is_direct_host(), "Cliente LAN não assume autoridade de anfitrião.")
	joined(31, [1, 31])
	check(session.peer_id == 31 and session.player_count == 2, "Confirmação de entrada conserva o ID real do convidado.")
	check(discovery.adverts.size() == adverts and discovery.counts.size() == counts,
			"Cliente não publica anúncio nem altera a contagem do host.")
	direct.actions.clear()
	session.send_movement(Vector3(1.234, .05, 2.345), .4567, 6, 0, .23456, false)
	var message: Dictionary = direct.actions.back()
	check(message.type == "move" and message.motion == 6 and message.locomotion == 6,
			"Movimento LAN mantém o estado nativo agachado, sem remapeamento legado WSS.")
	check(message.p == [1.23, .05, 2.35] and is_equal_approx(float(message.pitch), .235),
			"Posição e inclinação LAN usam o mesmo contrato de quantização.")
	session.send_shot(Vector3.FORWARD, 8)
	session.send_melee(Vector3.FORWARD, 9)
	check(direct.actions[-2].type == "shot" and direct.actions[-1].type == "melee", "Ações do convidado seguem para o anfitrião da sala LAN.")
	session.leave_room()


func _test_cancel_and_isolation() -> void:
	check(session.host_lan("Amigos") == OK, "É possível iniciar nova sala depois de sair da anterior.")
	joined(1, [1])
	session.start_lan_browser()
	notices.clear()
	session.leave_room("Encerrada")
	check(not session.is_in_room() and not direct.active and not discovery.advertising and not discovery.browsing,
			"Cancelar/voltar encerra jogo, anúncios e busca de salas.")
	check(notices == ["Encerrada"] and session.service_url == original_url,
			"Sair da LAN preserva a URL pública e informa o motivo uma vez.")
	joined(1, [1, 55])
	direct.transport_failed.emit("Aviso antigo")
	check(not session.is_in_room() and notices == ["Encerrada"], "Callbacks antigos não reabrem sala ou interrompem o modo público.")
	direct.join_error = ERR_CANT_CONNECT
	check(session.connect_lan("192.168.1.20", 7002) == ERR_CANT_CONNECT and not direct.active,
			"Falha imediata de conexão LAN deixa o transporte fechado.")
	check(session.get_connection_mode() == "online" and session.service_url == original_url,
			"Após erro local o serviço público permanece configurado.")
	direct.join_error = OK


func _test_legacy_wire_and_online_switch() -> void:
	var capture := CapturedSession.new()
	root.add_child(capture)
	capture.service_url = original_url
	var local_direct := FakeDirect.new()
	var local_discovery := FakeDiscovery.new()
	capture.add_child(local_direct)
	capture.add_child(local_discovery)
	capture._direct = local_direct
	capture._lan = local_discovery
	check(capture.host_lan("Troca de modo") == OK, "Cenário de troca inicia uma hospedagem LAN real da fachada.")
	capture.room_code = "PUBLIC"
	capture.peer_id = 1
	capture.send_movement(Vector3.ZERO, 0.0, 6, 0)
	check(capture.packets.back().motion == 6, "LAN transmite a postura completa ao transporte direto.")
	check(capture.connect_public() == OK and capture.opens == 1, "Mudar para o serviço público abre uma tentativa WSS sem requerer socket no teste.")
	check(not local_direct.active and not local_discovery.advertising and not local_discovery.browsing,
			"Trocar para Online encerra todo o estado LAN anterior.")
	check(capture.get_connection_mode() == "online" and capture.service_url == original_url,
			"Troca de modalidade conserva o endereço do Render.")
	capture.room_code = "PUBLIC"
	capture.peer_id = 8
	for pair in [[4, 2], [5, 1], [6, 0]]:
		capture.send_movement(Vector3.ZERO, 0.0, int(pair[0]), 0)
		check(capture.packets.back().motion == pair[1] and capture.packets.back().locomotion == pair[0],
				"WSS legado conserva compatibilidade e envia a postura nova no campo opcional.")
	capture.leave_room()
	capture.queue_free()
