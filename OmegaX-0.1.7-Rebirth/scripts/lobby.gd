extends Control
## Descoberta automática na rede local, serviço público ou IP/VPN opcional.

const Dialog016 = preload("res://scripts/online_dialog_016.gd")
const PvpOptions=preload("res://scripts/pvp_options_012.gd")
var _pvp_options:Control
const GAME_SCENE := "res://scenes/main.tscn"
const LAUNCHER_SCENE := "res://scenes/launcher.tscn"
const DIRECT_PREFERENCES := "user://omega_x_direct.cfg"
const LAN_VERSION = preload("res://network/lan_discovery.gd").VERSION
const ADDRESS_REFRESH_INTERVAL := 3.0

signal party_changed(profiles: Array)
signal return_to_play
@export var embedded := false
var preview_mount: Control
var _online_active := false
var _external_available := false
var _external_state: Label
var _party_title: Label
var _invite_hint: Label
var _room_actions: VBoxContainer
var _room_summary: Label
var _room_participants: Button
var _leave_button: Button
var _pvp_open: Button
var _pvp_dialog: Control
var _participants_dialog: Control
var _diagnostics_dialog: Control
var _clock_mount: VBoxContainer
@export_enum("lan", "online", "direct") var initial_mode := "lan"
var lan_tab: Button
var lan_section: VBoxContainer
var lan_host_button: Button
var lan_refresh_button: Button
var lan_addresses_label: Label
var lan_scan_label: Label
var lan_empty_label: Label
var lan_servers_list: VBoxContainer
var _lan_join_buttons: Array[Button] = []
var _lan_servers: Array = []
var _lan_list_signature := ""
var _lan_scan_running := false
var _lan_address_clock := 0.0

var pvp_mode_button: Button
var br_mode_button: Button
var _br_options_row: VBoxContainer
var _br_difficulty := "normal"
var _br_max_players := 32
var _br_bots := 0
var _br_difficulty_option: Button
var _br_players_option: Button
var _br_bots_option: Button
var _ready_room: VBoxContainer
var _players_column: VBoxContainer
var _chat_label: RichTextLabel
var _chat_input: LineEdit
var _start_match_button: Button
var _invitation_column: VBoxContainer
var _column: VBoxContainer
const Loader009 = preload("res://scripts/scene_loader.gd")
const Profile009 = preload("res://scripts/profile_009.gd")
const LobbyAudio009 = preload("res://scripts/lobby_audio.gd")
var _lobby_audio: Node
var explore_mode_button: Button
var zombie_mode_button: Button
var mode_hint_label: Label
var _game_mode := "explore"

var public_button: Button
var verify_public_button: Button
var _health_request: HTTPRequest
var _health_probe_active := false
var code_input: LineEdit
var create_button: Button
var join_button: Button
var back_button: Button
var solo_button: Button
var status_label: Label
var network_diagnostics_button: Button
var network_diagnostics_label: Label
var online_tab: Button
var direct_tab: Button
var server_input: LineEdit
var port_input: LineEdit
var host_button: Button
var direct_join_button: Button
var online_section: VBoxContainer
var direct_section: VBoxContainer
var _mode := "lan"
var _session: Node
var _busy := false
var _changing_scene := false
var _previous_mouse_emulation := false


func _enter_tree() -> void:
	_previous_mouse_emulation = Input.emulate_mouse_from_touch
	if not embedded: Input.emulate_mouse_from_touch = true


func _ready() -> void:
	if not embedded:
		get_tree().set_meta("open_online_tab", true)
		get_tree().change_scene_to_file.call_deferred(LAUNCHER_SCENE)
		return
	get_tree().quit_on_go_back = false
	var window := get_window()
	window.content_scale_size = Vector2i(1280, 720)
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	_lobby_audio = null # The launcher owns the only lobby audio instance.
	_build_interface()
	_load_direct_preferences()
	_session = _resolve_session()
	if _session == null:
		status_label.text = "Módulo online indisponível. Você pode jogar solo."
		_set_busy(true)
		return
	_pvp_options.configure(_session)
	_read_battle_options()
	_session.connection_status.connect(_on_connection_status)
	_session.room_joined.connect(_on_room_joined)
	_session.room_left.connect(_on_room_left)
	if _session.has_signal("room_updated"):
		_session.connect("room_updated", func(_code: String, _count: int): _refresh_start_permission())
	_session.match_started.connect(_on_match_started)
	_session.social_updated.connect(_refresh_room_social)
	_session.chat_message_received.connect(_on_chat)
	_session.squad_invite_received.connect(_on_squad_invite)
	_session.set_local_profile(Profile009.data())
	if _session.has_signal("game_mode_changed"):
		_session.connect("game_mode_changed", _on_game_mode_changed)
	var saved_mode: Variant = _session.get("game_mode")
	_on_game_mode_changed(str(saved_mode) if saved_mode is String else "explore")
	if _session.has_signal("lan_servers_changed"):
		_session.connect("lan_servers_changed", _on_lan_servers_changed)
	if _session.has_signal("lan_diagnostic"):
		_session.connect("lan_diagnostic", _on_lan_diagnostic)
	_select_mode(initial_mode)
	if _session.has_signal("cosmetics_updated"):
		_session.connect("cosmetics_updated", func(_profile: Dictionary): _refresh_party())
	if get_tree().has_meta("online_notice"):
		status_label.text = str(get_tree().get_meta("online_notice"))
		get_tree().remove_meta("online_notice")
	if _session.is_in_room():
		_on_room_joined(str(_session.room_code))


func _resolve_session() -> Node:
	return get_node_or_null("/root/Session")


func _exit_tree() -> void:
	_stop_lan_search()
	_cancel_health_probe()
	if not embedded: Input.emulate_mouse_from_touch = _previous_mouse_emulation


