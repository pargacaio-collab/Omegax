extends SceneTree
## Seleção de modo e HUD exercitados sem abrir conexão de rede.

class FakeSession:
	extends Node
	signal connection_status(message: String)
	signal room_joined(code: String)
	signal room_left(reason: String)
	signal lan_servers_changed(servers: Array)
	signal lan_diagnostic(message: String)
	signal game_mode_changed(mode: String)
	signal match_started
	signal social_updated(data: Dictionary)
	signal chat_message_received(data: Dictionary)
	signal squad_invite_received(data: Dictionary)
	var match_running := false
	var peer_id := 1
	var room_owner := 1
	var local_profile: Dictionary = {}
	var external_modes: Array[String] = []
	var game_mode := "explore"
	var service_url := "wss://omega-x-online.onrender.com/play"
	var in_room := false
	var sets: Array = []
	var hosted: Array = []
	var joined: Array = []
	var external_calls := 0
	var stops := 0

	func set_local_profile(profile: Dictionary) -> void:
		local_profile = profile.duplicate(true)
	func get_player_profiles() -> Array:
		return []
	func start_match() -> void:
		match_running = true
		match_started.emit()
	func is_in_room() -> bool:
		return in_room
	func service_status() -> String:
		return "Serviço configurado."
	func network_diagnostics() -> String:
		return "APK instalado\nINTERNET: ausente\nUDP: indisponível\nGodot: 4.7.2\nConfira a exportação."
	func connection_error_message(_error: int) -> String:
		return "O APK não contém a permissão INTERNET. Exporte com o preset corrigido."
	func set_game_mode(mode: String) -> void:
		if mode not in ["explore", "zombies", "pvp"]:
			return
		game_mode = mode
		sets.append(mode)
		game_mode_changed.emit(mode)
	func start_lan_browser() -> Error:
		return OK
	func stop_lan_browser() -> void:
		stops += 1
	func get_lan_addresses() -> Array:
		return ["192.168.1.10"]
	func get_lan_servers() -> Array:
		return []
	func refresh_lan_servers() -> void:
		pass
	func host_lan(name: String = "Sala local") -> Error:
		hosted.append([name, game_mode])
		return OK
	func host_direct(port: int) -> Error:
		hosted.append([port, game_mode])
		return OK
	func connect_lan(address: String, port: int) -> Error:
		joined.append([address, port, game_mode])
		return OK
	func connect_and_create() -> Error:
		external_calls += 1
		external_modes.append(game_mode)
		return OK
	func connect_and_join(_code: String) -> Error:
		external_calls += 1
		external_modes.append(game_mode)
		return OK
	func connect_public() -> Error:
		external_calls += 1
		external_modes.append(game_mode)
		return OK
	func leave_room() -> void:
		in_room = false


class TestLobby:
	extends "res://scripts/lobby.gd"
	var mock: Node
	var game_opens := 0
	func _resolve_session() -> Node:
		return mock
	func _open_game() -> void:
		game_opens += 1


class TestLauncher:
	extends "res://scripts/launcher.gd"
	var choices: Array = []
	func start_current_game() -> void:
		choices.append({"online": false, "game_mode": _next_game_mode})
	func open_online_lobby() -> void:
		choices.append({"online": true, "game_mode": _next_game_mode})


const Profile = preload("res://scripts/profile_009.gd")
var profile_backup: Variant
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


