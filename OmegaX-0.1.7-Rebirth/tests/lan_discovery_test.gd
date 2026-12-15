extends SceneTree
## Codec/TTL/limites reais; o teste não abre sockets neste ambiente.
const Discovery = preload("res://network/lan_discovery.gd")
class SimulatedScanner:
	extends "res://network/lan_discovery.gd"
	var sent: Array = []
	func _send(_socket: PacketPeerUDP, address: String, port: int, message: Dictionary) -> void:
		sent.append({"ip": address, "port": port, "message": message.duplicate()})

var checks := 0
var failures := 0
var updates: Array = []

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func room(id: String = "abcdef0123456789", name: String = "Amigos", count: int = 2) -> Dictionary:
	return {"app": Discovery.APP_MAGIC, "version": Discovery.VERSION, "type": "room", "id": id,
		"name": name, "port": 7000, "players": count, "max": 32, "ip": "8.8.8.8"}

func run() -> void:
	var service := Discovery.new()
	root.add_child(service)
	service.servers_changed.connect(func(servers: Array): updates.append(servers))
	check(not service.browsing and not service.advertising and service._browser == null and service._announcer == null,
			"Criar descoberta não abre rede nem finge uma conexão.")
	var data: Dictionary = room()
	check(service._decode(JSON.stringify(data).to_utf8_buffer()).id == data.id, "Datagrama válido preserva a identidade da sala.")
	for raw in [PackedByteArray(), "<html>503</html>".to_utf8_buffer(), "[]".to_utf8_buffer(), "bad".to_utf8_buffer(), "x".repeat(1025).to_utf8_buffer()]:
		check(service._decode(raw).is_empty(), "Resposta malformada ou grande demais é descartada sem erro no parser.")
	var wrong: Dictionary = data.duplicate()
	wrong.app = "another_game"
	check(service._decode(JSON.stringify(wrong).to_utf8_buffer()).is_empty(), "Outro aplicativo não ocupa a lista de salas.")
	wrong = data.duplicate()
	wrong.version = "0.0.5"
	check(service._decode(JSON.stringify(wrong).to_utf8_buffer()).is_empty(), "Versão incompatível não aparece como sala disponível.")
	check(service._accept_room(data, "192.168.1.9", 10.0), "Anúncio do host é aceito.")
	var rows: Array = service.get_servers()
	check(rows.size() == 1 and rows[0].ip == "192.168.1.9", "IP vem do remetente UDP e ignora o campo falsificado do anúncio.")
	check(rows[0].count == 2 and rows[0].max_players == 32 and rows[0].version == Discovery.VERSION, "Lista fornece contagem, limite e versão ao lobby.")
	check(not rows[0].has("seen"), "A lista pública não expõe estado interno do relógio.")
	check(updates.size() == 1, "O primeiro host atualiza a interface uma vez.")
	service._accept_room(data, "192.168.1.9", 13.0)
	check(updates.size() == 1, "Heartbeat sem mudanças não redesenha os botões repetidamente.")
	service._expire_servers(16.0)
	check(service.get_servers().size() == 1, "Resposta recente renova a validade da sala.")
	service._expire_servers(17.6)
	check(service.get_servers().is_empty() and updates.size() == 2, "Host que saiu desaparece depois do TTL.")
	service._accept_room(room(), "192.168.1.9", 20.0)
	service._accept_room(room("0123456789abcdef", "Amigos", 3), "192.168.1.9", 21.0)
	check(service.get_servers().size() == 1 and service.get_servers()[0].count == 3,
			"Reiniciar a sala no mesmo IP/porta substitui a identidade e contagem.")
	var copy: Array = service.get_servers()
	copy[0].name = "alterado"
	check(service.get_servers()[0].name == "Amigos", "Consumidor não altera o registro interno da descoberta.")
	for source in ["127.0.0.1", "169.254.1.9", "0.0.0.0", "invalid", "fd7a::1"]:
		check(not service._accept_room(data, source, 22.0), "Endereço inadequado é recusado: " + source)
	for pair in [["port", 0], ["port", 65536], ["players", 0], ["players", 33], ["max", 8], ["id", "bad"]]:
		wrong = data.duplicate(); wrong[pair[0]] = pair[1]
		check(not service._accept_room(wrong, "192.168.1.11", 22.0), "Limite inválido é rejeitado: " + str(pair))
	for pair in [["port", []], ["players", {}], ["max", "6"], ["port", 7000.5], ["name", []], ["id", 3]]:
		wrong = data.duplicate(); wrong[pair[0]] = pair[1]
		check(not service._accept_room(wrong, "192.168.1.11", 22.0), "Tipo inesperado é recusado sem conversão inválida: " + str(pair[0]))
	service._server_id = data.id
	check(not service._accept_room(data, "192.168.1.9", 22.0), "A própria sala não aparece duplicada como sala remota.")
	service._server_id = ""
	service._servers.clear()
	for index in Discovery.MAX_SERVERS:
		service._accept_room(data, "192.168.2." + str(index + 1), 30.0)
	check(service.get_servers().size() == Discovery.MAX_SERVERS, "Número de salas permanece limitado.")
	check(not service._accept_room(data, "192.168.3.55", 30.0), "Hosts além do limite não alocam memória sem fim.")
	var query := {"app": Discovery.APP_MAGIC, "version": Discovery.VERSION, "type": "query"}
	check(service._handle_query(query, "192.168.1.20", 41112, 30.0), "Consulta válida pode receber resposta unicast.")
	check(not service._handle_query(query, "192.168.1.20", 41112, 30.1), "Mesmo remetente não provoca reflexão de pacotes em rajada.")
	check(service._handle_query(query, "192.168.1.20", 41112, 30.5), "Outro intervalo permite resposta normal ao cliente.")
	check(Discovery._address_score("192.168.1.4") > Discovery._address_score("100.64.1.4"), "IP Wi-Fi privado é preferido ao IP de VPN.")
	service.stop_browsing(); service.stop_advertising()
	check(not service.is_processing() and service._servers.is_empty(), "Sair desliga processamento e registros sem rede residual.")
	service.queue_free()
	_test_recurring_scan()
	await process_frame
	print("Descoberta LAN: ", checks - failures, "/", checks, " verificações aprovadas (sem sockets).")
	quit(1 if failures > 0 else 0)


