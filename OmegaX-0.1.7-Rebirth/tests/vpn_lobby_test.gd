extends SceneTree
## Interface e roteamento com uma sessão simulada; nenhum socket é aberto.

class FakeSession:
	extends Node
	var service_url := "wss://omega-x-online.onrender.com/play"
	var calls: Array = []
	var next_error: Error = OK

	func service_status() -> String:
		return "Serviço público configurado."

	func host_direct(port: int) -> Error:
		calls.append(["host", port])
		return next_error

	func connect_direct(ip: String, port: int) -> Error:
		calls.append(["direct", ip, port])
		return next_error

	func connect_and_create() -> Error:
		calls.append(["create"])
		return next_error

	func connect_and_join(code: String) -> Error:
		calls.append(["join", code])
		return next_error

	func connect_public() -> Error:
		calls.append(["public"])
		return next_error

	func leave_room() -> void:
		calls.append(["leave"])

	# 0.1.6+: o painel embutido consulta sala e perfis da sessão.
	func is_in_room() -> bool:
		return false

	func get_player_profiles() -> Array:
		return []

var checks := 0
var failures := 0
var lobby: Control
var fake: FakeSession
var preference_backup := PackedByteArray()
var preference_existed := false


func _initialize() -> void:
	call_deferred("run")


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func ready_again() -> void:
	lobby._changing_scene = false
	lobby._set_busy(false)


func response(data: Dictionary) -> PackedByteArray:
	return JSON.stringify(data).to_utf8_buffer()


