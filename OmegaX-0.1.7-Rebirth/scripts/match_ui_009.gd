class_name OmegaMatchUI
extends Control
## Interface da partida 0.0.9. O feed é obrigatório e não entra no registro ocultável.

signal emote_requested(id: String)
signal respawn_requested
signal spectate_requested(direction: int)
signal marker_requested(position: Vector3)
signal marker_cancel_requested
signal revive_requested(peer_id: int)
signal lobby_requested
signal replay_requested
signal death_overlay_opened

class SkullCounterGlyph extends Control:
	const Glyph = preload("res://scripts/skull_glyph_015.gd")
	func _draw() -> void:
		Glyph.draw_glyph(self, size * 0.5, minf(size.x / 54.0, size.y / 40.0), Color("BF82FF"))

const StormRules = preload("res://network/storm_rules_012.gd")
const StormRain = preload("res://scripts/storm_rain_013.gd")
const EventAudio = preload("res://scripts/event_audio_014.gd")
const CompassScript = preload("res://scripts/navigation_compass_011.gd")
const LayoutScript011 = preload("res://scripts/hud_layout.gd")
const MinimapScript = preload("res://scripts/minimap_009.gd")
const Settings = preload("res://scripts/user_settings.gd")
const Profile = preload("res://scripts/profile_009.gd")
const EmoteButton = preload("res://scripts/emote_button_011.gd")
const Cosmetics = preload("res://scripts/cosmetic_catalog.gd")
const EliminationNotice = preload("res://scripts/elimination_notification_015.gd")
const SpectatorOverlay = preload("res://scripts/spectator_overlay_012.gd")
const ResultPanel = preload("res://scripts/match_results_012.gd")
const PANEL_COLOR := Color(0.035, 0.045, 0.07, 0.58)
const GOLD := Color(1.0, 0.72, 0.22)
var minimap: Control
var compass: Control
var _player: Node3D
var _terrain: Node3D
var _online_world: Node
var _session: Node
var _layout: RefCounted
var _widgets: Dictionary = {}
var _interactive: Array[Control] = []
var _feed_panel: PanelContainer
var _feed_label: RichTextLabel
var _feed: Array[Dictionary] = []
var _chat_panel: PanelContainer
var _chat_messages: RichTextLabel
var _chat_input: LineEdit
var _chat_toggle: Button
var _chat_open := false
var _chat_history: Array[String] = []
var _stats_label: Label
var _living_label: Label
var _stats_skull: Control
var _fps_label: Label
var _emote_panel: PanelContainer
var _emote_open := false
var _squad_panel: PanelContainer
var _squad_list: VBoxContainer
var _squad_scroll: ScrollContainer
var _squad_open := false
var _squad_signature := ""
var _death_panel: PanelContainer
var _death_title: Label
var _death_detail: Label
var _respawn_button: Button
var _previous_button: Button
var _next_button: Button
var _invite_panel: PanelContainer
var _invite_label: Label
var _invite: Dictionary = {}
var _stats: Dictionary = {"kills": 0, "zombie_kills": 0, "xp": 0, "level": 1, "alive": true, "downed": false}
var _refresh := 0.0
var _time := 0.0
var _touch_id := -99
var _touch_origin := Vector2.ZERO
var _touch_control: Control
var _touch_cancelled := false
var _touch_scroll_origin := 0
var _touch_in_squad := false
var _configured := false
var _was_paused := false
var _map_toggle: Button
var _map_open := true
var _spectate_row: HBoxContainer
var _language := "pt"
var _mode_signature := ""
var _stats_signature := ""
var _emote_column: Control
var _emote_owned_signature := ""
var _last_fps := -1
var _fps_enabled := false
var _death_overlay: Control
var _death_center: CenterContainer
var _death_column: VBoxContainer
var _death_lobby: Button
var _death_replay: Button
var _results: Control
var _terminal_result := false
var _victory_hidden: Dictionary = {}
var _flight_state: Dictionary = {}
var _death_reflow_pending := false
var _game_hud: Node
var _spectator_overlay: Control
var _spectator_state: Dictionary = {}
var _storm_state: Dictionary = {}
# 0.2.2: alertas sonoros da tempestade (zona se formando, começando a fechar,
# tique nos últimos 5 s antes de fechar).
var _storm_alert_state := ""
var _storm_alert_phase := -1
var _storm_tick_second := -1
var storm_alerts_played: Array[StringName] = []
var _storm_label: Label
var _elimination_notice: Control
var _seen_eliminations: Dictionary = {}
var _elimination_sequences: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_language = str(Settings.get_value("language", "pt"))
	_build()
	_build_patch_overlays()
	resized.connect(_place)
	_place()


func configure(player: Node3D, terrain: Node3D, online_world: Node, session: Node, layout: RefCounted = null) -> void:
	_player = player
	_terrain = terrain
	_online_world = online_world
	_session = session
	_layout = layout
	_configured = true
	if not is_node_ready():
		await ready
	minimap.configure(player, terrain, online_world, session)
	compass.configure(player, minimap)
	if _layout != null:
		_register_layout()
		if not _layout.changed.is_connected(_on_layout_changed):
			_layout.changed.connect(_on_layout_changed)
	if is_instance_valid(_session):
		_connect_optional(_session, "chat_message_received", _on_chat)
		_connect_optional(_session, "feed_event", _on_feed)
		_connect_optional(_session, "marker_received", minimap.set_marker)
		_connect_optional(_session, "squad_invite_received", _on_invite)
		_connect_optional(_session, "social_updated", _on_social)
		_connect_optional(_session, "snapshot_received", _on_player_snapshot)
	if is_instance_valid(_online_world):
		_connect_optional(_online_world, "match_stats_changed", set_match_stats)
		_connect_optional(_online_world, "lifecycle_changed", set_match_stats)
	if is_instance_valid(_online_world) and _online_world.has_method("get_match_stats"):
		set_match_stats(_online_world.get_match_stats())
	_refresh_squad()
	for sibling in get_parent().get_children():
		if sibling != self and sibling.has_method("set_external_death_ui"):
			sibling.set_external_death_ui(true)
		if sibling != self and sibling.has_method("set_flight_status"):
			_game_hud = sibling
			_connect_optional(_game_hud, "inventory_open_changed", _sync_inventory_emote_visibility)
	_place()


func _connect_optional(source: Object, signal_name: String, callback: Callable) -> void:
	if source.has_signal(signal_name) and not source.is_connected(signal_name, callback):
		source.connect(signal_name, callback)


func _tr(pt: String, en: String) -> String:
	return en if _language == "en" else pt


func _setting(key: String, fallback: Variant) -> Variant:
	return Settings.get_value(key, fallback)


func _game_mode() -> String:
	if is_instance_valid(_session):
		var mode: Variant = _session.get("game_mode")
		if mode is String and mode in ["explore", "zombies", "pvp", "battle_royale"]:
			return mode
	return str(get_tree().get_meta("game_mode", "explore"))


func _in_room() -> bool:
	return is_instance_valid(_session) and _session.has_method("is_in_room") and bool(_session.is_in_room())


func _social_enabled() -> bool:
	# Feed belongs to competitive modes, including a solo battle against bots.
	return _game_mode() == "battle_royale" or (_game_mode() == "pvp" and _in_room())


func _chat_enabled() -> bool:
	return _in_room()


func _panel(parent: Node) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := HudStyle.box(PANEL_COLOR, 12, HudStyle.EDGE, 1).duplicate() as StyleBoxFlat
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	return panel


