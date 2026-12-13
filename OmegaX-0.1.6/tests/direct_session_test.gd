extends SceneTree
## A fachada real recebe um transporte ENet simulado; nenhum socket é aberto.

class FakeDirectBackend:
	extends Node
	signal message_received(message: Dictionary)
	signal transport_failed(reason: String)
	var active := false
	var host_mode := false
	var host_error: Error = OK
	var join_error: Error = OK
	var host_calls: Array = []
	var join_calls: Array = []
	var actions: Array = []
	var stop_count := 0
	var world_calls: Array = []
	var release_count := 0

	func host_game(port: int = 7000) -> Error:
		host_calls.append(port)
		active = host_error == OK
		host_mode = active
		return host_error

	func join_game(address: String, port: int = 7000) -> Error:
		join_calls.append([address, port])
		active = join_error == OK
		host_mode = false
		return join_error

	func stop() -> void:
		active = false
		host_mode = false
		stop_count += 1

	func send_action(message: Dictionary) -> void:
		actions.append(message.duplicate(true))

	func configure_world(terrain: Node3D, forest: Node3D) -> void:
		world_calls.append([terrain, forest])

	func release_world() -> void:
		release_count += 1


var session: Node
var backend: FakeDirectBackend
var original_backend: Node
var original_url: String
var checks := 0
var failures := 0
var notices: Array = []
var shots: Array = []
var reloads: Array = []


func _initialize() -> void:
	call_deferred("run")


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func actor(id: int, generation: int = 0, health: int = 100) -> Dictionary:
	return {"id": id, "position": [1.25, 0.05, -3.5], "yaw": 0.5,
		"pitch": 0.2, "aiming": true, "motion": 1, "health": health,
		"alive": health > 0, "generation": generation, "weapon_id": "rifle",
		"respawn_remaining": 0.0}


func weapon(id: String = "rifle", generation: int = 0, revision: int = 0, sequence: int = -1, ammo: int = 30) -> Dictionary:
	return {"weapon_id": id, "generation": generation, "equip_revision": revision,
		"sequence": sequence, "ammo": ammo, "reloading": false, "remaining": 0.0,
		"magazines": WeaponCatalog.default_magazines()}


func enter(id: int) -> void:
	backend.message_received.emit({"type": "joined", "peer_id": id, "room_code": "PUBLIC",
		"count": 2, "states": [actor(id), actor(21 if id != 21 else 22)], "weapon": weapon()})


func run() -> void:
	session = root.get_node("Session")
	session.leave_room()
	original_backend = session._direct
	original_url = session.service_url
	backend = FakeDirectBackend.new()
	backend.name = "FakeDirectNetwork"
	session.add_child(backend)
	session._direct = backend
	backend.message_received.connect(session._on_direct_message)
	backend.transport_failed.connect(session._on_direct_failure)
	session.room_left.connect(_on_left)
	session.shot_received.connect(_on_shot)
	session.reload_acknowledged.connect(_on_reload)
	_test_validation()
	_test_host_and_world()
	_test_client_and_packets()
	_test_incoming_and_generations()
	_test_cancel_failure_and_isolation()
	session.leave_room()
	session.room_left.disconnect(_on_left)
	session.shot_received.disconnect(_on_shot)
	session.reload_acknowledged.disconnect(_on_reload)
	session._direct = original_backend
	session.service_url = original_url
	backend.queue_free()
	await process_frame
	print("Fachada IP/VPN: ", checks - failures, "/", checks, " verificações aprovadas (sem sockets).")
	quit(1 if failures > 0 else 0)


func _on_left(reason: String) -> void:
	notices.append(reason)


func _on_shot(event: Dictionary) -> void:
	shots.append(event)


func _on_reload(id: int, ammo: int, reloading: bool, remaining: float) -> void:
	reloads.append([id, ammo, reloading, remaining])