func run() -> void:
	profile_backup = FileAccess.get_file_as_bytes(Profile.PATH) if FileAccess.file_exists(Profile.PATH) else null
	Profile.reload()
	if not Profile.has_nick():
		check(bool(Profile.create_nick("ZombieTester009").ok), "A fixture prepara um nick local válido para acessar o lobby.")
	root.size = Vector2i(1280, 720)
	fake = FakeSession.new()
	root.add_child(fake)
	lobby = TestLobby.new()
	lobby.mock = fake
	# 0.1.6+: o painel online vive embutido no launcher.
	lobby.embedded = true
	root.add_child(lobby)
	await process_frame
	check(lobby.network_diagnostics_button.is_visible_in_tree() and not lobby.network_diagnostics_label.visible,
			"O diagnóstico de APK está disponível, sem abrir relatório automaticamente.")
	lobby.status_label.text = "Erro importante anterior"
	lobby.network_diagnostics_button.pressed.emit()
	check(lobby.network_diagnostics_label.visible and lobby.network_diagnostics_label.text.contains("INTERNET: ausente")
			and lobby.status_label.text == "Erro importante anterior",
			"O relatório mostra as permissões do APK sem esconder o erro de conexão.")
	lobby._handle_connect_error(ERR_CANT_CREATE)
	check(lobby.status_label.text.contains("permissão INTERNET") and lobby.status_label.text.contains("preset corrigido"),
			"A UI preserva a explicação específica de erro fornecida pelo diagnóstico de rede.")
	check(lobby.explore_mode_button.button_pressed and not lobby.zombie_mode_button.button_pressed,
			"O lobby começa em exploração sem escolher ondas implicitamente.")
	check(lobby.explore_mode_button.get_parent() == lobby.zombie_mode_button.get_parent(),
			"As opções de modo ficam no mesmo painel, com seleção inline.")
	lobby.zombie_mode_button.pressed.emit()
	check(fake.game_mode == "zombies" and lobby._game_mode == "zombies",
			"Selecionar ondas transmite o modo à sessão.")
	check(lobby.zombie_mode_button.button_pressed and not lobby.explore_mode_button.button_pressed,
			"Só uma opção de jogo permanece selecionada.")
	check(lobby.solo_button.text == "Zumbis solo" and lobby.mode_hint_label.text.contains("cooperativo"),
			"Solo e cooperativo de zumbis são identificados na interface.")
	lobby._host_lan()
	check(fake.hosted == [["Horda zumbi", "zombies"]] and lobby._busy,
			"Criar horda LAN envia o modo selecionado e anuncia um nome reconhecível.")
	check(lobby.zombie_mode_button.disabled and lobby.explore_mode_button.disabled,
			"A seleção de modo fica bloqueada enquanto o anfitrião está abrindo a sala.")
	lobby._select_game_mode("explore")
	check(fake.game_mode == "zombies", "Um gesto tardio não troca de modo durante conexão.")
	fake.room_left.emit("Teste cancelado")
	check(not lobby._busy and not lobby.zombie_mode_button.disabled,
			"Cancelar devolve a seleção de modo ao usuário.")
	lobby._select_mode("online")
	# 0.1.6+: as salas do serviço exigem servidor verificado antes.
	lobby._external_available = true
	lobby.code_input.text = "AB1234"
	lobby._create_room()
	fake.room_left.emit("Criar validado sem servidor real")
	lobby._external_available = true
	lobby._join_room()
	fake.room_left.emit("Entrar validado sem servidor real")
	lobby._external_available = true
	lobby._public_room()
	check(fake.external_calls == 3 and fake.external_modes == ["zombies", "zombies", "zombies"],
			"O serviço 0.0.9 recebe o modo de ondas nos fluxos Criar, Entrar e Sala Pública.")
	check(lobby._busy, "Um pedido público de zumbis aguarda confirmação real da sessão.")
	fake.room_left.emit("Sem servidor neste teste")
	lobby._select_game_mode("explore")
	lobby._external_available = true
	lobby._create_room()
	check(fake.external_calls == 4 and fake.external_modes.back() == "explore", "Exploração mantém o fluxo do serviço público atualizado.")
	fake.room_left.emit("Sem servidor neste teste")
	lobby._select_mode("direct")
	lobby._select_game_mode("zombies")
	lobby.port_input.text = "7000"
	lobby._host_direct()
	check(fake.hosted.back() == [7000, "zombies"], "Hospedagem por IP também recebe o modo de ondas.")
	fake.room_left.emit("Cancelado")
	lobby._select_mode("lan")
	lobby._select_game_mode("explore")
	var sets_before: int = fake.sets.size()
	fake.in_room = true
	fake.game_mode = "zombies"
	fake.game_mode_changed.emit("zombies")
	fake.room_joined.emit("PUBLIC")
	await process_frame
	check(fake.sets.size() == sets_before and lobby._game_mode == "zombies",
			"Ao entrar, o modo vindo do anfitrião vence sem ser sobrescrito pela seleção anterior.")
	check(lobby.game_opens == 0 and lobby._ready_room.visible and not lobby._changing_scene,
			"Entrar na sala abre a espera com chat e equipe sem iniciar a partida automaticamente.")
	lobby._start_match_button.pressed.emit()
	await process_frame
	check(lobby.game_opens == 1 and lobby._changing_scene and fake.match_running,
			"Iniciar partida aguarda o sinal confirmado da sessão e então abre o mapa.")
	lobby.queue_free()
	fake.queue_free()
	await process_frame
	await _test_launcher()
	await _test_hud()
	await create_timer(0.12).timeout
	if profile_backup == null:
		if FileAccess.file_exists(Profile.PATH):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(Profile.PATH))
	else:
		var saved_profile := FileAccess.open(Profile.PATH, FileAccess.WRITE)
		saved_profile.store_buffer(profile_backup)
	Profile.reload()
	print("UI zumbis 0.0.9: ", checks - failures, "/", checks, " verificações aprovadas (sem sockets).")
	quit(1 if failures > 0 else 0)