func _button(parent: Node, caption: String, callback: Callable, round_emote: bool = false) -> Button:
	var button: Button = EmoteButton.new() if round_emote else Button.new()
	button.text = caption
	button.custom_minimum_size.y = 42
	button.add_theme_font_size_override("font_size", 13)
	if not round_emote:
		_apply_glass_button(button)
	button.mouse_entered.connect(func(): EventAudio.play_ui(self, &"ui_hover"))
	button.pressed.connect(func():
		EventAudio.play_ui(self, &"ui_confirm")
		callback.call())
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(button)
	_interactive.append(button)
	return button


static func _apply_glass_button(button: Button) -> void:
	# Pílula de vidro: mesmo visual do HUD 0.1.7 em todos os botões da partida.
	var states := {"normal": HudStyle.box(HudStyle.GLASS, 21, HudStyle.EDGE, 1),
		"hover": HudStyle.box(Color(0.08, 0.10, 0.15, 0.58), 21, Color(1, 1, 1, 0.26), 1),
		"pressed": HudStyle.box(Color(1, 1, 1, 0.85), 21, Color(1, 1, 1, 0.95), 1),
		"focus": StyleBoxEmpty.new(),
		"disabled": HudStyle.box(Color(0.03, 0.04, 0.06, 0.25), 21, Color(1, 1, 1, 0.06), 1)}
	for state in states:
		var style: StyleBox = states[state].duplicate()
		if style is StyleBoxFlat:
			(style as StyleBoxFlat).content_margin_left = 14
			(style as StyleBoxFlat).content_margin_right = 14
		button.add_theme_stylebox_override(state, style)
	button.add_theme_color_override("font_color", HudStyle.TEXT)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color(0.05, 0.06, 0.09))


func _label(parent: Node, caption: String, font_size: int = 14) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _build() -> void:
	_feed_panel = _panel(self)
	_feed_panel.name = "MandatoryKillFeed"
	_feed_panel.set_meta("normal_style",_feed_panel.get_theme_stylebox("panel"))
	_feed_label = RichTextLabel.new()
	_feed_label.bbcode_enabled = false
	_feed_label.scroll_active = false
	_feed_label.add_theme_constant_override("outline_size",3)
	_feed_label.add_theme_color_override("font_outline_color",Color(0.02,0.015,0.035,0.9))
	_feed_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed_label.add_theme_font_size_override("normal_font_size", 12)
	_feed_panel.add_child(_feed_label)
	_feed_panel.hide()
	_chat_toggle = _button(self, _tr("CHAT", "CHAT"), func(): set_chat_visible(not _chat_open))
	_widgets["chat_toggle"] = _chat_toggle
	_chat_panel = _panel(self)
	_chat_panel.name = "MatchChat"
	_chat_panel.z_index = 80
	var chat_column := VBoxContainer.new()
	_chat_panel.add_child(chat_column)
	_label(chat_column, _tr("CHAT DA PARTIDA", "MATCH CHAT"), 13)
	_chat_messages = RichTextLabel.new()
	_chat_messages.bbcode_enabled = false
	_chat_messages.scroll_following = true
	_chat_messages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chat_messages.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chat_messages.add_theme_font_size_override("normal_font_size", 13)
	chat_column.add_child(_chat_messages)
	var chat_row := HBoxContainer.new()
	chat_column.add_child(chat_row)
	_chat_input = LineEdit.new()
	_chat_input.placeholder_text = _tr("Mensagem…", "Message…")
	_chat_input.max_length = 160
	_chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_input.custom_minimum_size.y = 42
	_chat_input.text_submitted.connect(func(_text: String): _send_chat())
	_chat_input.focus_entered.connect(_update_input_block)
	_chat_input.focus_exited.connect(_update_input_block)
	chat_row.add_child(_chat_input)
	_interactive.append(_chat_input)
	_button(chat_row, _tr("Enviar", "Send"), _send_chat)
	_widgets["chat"] = _chat_panel
	_chat_panel.hide()
	var stats_panel := _panel(self)
	var stats_style: StyleBoxFlat = stats_panel.get_theme_stylebox("panel").duplicate()
	stats_style.set_content_margin_all(5)
	stats_panel.add_theme_stylebox_override("panel", stats_style)
	var stats_row := HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 3)
	stats_panel.add_child(stats_row)
	_living_label = _label(stats_row, "", 12)
	_living_label.clip_text = true
	_living_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stats_skull = SkullCounterGlyph.new()
	_stats_skull.name = "EliminationCounterSkull"
	_stats_skull.custom_minimum_size = Vector2(18, 18)
	_stats_skull.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_row.add_child(_stats_skull)
	_stats_label = _label(stats_row, "", 12)
	_stats_label.clip_text = false
	_widgets["match_stats"] = stats_panel
	_fps_label = _label(self, "", 12)
	_widgets["fps"] = _fps_label
	var emote_button := _button(self, "", func():
		if is_instance_valid(_game_hud) and _game_hud.has_method("is_inventory_open") and _game_hud.is_inventory_open(): return
		_emote_open = not _emote_open
		if _emote_open:
			_refresh_emotes()
		_emote_panel.visible = _emote_open
		_update_input_block(), true)
	_widgets["emote_button"] = emote_button
	_emote_panel = _panel(self)
	_emote_column = preload("res://scripts/emote_wheel_016.gd").new()
	_emote_panel.add_child(_emote_column)
	_interactive.append_array(_emote_column.get_controls())
	_emote_column.selected.connect(func(id: String):
		_emote_open = false
		_emote_panel.hide()
		_update_input_block()
		emote_requested.emit(id))
	_emote_column.closed.connect(func():
		_emote_open = false
		_emote_panel.hide()
		_update_input_block())
	_emote_panel.hide()
	var squad_button := _button(self, _tr("EQUIPE", "SQUAD"), func():
		_squad_open = not _squad_open
		_squad_panel.visible = _squad_open
		_refresh_squad()
		_update_input_block())
	_widgets["squad_button"] = squad_button
	_squad_panel = _panel(self)
	var squad_scroll := ScrollContainer.new()
	_squad_scroll = squad_scroll
	squad_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_squad_panel.add_child(squad_scroll)
	_squad_list = VBoxContainer.new()
	_squad_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_squad_list.add_theme_constant_override("separation", 6)
	squad_scroll.add_child(_squad_list)
	_squad_panel.hide()
	_death_overlay = Control.new()
	_death_overlay.name = "DeathOverlay012"
	_death_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_death_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death_overlay.z_index = 120
	add_child(_death_overlay)
	_death_center = CenterContainer.new()
	_death_center.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_death_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death_overlay.add_child(_death_center)
	_death_center.minimum_size_changed.connect(_queue_death_reflow)
	_death_panel = _panel(_death_center)
	_death_panel.name = "DeathPanel012"
	_death_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_death_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var death_column := VBoxContainer.new()
	_death_column = death_column
	death_column.add_theme_constant_override("separation", 10)
	_death_panel.add_child(death_column)
	_death_title = _label(death_column, "", 22)
	_death_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_death_title.add_theme_color_override("font_color", GOLD)
	_death_detail = _label(death_column, "", 13)
	_death_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var spectate_row := HBoxContainer.new()
	_spectate_row = spectate_row
	death_column.add_child(spectate_row)
	_previous_button = _button(spectate_row, _tr("‹ Anterior", "‹ Previous"), func(): spectate_requested.emit(-1))
	_previous_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next_button = _button(spectate_row, _tr("Próximo ›", "Next ›"), func(): spectate_requested.emit(1))
	_next_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_respawn_button = _button(death_column, _tr("RENASCER", "RESPAWN"), func():
		# A autoridade decide se o pedido pode ser atendido. Um clique não trava
		# o botão para sempre caso uma confirmação de rede seja perdida.
		respawn_requested.emit())
	_respawn_button.custom_minimum_size.y = 52
	_respawn_button.add_theme_font_size_override("font_size", 19)
	var death_actions := HBoxContainer.new()
	death_column.add_child(death_actions)
	_death_lobby = _button(death_actions, _tr("VOLTAR AO LOBBY", "RETURN TO LOBBY"), func(): lobby_requested.emit())
	_death_lobby.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_death_replay = _button(death_actions, _tr("JOGAR NOVAMENTE", "PLAY AGAIN"), func(): replay_requested.emit())
	_death_replay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_death_panel.hide()
	_death_overlay.hide()
	_invite_panel = _panel(self)
	var invite_column := VBoxContainer.new()
	_invite_panel.add_child(invite_column)
	_invite_label = _label(invite_column, "", 16)
	_invite_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var invite_row := HBoxContainer.new()
	invite_column.add_child(invite_row)
	_button(invite_row, _tr("Aceitar", "Accept"), func(): _respond_invite(true))
	_button(invite_row, _tr("Recusar", "Decline"), func(): _respond_invite(false))
	_invite_panel.hide()
	minimap = MinimapScript.new()
	minimap.name = "OmegaMinimap"
	add_child(minimap)
	minimap.marker_requested.connect(func(at: Vector3): marker_requested.emit(at))
	minimap.marker_cancel_requested.connect(func(): marker_cancel_requested.emit())
	compass = CompassScript.new()
	compass.name = "NavigationCompass011"
	add_child(compass)
	_widgets["compass"] = compass
	minimap.expanded_changed.connect(func(expanded: bool):
		EventAudio.play_ui(self, &"ui_confirm" if expanded else &"ui_back")
		# 0.2.0: mapa aberto fica acima do HUD; a bússola some para não cobrir o título.
		minimap.z_index = 100 if expanded else 0
		_place()
		_update_input_block())
	minimap.close_requested.connect(func(): set_map_visible(false))
	_map_toggle = _button(self, _tr("MAPA +", "MAP +"), func():
		if not _map_open:
			set_map_visible(true)
		else:
			minimap.toggle_zoom())
	_widgets["map_toggle"] = _map_toggle
	_widgets["minimap"] = minimap
	minimap.touch_blocker = _button_over_map
	_results = ResultPanel.new()
	_results.name = "MatchResults012"
	add_child(_results)
	_results.lobby_requested.connect(func(): lobby_requested.emit())
	_results.replay_requested.connect(func(): replay_requested.emit())
	_update_stats_text()