func _build_interface() -> void:
	# One embedded Canvas inside the existing launcher. Networking still belongs
	# exclusively to the Session autoload; the character viewport is reparented.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var row := HBoxContainer.new()
	row.name = "IntegratedOnlineLayout"
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	var left := _section(row, "MODO DE JOGO", 234)
	var descriptions := {"explore":"Mapa livre cooperativo", "zombies":"Sobrevivência em equipe", "pvp":"Jogadores · individual / equipes", "battle_royale":"Último sobrevivente"}
	var names := {"explore":"EXPLORAÇÃO", "zombies":"ONDAS DE ZUMBIS", "pvp":"PVP", "battle_royale":"BATTLE ROYALE"}
	var buttons: Array[Button] = []
	for mode in ["explore", "zombies", "pvp", "battle_royale"]:
		var button := _new_button(str(names[mode]) + "\n" + str(descriptions[mode]), _select_game_mode.bind(mode))
		button.name = "Mode_" + mode
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 62
		button.toggle_mode = true
		left.add_child(button)
		buttons.append(button)
	explore_mode_button = buttons[0]
	zombie_mode_button = buttons[1]
	pvp_mode_button = buttons[2]
	br_mode_button = buttons[3]
	mode_hint_label = _wrapped_label(left, "", 12)
	_br_difficulty = str(get_tree().get_meta("br_difficulty", "normal"))
	_br_options_row = VBoxContainer.new()
	_br_options_row.name = "BattleRoomSettings"
	left.add_child(_br_options_row)
	_br_players_option = _new_button("JOGADORES: 32", func():
		var choices := [2, 4, 8, 16, 32]
		_br_max_players = choices[(choices.find(_br_max_players) + 1) % choices.size()]
		_sync_battle_options())
	_br_bots_option = _new_button("BOTS ADICIONAIS: 0", func():
		_br_bots = (_br_bots + 5) % 30
		_sync_battle_options())
	_br_difficulty_option = _new_button("BOTS: NORMAL", func():
		var choices := ["easy", "normal", "hard"]
		_br_difficulty = choices[(choices.find(_br_difficulty) + 1) % choices.size()]
		_sync_battle_options())
	for option in [_br_players_option, _br_bots_option, _br_difficulty_option]:
		_br_options_row.add_child(option)
	_pvp_dialog = Dialog016.new()
	_pvp_dialog.title = "PVP · EQUIPES E PARTICIPANTES"
	_pvp_dialog.min_size = Vector2i(580, 360)
	add_child(_pvp_dialog)
	var pvp_scroll := ScrollContainer.new()
	pvp_scroll.custom_minimum_size = Vector2(580, 320)
	pvp_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_pvp_dialog.body.add_child(pvp_scroll)
	_pvp_options = PvpOptions.new()
	_pvp_options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pvp_scroll.add_child(_pvp_options)
	_pvp_options.validation_changed.connect(func(_valid: bool): _refresh_start_permission())
	_pvp_open = _new_button("CONFIGURAR EQUIPES", func(): _pvp_dialog.popup_centered())
	left.add_child(_pvp_open)
	_clock_mount = VBoxContainer.new()
	left.add_child(_clock_mount)
	var flexible := Control.new()
	flexible.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(flexible)
	var center := VBoxContainer.new()
	center.name = "OnlineCharacterStage"
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("separation", 6)
	row.add_child(center)
	_party_title = _add_label(center, "SUA EQUIPE", 14)
	_party_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	preview_mount = Control.new()
	preview_mount.name = "OnlinePreviewMount"
	preview_mount.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_mount.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_mount.custom_minimum_size = Vector2(220, 220)
	center.add_child(preview_mount)
	_invite_hint = _add_label(center, "+  CRIE UMA SALA E CONVIDE SEUS AMIGOS", 12)
	_invite_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_invite_hint.modulate = Color(.72, .62, .88)
	_build_ready_room(center)
	var right := _section(row, "CONEXÃO", 340)
	_column = right
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 5)
	right.add_child(tabs)
	lan_tab = _new_button("REDE\nLOCAL", _select_mode.bind("lan"))
	direct_tab = _new_button("IP / VPN", _select_mode.bind("direct"))
	online_tab = _new_button("SERVIDOR\nONLINE", _select_mode.bind("online"))
	for tab in [lan_tab, direct_tab, online_tab]:
		tab.toggle_mode = true
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.custom_minimum_size.y = 44
		tab.add_theme_font_size_override("font_size", 11)
		tabs.add_child(tab)
	var connection_scroll := ScrollContainer.new()
	connection_scroll.name = "ConnectionOptionsScroll"
	connection_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	connection_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(connection_scroll)
	var connection_options := VBoxContainer.new()
	connection_options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	connection_scroll.add_child(connection_options)
	lan_section = VBoxContainer.new()
	lan_section.name = "LanSection"
	connection_options.add_child(lan_section)
	_wrapped_label(lan_section, "Mesmo Wi-Fi ou hotspot. Sem digitar IP.", 13)
	lan_addresses_label = _wrapped_label(lan_section, "Identificando rede…", 12)
	lan_host_button = _new_button("CRIAR SERVIDOR LOCAL", _host_lan)
	lan_host_button.name = "HostLan"
	lan_section.add_child(lan_host_button)
	lan_refresh_button = _new_button("ATUALIZAR SALAS", _refresh_lan)
	lan_section.add_child(lan_refresh_button)
	lan_scan_label = _wrapped_label(lan_section, "Buscando salas…", 12)
	lan_servers_list = VBoxContainer.new()
	lan_servers_list.name = "LocalServers"
	lan_section.add_child(lan_servers_list)
	lan_empty_label = _wrapped_label(lan_section, "Nenhuma sala encontrada. Crie uma sala em um dos aparelhos. Redes com isolamento de clientes podem impedir a descoberta.", 12)
	direct_section = VBoxContainer.new()
	direct_section.name = "DirectSection"
	connection_options.add_child(direct_section)
	_wrapped_label(direct_section, "Conexão direta na rede ou VPN. O anfitrião mantém o jogo aberto.", 13)
	_add_label(direct_section, "IP DO ANFITRIÃO", 11)
	server_input = _new_input("Ex.: 100.64.1.20", 64)
	server_input.name = "ServerAddress"
	server_input.text_submitted.connect(func(_value: String): _join_direct())
	direct_section.add_child(server_input)
	_add_label(direct_section, "PORTA UDP", 11)
	port_input = _new_input("7000", 5)
	port_input.name = "ServerPort"
	port_input.text = "7000"
	port_input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	direct_section.add_child(port_input)
	host_button = _new_button("HOSPEDAR NO CELULAR", _host_direct)
	direct_join_button = _new_button("ENTRAR POR IP", _join_direct)
	direct_section.add_child(host_button)
	direct_section.add_child(direct_join_button)
	_wrapped_label(direct_section, "Mesma porta nos dois aparelhos · UDP habilitado. Independente do servidor externo.", 12)
	online_section = VBoxContainer.new()
	online_section.name = "OnlineSection"
	connection_options.add_child(online_section)
	_external_state = _wrapped_label(online_section, "SERVIDOR INDISPONÍVEL", 12)
	_external_state.modulate = Color(.94, .66, .79)
	code_input = _new_input("CÓDIGO DA SALA · 6 CARACTERES", 6)
	code_input.name = "RoomCode"
	code_input.text_changed.connect(_on_code_changed)
	code_input.text_submitted.connect(func(_value: String): _join_room())
	online_section.add_child(code_input)
	create_button = _new_button("CRIAR SALA PRIVADA", _create_room)
	join_button = _new_button("ENTRAR COM CÓDIGO", _join_room)
	public_button = _new_button("SALA PÚBLICA", _public_room)
	verify_public_button = _new_button("VERIFICAR SERVIDOR", _verify_public_server)
	verify_public_button.name = "VerifyPublicServer"
	for button in [create_button, join_button, public_button, verify_public_button]: online_section.add_child(button)
	_wrapped_label(online_section, "O serviço externo é independente da rede local. As salas serão liberadas após uma verificação compatível.", 12)
	_room_actions = VBoxContainer.new()
	_room_actions.name = "ConnectedRoomActions"
	connection_options.add_child(_room_actions)
	_room_summary = _wrapped_label(_room_actions, "", 16)
	_room_participants = _new_button("PARTICIPANTES E CONVITES", func(): _participants_dialog.popup_centered())
	_room_actions.add_child(_room_participants)
	_start_match_button = _new_button("INICIAR PARTIDA", func(): _session.start_match())
	_start_match_button.name = "StartOnlineMatch"
	_room_actions.add_child(_start_match_button)
	_leave_button = _new_button("SAIR DA SALA", _leave_room)
	_leave_button.name = "LeaveOnlineRoom"
	_room_actions.add_child(_leave_button)
	_room_actions.hide()
	status_label = _wrapped_label(right, "Escolha como conectar.", 12)
	status_label.name = "ConnectionStatus"
	status_label.custom_minimum_size.y = 42
	# Diagnóstico de rede do aparelho (permissões do APK, IPs, serviço). Existia
	# antes da integração 0.1.6 e voltou a ter botão e janela próprios.
	network_diagnostics_button = _new_button("DIAGNÓSTICO DE REDE", _show_network_diagnostics)
	network_diagnostics_button.name = "NetworkDiagnostics"
	right.add_child(network_diagnostics_button)
	_diagnostics_dialog = Dialog016.new()
	_diagnostics_dialog.title = "DIAGNÓSTICO DE REDE"
	add_child(_diagnostics_dialog)
	var diagnostics_scroll := ScrollContainer.new()
	diagnostics_scroll.custom_minimum_size = Vector2(570, 300)
	diagnostics_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_diagnostics_dialog.body.add_child(diagnostics_scroll)
	network_diagnostics_label = Label.new()
	network_diagnostics_label.name = "NetworkDiagnosticsText"
	network_diagnostics_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	network_diagnostics_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	network_diagnostics_label.add_theme_font_size_override("font_size", 13)
	network_diagnostics_label.hide()
	diagnostics_scroll.add_child(network_diagnostics_label)
	back_button = _new_button("CANCELAR CONEXÃO", _cancel_pending)
	right.add_child(back_button)
	back_button.hide()
	# Compatibility handle for existing mode logic; solo starts only in JOGAR.
	solo_button = Button.new()
	solo_button.hide()
	add_child(solo_button)
	_on_game_mode_changed(_game_mode)
	_refresh_external_buttons()