func _test_validation() -> void:
	var host_count: int = backend.host_calls.size()
	var join_count: int = backend.join_calls.size()
	for port in [-1, 0, 65536]:
		check(session.host_direct(port) == ERR_INVALID_PARAMETER, "Hospedagem rejeita porta fora do intervalo.")
		check(session.connect_direct("100.82.4.10", port) == ERR_INVALID_PARAMETER, "Entrada rejeita porta fora do intervalo.")
	for address in ["", "vpn.example", "https://100.82.4.10", "999.1.1.1", "100.82.4.10:7000", "1.2.3"]:
		check(session.connect_direct(address, 7000) == ERR_INVALID_PARAMETER, "Endereço IP inválido é recusado antes de acessar transporte: " + address)
	check(backend.host_calls.size() == host_count and backend.join_calls.size() == join_count,
			"Entradas inválidas nunca abrem o transporte.")
	check(session.get_connection_mode() == "online" and not session.is_in_room(), "Validação inválida mantém o estado anterior limpo.")
	for port in [1, 65535]:
		check(session.host_direct(port) == OK and session.host_port == port, "Limites válidos de porta chegam ao backend.")
		session.leave_room()
	check(session.connect_direct(" 100.82.4.10 ", 7000) == OK and backend.join_calls.back() == ["100.82.4.10", 7000],
			"IPv4 de VPN é normalizado e encaminhado sem URL.")
	session.leave_room()
	check(session.connect_direct("fd7a:115c:a1e0::2", 7010) == OK and backend.join_calls.back() == ["fd7a:115c:a1e0::2", 7010],
			"IPv6 de VPN também é aceito.")
	session.leave_room()


func _test_host_and_world() -> void:
	check(session.host_direct(7331) == OK and backend.host_calls.back() == 7331, "Host usa a porta escolhida.")
	check(session.get_connection_mode() == "direct" and session.is_direct_host(), "Fachada identifica o aparelho hospedeiro.")
	check(not session.is_in_room(), "Abrir host não inventa entrada antes da confirmação do backend.")
	enter(1)
	check(session.is_in_room() and session.peer_id == 1 and session.player_count == 2,
			"Confirmação do host aceita ID ENet1 e usa o mesmo protocolo de sala.")
	check(session.last_states.has(1) and session.local_ammo == 30 and session._socket == null,
			"Host mantém estado de jogo sem conexão WebSocket paralela.")
	var terrain := Node3D.new()
	var forest := Node3D.new()
	root.add_child(terrain)
	root.add_child(forest)
	session.configure_direct_world(terrain, forest)
	check(backend.world_calls.back() == [terrain, forest], "Terreno e troncos são entregues ao backend direto.")
	session.release_direct_world()
	check(backend.release_count == 1, "Sair do mapa libera referências do mundo no host.")
	_test_packets(1)
	session.leave_room()
	var world_count: int = backend.world_calls.size()
	session.configure_direct_world(terrain, forest)
	check(backend.world_calls.size() == world_count, "Mundo não é configurado em transporte direto inativo.")
	terrain.queue_free()
	forest.queue_free()


func _test_client_and_packets() -> void:
	check(session.connect_direct("10.147.17.42", 7444) == OK and backend.join_calls.back() == ["10.147.17.42", 7444],
			"Cliente liga ao IP e à porta escolhidos.")
	check(session.get_connection_mode() == "direct" and not session.is_direct_host(), "Cliente direto não assume autoridade do host.")
	enter(17)
	check(session.peer_id == 17 and session.is_in_room(), "Confirmação direta conserva ID real do cliente.")
	_test_packets(17)


func _test_packets(expected_id: int) -> void:
	backend.actions.clear()
	session.send_movement(Vector3(1.234, 2.345, -3.456), 0.54321, 2, 0, 0.12345, true)
	var move: Dictionary = backend.actions.back()
	check(move.type == "move" and move.p == [1.23, 2.35, -3.46] and is_equal_approx(float(move.yaw), 0.543),
			"Movimento é quantizado e roteado ao ENet.")
	check(move.motion == 2 and move.generation == 0 and move.aiming and is_equal_approx(float(move.pitch), 0.123),
			"Rotação de mira, animação e geração acompanham o movimento direto.")
	var revision: int = session.send_equip("sniper")
	check(revision == 1 and backend.actions.back() == {"type": "equip", "weapon_id": "sniper", "revision": 1},
			"Troca direta usa revisão de equipamento do mesmo contrato online.")
	var count: int = backend.actions.size()
	check(session.send_equip("invalid") == -1 and backend.actions.size() == count, "Arma desconhecida não é enviada ao host.")
	session.send_shot(Vector3.FORWARD, 11)
	check(backend.actions.back().type == "shot" and backend.actions.back().sequence == 11 and backend.actions.back().generation == 0,
			"Tiro direto envia sequência e geração.")
	session.send_melee(Vector3.FORWARD, 12)
	check(backend.actions.back().type == "melee" and backend.actions.back().direction == [0.0, 0.0, -1.0],
			"Melee é roteado ao mesmo host autoritativo.")
	var request: int = session.send_reload()
	check(request == 1 and backend.actions.back() == {"type": "reload", "request_id": 1, "generation": 0},
			"Recarga direta identifica pedido e vida do personagem.")
	count = backend.actions.size()
	session.send_shot(Vector3.ZERO, 13)
	session.send_movement(Vector3.INF, 0.0, 0, 0)
	check(backend.actions.size() == count, "Dados não finitos/direção zero não chegam ao transporte.")
	check(session.peer_id == expected_id and session._socket == null and session.service_url == original_url,
			"Ações diretas preservam identidade e endereço Render, sem socket WSS.")