func _refresh_emotes() -> void:
	_emote_column.refresh()


func set_map_visible(value: bool) -> void:
	_map_open = value
	if not value and minimap.expanded:
		minimap.set_expanded(false)
	minimap.visible = value and (_layout == null or _layout.is_visible("minimap"))
	_map_toggle.text = _tr("MAPA −", "MAP −") if value else _tr("MAPA +", "MAP +")
	_update_input_block()


func _default_rectangles() -> Dictionary:
	var result := {}
	for id in ["minimap", "map_toggle", "chat_toggle", "chat", "match_stats", "fps", "emote_button", "squad_button", "compass"]:
		result[id] = LayoutScript011.default_rect(id, size)
	return result


func _register_layout() -> void:
	if _layout == null:
		return
	var captions := {"minimap": _tr("Minimapa", "Minimap"), "chat_toggle": _tr("Abrir chat", "Open chat"),
			"chat": _tr("Mensagens da partida", "Match messages"), "match_stats": _tr("Kills, XP e nível", "Kills, XP and level"),
			"fps": "FPS", "emote_button": "Emotes", "squad_button": _tr("Equipe e convites", "Squad and invitations"), "compass": _tr("Bússola", "Compass"), "map_toggle": _tr("Abrir/ampliar mapa", "Open/expand map")}
	var defaults := _default_rectangles()
	for id in defaults:
		_layout.register(id, captions[id], defaults[id], size)


func _sync_inventory_emote_visibility(_opened: bool = false) -> void:
	var inventory_open := is_instance_valid(_game_hud) and _game_hud.has_method("is_inventory_open") and bool(_game_hud.is_inventory_open())
	if inventory_open:
		_emote_open = false
		_emote_panel.hide()
	var allowed: bool = _layout == null or _layout.is_visible("emote_button")
	if _widgets.has("emote_button"):
		_widgets["emote_button"].visible = allowed and not inventory_open and not _terminal_result and not bool(_spectator_state.get("active",false)) and not get_tree().paused


func _on_layout_changed(_id: String) -> void:
	_place()


func _place() -> void:
	if _widgets.is_empty():
		return
	if _layout != null:
		_register_layout()
	var defaults := _default_rectangles()
	var ui_scale := size.y / 720.0
	_stats_label.add_theme_font_size_override("font_size", maxi(9, roundi(12 * ui_scale)))
	_living_label.add_theme_font_size_override("font_size", maxi(9, roundi(12 * ui_scale)))
	_fps_label.add_theme_font_size_override("font_size", maxi(9, roundi(12 * ui_scale)))
	_feed_label.add_theme_font_size_override("normal_font_size", maxi(9, roundi(12 * ui_scale)))
	for id in _widgets:
		var control: Control = _widgets[id]
		if control is Button:
			control.custom_minimum_size = Vector2.ZERO
			control.add_theme_font_size_override("font_size", maxi(10, roundi(14 * ui_scale)))
		var rect: Rect2 = _layout.get_rect(id, size) if _layout != null else defaults[id]
		if id == "minimap":
			minimap.set_collapsed_rect(rect)
		else:
			control.position = rect.position
			control.size = rect.size
		var enabled: bool = _layout == null or _layout.is_visible(id)
		control.visible = enabled
		control.modulate.a = _layout.get_opacity(id) if _layout != null else 1.0
	_sync_inventory_emote_visibility()
	_chat_toggle.visible = _chat_toggle.visible and _chat_enabled()
	_chat_panel.visible = _chat_enabled() and _chat_open and (_layout == null or _layout.is_visible("chat"))
	_widgets["squad_button"].visible = _widgets["squad_button"].visible and _in_room()
	minimap.visible = _map_open and (_layout == null or _layout.is_visible("minimap"))
	# 0.2.0: com o mapa ampliado ele fica por cima do HUD e a bússola some (cobria o título).
	minimap.z_index = 100 if minimap.expanded else 0
	if minimap.expanded: compass.visible = false
	_map_toggle.text = _tr("MAPA +", "MAP +") if not _map_open else _tr("MAPA −", "MAP −")
	_fps_enabled = bool(_setting("show_fps", false))
	_fps_label.visible = _fps_enabled and (_layout == null or _layout.is_visible("fps"))
	_refresh_feed()
	var factor := clampf(size.y / 720.0, 0.75, 1.5)
	var feed_rect := LayoutScript011.default_rect("feed", size)
	_feed_panel.position = feed_rect.position
	_feed_panel.size = feed_rect.size
	if _game_mode() == "battle_royale":
		var clean := StyleBoxEmpty.new()
		clean.set_content_margin_all(2)
		_feed_panel.add_theme_stylebox_override("panel",clean)
		var safe := LayoutScript011.safe_rect(size)
		var font_size := clampi(roundi(14*ui_scale),12,18)
		_feed_label.add_theme_font_size_override("normal_font_size",font_size)
		_feed_panel.position = safe.position+Vector2(8,152*ui_scale)
		_feed_panel.size = Vector2(minf(430*ui_scale,safe.size.x*0.38),font_size*4.2)
	else:
		_feed_panel.add_theme_stylebox_override("panel",_feed_panel.get_meta("normal_style"))
	# Keep the elimination feed below the actual CHAT/EQUIPE rectangles,
	# including saved HUD positions. The feed is not the chat message panel.
	var feed_top := _feed_panel.position.y
	for key in ["chat_toggle", "squad_button"]:
		var button: Control = _widgets.get(key)
		if is_instance_valid(button) and button.visible:
			var button_rect := Rect2(button.position, button.size)
			if button_rect.end.x > _feed_panel.position.x and button_rect.position.x < _feed_panel.position.x + _feed_panel.size.x:
				feed_top = maxf(feed_top, button_rect.end.y + 8.0 * factor)
	_feed_panel.position.y = feed_top
	_feed_panel.size.y = minf(_feed_panel.size.y, maxf(1.0, size.y - feed_top - 16.0))
	_chat_panel.size = Vector2(minf(440, size.x - 36), minf(260, size.y - 64))
	_chat_panel.position = (size - _chat_panel.size) * 0.5
	_emote_panel.size = Vector2(minf(440, size.x - 36), minf(450, size.y - 56))
	_emote_panel.position = (size - _emote_panel.size) * 0.5
	_squad_panel.size = Vector2(minf(380, size.x - 40), minf(390, size.y - 60))
	_squad_panel.position = (size - _squad_panel.size) * 0.5
	_place_death_panel()
	if _results != null and _results.is_node_ready():
		_results._place()
	_invite_panel.size = Vector2(minf(420, size.x - 36), 146)
	_invite_panel.position = Vector2((size.x - _invite_panel.size.x) * 0.5, 145 * factor)
	if _is_compact_victory(): _set_victory_widgets_hidden(true)
	_publish_reserved.call_deferred()