func _section(parent: Node, title: String, width: float) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = width
	var style := StyleBoxFlat.new()
	style.bg_color = Color(.055, .025, .13, .91)
	style.border_color = Color(.47, .29, .68, .35)
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var heading := _add_label(column, title, 12)
	heading.modulate = Color(.75, .62, .96)
	return column

func _write_game_mode(mode: String) -> void:
	if _session != null and _session.has_method("set_game_mode"):
		_session.set_game_mode(mode)
	_sync_battle_options()


func _sync_battle_options() -> void:
	if is_instance_valid(_br_options_row):
		_br_options_row.visible = _game_mode == "battle_royale"
		_br_difficulty_option.text = "BOTS: " + {"easy":"FÁCIL", "normal":"NORMAL", "hard":"DIFÍCIL"}.get(_br_difficulty, "NORMAL")
		_br_players_option.text = "JOGADORES: %d" % _br_max_players
		_br_bots_option.text = "BOTS ADICIONAIS: %d" % _br_bots
	get_tree().set_meta("br_difficulty", _br_difficulty)
	if _session != null and not _session.is_in_room() and _session.has_method("set_battle_options"):
		_session.set_battle_options({"difficulty": _br_difficulty, "bot_count": _br_bots, "max_players": _br_max_players})


func _select_game_mode(mode: String) -> void:
	if _busy or _changing_scene or not mode in ["explore", "zombies", "pvp", "battle_royale"]:
		return
	if _session != null and _session.is_in_room():
		return
	_on_game_mode_changed(mode)
	_write_game_mode(_game_mode)