func run() -> void:
	var preference_path: String = ProjectSettings.globalize_path("user://omega_x_direct.cfg")
	preference_existed = FileAccess.file_exists(preference_path)
	if preference_existed:
		preference_backup = FileAccess.get_file_as_bytes(preference_path)
	root.size = Vector2i(1280, 720)
	lobby = load("res://scenes/lobby.tscn").instantiate()
	lobby.initial_mode = "online"
	# 0.1.6+: o painel online vive embutido no launcher; a cena solta só redireciona.
	lobby.embedded = true
	root.add_child(lobby)
	await process_frame
	await process_frame
	fake = FakeSession.new()
	root.add_child(fake)
	lobby._session = fake
	check(lobby._mode == "online" and lobby.online_section.visible and not lobby.direct_section.visible,
			"Online permanece como modo inicial e mantém IP/VPN opcional.")
	check(lobby.public_button.is_visible_in_tree() and lobby.verify_public_button.is_visible_in_tree(),
			"Sala pública e diagnóstico ficam acessíveis no modo Online.")
	var visible_fields: Array = []
	for field in lobby.find_children("*", "LineEdit", true, false):
		if field.is_visible_in_tree():
			visible_fields.append(field)
	check(visible_fields.size() == 1 and visible_fields[0].name == "RoomCode",
			"A aba Online exibe somente o código, mantendo IP/porta na aba própria.")
	lobby.direct_tab.pressed.emit()
	await process_frame
	check(lobby._mode == "direct" and lobby.direct_section.visible and not lobby.online_section.visible,
			"A aba IP/VPN mostra conexão direta e esconde as salas do serviço.")
	check(lobby.direct_tab.button_pressed and not lobby.online_tab.button_pressed,
			"A seleção visual dos modos é exclusiva.")
	check(lobby.server_input.is_visible_in_tree() and lobby.port_input.is_visible_in_tree(),
			"IP e porta estão acessíveis no modo direto.")
	for ip in ["100.64.1.20", "10.147.17.2", "192.168.1.20", "fd7a:115c:a1e0::1234", "::1", " 100.64.2.2 "]:
		lobby.server_input.text = ip
		check(lobby._direct_address_is_valid(), "Aceita IP de rede privada/VPN válido: " + ip)
	for ip in ["", "nome-do-amigo", "https://100.64.1.2", "100.999.1.2", "100.64.1.2:7000", "100.64.1.2/play"]:
		lobby.server_input.text = ip
		check(not lobby._direct_address_is_valid(), "Rejeita texto que não é um IP: " + ip)
	for port in ["1", "7000", "65535", " 7001 "]:
		lobby.port_input.text = port
		check(lobby._direct_port() == int(port.strip_edges()), "Aceita porta UDP válida: " + port)
	for port in ["", "0", "65536", "-1", "7.5", "+123"]:
		lobby.port_input.max_length = 10
		lobby.port_input.text = port
		check(lobby._direct_port() < 0, "Rejeita porta inválida: " + port)
	lobby.port_input.max_length = 5
	lobby.port_input.text = "7000"
	lobby.server_input.text = "inválido"
	lobby.direct_join_button.pressed.emit()
	check(fake.calls.is_empty() and not lobby._busy and lobby.status_label.text.contains("IP da VPN"),
			"IP inválido não abre conexão e explica qual endereço informar.")
	lobby.server_input.text = "100.64.1.20"
	lobby.port_input.text = "0"
	lobby.host_button.pressed.emit()
	check(fake.calls.is_empty() and not lobby._busy and lobby.status_label.text.contains("65535"),
			"Hospedagem com porta inválida não chega à sessão.")
	lobby.port_input.text = "7001"
	lobby.host_button.pressed.emit()
	check(fake.calls == [["host", 7001]], "Hospedar encaminha a porta escolhida ao servidor do celular.")
	check(lobby._busy and lobby.host_button.disabled and lobby.direct_join_button.disabled
			and lobby.online_tab.disabled and not lobby.back_button.disabled and not lobby.solo_button.disabled,
			"Conectar bloqueia ações duplicadas e mantém Cancelar/Solo acessíveis.")
	lobby._select_mode("online")
	check(lobby._mode == "direct", "Não muda o tipo de conexão enquanto há um pedido pendente.")
	lobby._on_room_left("Falha de rede")
	check(not lobby._busy and lobby.status_label.text == "Falha de rede" and not lobby.host_button.disabled,
			"Falha libera os campos sem perder o motivo recebido.")
	fake.calls.clear()
	lobby.server_input.text = " 100.64.2.2 "
	lobby.port_input.text = "7000"
	lobby.direct_join_button.pressed.emit()
	check(fake.calls == [["direct", "100.64.2.2", 7000]], "Entrar usa IP normalizado e porta, sem exigir código de sala.")
	ready_again()
	lobby.server_input.text = ""
	lobby.port_input.text = "1"
	lobby._load_direct_preferences()
	check(lobby.server_input.text == "100.64.2.2" and lobby.port_input.text == "7000",
			"O último IP e a porta válidos são persistidos localmente.")
	fake.next_error = ERR_CANT_CREATE
	lobby.host_button.pressed.emit()
	check(not lobby._busy and lobby.status_label.text.contains("Não foi possível"),
			"Erro imediato ao hospedar mantém o menu utilizável.")
	fake.next_error = OK
	fake.calls.clear()
	lobby.online_tab.pressed.emit()
	# 0.1.6+: salas do serviço só abrem depois de o servidor ser confirmado.
	lobby._external_available = true
	lobby.create_button.pressed.emit()
	check(fake.calls == [["create"]], "Criar sala Online continua usando o serviço automático.")
	ready_again()
	lobby._external_available = true
	# Digitação real: cada tecla passa pela normalização (o campo limita a 6).
	lobby.code_input.text = ""
	for character in "ab?12cd":
		lobby.code_input.text += character
		lobby._on_code_changed(lobby.code_input.text)
	lobby.join_button.pressed.emit()
	check(fake.calls.back() == ["join", "AB12CD"], "Entrar por código permanece normalizado e independente do IP.")
	ready_again()
	lobby._external_available = true
	lobby.public_button.pressed.emit()
	check(fake.calls.back() == ["public"], "Sala pública continua sendo uma opção separada.")
	ready_again()
	check(lobby._health_url() == "https://omega-x-online.onrender.com/health", "Diagnóstico usa o endpoint HTTP correto do serviço WSS.")
	var current_version: String = lobby.LAN_VERSION
	var health := {"service": "Omega X", "version": current_version, "protocol": "websocket-json", "max_players": 32, "online": true, "features_009": true, "features_012": true, "game_modes": ["explore", "zombies", "pvp", "battle_royale"]}
	var text: String = lobby._public_health_message(200, response(health))
	check(text.contains("compatível confirmado") and text.contains("sala") and not text.contains("conectou"),
			"Health válido confirma o serviço sem alegar que uma partida conectou.")
	fake.calls.clear()
	# A verificação nunca roda com uma conexão pendente (_verify_public_server recusa).
	ready_again()
	lobby._health_probe_active = true
	lobby._on_public_health_completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), response(health))
	check(not lobby._busy and not lobby._health_probe_active and fake.calls.is_empty()
			and lobby.status_label.text.contains("compatível confirmado") and lobby._external_available,
			"Health bem-sucedido atualiza o diagnóstico sem criar ou entrar em sala.")
	var service_url: String = fake.service_url
	fake.service_url = ""
	lobby._verify_public_server()
	check(not lobby._busy and not lobby._health_probe_active and lobby.status_label.text.contains("não está configurado"),
			"Diagnóstico sem URL explica a configuração ausente sem abrir uma requisição.")
	fake.service_url = service_url
	check(lobby._public_health_message(503, response(health)).contains("HTTP 503"), "Resposta HTTP de erro informa o código e pede nova tentativa.")
	check(lobby._public_health_message(200, "<html>Render</html>".to_utf8_buffer()).contains("não reconheci"), "Uma página HTML não é aceita como servidor válido.")
	health.version = "0.0.4"
	check(lobby._public_health_message(200, response(health)).contains("versão 0.0.4"), "Versão incorreta recebe diagnóstico próprio.")
	health.version = current_version
	health.protocol = "outro"
	check(lobby._public_health_message(200, response(health)).contains("não reconheci"), "Protocolo desconhecido não é anunciado como disponível.")
	ready_again()
	lobby._health_probe_active = true
	lobby._on_public_health_completed(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray())
	check(not lobby._busy and not lobby._health_probe_active and lobby.status_label.text.to_lower().contains("não consegui"),
			"Erro de rede no diagnóstico libera os controles e não inventa resposta HTTP.")
	for resolution in [Vector2i(1280, 720), Vector2i(960, 540)]:
		root.size = resolution
		root.content_scale_size = resolution
		lobby.direct_tab.pressed.emit()
		await process_frame
		await process_frame
		var scroll: ScrollContainer = lobby.find_child("ConnectionOptionsScroll", true, false)
		check(scroll.get_global_rect().size.x <= root.get_visible_rect().size.x,
				"O menu não extrapola a largura em %dx%d." % [resolution.x, resolution.y])
		check(lobby.host_button.size.y >= 48 and lobby.direct_join_button.size.y >= 48,
				"Os botões de VPN mantêm alvos de toque acessíveis.")
	fake.calls.clear()
	lobby._health_probe_active = true
	lobby._cancel_connection()
	check(not lobby._health_probe_active and lobby._changing_scene and fake.calls == [["leave"]],
			"Voltar/Solo cancela o diagnóstico e a sessão pendente antes de mudar a cena.")
	var final_status: String = lobby.status_label.text
	lobby._on_public_health_completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), response(health))
	check(lobby._changing_scene and lobby.status_label.text == final_status and fake.calls == [["leave"]],
			"Resposta atrasada após Cancelar é ignorada e não reabre o menu nem a sala.")
	lobby.queue_free()
	fake.queue_free()
	await process_frame
	check(not Input.emulate_mouse_from_touch, "Sair do menu devolve os controles multitoque do jogo.")
	if preference_existed:
		var file := FileAccess.open(preference_path, FileAccess.WRITE)
		file.store_buffer(preference_backup)
	else:
		DirAccess.remove_absolute(preference_path)
	await create_timer(0.12).timeout
	print("Lobby IP/VPN e diagnóstico público 0.0.9: ", checks - failures, "/", checks, " verificações aprovadas (sem sockets).")
	quit(1 if failures > 0 else 0)