func _publish_reserved() -> void:
	if not is_inside_tree():
		return
	for sibling in get_parent().get_children():
		if sibling != self and sibling.has_method("_update_reserved_rects"):
			sibling._update_reserved_rects()


func get_reserved_rects() -> Array[Rect2]:
	var rectangles: Array[Rect2] = []
	for id in _widgets:
		var control: Control = _widgets[id]
		if control.is_visible_in_tree() and control.modulate.a > 0.01:
			rectangles.append(control.get_global_rect())
	for control in [_emote_panel, _squad_panel, _death_panel, _invite_panel]:
		if control.is_visible_in_tree():
			rectangles.append(control.get_global_rect())
	return rectangles


func set_chat_visible(value: bool) -> void:
	value = value and _chat_enabled()
	_chat_open = value
	_chat_panel.visible = value and (_layout == null or _layout.is_visible("chat"))
	_chat_toggle.text = _tr("OCULTAR", "HIDE") if value else "CHAT"
	if not value:
		_chat_input.release_focus()
		if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD): DisplayServer.virtual_keyboard_hide()
	_update_input_block()


func _send_chat() -> void:
	if not _chat_enabled():
		return
	var message := _chat_input.text.strip_edges().left(160)
	if message.is_empty():
		return
	if is_instance_valid(_session) and _session.has_method("is_in_room") and _session.is_in_room() and _session.has_method("send_chat"):
		_session.send_chat(message)
	else:
		_on_chat({"nick": _tr("Você", "You"), "text": message})
	_chat_input.clear()
	_chat_input.release_focus()
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD): DisplayServer.virtual_keyboard_hide()
	_update_input_block()


func _on_chat(data: Dictionary) -> void:
	if not _chat_enabled():
		return
	var nick := str(data.get("nick", _tr("Jogador", "Player"))).strip_edges().left(20)
	var message := str(data.get("text", "")).strip_edges().replace("\n", " ").left(160)
	if message.is_empty():
		return
	_chat_history.append(nick + ": " + message)
	while _chat_history.size() > 30:
		_chat_history.pop_front()
	_chat_messages.text = "\n".join(_chat_history)
	if not _chat_open:
		_chat_toggle.text = _tr("CHAT •", "CHAT •")


func _on_feed(data: Dictionary) -> void:
	notify_elimination(data)
	if not _social_enabled():
		return
	var message := str(data.get("text", "")).replace("\n", " ").left(160)
	var kind := str(data.get("kind", ""))
	if _game_mode() == "battle_royale" and kind in ["join","joined","leave","spawn"]: return
	var killer := str(data.get("killer", data.get("killer_nick",data.get("attacker", "")))).left(24)
	var victim := str(data.get("victim", data.get("victim_nick",data.get("nick", "")))).left(24)
	if _game_mode() == "battle_royale":
		if killer.length()>16:killer=killer.left(15)+"…"
		if victim.length()>16:victim=victim.left(15)+"…"
	match kind:
		"join", "joined":
			message = victim + _tr(" entrou na partida", " joined the match")
		"leave":
			message = victim + _tr(" saiu da partida", " left the match")
		"kill", "zombie_kill":
			message = killer + _tr(" eliminou ", " eliminated ") + (_tr("Zumbi", "Zombie") if kind == "zombie_kill" else victim)
		"downed":
			message = killer + _tr(" derrubou ", " knocked down ") + victim
		"revive":
			message = killer + _tr(" reviveu ", " revived ") + victim
		"spawn":
			message = victim + _tr(" renasceu", " respawned")
	if message.is_empty():
		return
	_feed.append({"text": message, "expires": _time + (6.0 if _game_mode() == "battle_royale" else 12.0)})
	while _feed.size() > (3 if _game_mode() == "battle_royale" else 5):
		_feed.pop_front()
	_refresh_feed()


func _refresh_feed() -> void:
	var lines := PackedStringArray()
	var battle := _game_mode() == "battle_royale"
	_feed_label.bbcode_enabled = battle
	for entry in _feed:
		var text := str(entry.text)
		if battle:
			var opacity := clampi(roundi(255*clampf((float(entry.expires)-_time)/0.8,0,1)),0,255)
			text = "[color=#FFFFFF%02X]"%opacity+text.replace("[","[lb]")+"[/color]"
		lines.append(text)
	var caption := "\n".join(lines)
	if _feed_label.text != caption:
		_feed_label.text = caption
	_feed_panel.visible = _social_enabled() and not _feed.is_empty()