func _on_game_mode_changed(mode: String) -> void:
	_game_mode = mode if mode in ["explore", "zombies", "pvp", "battle_royale"] else "explore"
	if not is_instance_valid(explore_mode_button):
		return
	explore_mode_button.set_pressed_no_signal(_game_mode == "explore")
	zombie_mode_button.set_pressed_no_signal(_game_mode == "zombies")
	pvp_mode_button.set_pressed_no_signal(_game_mode == "pvp")
	br_mode_button.set_pressed_no_signal(_game_mode == "battle_royale")
	_sync_battle_options()
	if is_instance_valid(_pvp_options):_pvp_options.set_mode(_game_mode)
	if is_instance_valid(_pvp_open): _pvp_open.visible = _game_mode == "pvp"
	mode_hint_label.text = "Modo cooperativo: sobreviva às ondas com seus aliados." if _game_mode == "zombies" \
			else "Explore o mapa livremente."
	if _game_mode == "battle_royale": mode_hint_label.text = "Configure antes de criar a sala. Limite total: 32 participantes."
	if _game_mode == "pvp": mode_hint_label.text = "De 2 a 32 jogadores humanos. Sem bots."
	if is_instance_valid(solo_button):
		solo_button.text = "Zumbis solo" if _game_mode == "zombies" else "Jogar solo"
		solo_button.disabled = _game_mode == "pvp"


func _allow_external_mode() -> bool:
	return _external_available


