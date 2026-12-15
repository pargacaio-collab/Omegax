extends SceneTree
## Rede e respostas simuladas: valida descoberta/roteamento da UI sem abrir sockets.

class FakeSession:
	extends Node
	signal connection_status(message: String)
	signal room_joined(code: String)
	signal room_left(reason: String)
	signal lan_servers_changed(servers: Array)
	signal lan_diagnostic(message: String)
	signal match_started
	signal social_updated(data: Dictionary)
	signal chat_message_received(data: Dictionary)
	signal squad_invite_received(data: Dictionary)
	signal game_mode_changed(mode: String)
	var game_mode := "explore"
	var match_running := false
	var peer_id := 1
	var room_owner := 1
	var local_profile: Dictionary = {}
	var service_url := "wss://omega-x-online.onrender.com/play"
	var room_code := ""
	var starts := 0
	var address_reads := 0
	var stops := 0
	var refreshes := 0
	var host_calls: Array = []
	var join_calls: Array = []
	var servers: Array = []
	var addresses: Array = ["192.168.1.20", "fd00::20"]
	var next_error: Error = OK
	var scan_error: Error = OK
	var advertising := false
	var start_message := ""
	var leave_count := 0

	func set_local_profile(profile: Dictionary) -> void:
		local_profile = profile.duplicate(true)
	func set_game_mode(mode: String) -> void:
		game_mode = mode
		game_mode_changed.emit(mode)
	func get_player_profiles() -> Array:
		return []
	func is_in_room() -> bool:
		return false
	func service_status() -> String:
		return "Serviço público configurado."
	func start_lan_browser() -> Error:
		starts += 1
		if not start_message.is_empty():
			lan_diagnostic.emit(start_message)
		return scan_error
	func stop_lan_browser() -> void:
		stops += 1
	func refresh_lan_servers() -> void:
		refreshes += 1
	func get_lan_addresses() -> Array:
		address_reads += 1
		return addresses
	func get_lan_servers() -> Array:
		return servers.duplicate(true)
	func host_lan(name: String = "Sala local") -> Error:
		host_calls.append(name)
		advertising = next_error == OK
		return next_error
	func connect_lan(address: String, port: int) -> Error:
		join_calls.append([address, port])
		return next_error
	func leave_room() -> void:
		leave_count += 1

class TestLobby:
	extends "res://scripts/lobby.gd"
	var mock: Node
	func _resolve_session() -> Node:
		return mock

var checks := 0
var failures := 0
var lobby: TestLobby
var fake: FakeSession

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func server(ip: String = "192.168.1.30", port: int = 7000, count: int = 2, name: String = "Sala do amigo") -> Dictionary:
	return {"name": name, "ip": ip, "port": port, "count": count, "max": 32, "max_players": 32, "version": lobby.LAN_VERSION}

func unlock() -> void:
	lobby._changing_scene = false
	lobby._set_busy(false)