func set_match_stats(data: Dictionary) -> void:
	if _terminal_result:
		return
	var changed := _stats_signature.is_empty()
	for key in data:
		if not _stats.has(key) or _stats[key] != data[key]:
			changed = true
	if not changed:
		return
	if not _stats_signature.is_empty():
		var leveled := int(data.get("level",_stats.get("level",1))) > int(_stats.get("level",1))
		var gained := int(data.get("xp",_stats.get("xp",0))) > int(_stats.get("xp",0))
		if leveled or gained: EventAudio.play_ui(self, &"level_up" if leveled else &"xp_gain")
	_stats.merge(data, true)
	_stats_signature = "initialized"
	var alive := bool(_stats.get("alive", true))
	if not alive and (_game_mode() == "battle_royale" or (_game_mode() == "pvp" and bool(_spectator_state.get("active",false)))):
		_respawn_button.hide()
		_spectate_row.hide()
		_death_overlay.hide()
		_death_panel.hide()
		_update_stats_text()
		_update_input_block()
		return
	var downed := bool(_stats.get("downed", false))
	var was_dead := _death_overlay.visible
	_death_panel.visible = not alive or downed
	_death_overlay.visible = not alive or downed
	if not alive or downed:
		if not was_dead:
			_close_conflicting_overlays()
			death_overlay_opened.emit()
		_emote_open = false
		_squad_open = false
		_emote_panel.hide()
		_squad_panel.hide()
		if minimap.expanded:
			minimap.set_expanded(false)
	if downed:
		_death_title.text = _tr("VOCÊ ESTÁ CAÍDO", "YOU ARE DOWN")
		_death_detail.text = _tr("Um aliado pode reviver você. Tempo: %ds", "An ally can revive you. Time: %ds") % ceili(float(_stats.get("downed_remaining", _stats.get("revive_remaining", 0))))
	else:
		_death_title.text = _tr("VOCÊ FOI ELIMINADO", "YOU WERE ELIMINATED")
		if _game_mode() == "battle_royale":
			var placement := int(_stats.get("placement", 0))
			_death_detail.text = (_tr("Colocação #%d\n", "Placement #%d\n") % placement if placement > 0 else "") + _tr("Sua eliminação é definitiva nesta partida.", "Your elimination is final for this match.")
		elif _social_enabled():
			var watched := str(_stats.get("spectating_nick", ""))
			_death_detail.text = (_tr("Espectando: ", "Watching: ") + watched + "\n" if not watched.is_empty() else "") + _tr("Observe outros jogadores ou escolha renascer.", "Watch other players or choose to respawn.")
		else:
			_death_detail.text = _tr("Toque em RENASCER para voltar à partida.", "Tap RESPAWN to return to the game.")
	var may_respawn := _game_mode() != "battle_royale" and bool(_stats.get("can_respawn", true)) and not bool(_stats.get("defeated", false))
	if not downed and not may_respawn and _game_mode() != "battle_royale":
		_death_detail.text = _tr("Suas tentativas terminaram. Veja o resultado ou inicie uma nova partida.", "No respawns remain. View the result or start a new match.")
	_respawn_button.visible = not downed and may_respawn
	var remaining := maxf(0.0, float(_stats.get("respawn_remaining", 0.0)))
	_respawn_button.disabled = bool(data.get("respawn_pending", false)) or remaining > 0.0
	_respawn_button.text = _tr("RENASCER", "RESPAWN")
	if remaining > 0.0 and may_respawn and not downed:
		_death_detail.text = _tr("Renascimento disponível em %ds.", "Respawn available in %ds.") % ceili(remaining)
	if may_respawn and not downed and int(_stats.get("respawns_remaining", -1)) >= 0:
		_death_detail.text += _tr("\nRenascimentos restantes: %d", "\nRespawns remaining: %d") % int(_stats.respawns_remaining)
	_spectate_row.visible = not downed and _social_enabled() and _in_room()
	_previous_button.visible = _spectate_row.visible
	_next_button.visible = _spectate_row.visible
	_death_lobby.visible = not downed
	_death_replay.visible = not downed and not may_respawn
	_death_replay.disabled = _in_room() and not bool(_stats.get("can_replay", false))
	_place_death_panel()
	_update_stats_text()
	_update_input_block()


func _on_player_snapshot(_snapshot: Variant) -> void:
	_update_stats_text()


func _living_players() -> int:
	if _game_mode() == "battle_royale" and _stats.has("participants_alive"):
		return int(_stats.participants_alive)
	if not _in_room():
		return 0
	var states: Variant = _session.get("last_states")
	if states is Dictionary and not states.is_empty():
		var count := 0
		for state in states.values():
			if state is Dictionary and bool(state.get("alive", true)):
				count += 1
		return count
	return int(_session.get("player_count")) if "player_count" in _session else 0


func _update_stats_text() -> void:
	if not is_instance_valid(_stats_label): return
	var watching := bool(_spectator_state.get("active", false))
	var count := int(_spectator_state.get("kills", 0)) if watching else int(_stats.get("zombie_kills", 0) if _game_mode() in ["explore", "zombies"] else _stats.get("kills", 0))
	_stats_label.text = str(maxi(0, count))
	_living_label.visible = _in_room() or _game_mode() == "battle_royale"
	_living_label.text = _tr("%d VIVOS", "%d ALIVE") % _living_players() if _living_label.visible else ""
	_stats_skull.tooltip_text = _tr("Eliminações", "Eliminations")


func _on_invite(data: Dictionary) -> void:
	if not _in_room():
		return
	if minimap.expanded:
		minimap.set_expanded(false)
	_emote_open = false
	_squad_open = false
	_emote_panel.hide()
	_squad_panel.hide()
	_invite = data.duplicate(true)
	_invite_label.text = _tr("%s convidou você para a equipe. Aliados não causam dano entre si.", "%s invited you to their squad. Allies cannot damage each other.") % str(data.get("nick", "Jogador")).left(20)
	_invite_panel.show()
	_update_input_block()


func _respond_invite(accept: bool) -> void:
	if is_instance_valid(_session) and _session.has_method("respond_squad_invite"):
		_session.respond_squad_invite(_invite.get("id", ""), accept)
	_invite.clear()
	_invite_panel.hide()
	_update_input_block()


func _on_social(_data: Dictionary) -> void:
	_squad_signature = ""
	if _squad_open:
		_refresh_squad()


func _refresh_squad() -> void:
	if not is_instance_valid(_squad_list):
		return
	var profiles: Array = _session.get_player_profiles() if is_instance_valid(_session) and _session.has_method("get_player_profiles") else []
	profiles = profiles.duplicate(true)
	var states: Variant = _session.get("last_states") if is_instance_valid(_session) else null
	if states is Dictionary:
		for profile in profiles:
			var state: Dictionary = states.get(int(profile.get("id", -1)), {})
			profile["downed"] = bool(state.get("downed", profile.get("downed", false)))
	var signature := str(profiles)
	if signature == _squad_signature and _squad_list.get_child_count() > 0:
		return
	_squad_signature = signature
	for child in _squad_list.get_children():
		_interactive.erase(child)
		for descendant in child.find_children("*", "Control", true, false):
			_interactive.erase(descendant)
		_squad_list.remove_child(child)
		child.queue_free()
	_label(_squad_list, _tr("EQUIPE E JOGADORES", "SQUAD AND PLAYERS"), 18)
	if profiles.is_empty():
		_label(_squad_list, _tr("Entre em uma sala para convidar aliados.", "Join a room to invite allies."), 13)
	var local_id := int(_session.get("peer_id")) if is_instance_valid(_session) else 0
	var local_squad := ""
	for profile in profiles:
		if int(profile.get("id", -1)) == local_id:
			local_squad = str(profile.get("squad_id", ""))
	for profile in profiles:
		var id := int(profile.get("id", -1))
		if id == local_id:
			continue
		var row := VBoxContainer.new()
		_squad_list.add_child(row)
		var is_ally := not local_squad.is_empty() and str(profile.get("squad_id", "")) == local_squad
		_label(row, str(profile.get("nick", _tr("Jogador", "Player"))).left(20) + (_tr(" · aliado", " · ally") if is_ally else ""), 14)
		if is_ally:
			var revive := _button(row, _tr("Reviver (perto do aliado)", "Revive (near ally)"), func(): revive_requested.emit(id))
			revive.disabled = not bool(profile.get("downed", false))
		else:
			_button(row, _tr("Convidar para equipe", "Invite to squad"), func():
				if is_instance_valid(_session) and _session.has_method("invite_squad"):
					_session.invite_squad(id))
	_button(_squad_list, _tr("Fechar", "Close"), func():
		_squad_open = false
		_squad_panel.hide()
		_update_input_block())