func _test_recurring_scan() -> void:
	var scanner := SimulatedScanner.new()
	root.add_child(scanner)
	scanner.browsing = true
	scanner._scan_targets = ["192.168.1.10", "192.168.1.11"]
	scanner._advance_unicast_scan(0.03125, 100.0)
	check(scanner.sent.size() == 1 and scanner.sent[0].ip == "192.168.1.10", "A primeira passagem consulta um endereço por unidade do orçamento.")
	scanner._advance_unicast_scan(0.03125, 100.03125)
	check(scanner.sent.size() == 2 and scanner.sent[1].ip == "192.168.1.11", "A primeira passagem percorre os endereços restantes.")
	check(is_equal_approx(scanner._scan_resume_at, 108.03125), "O término agenda uma pausa de oito segundos antes da próxima passagem.")
	scanner._advance_unicast_scan(1.0, 108.0)
	check(scanner.sent.size() == 2, "A pausa não gera consultas unicast em cada quadro.")
	scanner._advance_unicast_scan(0.03125, 108.03125)
	check(scanner.sent.size() == 3 and scanner.sent[2].ip == "192.168.1.10", "A lista recomeça automaticamente, sem tocar Atualizar.")
	check(scanner.sent[2].message.type == "query" and scanner.sent[2].port == Discovery.DISCOVERY_PORT, "A nova passagem usa o mesmo protocolo de descoberta de hosts tardios.")
	scanner._advance_unicast_scan(0.03125, 108.0625)
	check(scanner.sent.size() == 4 and scanner._scan_resume_at > 108.0, "As próximas passagens também recebem intervalo de descanso.")
	scanner.stop_browsing()
	scanner._advance_unicast_scan(100.0, 500.0)
	check(scanner.sent.size() == 4 and scanner._scan_resume_at < 0.0, "Sair da busca cancela a próxima passagem sem ressuscitar consultas.")
	scanner.queue_free()