func _add_label(parent: Node, text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


func _wrapped_label(parent: Node, text: String, font_size: int) -> Label:
	var label := _add_label(parent, text, font_size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _new_input(placeholder: String, max_length: int) -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = placeholder
	field.max_length = max_length
	field.custom_minimum_size.y = 40
	field.add_theme_font_size_override("font_size", 14)
	field.virtual_keyboard_enabled = true
	field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT
	return field


func _new_button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	# 48 px: alvo de toque confortável no celular.
	button.custom_minimum_size.y = 48
	button.add_theme_font_size_override("font_size", 14)
	button.mouse_entered.connect(func():
		if is_instance_valid(_lobby_audio): _lobby_audio.play("hover"))
	button.pressed.connect(func():
		if is_instance_valid(_lobby_audio): _lobby_audio.play("select"))
	button.pressed.connect(action)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(.12, .068, .23, .96) if state == "normal" else Color(.20, .13, .30, .96)
		if state == "pressed": style.bg_color = Color(.15, .075, .035, .98)
		if state == "disabled": style.bg_color = Color(.07, .04, .12, .7)
		style.border_color = Color(.48, .30, .73, .7)
		style.set_border_width_all(1)
		style.set_corner_radius_all(5)
		style.content_margin_left = 8
		style.content_margin_right = 8
		button.add_theme_stylebox_override(state, style)
	button.add_theme_color_override("font_pressed_color", Color(1.0, .80, .21))
	button.add_theme_color_override("font_disabled_color", Color(.53, .47, .63))
	return button


func _select_mode(mode: String) -> void:
	if _busy or not mode in ["lan", "online", "direct"]:
		return
	if _mode == "lan" and mode != "lan":
		_stop_lan_search()
	_mode = mode
	_lan_address_clock = 0.0
	set_process(mode == "lan" and _online_active)
	lan_section.visible = mode == "lan"
	online_section.visible = mode == "online"
	direct_section.visible = mode == "direct"
	lan_tab.set_pressed_no_signal(mode == "lan")
	online_tab.set_pressed_no_signal(mode == "online")
	direct_tab.set_pressed_no_signal(mode == "direct")
	_hide_keyboard()
	if mode != "online": _cancel_health_probe()
	if mode == "lan":
		status_label.text = "Rede local · até 32 jogadores, sem digitar IP."
		_start_lan_search()
	elif mode == "direct":
		status_label.text = "VPN / IP direto · um celular hospeda e até 31 amigos entram."
	elif _session != null:
		status_label.text = _session.service_status()


func _process(delta: float) -> void:
	if not _online_active or _mode != "lan" or _busy or _changing_scene:
		return
	_lan_address_clock += maxf(delta, 0.0)
	if _lan_address_clock < ADDRESS_REFRESH_INTERVAL:
		return
	_lan_address_clock = fmod(_lan_address_clock, ADDRESS_REFRESH_INTERVAL)
	var before: String = lan_addresses_label.text
	_update_lan_addresses()
	var changed: bool = before != lan_addresses_label.text
	if not _lan_scan_running:
		_start_lan_search(true)
	if changed and _lan_scan_running and _session != null and _session.has_method("refresh_lan_servers"):
		_session.refresh_lan_servers()


func _update_lan_addresses() -> void:
	var addresses: Array = []
	if _session != null and _session.has_method("get_lan_addresses"):
		addresses = _session.get_lan_addresses()
	var clean := PackedStringArray()
	for address in addresses:
		if address is String and str(address).is_valid_ip_address():
			clean.append(str(address))
	lan_addresses_label.text = "IP detectado: " + ", ".join(clean) if not clean.is_empty() 			else "Nenhum IP local foi detectado. Ative o Wi-Fi ou conecte-se a um hotspot."


func _start_lan_search(preserve_status: bool = false) -> void:
	if not _online_active or _mode != "lan" or _changing_scene or _busy:
		return
	_update_lan_addresses()
	if _session == null or not _session.has_method("start_lan_browser"):
		lan_scan_label.text = "Descoberta local indisponível nesta instalação."
		return
	var prior_status: String = status_label.text
	if not _lan_scan_running:
		_lan_scan_running = true
		lan_scan_label.text = "Iniciando busca local…"
		var error: Error = _session.start_lan_browser()
		if error != OK:
			_lan_scan_running = false
			lan_scan_label.text = "Não foi possível buscar salas nesta rede: %s." % error_string(error)
		elif lan_scan_label.text == "Iniciando busca local…":
			# O serviço pode emitir um diagnóstico de interface durante a abertura.
			lan_scan_label.text = "Busca automática ativa. As salas aparecem quando um aparelho hospeda."
	if _session.has_method("get_lan_servers"):
		_on_lan_servers_changed(_session.get_lan_servers())
	if preserve_status:
		status_label.text = prior_status


func _stop_lan_search() -> void:
	_lan_scan_running = false
	if is_instance_valid(_session) and _session.has_method("stop_lan_browser"):
		_session.stop_lan_browser()


func _refresh_lan() -> void:
	if _busy or _mode != "lan" or _changing_scene:
		return
	_start_lan_search()
	if _session != null and _session.has_method("refresh_lan_servers"):
		_session.refresh_lan_servers()
	lan_scan_label.text = "Atualizando salas na rede local…"


func _on_lan_diagnostic(message: String) -> void:
	if _mode == "lan" and not _changing_scene and not _busy:
		lan_scan_label.text = message


func _on_lan_servers_changed(servers: Array) -> void:
	var clean: Array = []
	var seen: Dictionary = {}
	for item in servers:
		if clean.size() >= 32:
			break
		if not item is Dictionary:
			continue
		var address: String = str(item.get("ip", ""))
		var port_value: Variant = item.get("port", 0)
		var count_value: Variant = item.get("count", 0)
		if not address.is_valid_ip_address() or not port_value is int or not count_value is int:
			continue
		var port: int = int(port_value)
		var count: int = int(count_value)
		var capacity_value: Variant = item.get("max", item.get("max_players", 32))
		if not capacity_value is int:
			continue
		var capacity := int(capacity_value)
		if port < 1 or port > 65535 or (capacity < 2 or capacity > 32) or count < 1 or count > capacity or str(item.get("version", "")) != LAN_VERSION:
			continue
		var key: String = address + ":" + str(port)
		if seen.has(key):
			continue
		seen[key] = true
		var display_name := str(item.get("name", "Sala local")).replace("\n", " ").replace("\r", " ").strip_edges().left(40)
		if display_name.is_empty():
			display_name = "Sala local"
		clean.append({"name": display_name, "ip": address, "port": port, "count": count,
			"max": capacity, "max_players": capacity, "version": LAN_VERSION})
	clean.sort_custom(func(a: Dictionary, b: Dictionary): return str(a.ip) + ":" + str(a.port) < str(b.ip) + ":" + str(b.port))
	_lan_servers = clean
	var signature: String = JSON.stringify(clean)
	if signature == _lan_list_signature:
		return
	_lan_list_signature = signature
	for child in lan_servers_list.get_children():
		lan_servers_list.remove_child(child)
		child.queue_free()
	_lan_join_buttons.clear()
	for server in clean:
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", _server_panel_style())
		lan_servers_list.add_child(panel)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		panel.add_child(row)
		var details := VBoxContainer.new()
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(details)
		var title := _add_label(details, "%s · %d / %d" % [str(server.name), int(server.count), int(server.get("max", 32))], 19)
		title.clip_text = true
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_add_label(details, "%s:%d" % [str(server.ip), int(server.port)], 12)
		var entry: Dictionary = server.duplicate()
		var join := _new_button("Cheio" if int(server.count) >= int(server.get("max", 32)) else "Entrar", func(): _join_lan(entry))
		join.custom_minimum_size.x = 64
		join.disabled = _busy or int(server.count) >= int(server.get("max", 32))
		row.add_child(join)
		_lan_join_buttons.append(join)
	lan_empty_label.visible = clean.is_empty()


func _server_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.065, 0.13, 0.18)
	style.set_corner_radius_all(10)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style


func _host_lan() -> void:
	if _busy or _changing_scene or _session == null:
		return
	_stop_lan_search()
	_set_busy(true)
	status_label.text = "Criando servidor local neste aparelho…"
	_write_game_mode(_game_mode)
	_handle_connect_error(_session.host_lan("Horda zumbi" if _game_mode == "zombies" else "Sala local"))


func _join_lan(server: Dictionary) -> void:
	if _busy or _changing_scene or _session == null or int(server.get("count", 6)) >= 32:
		return
	var target: String = str(server.get("ip", "")) + ":" + str(server.get("port", 0))
	var discovered := false
	for entry in _lan_servers:
		if str(entry.ip) + ":" + str(entry.port) == target:
			discovered = true
			break
	if not discovered:
		return
	_stop_lan_search()
	_set_busy(true)
	status_label.text = "Entrando na sala local %s…" % str(server.get("name", "Sala local"))
	_handle_connect_error(_session.connect_lan(str(server.ip), int(server.port)))


func _load_direct_preferences() -> void:
	var config := ConfigFile.new()
	if config.load(DIRECT_PREFERENCES) == OK:
		server_input.text = str(config.get_value("direct", "ip", "")).left(64)
		var port: int = clampi(int(config.get_value("direct", "port", 7000)), 1, 65535)
		port_input.text = str(port)


func _save_direct_preferences() -> void:
	var config := ConfigFile.new()
	config.load(DIRECT_PREFERENCES)
	if _direct_address_is_valid():
		config.set_value("direct", "ip", server_input.text.strip_edges())
	config.set_value("direct", "port", _direct_port())
	config.save(DIRECT_PREFERENCES)


func _direct_port() -> int:
	var value := port_input.text.strip_edges()
	if value.is_empty() or not value.is_valid_int():
		return -1
	for character in value:
		if character < "0" or character > "9":
			return -1
	var port := int(value)
	return port if port >= 1 and port <= 65535 else -1


func _direct_address_is_valid() -> bool:
	return server_input.text.strip_edges().is_valid_ip_address()


func _host_direct() -> void:
	if _busy or _session == null:
		return
	if _direct_port() < 1:
		status_label.text = "Digite uma porta UDP entre 1 e 65535."
		port_input.grab_focus()
		return
	_save_direct_preferences()
	_set_busy(true)
	status_label.text = "Abrindo sala neste celular…"
	_write_game_mode(_game_mode)
	_handle_connect_error(_session.host_direct(_direct_port()))


func _join_direct() -> void:
	if _busy or _session == null:
		return
	if not _direct_address_is_valid():
		status_label.text = "Digite o IP da VPN do jogador que está hospedando."
		server_input.grab_focus()
		return
	if _direct_port() < 1:
		status_label.text = "Digite uma porta UDP entre 1 e 65535."
		port_input.grab_focus()
		return
	_save_direct_preferences()
	_set_busy(true)
	status_label.text = "Conectando ao IP %s…" % server_input.text.strip_edges()
	_handle_connect_error(_session.connect_direct(server_input.text.strip_edges(), _direct_port()))


func _health_url() -> String:
	if _session == null:
		return ""
	var service: String = str(_session.service_url)
	if not service.begins_with("wss://") and not service.begins_with("ws://"):
		return ""
	var authority := service.get_slice("://", 1).get_slice("/", 0)
	if authority.is_empty():
		return ""
	return ("https://" if service.begins_with("wss://") else "http://") + authority + "/health"


func _verify_public_server() -> void:
	if _health_probe_active:
		_cancel_health_probe()
		status_label.text = "Verificação cancelada."
		return
	if _busy or _changing_scene:
		return
	var url := _health_url()
	if url.is_empty():
		status_label.text = "O endereço do serviço público não está configurado."
		return
	_cancel_health_probe()
	_health_request = HTTPRequest.new()
	_health_request.name = "PublicHealthRequest"
	_health_request.timeout = 25.0
	_health_request.body_size_limit = 8192
	_health_request.request_completed.connect(_on_public_health_completed)
	add_child(_health_request)
	_health_probe_active = true
	_external_available = false
	_refresh_external_buttons()
	status_label.text = "Verificando servidor público…"
	var error: Error = _health_request.request(url, PackedStringArray(["Accept: application/json"]))
	if error != OK:
		_cancel_health_probe()
		status_label.text = "Não foi possível iniciar a verificação: %s." % error_string(error)


func _cancel_health_probe() -> void:
	_health_probe_active = false
	if is_instance_valid(_health_request):
		_health_request.cancel_request()
		_health_request.queue_free()
	_health_request = null
	_refresh_external_buttons()


func _public_health_message(response_code: int, body: PackedByteArray) -> String:
	_external_available = false
	if response_code != 200:
		return "O serviço respondeu HTTP %d. Aguarde o Render iniciar e tente novamente." % response_code
	var decoder := JSON.new()
	var payload: Variant = null
	if decoder.parse(body.get_string_from_utf8()) == OK:
		payload = decoder.data
	if not payload is Dictionary or str(payload.get("service", "")) != "Omega X" \
			or str(payload.get("protocol", "")) != "websocket-json" \
			or int(payload.get("max_players", 0)) != 32 or not bool(payload.get("online", false)):
		return "O endereço respondeu, mas não reconheci o servidor Omega X. Confira o deploy."
	if str(payload.get("version", "")) != LAN_VERSION:
		return "O servidor está na versão %s; este jogo usa %s. Atualize o serviço. Rede local e IP / VPN continuam disponíveis." % [str(payload.get("version", "?")), LAN_VERSION]
	if not bool(payload.get("features_012", false)):
		return "O servidor ainda não oferece os sistemas atuais da Alpha. Atualize o serviço; Rede local e IP / VPN continuam disponíveis."
	_external_available = true
	return "Servidor compatível confirmado. Crie ou entre em uma sala."


func _on_public_health_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if not _health_probe_active or _changing_scene:
		return
	_cancel_health_probe()
	_external_available = false
	status_label.text = _public_health_message(response_code, body) if result == HTTPRequest.RESULT_SUCCESS \
			else "Não consegui alcançar o servidor nesta rede (erro %d). Rede local e IP/VPN continuam disponíveis." % result
	_refresh_external_buttons()


func _on_code_changed(value: String) -> void:
	var clean := ""
	for character in value.to_upper():
		if (character >= "A" and character <= "Z") or (character >= "0" and character <= "9"):
			clean += character
	clean = clean.left(6)
	if clean != value:
		var caret := code_input.caret_column
		code_input.text = clean
		code_input.caret_column = mini(caret, clean.length())


func _create_room() -> void:
	if _busy or _session == null:
		return
	if not _allow_external_mode():
		return
	_set_busy(true)
	status_label.text = "Conectando ao servidor e criando sala…"
	_handle_connect_error(_session.connect_and_create())


func _join_room() -> void:
	if _busy or _session == null:
		return
	if not _allow_external_mode():
		return
	_on_code_changed(code_input.text)
	if code_input.text.length() != 6:
		status_label.text = "Digite o código de 6 letras ou números da sala."
		code_input.grab_focus()
		return
	_set_busy(true)
	status_label.text = "Conectando à sala %s…" % code_input.text
	_handle_connect_error(_session.connect_and_join(code_input.text))


func _public_room() -> void:
	if _busy or _session == null:
		return
	if not _allow_external_mode():
		return
	_set_busy(true)
	status_label.text = "Entrando na sala pública…"
	_handle_connect_error(_session.connect_public())


func _show_network_diagnostics() -> void:
	if _session != null and _session.has_method("network_diagnostics"):
		network_diagnostics_label.text = str(_session.network_diagnostics())
	else:
		network_diagnostics_label.text = "Diagnóstico detalhado indisponível nesta instalação."
	network_diagnostics_label.show()
	_diagnostics_dialog.popup_centered(Vector2i(610, 390))


func _handle_connect_error(error: Error) -> void:
	if error != OK:
		if _mode == "online": _external_available = false
		_set_busy(false)
		if error == ERR_UNCONFIGURED:
			status_label.text = _session.service_status()
		elif _session.has_method("connection_error_message"):
			status_label.text = str(_session.connection_error_message(error))
		else:
			status_label.text = "Não foi possível iniciar a conexão: %s." % error_string(error)
		if _mode == "lan":
			_start_lan_search(true)


func _set_busy(value: bool) -> void:
	_busy = value
	set_process(_online_active and _mode == "lan" and not value and not _changing_scene)
	for button in [create_button, join_button, public_button, verify_public_button, host_button, direct_join_button, lan_host_button, lan_refresh_button, lan_tab, online_tab, direct_tab, explore_mode_button, zombie_mode_button, pvp_mode_button, br_mode_button, _br_difficulty_option, _br_players_option, _br_bots_option]:
		button.disabled = value
	for index in _lan_join_buttons.size():
		_lan_join_buttons[index].disabled = value or int(_lan_servers[index].count) >= int(_lan_servers[index].get("max", 32))
	for field in [code_input, server_input, port_input]:
		field.editable = not value
	back_button.visible = value and (not is_instance_valid(_session) or not _session.is_in_room())
	_refresh_external_buttons()
	if value:
		for field in [code_input, server_input, port_input]:
			field.release_focus()
		_hide_keyboard()


func _on_connection_status(message: String) -> void:
	if not _changing_scene:
		status_label.text = message


func _on_room_joined(code: String) -> void:
	if _changing_scene:
		return
	_stop_lan_search()
	_read_battle_options()
	_set_busy(true)
	_ready_room.show()
	lan_section.hide()
	online_section.hide()
	direct_section.hide()
	_room_actions.show()
	_invite_hint.hide()
	status_label.text = "SALA " + code + " · CONECTADO"
	_refresh_room_social({})
	if bool(_session.match_running): _on_match_started()


func _on_match_started() -> void:
	if _changing_scene:
		return
	_changing_scene = true
	_stop_lan_search()
	_cancel_health_probe()
	get_tree().set_meta("omega_return_tab", "online")
	call_deferred("_open_game")


func _open_game() -> void:
	var error := Loader009.go(get_tree(), GAME_SCENE, "Preparando a partida e os personagens…")
	if error != OK:
		_changing_scene = false
		_session.leave_room("Não foi possível carregar o mapa.")
		_set_busy(false)
		status_label.text = "Não foi possível carregar o mapa: %s." % error_string(error)


func _on_room_left(reason: String) -> void:
	if not _changing_scene:
		_ready_room.hide()
		_room_actions.hide()
		_invite_hint.show()
		_party_title.text = "SUA EQUIPE"
		_refresh_party()
		_set_busy(false)
		_select_mode(_mode)
		status_label.text = reason if not reason.is_empty() else "Você saiu da sala."
		if _mode == "lan":
			_start_lan_search(true)


func _back_to_graphics() -> void:
	if _busy and not _session.is_in_room(): _cancel_pending()
	return_to_play.emit()


func _play_solo() -> void:
	var selected_mode: String = _game_mode
	_cancel_connection()
	_write_game_mode(selected_mode)
	if selected_mode == "battle_royale":
		get_tree().set_meta("br_bot_count", 25)
	Loader009.go(get_tree(), GAME_SCENE, "Preparando a partida…")


func _cancel_connection() -> void:
	_changing_scene = true
	set_process(false)
	_stop_lan_search()
	_cancel_health_probe()
	_hide_keyboard()
	if _session != null:
		_session.leave_room()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready() and _online_active:
		_back_to_graphics()


func _build_ready_room(parent: VBoxContainer) -> void:
	_ready_room = VBoxContainer.new()
	_ready_room.name = "ReadyRoom009"
	parent.add_child(_ready_room)
	var heading := HBoxContainer.new()
	_ready_room.add_child(heading)
	var chat_heading := _add_label(heading, "CONVERSA DA SALA", 11)
	chat_heading.modulate = Color(.76, .63, .95)
	_chat_label = RichTextLabel.new()
	_chat_label.name = "RoomChat"
	_chat_label.custom_minimum_size.y = 86
	_chat_label.bbcode_enabled = false
	_chat_label.scroll_following = true
	_chat_label.add_theme_font_size_override("normal_font_size", 13)
	_ready_room.add_child(_chat_label)
	var compose := HBoxContainer.new()
	_ready_room.add_child(compose)
	_chat_input = _new_input("Mensagem para a sala…", 180)
	_chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	compose.add_child(_chat_input)
	_chat_input.text_submitted.connect(func(_text: String): _send_chat())
	compose.add_child(_new_button("ENVIAR", _send_chat))
	_participants_dialog = Dialog016.new()
	_participants_dialog.title = "SALA · PARTICIPANTES E CONVITES"
	add_child(_participants_dialog)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(570, 330)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_participants_dialog.body.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	_players_column = VBoxContainer.new()
	content.add_child(_players_column)
	_invitation_column = VBoxContainer.new()
	content.add_child(_invitation_column)
	_ready_room.hide()


func _refresh_room_social(_data: Dictionary) -> void:
	if not is_instance_valid(_session) or not is_instance_valid(_players_column): return
	for child in _players_column.get_children():
		_players_column.remove_child(child)
		child.queue_free()
	var profiles: Array = _session.get_player_profiles()
	for profile in profiles:
		var row := HBoxContainer.new()
		_players_column.add_child(row)
		var id := int(profile.get("id", 0))
		var owner := " · ANFITRIÃO" if id == int(_session.room_owner) else ""
		var nick := _add_label(row, "%s · Nv.%d%s · equipe %d" % [str(profile.get("nick", "Jogador")), int(profile.get("level", 1)), owner, int(profile.get("squad_id", id))], 13)
		nick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if id != int(_session.peer_id):
			row.add_child(_new_button("+ AMIGO", func(): _session.add_friend(id)))
			var invite := _new_button("CONVIDAR", func(): _session.invite_squad(id))
			invite.disabled = _game_mode == "pvp"
			row.add_child(invite)
	var capacity := _br_max_players if _game_mode == "battle_royale" else 32
	if _game_mode == "pvp" and _session.has_method("get_pvp_options"):
		capacity = int(_session.get_pvp_options().get("max_players", 32))
	_party_title.text = "SUA EQUIPE · %d / %d" % [profiles.size(), capacity]
	_room_summary.text = "%s\n%d / %d jogadores\n%s" % [{"explore":"EXPLORAÇÃO", "zombies":"ONDAS DE ZUMBIS", "pvp":"PVP", "battle_royale":"BATTLE ROYALE"}.get(_game_mode, _game_mode), profiles.size(), capacity, "ANFITRIÃO" if int(_session.peer_id) == int(_session.room_owner) else "CONVIDADO"]
	if _game_mode == "battle_royale":
		_room_summary.text += "\n%d bots · %s" % [mini(_br_bots, 32 - profiles.size()), {"easy":"FÁCIL", "normal":"NORMAL", "hard":"DIFÍCIL"}.get(_br_difficulty, "NORMAL")]
	_room_participants.text = "PARTICIPANTES E CONVITES (%d)" % profiles.size()
	_refresh_start_permission()
	_refresh_party()


func _refresh_party() -> void:
	if is_instance_valid(_session): party_changed.emit(_session.get_player_profiles())


func set_online_active(active: bool) -> void:
	_online_active = active
	if not is_node_ready(): return
	if not active:
		_stop_lan_search()
		_cancel_health_probe()
		set_process(false)
	elif is_instance_valid(_session) and _session.is_in_room():
		_refresh_room_social({})
	elif not _busy:
		_select_mode(_mode)


func _refresh_external_buttons() -> void:
	for button in [create_button, join_button, public_button]:
		if is_instance_valid(button): button.disabled = _busy or not _external_available
	if is_instance_valid(_external_state):
		_external_state.text = "SERVIDOR DISPONÍVEL" if _external_available else "SERVIDOR INDISPONÍVEL"
	if is_instance_valid(verify_public_button):
		verify_public_button.disabled = _busy
		verify_public_button.text = "CANCELAR VERIFICAÇÃO" if _health_probe_active else "VERIFICAR SERVIDOR"


func _cancel_pending() -> void:
	_cancel_health_probe()
	if is_instance_valid(_session) and not _session.is_in_room(): _session.leave_room()
	_set_busy(false)
	if _online_active: _select_mode(_mode)


func _leave_room() -> void:
	if is_instance_valid(_session): _session.leave_room()


func get_ui_controls() -> Array[Control]:
	var result: Array[Control] = []
	for control in find_children("*", "Control", true, false):
		if control is BaseButton or control is LineEdit or control is HSlider:
			result.append(control)
	return result

func _refresh_start_permission() -> void:
	if not is_instance_valid(_session) or not is_instance_valid(_start_match_button):
		return
	_start_match_button.disabled = int(_session.peer_id) != int(_session.room_owner)
	var is_room_owner:=int(_session.peer_id)==int(_session.room_owner)
	if is_room_owner and _game_mode=="pvp" and is_instance_valid(_pvp_options):_start_match_button.disabled=not _pvp_options.is_valid_start()
	_start_match_button.text = ("INICIAR PARTIDA" if not _start_match_button.disabled else "CONFIGURE AS EQUIPES / AGUARDE JOGADORES") if is_room_owner else "AGUARDANDO O ANFITRIÃO"


func _send_chat() -> void:
	if not _chat_input.text.strip_edges().is_empty():
		_session.send_chat(_chat_input.text)
		_chat_input.clear()


func _on_chat(data: Dictionary) -> void:
	_chat_label.append_text(str(data.get("nick", "")) + ": " + str(data.get("text", "")) + "\n")


func _on_squad_invite(data: Dictionary) -> void:
	var row := HBoxContainer.new()
	_invitation_column.add_child(row)
	_add_label(row, str(data.nick) + " convidou você para a equipe", 16)
	var invitation := int(data.id)
	row.add_child(_new_button("Aceitar", func(): _session.respond_squad_invite(invitation, true); row.queue_free()))
	row.add_child(_new_button("Recusar", func(): _session.respond_squad_invite(invitation, false); row.queue_free()))


func _read_battle_options() -> void:
	if not is_instance_valid(_session) or not _session.has_method("get_battle_options"): return
	var options: Dictionary = _session.get_battle_options()
	_br_max_players = int(options.get("max_players", 32))
	_br_bots = int(options.get("bot_count", 0))
	_br_difficulty = str(options.get("difficulty", "normal"))
	_sync_battle_options()


func get_active_dialog() -> Control:
	for dialog in [_pvp_dialog, _participants_dialog, _diagnostics_dialog]:
		if is_instance_valid(dialog) and dialog.visible: return dialog
	return null


func _hide_keyboard() -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()