func _test_launcher() -> void:
	# A partida online simulada acima marca o retorno para a aba Online (correto
	# no jogo); aqui o launcher deve abrir na tela inicial.
	if get_meta_list().has(&"omega_return_tab"): remove_meta("omega_return_tab")
	var menu := TestLauncher.new()
	root.add_child(menu)
	await process_frame
	check(menu.zombie_button.is_visible_in_tree() and menu._buttons.has(menu.zombie_button),
			"O modo zumbi solo aparece no menu inicial e no dono de toque mobile.")
	var point: Vector2 = menu.zombie_button.get_global_rect().get_center()
	var down := InputEventScreenTouch.new()
	down.index = 201
	down.position = point
	down.pressed = true
	root.push_input(down, true)
	var up := InputEventScreenTouch.new()
	up.index = 201
	up.position = point
	up.pressed = false
	root.push_input(up, true)
	check(menu.choices.is_empty() and menu._next_game_mode == "zombies",
			"Um toque no cartão de sobrevivência seleciona o modo sem iniciar uma partida acidentalmente.")
	point = menu.start_button.get_global_rect().get_center()
	down.index = 202
	down.position = point
	root.push_input(down, true)
	up.index = 202
	up.position = point
	root.push_input(up, true)
	check(menu.choices.size() == 1 and menu.choices[0] == {"online": false, "game_mode": "zombies"},
			"Jogar inicia zumbis solo com o modo selecionado no novo lobby.")
	check(not menu.has_method("build_restart_args"),
			"A seleção de zumbis não oferece nem reinicia outro renderizador.")
	menu._on_start_pressed()
	check(menu.choices.back() == {"online": false, "game_mode": "explore"},
			"Jogar solo normal continua selecionando exploração.")
	menu.queue_free()
	await process_frame


func _test_hud() -> void:
	var hud := GameHUD.new()
	root.add_child(hud)
	await process_frame
	check(not hud._zombie_panel.visible, "O painel não aparece antes de receber estado de zumbis.")
	hud.set_zombie_status(3, 7, 12, 0.0)
	await process_frame
	check(hud._zombie_label.size.y >= 14.0, "O texto ocupa altura legível dentro do painel compacto.")
	# Formato do contador desde a 0.1.3 (ver zombie_wave_counter_013): onda / total.
	check(hud._zombie_panel.visible and hud._zombie_label.text == "ONDA 3 / 10 · 12 restantes",
			"O estado da horda começa no modo discreto com onda e restantes.")
	hud.set_zombie_status(3, 0, 0, 4.2)
	check(hud._zombie_label.text == "ONDA 3 / 10 · 5s · 0 restantes", "Intervalo discreto arredonda a contagem para cima.")
	hud.hud_layout.set_option("zombie_mode", 2)
	check(hud._zombie_label.text.contains("ONDA 3") and hud._zombie_label.text.contains("Próxima em 5 s")
			and hud._zombie_label.text.contains("Restantes: 0"), "O modo completo preserva contagem e inimigos restantes.")
	hud.hud_layout.set_option("zombie_mode", 0)
	check(not hud._zombie_panel.visible, "A opção oculta remove as informações da horda.")
	hud.hud_layout.set_option("zombie_mode", 1)
	hud.set_zombie_status(-1, -8, -2, -4.0)
	check(not hud._zombie_label.text.contains("-"), "Dados negativos não aparecem nos contadores da HUD.")
	hud.set_zombie_status(0, 5, 0, 0.0, "explore")
	check(hud._zombie_label.text == "Zumbis · 5", "Exploração discreta exibe apenas o contador ambiental.")
	hud.hud_layout.set_option("zombie_mode", 2)
	check(hud._zombie_label.text == "Zumbis no mapa: 5", "Exploração completa mantém o rótulo ambiental detalhado.")
	hud.hud_layout.set_option("zombie_mode", 1)
	hud.set_zombie_status(0, 0, 0, 0.0, "explore")
	check(not hud._zombie_panel.visible, "Exploração sem zumbis não mantém um painel vazio.")
	var nodes_before: int = get_node_count()
	for value in 100:
		hud.set_zombie_status(1, value % 19, 20, float(value) / 10.0)
	check(get_node_count() == nodes_before and not hud.is_processing(),
			"Atualizar ondas reutiliza os nós e não ativa processamento por quadro.")
	check(hud._zombie_panel.mouse_filter == Control.MOUSE_FILTER_IGNORE and hud._zombie_label.mouse_filter == Control.MOUSE_FILTER_IGNORE,
			"A contagem de ondas não intercepta os gestos de mirar.")
	for viewport_size in [Vector2i(1280, 720), Vector2i(960, 540)]:
		root.size = viewport_size
		root.content_scale_size = viewport_size
		await process_frame
		hud._layout_zombie_panel()
		var rect: Rect2 = hud._zombie_panel.get_global_rect()
		check(not rect.intersects(hud._health_panel.get_global_rect())
				and not rect.intersects(hud._room_panel.get_global_rect()),
				"O painel de ondas preserva a área de vida/sala também na resolução econômica.")
	hud.queue_free()
	await process_frame