func _test_incoming_and_generations() -> void:
	backend.message_received.emit({"type": "weapon", "weapon": weapon("sniper", 0, 5, 12, 3)})
	check(session.local_weapon_id == "sniper" and session.local_equip_revision == 5 and session.local_ammo == 3,
			"Estado autoritativo de arma direta atualiza o carregador local.")
	check(session.send_equip("rifle") == 6, "Próximo pedido usa nonce maior que o estado recebido do host.")
	backend.message_received.emit({"type": "snapshot", "states": [actor(17, 1), actor(21, 0)],
			"weapon": weapon("rifle", 1, 6, 12, 30)})
	check(session.local_generation == 1 and session.local_weapon_generation == 1 and session.local_ammo == 30,
			"Respawn e carregador direto avançam a geração juntos.")
	backend.message_received.emit({"type": "weapon", "weapon": weapon("sniper", 0, 99, 999, 0)})
	check(session.local_weapon_id == "rifle" and session.local_ammo == 30, "ACK da vida anterior é rejeitado também no modo direto.")
	reloads.clear()
	backend.message_received.emit({"type": "reload_ack", "request_id": 8, "weapon": weapon("rifle", 1, 6, 12, 30)})
	check(reloads == [[8, 30, false, 0.0]], "Confirmação direta de recarga chega à HUD pelo contrato existente.")
	shots.clear()
	backend.message_received.emit({"type": "shot", "event": {"shooter": 21, "weapon_id": "rifle", "damage": 25,
			"origin": [0.0, 1.35, 0.0], "end": [0.0, 1.35, -10.0], "normal": [0.0, 0.0, 1.0]}})
	check(shots.size() == 1 and shots[0].origin == Vector3(0, 1.35, 0) and shots[0].end == Vector3(0, 1.35, -10),
			"Tiro remoto direto converte vetores para os efeitos existentes.")


func _test_cancel_failure_and_isolation() -> void:
	notices.clear()
	var stops: int = backend.stop_count
	session.leave_room("Saída de teste")
	check(not session.is_in_room() and not backend.active and backend.stop_count > stops,
			"Saída encerra o transporte do host/cliente e limpa a sala.")
	check(session.get_connection_mode() == "online" and session.local_equip_revision == 0 and session.last_states.is_empty(),
			"Sair restaura modo online e descarta avatares/revisões antigos.")
	check(notices == ["Saída de teste"] and session.service_url == original_url, "Saída emite um aviso e preserva o Render configurado.")
	backend.message_received.emit({"type": "joined", "peer_id": 999, "room_code": "STALE1", "states": [actor(999)]})
	check(not session.is_in_room() and session.peer_id == 0, "Mensagem direta atrasada não recria a sala após cancelar.")
	backend.transport_failed.emit("Falha atrasada")
	check(notices == ["Saída de teste"], "Falha antiga de ENet não interrompe o modo online restaurado.")
	backend.host_error = ERR_CANT_CREATE
	check(session.host_direct(7000) == ERR_CANT_CREATE and not backend.active and session.get_connection_mode() == "online",
			"Porta ocupada/sem permissão desfaz o host incompleto.")
	backend.host_error = OK
	backend.join_error = ERR_CANT_CONNECT
	check(session.connect_direct("100.82.4.10") == ERR_CANT_CONNECT and session.get_connection_mode() == "online",
			"Erro ao iniciar cliente direto limpa o modo incompleto.")
	backend.join_error = OK
	session.connect_direct("100.82.4.10")
	enter(17)
	notices.clear()
	backend.transport_failed.emit("O hospedeiro encerrou a sala.")
	check(not session.is_in_room() and not backend.active and session.peer_id == 0 and notices == ["O hospedeiro encerrou a sala."],
			"Desconexão do host encerra o cliente e preserva o motivo recebido.")
	check(session.service_url == original_url and session.get_connection_mode() == "online", "Falha direta mantém o serviço público disponível para outra tentativa.")