func _scene_overlay_active() -> bool:
	var scene := get_tree().current_scene
	if scene != null:
		if bool(scene.get_meta("loading_visuals", false)):
			return true
		var pause_menu: Variant = scene.get("_pause_menu") if "_pause_menu" in scene else null
		if is_instance_valid(pause_menu):
			return true
	for sibling in get_parent().get_children():
		if sibling != self and sibling.has_method("is_modal_open") and sibling.is_modal_open():
			return true
	return false


func _update_input_block() -> void:
	var scene_blocked := _scene_overlay_active()
	if is_instance_valid(minimap):
		minimap.set_process_input(_active_modal() == null and not get_tree().paused and not scene_blocked)
	if not is_instance_valid(_player):
		return
	var controls: Variant = _player.get("controls")
	if controls != null and controls.has_method("set_input_blocked"):
		var modal: bool = _terminal_result or _emote_open or _squad_open or _invite_panel.visible or minimap.expanded or _chat_input.has_focus()
		var blocked := modal or scene_blocked or get_tree().paused or not bool(_stats.get("alive", true)) or bool(_stats.get("downed", false))
		if bool(controls.get("input_blocked")) != blocked:
			controls.set_input_blocked(blocked)
	_publish_reserved.call_deferred()


## Painéis desta camada que cobrem a barra de itens (resultado, morte, convites,
## emotes, esquadrão, mapa grande, carregamento ou pausa).
func blocks_hotbar() -> bool:
	return _terminal_result or _active_modal() != null or (is_instance_valid(minimap) and minimap.expanded) \
		or _scene_overlay_active() or get_tree().paused


func refresh_input_block() -> void:
	if _was_paused and not get_tree().paused:
		_was_paused = false
		_place()
		_invite_panel.visible = not _invite.is_empty()
		_restore_life_overlay()
	_update_input_block()


func _restore_life_overlay() -> void:
	if _game_mode() == "battle_royale" and not bool(_stats.get("alive",true)):
		_death_overlay.hide()
		_death_panel.hide()
		return
	var dead := not bool(_stats.get("alive", true)) or bool(_stats.get("downed", false))
	_death_overlay.visible = dead and not _terminal_result
	_death_panel.visible = dead and not _terminal_result


func _process(delta: float) -> void:
	if _terminal_result and is_instance_valid(_results) and _results.visible:
		_set_victory_widgets_hidden(true)
		return
	if not _configured:
		return
	if get_tree().paused:
		if _was_paused:
			return
		_was_paused = true
		_touch_id = -99
		_touch_control = null
		# Os fantasmas do editor continuam no registro; os controles reais cedem
		# sua camada ao editor e ao menu de pausa. O feed continua obrigatório.
		for widget in _widgets.values():
			widget.hide()
		for panel in [_emote_panel, _squad_panel, _death_panel, _invite_panel]:
			panel.hide()
		_emote_open = false
		_squad_open = false
		if minimap.expanded:
			minimap.set_expanded(false)
		if _chat_input.has_focus():
			_chat_input.release_focus()
			if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD): DisplayServer.virtual_keyboard_hide()
		return
	if _was_paused:
		_was_paused = false
		_place()
		_invite_panel.visible = not _invite.is_empty()
		_restore_life_overlay()
		_update_input_block()
	_time += delta
	_refresh += delta
	if _refresh >= 0.25:
		_refresh = 0.0
		var changed := false
		for index in range(_feed.size() - 1, -1, -1):
			if float(_feed[index].expires) < _time:
				_feed.remove_at(index)
				changed = true
		if changed or _game_mode() == "battle_royale":
			_refresh_feed()
		_fps_enabled = bool(_setting("show_fps", false))
		_fps_label.visible = _fps_enabled and (_layout == null or _layout.is_visible("fps"))
		if _fps_enabled:
			var fps := int(Engine.get_frames_per_second())
			if fps != _last_fps:
				_last_fps = fps
				_fps_label.text = "%d FPS" % fps
		var mode_signature := "%s:%s" % [_game_mode(), _in_room()]
		if mode_signature != _mode_signature:
			_mode_signature = mode_signature
			_place()
			_update_stats_text()
			_stats_signature = ""
			set_match_stats(_stats)
		if _squad_open:
			_refresh_squad()


func _control_at(point: Vector2) -> Control:
	if _chat_panel.visible and _chat_panel.get_global_rect().has_point(point):
		for index in range(_interactive.size()-1, -1, -1):
			var candidate: Control = _interactive[index]
			if is_instance_valid(candidate) and _chat_panel.is_ancestor_of(candidate) and candidate.is_visible_in_tree() and candidate.get_global_rect().has_point(point):
				if candidate is BaseButton and candidate.disabled: continue
				return candidate
		return _chat_panel
	if minimap != null and minimap.expanded:
		return null
	var modal := _active_modal()
	for index in range(_interactive.size() - 1, -1, -1):
		var control: Control = _interactive[index]
		if is_instance_valid(control) and control.is_visible_in_tree() and control.get_global_rect().has_point(point):
			if modal != null and not modal.is_ancestor_of(control):
				continue
			if control is BaseButton and control.disabled:
				continue
			if _squad_list.is_ancestor_of(control) and not _squad_scroll.get_global_rect().has_point(point):
				continue
			return control
	return null


func _active_modal() -> Control:
	if _results != null and _results.visible:
		return _results
	for panel in [_invite_panel, _death_panel, _squad_panel, _emote_panel]:
		if panel.is_visible_in_tree():
			return panel
	return null


func _place_death_panel() -> void:
	if not is_instance_valid(_death_center): return
	var safe := LayoutScript011.safe_rect(size).grow(-12)
	_death_center.position = safe.position
	_death_center.size = safe.size
	_death_panel.custom_minimum_size = Vector2(minf(440, safe.size.x), 0)
	var text_width := maxf(40.0, minf(440, safe.size.x) - 20.0)
	_death_title.custom_minimum_size.x = text_width
	_death_detail.custom_minimum_size.x = text_width
	_death_title.add_theme_font_size_override("font_size", roundi(clampf(size.y * 0.036, 18, 25)))
	# CenterContainer responds to the real combined minimum after text/visibility
	# changes. No stale fixed-height/position survives the deferred container sort.
	_death_panel.queue_sort()
	_death_center.queue_sort()


func _queue_death_reflow() -> void:
	if _death_reflow_pending: return
	_death_reflow_pending = true
	call_deferred("_finish_death_reflow")


func _finish_death_reflow() -> void:
	_death_reflow_pending = false
	_place_death_panel()


func _close_conflicting_overlays() -> void:
	for sibling in get_parent().get_children():
		if sibling != self and sibling.has_method("close_active_overlay"):
			for _attempt in 3:
				if not sibling.close_active_overlay(): break
	var scene := get_tree().current_scene
	if scene != null and "_pause_menu" in scene and is_instance_valid(scene.get("_pause_menu")) and scene.has_method("_close_pause"):
		scene._close_pause()
	if _chat_input.has_focus(): _chat_input.release_focus()
	_chat_open = false
	_chat_panel.hide()


func show_match_result(result: Dictionary) -> void:
	if result.is_empty(): return
	_close_conflicting_overlays()
	_terminal_result = true
	_death_overlay.hide()
	_death_panel.hide()
	_emote_open = false
	_squad_open = false
	_emote_panel.hide()
	_squad_panel.hide()
	_invite_panel.hide()
	if minimap.expanded: minimap.set_expanded(false)
	var display := result.duplicate(true)
	if not display.has("can_replay"):
		display.can_replay = not _in_room()
	if is_instance_valid(_spectator_overlay): _spectator_overlay.hide()
	if is_instance_valid(_elimination_notice): _elimination_notice.hide()
	if is_instance_valid(_game_hud): _game_hud.set_spectator_state({"active":false})
	_set_victory_widgets_hidden(false)
	_results.present(display)
	# 0.1.8: vitória e derrota usam a mesma tela limpa; o HUD de combate sai de cena.
	_set_victory_widgets_hidden(true)
	_update_input_block()