func run() -> void:
	root.size = Vector2i(1280, 720)
	fake = FakeSession.new()
	root.add_child(fake)
	lobby = TestLobby.new()
	lobby.mock = fake
	# 0.1.6+: o painel online vive embutido no launcher.
	lobby.embedded = true
	root.add_child(lobby)
	# O launcher ativa o painel quando a aba Online é aberta.
	lobby.set_online_active(true)
	await process_frame
	await process_frame
	check(lobby._mode == "lan" and lobby.lan_section.visible and not lobby.online_section.visible and not lobby.direct_section.visible,
			"Rede local é a opção inicial, sem apagar os modos existentes.")
	check(fake.starts == 1 and lobby._lan_scan_running, "Abrir Rede local inicia a descoberta automaticamente uma vez.")
	check(lobby.lan_tab.button_pressed and not lobby.online_tab.button_pressed and not lobby.direct_tab.button_pressed,
			"A seleção das três abas é exclusiva.")
	check(lobby.lan_addresses_label.text.contains("192.168.1.20") and lobby.lan_addresses_label.text.contains("fd00::20"),
			"Os IPs realmente retornados pela sessão são exibidos.")
	check(lobby.lan_empty_label.visible and lobby._lan_join_buttons.is_empty(),
			"Não há servidor de exemplo inventado quando nenhuma resposta chegou.")
	var visible_fields := 0
	for field in lobby.find_children("*", "LineEdit", true, false):
		visible_fields += 1 if field.is_visible_in_tree() else 0
	check(visible_fields == 0, "Não é preciso preencher IP, porta ou código na aba local.")
	var reads_before: int = fake.address_reads
	fake.addresses = ["192.168.2.20"]
	# Os quadros reais acima já somaram tempo; o teste mede a partir de zero.
	lobby._lan_address_clock = 0.0
	lobby._process(2.9)
	check(fake.address_reads == reads_before, "As interfaces não são consultadas a cada quadro.")
	lobby._process(0.2)
	check(lobby.lan_addresses_label.text.contains("192.168.2.20") and fake.refreshes == 1,
			"Mudar de Wi-Fi/IP atualiza o endereço e os destinos de busca automaticamente.")
	lobby._stop_lan_search()
	var retry_starts: int = fake.starts
	lobby._process(3.1)
	check(fake.starts == retry_starts + 1 and lobby._lan_scan_running,
			"A busca é retomada automaticamente se a interface voltar após uma falha.")
	var refresh_before: int = fake.refreshes
	var starts_now: int = fake.starts
	lobby.lan_refresh_button.pressed.emit()
	check(fake.refreshes == refresh_before + 1 and fake.starts == starts_now, "Atualizar solicita uma nova busca sem duplicar o socket de descoberta.")

	fake.servers = [server()]
	fake.lan_servers_changed.emit(fake.servers)
	await process_frame
	check(lobby._lan_join_buttons.size() == 1 and not lobby.lan_empty_label.visible,
			"Uma resposta de descoberta cria uma opção real de entrada.")
	check(lobby._lan_join_buttons[0].text == "Entrar" and not lobby._lan_join_buttons[0].disabled,
			"Uma sala com vaga pode ser escolhida com um toque.")
	var row_id: int = lobby.lan_servers_list.get_child(0).get_instance_id()
	var repeated: Array = [server()]
	repeated[0]["last_seen"] = 99.0
	fake.lan_servers_changed.emit(repeated)
	check(lobby.lan_servers_list.get_child(0).get_instance_id() == row_id,
			"Heartbeats sem mudança de sala não recriam os elementos da interface.")
	lobby.status_label.text = "Falha anterior a preservar"
	fake.lan_diagnostic.emit("Buscando pela rede Wi-Fi…")
	check(lobby.lan_scan_label.text.contains("Buscando") and lobby.status_label.text == "Falha anterior a preservar",
			"Diagnósticos de descoberta não apagam um erro importante de conexão.")
	lobby._lan_join_buttons[0].pressed.emit()
	check(fake.join_calls == [["192.168.1.30", 7000]], "Entrar usa automaticamente o IP e a porta anunciados.")
	check(lobby._busy and lobby.lan_host_button.disabled and lobby.lan_refresh_button.disabled and lobby.lan_tab.disabled,
			"Uma conexão pendente bloqueia tentativas duplicadas e mudança de aba.")
	check(not lobby.back_button.disabled and not lobby.solo_button.disabled, "Voltar e Solo continuam disponíveis durante a conexão.")
	reads_before = fake.address_reads
	lobby._process(3.1)
	check(fake.address_reads == reads_before and not lobby.is_processing(),
			"Conectar pausa a consulta de interfaces e evita trocar a rede no meio do pedido.")
	var starts_before: int = fake.starts
	lobby._select_mode("online")
	check(lobby._mode == "lan", "A aba não muda no meio de uma tentativa.")
	fake.room_left.emit("Não foi possível entrar na sala local.")
	check(not lobby._busy and fake.starts == starts_before + 1 and lobby._lan_scan_running,
			"Uma falha de entrada retoma a busca automática.")
	check(lobby.status_label.text == "Não foi possível entrar na sala local.", "Retomar a busca preserva o motivo da falha.")

	fake.lan_servers_changed.emit([server("192.168.1.31", 7001, 32)])
	check(lobby._lan_join_buttons[0].disabled and lobby._lan_join_buttons[0].text == "Cheio",
			"Uma sala lotada é identificada e não aceita um 33º jogador pela UI.")
	var attempts: int = fake.join_calls.size()
	lobby._join_lan(lobby._lan_servers[0])
	check(fake.join_calls.size() == attempts, "Mesmo uma chamada direta do botão não entra numa sala cheia.")
	var invalid: Dictionary = server("192.168.1.32")
	invalid.version = "0.0.5"
	fake.lan_servers_changed.emit([invalid, server("não-é-ip"), server("192.168.1.32", 0), server("192.168.1.32", 7000, 0), server("192.168.1.32", 7000, 33), {"ip": "192.168.1.32", "port": "7000", "count": 1, "version": "0.1.1"}])
	check(lobby._lan_servers.is_empty() and lobby.lan_empty_label.visible,
			"Versão, IP, porta, tipo e contagens incompatíveis são recusados antes de criar botões.")
	lobby._join_lan(server("192.168.1.99"))
	check(fake.join_calls.size() == attempts, "Uma sala que nunca foi descoberta não é conectada por uma referência solta.")
	fake.lan_servers_changed.emit([server("192.168.1.32"), server("192.168.1.32"), server("192.168.1.33")])
	check(lobby._lan_servers.size() == 2, "Anúncios duplicados do mesmo IP e porta ocupam uma única linha.")
	fake.lan_servers_changed.emit([])
	check(lobby._lan_join_buttons.is_empty() and lobby.lan_empty_label.visible, "Expirar a lista remove as opções antigas da tela.")

	lobby.lan_host_button.pressed.emit()
	check(fake.host_calls == ["Sala local"] and lobby._busy and fake.advertising,
			"Criar servidor local hospeda neste aparelho sem pedir IP ou porta.")
	check(not lobby._lan_scan_running, "O anfitrião deixa de procurar salas enquanto inicia o jogo.")
	lobby._changing_scene = true
	lobby._stop_lan_search()
	check(fake.advertising, "Parar a busca ao abrir o mapa não desliga o anúncio do anfitrião.")
	unlock()
	fake.next_error = ERR_CANT_CREATE
	lobby._host_lan()
	check(not lobby._busy and lobby._lan_scan_running and lobby.status_label.text.contains("Não foi possível"),
			"Erro imediato de hospedagem libera a UI e reinicia a busca.")
	fake.next_error = OK

	lobby.online_tab.pressed.emit()
	check(lobby._mode == "online" and not lobby._lan_scan_running and lobby.public_button.is_visible_in_tree(),
			"Online mantém as salas públicas e interrompe descoberta fora da aba local.")
	reads_before = fake.address_reads
	lobby._process(3.1)
	check(fake.address_reads == reads_before and not lobby.is_processing(),
			"Fora da aba Rede local não há consultas periódicas de IP.")
	check(lobby.verify_public_button.is_visible_in_tree() and not lobby.server_input.is_visible_in_tree(),
			"Diagnóstico Render permanece separado dos campos IP/VPN.")
	lobby.direct_tab.pressed.emit()
	check(lobby._mode == "direct" and lobby.server_input.is_visible_in_tree() and not lobby.lan_section.visible,
			"IP/VPN continua como alternativa manual para redes sem descoberta.")
	fake.addresses = []
	lobby.lan_tab.pressed.emit()
	check(lobby.lan_addresses_label.text.contains("Nenhum IP local"), "Sem interface local não inventa um endereço Wi-Fi.")
	fake.scan_error = ERR_CANT_CREATE
	lobby._stop_lan_search()
	lobby._start_lan_search()
	check(not lobby._lan_scan_running and lobby.lan_scan_label.text.contains("Não foi possível"),
			"Falha ao abrir descoberta é comunicada sem apresentar busca falsa como ativa.")
	fake.scan_error = OK
	fake.addresses = ["192.168.1.20"]
	fake.start_message = "Não encontrei um IP IPv4 local. Confira o Wi-Fi."
	lobby._start_lan_search()
	check(lobby.lan_scan_label.text == fake.start_message,
			"Um diagnóstico síncrono de interface não é apagado por uma mensagem genérica de busca.")
	fake.start_message = ""
	fake.lan_servers_changed.emit([server("192.168.1.40", 7000, 1, "Sala para testar")])
	for resolution in [Vector2i(1280, 720), Vector2i(960, 540)]:
		root.size = resolution
		root.content_scale_size = resolution
		await process_frame
		await process_frame
		var scroll: ScrollContainer = lobby.find_child("ConnectionOptionsScroll", true, false)
		check(scroll.size.x <= root.get_visible_rect().size.x and lobby.lan_host_button.size.y >= 48,
				"A lista cabe em %dx%d e mantém área de toque acessível." % [resolution.x, resolution.y])
		check(lobby._lan_join_buttons[0].size.y >= 48, "O botão de entrada mantém altura confortável para toque.")
	fake.lan_servers_changed.emit([server("192.168.1.40", 7000, 1, "Sala que sumiu")])
	lobby._set_busy(true)
	var message: String = "Conectando à sala escolhida…"
	lobby.status_label.text = message
	fake.lan_diagnostic.emit("Nova busca…")
	check(lobby.status_label.text == message, "Notificações da busca não substituem o andamento da conexão.")
	lobby._cancel_connection()
	check(lobby._changing_scene and not lobby._lan_scan_running and fake.leave_count == 1,
			"Voltar ou Solo cancela busca e conexão antes de mudar a cena.")
	var old_starts: int = fake.starts
	fake.room_left.emit("Saída tardia")
	check(fake.starts == old_starts, "Sinal de saída atrasado não reabre descoberta depois de cancelar.")
	lobby.queue_free()
	fake.queue_free()
	await process_frame
	check(not Input.emulate_mouse_from_touch, "Sair do lobby restaura os controles de toque da partida.")
	await create_timer(0.12).timeout
	print("Lobby rede local 0.0.9: ", checks - failures, "/", checks, " verificações aprovadas (sem sockets).")
	quit(1 if failures > 0 else 0)