func set_flight_state(state: Dictionary) -> void:
	# 0.2.1: cópia rasa; o estado da partida é recriado a cada atualização e só é lido aqui.
	_flight_state = state.duplicate()
	if state.get("storm") is Dictionary: set_storm_state(state.storm)
	if state.has("alive"):
		_stats["participants_alive"] = int(state.alive)
		_update_stats_text()
	if is_instance_valid(_game_hud):
		var actor_id := int(_session.get("peer_id")) if _in_room() else 2
		var route: Dictionary = state.get("route", {})
		var caption_state := {"flight_state": "ground", "countdown": float(route.get("countdown", 0))}
		for actor in state.get("participants", []):
			if int(actor.get("id", 0)) == actor_id:
				caption_state.flight_state = str(actor.get("flight_state", "ground"))
				break
		_game_hud.set_flight_status(caption_state)


func _is_compact_victory() -> bool:
	return _terminal_result and is_instance_valid(_results) and _results.visible and bool(_results.result.get("won",_results.result.get("victory",false)))


func _set_victory_widgets_hidden(hidden: bool) -> void:
	if not hidden:
		for node in _victory_hidden:
			if is_instance_valid(node): node.visible = bool(_victory_hidden[node])
		_victory_hidden.clear()
		return
	# Lista sem tipo: get_children() é Array[Node] e rejeita objetos já liberados.
	var items: Array = []
	items.append_array(get_children())
	if is_instance_valid(_game_hud): items.append(_game_hud)
	if is_instance_valid(_player):
		var player_controls: Variant = _player.get("controls")
		if is_instance_valid(player_controls): items.append(player_controls)
	for node in items:
		if not is_instance_valid(node) or not node is CanvasItem or node == _results: continue
		if not _victory_hidden.has(node): _victory_hidden[node] = node.visible
		node.hide()


func clear_match_result() -> void:
	_set_victory_widgets_hidden(false)
	_terminal_result = false
	if _results != null: _results.hide()


## A visible HUD button (not the map itself) under this point.
func _button_over_map(point: Vector2) -> bool:
	for control in _interactive:
		if is_instance_valid(control) and control != minimap and control is BaseButton and not control.disabled \
				and control.is_visible_in_tree() and control.get_global_rect().has_point(point):
			return true
	return false


func _ui_at(point: Vector2) -> bool:
	if _control_at(point) != null:
		return true
	for panel in [_chat_panel, _emote_panel, _squad_panel, _death_panel, _invite_panel]:
		if panel.is_visible_in_tree() and panel.get_global_rect().has_point(point):
			return true
	return false


func _input(event: InputEvent) -> void:
	if _scene_overlay_active():
		_touch_id = -99
		_touch_control = null
		return
	if not _configured:
		return
	if get_tree().paused:
		# A soltura durante a pausa ainda encerra o toque preso.
		if event is InputEventScreenTouch and not event.pressed and int(event.index) == _touch_id:
			_touch_id = -99
			_touch_control = null
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and _touch_id == -2:
			_touch_id = -99
			_touch_control = null
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if minimap.expanded:
				minimap.set_expanded(false)
			elif _emote_open or _squad_open or _chat_open:
				_emote_open = false
				_emote_panel.hide()
				_squad_open = false
				_squad_panel.hide()
				set_chat_visible(false)
			else:
				return
			_update_input_block()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_M and not _chat_input.has_focus() and _active_modal() == null:
			if not _map_open:
				set_map_visible(true)
			else:
				minimap.toggle_zoom()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ENTER and _chat_enabled() and not _chat_input.has_focus():
			set_chat_visible(true)
			_chat_input.grab_focus()
			get_viewport().set_input_as_handled()
		return
	var point := Vector2.ZERO
	var id := -99
	var pressed := false
	var released := false
	if event is InputEventScreenTouch:
		point = event.position
		id = event.index
		pressed = event.pressed and not event.canceled
		released = not pressed
		if event.canceled:
			_touch_cancelled = true
	elif event is InputEventScreenDrag:
		point = event.position
		id = event.index
		if _touch_id == id and point.distance_to(_touch_origin) > 16:
			_touch_cancelled = true
			if _touch_in_squad and absf(point.y - _touch_origin.y) > absf(point.x - _touch_origin.x):
				_squad_scroll.scroll_vertical = _touch_scroll_origin + roundi(_touch_origin.y - point.y)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		point = event.position
		id = -2
		pressed = event.pressed
		released = not pressed
	else:
		return
	if pressed and _touch_id == id:
		# Mesmo dedo pressionando de novo: a soltura anterior se perdeu.
		_touch_id = -99
		_touch_control = null
	# 0.2.3: um toque na barra de itens nunca é engolido aqui sem um painel aberto
	# por cima (antes, qualquer controle desta camada que encostasse na barra, ou um
	# dedo "preso" nela, levava a troca de arma junto).
	if pressed and not blocks_hotbar() and is_instance_valid(_game_hud) and _game_hud.has_method("hotbar_slot_at") \
			and int(_game_hud.hotbar_slot_at(point)) >= 0:
		return
	if pressed and (_ui_at(point) or _active_modal() != null or minimap.expanded):
		if _touch_id != -99:
			get_viewport().set_input_as_handled()
			return
		_touch_id = id
		_touch_origin = point
		_touch_cancelled = false
		_touch_control = _control_at(point)
		_touch_in_squad = _squad_panel.visible and _squad_scroll.get_global_rect().has_point(point)
		_touch_scroll_origin = _squad_scroll.scroll_vertical
		get_viewport().set_input_as_handled()
	elif _touch_id == id:
		# Respawn/lobby podem remover esta cena de forma síncrona.
		# Consumir o toque antes dos sinais evita usar um viewport já destacado.
		get_viewport().set_input_as_handled()
		if released:
			var control := _touch_control
			var activate := not _touch_cancelled and is_instance_valid(control) and control == _control_at(point) and point.distance_to(_touch_origin) < 16
			_touch_id = -99
			_touch_control = null
			if activate and control is BaseButton:
				control.pressed.emit()
			elif activate and control is LineEdit:
				control.grab_focus()
				if event is InputEventScreenTouch:
					DisplayServer.virtual_keyboard_show(control.text, control.get_global_rect(), DisplayServer.KEYBOARD_TYPE_DEFAULT, 160)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_touch_id = -99
		_touch_control = null
		if is_instance_valid(_chat_input):
			_chat_input.release_focus()
			if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD): DisplayServer.virtual_keyboard_hide()


func _build_patch_overlays() -> void:
	_elimination_notice = EliminationNotice.new()
	_elimination_notice.name = "EliminationNotification015"
	add_child(_elimination_notice)
	_spectator_overlay = SpectatorOverlay.new()
	_spectator_overlay.name = "SpectatorOverlay012"
	add_child(_spectator_overlay)
	_spectator_overlay.lobby_requested.connect(func():lobby_requested.emit())
	_spectator_overlay.replay_requested.connect(func():replay_requested.emit())
	_storm_label = Label.new()
	_storm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_storm_label.add_theme_font_size_override("font_size",17)
	_storm_label.add_theme_constant_override("outline_size",6)
	_storm_label.add_theme_color_override("font_outline_color",Color(.06,.015,.12))
	_storm_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_storm_label.z_index = 110
	add_child(_storm_label)
	_storm_label.hide()


func set_spectator_state(state: Dictionary) -> void:
	if _terminal_result and bool(state.get("active",false)): return
	_spectator_state = state.duplicate(true)
	if not is_instance_valid(_spectator_overlay): return
	if bool(state.get("active",false)):
		_death_overlay.hide()
		_death_panel.hide()
		_emote_open = false
		_emote_panel.hide()
		_squad_open = false
		_squad_panel.hide()
		for key in ["emote_button","squad_button","chat_toggle"]:
			if _widgets.has(key): _widgets[key].hide()
	_spectator_overlay.set_state(state)
	if is_instance_valid(_game_hud): _game_hud.set_spectator_state(state)
	_update_stats_text()
	# A transição de morte pode ocorrer entre dois snapshots da tempestade.
	# Reposicionar o aviso já neste quadro evita sobrepor as estatísticas.
	if not _storm_state.is_empty(): set_storm_state(_storm_state)
	_update_input_block()


func set_storm_state(state: Dictionary) -> void:
	_storm_state = state.duplicate(true) if _game_mode() == "battle_royale" else {}
	if is_instance_valid(minimap) and minimap.has_method("set_storm_state"): minimap.set_storm_state(_storm_state)
	if not is_instance_valid(_storm_label): return
	var phase := str(_storm_state.get("state",_storm_state.get("phase","FINISHED"))).to_upper()
	_storm_alerts(phase)
	_storm_label.visible = not _storm_state.is_empty() and phase != "FINISHED" and bool(_storm_state.get("active",true)) and not _terminal_result
	if not _storm_label.visible: return
	var countdown := maxi(0,ceili(float(_storm_state.get("remaining",_storm_state.get("countdown",0)))))
	# Exposure uses the authority's phase gate and the actor currently watched.
	var target: Node3D = minimap.get("_player") if bool(_spectator_state.get("active",false)) and is_instance_valid(minimap) else _player
	var flight_state := StormRain.actor_flight_state(target, _storm_state)
	var viewer_id := int(_spectator_state.get("peer_id", 0)) if bool(_spectator_state.get("active",false)) else (int(_session.get("peer_id")) if _in_room() else 2)
	for actor in _flight_state.get("participants", []):
		if int(actor.get("id", 0)) == viewer_id:
			flight_state = str(actor.get("flight_state", flight_state))
			break
	var outside := StormRules.has_formed_zone(_storm_state, _game_mode()) and bool(_storm_state.get("exposure_enabled",true)) and flight_state != "ship" and bool(_storm_state.get("outside",false))
	if is_instance_valid(target):
		outside = StormRules.is_storm_exposed(target.global_position, _storm_state, _game_mode(), flight_state)
	var caption := _tr("TEMPESTADE DIMINUINDO","STORM SHRINKING") if phase in ["SHRINKING","FINAL_PHASE"] else _tr("TEMPESTADE SE FORMANDO","STORM FORMING")
	if outside: caption = _tr("VOCÊ ESTÁ NA TEMPESTADE! CORRA PARA A ZONA SEGURA!","YOU ARE IN THE STORM! REACH THE SAFE ZONE!")
	_storm_label.text = caption + ("  %02d:%02d" % [int(countdown/60.0),countdown%60] if not outside else "")
	_storm_label.modulate = Color(1,.7,1) if outside else Color(.9,.76,1)
	var safe := LayoutScript011.safe_rect(size)
	var width := minf(610,safe.size.x*.68)
	_storm_label.position = Vector2(safe.get_center().x-width*.5,safe.position.y+(151 if bool(_spectator_state.get("active",false)) else 104))
	_storm_label.size = Vector2(width,48)
	_storm_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _storm_alerts(phase: String) -> void:
	if _storm_state.is_empty() or _terminal_result or not bool(_storm_state.get("active", true)):
		return
	var number := int(_storm_state.get("phase", 0))
	var first := _storm_alert_state.is_empty()
	var changed := phase != _storm_alert_state or number != _storm_alert_phase
	var previous := _storm_alert_state
	_storm_alert_state = phase
	_storm_alert_phase = number
	var cue := &""
	if changed and not first:
		if phase == "WARNING": cue = &"storm_warning"
		elif phase in ["SHRINKING", "FINAL_PHASE"] and previous in ["WARNING", "PAUSED"]: cue = &"storm_shrink"
	elif first and phase == "WARNING" and float(_storm_state.get("reveal_progress", 1.0)) < 0.5:
		cue = &"storm_warning" # a primeira zona acabou de aparecer
	if cue != &"":
		_storm_tick_second = -1
		EventAudio.play_ui(self, cue)
		storm_alerts_played.append(cue)
		return
	if phase == "WARNING":
		var left := ceili(float(_storm_state.get("remaining", _storm_state.get("countdown", 0))))
		if left >= 1 and left <= 5 and left != _storm_tick_second:
			_storm_tick_second = left
			EventAudio.play_ui(self, &"storm_tick")
			storm_alerts_played.append(&"storm_tick")
	if storm_alerts_played.size() > 32: storm_alerts_played = storm_alerts_played.slice(-16)


func notify_elimination(data: Dictionary) -> bool:
	# Invoke only with a confirmed authority lifecycle/feed event. Damage,
	# knockdowns, and zombies never create personal victory feedback.
	if _terminal_result or not is_instance_valid(_elimination_notice): return false
	if str(data.get("kind", "")) != "kill" or not bool(data.get("confirmed", true)): return false
	if bool(data.get("downed",false)) or bool(data.get("zombie",false)) or _game_mode() == "zombies": return false
	var watched := bool(_spectator_state.get("active",false)) and int(_spectator_state.get("peer_id",0)) > 0
	var local_id := int(_session.get("peer_id")) if _in_room() else 2
	if is_instance_valid(_online_world) and _online_world.has_method("local_actor_id"): local_id = int(_online_world.local_actor_id())
	var viewer_actor := int(_spectator_state.get("peer_id",0)) if watched else local_id
	var killer_id := int(data.get("killer_id",data.get("shooter",data.get("attacker_id",0))))
	var victim_id := int(data.get("victim_id",data.get("target",data.get("player",0))))
	if killer_id <= 0 or victim_id <= 0 or killer_id != viewer_actor or victim_id == killer_id: return false
	var victim_nick := str(data.get("victim_nick",data.get("victim",data.get("nick","")))).strip_edges().left(24)
	if victim_nick.is_empty(): return false
	var identity := str(data.get("elimination_id", "")).strip_edges()
	if identity.is_empty(): identity = str(data.get("event_id", "")).strip_edges()
	if identity.is_empty(): return false
	identity = str(data.get("match_id", "")) + ":" + identity
	if _seen_eliminations.has(identity): return false
	_seen_eliminations[identity] = true
	if _seen_eliminations.size() > 256: _seen_eliminations.erase(_seen_eliminations.keys()[0])
	var previous: Dictionary = _elimination_sequences.get(killer_id,{})
	var sequence := int(previous.get("count",0))+1 if _time-float(previous.get("time",-100.0)) <= 4.5 else 1
	var default_total := int(_spectator_state.get("kills",0)) if watched else int(_stats.get("kills",0))
	var total := int(data.get("total_kills",data.get("kills",default_total)))
	var notice := data.duplicate(true)
	notice.victim_nick = victim_nick
	notice.sequence = sequence
	notice.first = total == 1
	notice.spectating = watched
	if watched: notice.killer_nick = str(_spectator_state.get("nick",data.get("killer_nick",data.get("killer",""))))
	_elimination_sequences[killer_id] = {"time":_time,"count":sequence}
	_elimination_notice.present(notice)
	return true
