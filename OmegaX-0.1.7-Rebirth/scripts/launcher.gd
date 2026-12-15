extends Control
## Lobby Project X, Alpha 0.1.7 Rebirth. Todos os cliques de toque são tratados sem emulação global.

const OnlinePanel016 = preload("res://scripts/lobby.gd")
const TimeSettings = preload("res://scripts/time_settings_016.gd")
var _online_panel: Control
var _clock_settings: Control
const PvpOptions=preload("res://scripts/pvp_options_012.gd")
const ProjectXAbout=preload("res://scripts/project_x_about_013.gd")
var _pvp_settings_button:Button
const Profile = preload("res://scripts/profile_009.gd")
const Settings = preload("res://scripts/user_settings.gd")
const Loader = preload("res://scripts/scene_loader.gd")
const LobbyAudio = preload("res://scripts/lobby_audio.gd")
const EventAudio015 = preload("res://scripts/event_audio_014.gd")
const Accounts = preload("res://scripts/account_service_009.gd")
const Cosmetics = preload("res://scripts/cosmetic_catalog.gd")
const Icons = preload("res://scripts/weapon_icons.gd")
const Weapons = preload("res://scripts/weapon_catalog.gd")
const TimeRules = preload("res://scripts/time_rules_011.gd")
const SETTINGS_PATH := "user://graphics.cfg"
const SafeConfig = preload("res://scripts/safe_config_023.gd")
const GAME_SCENE := "res://scenes/main.tscn"
const LOBBY_SCENE := "res://scenes/lobby.tscn"
const QUALITY_IDS := ["economy", "balanced", "high", "ultra"]
const VIEW_DISTANCES := [120, 220, 360, 480]
const GRASS_DISTANCES := [16, 32, 48, 64, 96, 128]
const TIME_HOURS := [6.0, 9.0, 13.5, 17.0, 22.0, 0.0]
const QUALITY_HINTS := ["Vegetação leve e sombras econômicas.", "Equilíbrio entre definição e desempenho.", "Luz dinâmica, vento, texturas detalhadas e sombras suaves.", "Sombras mais definidas, vegetação rica e atmosfera completa."]
const MENU_SHADER: Shader = preload("res://art/lobby_background.gdshader")
const INK := Color(0.035, 0.025, 0.075)
const PANEL := Color(0.05, 0.026, 0.12, 0.94)
const ACCENT := Color(1.0, 0.80, 0.21)
const MUTED := Color(0.65, 0.59, 0.78)
const ORANGE := Color("FFAA22")

class InlineChoice extends HBoxContainer:
	signal selection_changed(index: int)
	var selected: int = 0
	var buttons: Array[Button] = []
	var _group := ButtonGroup.new()

	func _init() -> void:
		add_theme_constant_override("separation", 6)

	func add_item(label: String) -> void:
		var item := Button.new()
		item.text = label
		item.toggle_mode = true
		item.button_group = _group
		item.custom_minimum_size.y = 46
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item.add_theme_font_size_override("font_size", 14)
		item.add_theme_color_override("font_color", Color(0.73, 0.84, 0.97))
		item.add_theme_color_override("font_pressed_color", Color(0.035, 0.065, 0.12))
		item.add_theme_color_override("font_hover_color", Color.WHITE)
		for state in ["normal", "hover", "pressed", "focus"]:
			var style := StyleBoxFlat.new()
			style.bg_color = Color(0.10, 0.055, 0.22) if state == "normal" else Color(0.20, 0.11, 0.36)
			if state == "pressed":
				style.bg_color = Color(1.0, 0.82, 0.20)
			style.border_color = Color(0.36, 0.24, 0.54)
			style.set_border_width_all(1 if state != "focus" else 2)
			style.set_corner_radius_all(12)
			style.corner_detail = 8
			style.border_color = Color(1, 1, 1, 0.08) if state != "focus" else Color(1, 1, 1, 0.6)
			style.content_margin_left = 9
			style.content_margin_right = 9
			item.add_theme_stylebox_override(state, style)
		var index: int = buttons.size()
		buttons.append(item)
		add_child(item)
		item.pressed.connect(select.bind(index))
		if index == 0:
			item.set_pressed_no_signal(true)

	func select(index: int) -> void:
		selected = clampi(index, 0, maxi(buttons.size() - 1, 0))
		for item_index in buttons.size():
			buttons[item_index].set_pressed_no_signal(item_index == selected)
		selection_changed.emit(selected)

	func get_item_count() -> int:
		return buttons.size()




var quality_option: InlineChoice
var distance_option: InlineChoice
var grass_option: InlineChoice
var cycle_option: InlineChoice
var time_option: InlineChoice
var status_label: Label
var start_button: Button
var online_button: Button
var zombie_button: Button
var _next_game_mode := "explore"
var _br_difficulty := "normal"
var _br_difficulty_button: Button
var _loading_preferences := true
var _buttons: Array[Button] = []
var _ui_controls: Array[Control] = []
var _menu_scroll: ScrollContainer
var _pages: Dictionary = {}
var _tabs: Dictionary = {}
var _current_page := "play"
var _previews: Array[Control] = []
var _nickname_label: Label
var _level_label: Label
var _xp_bar: ProgressBar
var _mode_title: Label
var _mode_description: Label
var _mode_buttons: Dictionary = {}
var _skin_title: Label
var _skin_subtitle: Label
var _cosmetic_status: Label
var _locker_description: Label
var _locker_heading: Label
var _skin_buttons: Dictionary = {}
var _cosmetic_buttons: Dictionary = {}
var _locker_tabs: Dictionary = {}
var _locker_pages: Dictionary = {}
var _locker_tab := "skin"
var _preview_mounts: Dictionary = {}
var _shared_preview: Control
var _stop_emote_button: Button
var _equip_button: Button
var _equipped_notice: Label
var _music_preview_button: Button
var _emote_selector: Control
var _lobby_emote_wheel: Control
var _wheel_row: VBoxContainer
var _wheel_slot: HSlider
var _preview_selection: Dictionary = {}
var _time_notice: Label
var _shown_skin := ""
var _leaving := false
var _friends_list: VBoxContainer
var _chat_log: RichTextLabel
var _chat_input: LineEdit
var _friends_notice: Label
var _modal: Control
var _modal_kind := ""
var _nick_input: LineEdit
var _nick_error: Label
var _audio: Node
var _fps: Label
var _fps_time := 0.0
var _show_pause_on_resume := false
var _account_service: Node
var _google_button: Button
var _account_notice: Label
var _google_status: Label
var _active_touch := -99
var _touch_control: Control
var _touch_origin := Vector2.ZERO
var _touch_scroll: ScrollContainer
var _touch_scroll_origin := 0
var _touch_scrolling := false
var _touch_slider := false


func _tr(pt: String, en: String) -> String:
	return Settings.tr_text(pt, en)


func _ready() -> void:
	var session := get_node_or_null("/root/Session")
	if session != null and bool(session.get("is_server_mode")):
		return
	get_tree().quit_on_go_back = false
	get_tree().auto_accept_quit = false
	# 0.2.1: se a instalação de conteúdo foi interrompida, o som volta no lobby.
	preload("res://scripts/game_prepare_020.gd").restore_audio(get_tree())
	_restore_ui_resolution()
	Settings.apply_display()
	# 0.2.1: lobby parado por 10 s desenha a 30 FPS (menos calor); um toque volta ao normal.
	var throttle := preload("res://scripts/idle_throttle_021.gd").new()
	throttle.name = "IdleThrottle021"
	add_child(throttle)
	var saved_mode := str(get_tree().get_meta("game_mode", "explore"))
	if session != null:
		saved_mode = str(session.get("game_mode"))
	_next_game_mode = saved_mode if saved_mode in ["explore", "zombies", "pvp", "battle_royale"] else "explore"
	var saved_difficulty := str(get_tree().get_meta("br_difficulty", "normal"))
	_br_difficulty = saved_difficulty if saved_difficulty in ["easy", "normal", "hard"] else "normal"
	_audio = LobbyAudio.new()
	add_child(_audio)
	_account_service = get_node_or_null("/root/AccountService")
	if _account_service == null:
		_account_service = Accounts.new()
		_account_service.name = "AccountService"
		get_tree().root.add_child.call_deferred(_account_service)
	_build_menu()
	_load_preferences()
	_update_profile()
	_select_mode(_next_game_mode)
	_check_storage.call_deferred()
	_bind_session()
	_bind_accounts.call_deferred()
	if not Profile.has_nick():
		_open_nick_dialog()
	elif (session != null and session.is_in_room()) or str(get_tree().get_meta("omega_return_tab", "")) == "online" or bool(get_tree().get_meta("open_online_tab", false)):
		_show_page("online")
		get_tree().remove_meta("omega_return_tab")
		get_tree().remove_meta("open_online_tab")


func _restore_ui_resolution() -> void:
	var window := get_window()
	window.content_scale_size = Vector2i(1280, 720)
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND


func _build_menu() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := ShaderMaterial.new()
	shader.shader = MENU_SHADER
	background.material = shader
	add_child(background)
	var root_margin := MarginContainer.new()
	root_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		root_margin.add_theme_constant_override("margin_" + side, 30)
	root_margin.add_theme_constant_override("margin_top", 20)
	root_margin.add_theme_constant_override("margin_bottom", 15)
	add_child(root_margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	root_margin.add_child(column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	column.add_child(header)
	var brand := VBoxContainer.new()
	brand.add_theme_constant_override("separation", 0)
	header.add_child(brand)
	var title := _label("OMEGA X", 38)
	title.name = "GameTitle"
	brand.add_child(title)
	brand.add_child(_label("PROJECT X", 10, MUTED))
	var tabs := HBoxContainer.new()
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 6)
	header.add_child(tabs)
	for entry in [["play", _tr("JOGAR", "PLAY")], ["online", "ONLINE"], ["locker", _tr("ARMÁRIO", "LOCKER")], ["friends", _tr("AMIGOS", "FRIENDS")], ["settings", _tr("CONFIGURAÇÕES", "SETTINGS")]]:
		var button := _action(str(entry[1]))
		button.custom_minimum_size = Vector2(91 if str(entry[0]) != "settings" else 145, 44)
		button.add_theme_font_size_override("font_size", 14)
		var key := str(entry[0])
		button.pressed.connect(func(): _show_page(key))
		tabs.add_child(button)
		_tabs[key] = button
	var shop := _action(_tr("LOJA", "SHOP"))
	shop.disabled = true
	shop.custom_minimum_size = Vector2(76, 44)
	shop.tooltip_text = _tr("A loja ficará disponível em uma atualização futura.", "The shop will be available in a future update.")
	tabs.add_child(shop)
	var account := VBoxContainer.new()
	account.custom_minimum_size.x = 140
	header.add_child(account)
	account.hide()
	_nickname_label = _label("", 18, ACCENT)
	_nickname_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	account.add_child(_nickname_label)
	_level_label = _label("", 12, MUTED)
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	account.add_child(_level_label)
	var separator := ColorRect.new()
	separator.custom_minimum_size.y = 1
	separator.color = Color(0.58, 0.38, 0.82, 0.35)
	column.add_child(separator)
	var pages := Control.new()
	pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pages.custom_minimum_size.y = 465
	column.add_child(pages)
	for key in ["play", "online", "locker", "friends", "settings"]:
		var page := Control.new()
		page.name = "Page_" + key
		page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pages.add_child(page)
		_pages[key] = page
	_build_play(_pages.play)
	_build_locker(_pages.locker)
	_build_friends(_pages.friends)
	_build_settings(_pages.settings)
	_build_online(_pages.online)
	var footer := HBoxContainer.new()
	column.add_child(footer)
	var version := _label(str(ProjectSettings.get_setting("application/config/version", "ALPHA 0.2.6")) + " · Project X", 11, Color(0.85, 0.78, 1.0, 0.38))
	version.name = "GameVersion"
	version.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(version)
	_fps = _label("", 12, MUTED)
	footer.add_child(_fps)
	var copyright := _label(_tr("© 2026 Project X. Todos os direitos reservados.", "© 2026 Project X. All rights reserved."), 11, Color(0.85, 0.78, 1.0, 0.38))
	footer.add_child(copyright)
	_show_page("play")


func _build_play(parent: Control) -> void:
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 18)
	parent.add_child(row)
	var left_panel := _panel(Color(0.05, 0.025, 0.12, 0.74), 16)
	left_panel.name = "LobbyModesPanel"
	left_panel.custom_minimum_size.x = 300
	row.add_child(left_panel)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	left_panel.add_child(left)
	left.add_child(_label(_tr("ESCOLHA SEU MODO", "CHOOSE YOUR MODE"), 12, MUTED))
	for entry in [["explore", _tr("EXPLORAÇÃO", "EXPLORATION"), _tr("Mapa livre", "Free exploration")], ["zombies", _tr("SOBREVIVÊNCIA", "SURVIVAL"), _tr("Solo ou com seus aliados", "Solo or with your allies")], ["pvp", "PVP", _tr("Apenas jogadores. Sem zumbis.", "Players only. No zombies.")], ["battle_royale", "BATTLE ROYALE", _tr("Você contra 25 bots", "You against 25 bots")]]:
		var mode := str(entry[0])
		var button := _action(str(entry[1]) + "\n" + str(entry[2]))
		button.custom_minimum_size.y = 64
		button.add_theme_font_size_override("font_size", 16)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(func(): _select_mode(mode))
		left.add_child(button)
		_mode_buttons[mode] = button
		if mode == "zombies":
			zombie_button = button
	_br_difficulty_button = _action("BOTS: NORMAL")
	_br_difficulty_button.custom_minimum_size.y = 36
	_br_difficulty_button.add_theme_font_size_override("font_size", 13)
	_br_difficulty_button.pressed.connect(func():
		var choices := ["easy", "normal", "hard"]
		_br_difficulty = choices[(choices.find(_br_difficulty) + 1) % choices.size()]
		get_tree().set_meta("br_difficulty", _br_difficulty)
		_update_br_difficulty())
	left.add_child(_br_difficulty_button)
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(fill)
	var center := VBoxContainer.new()
	center.name = "LobbyCharacterStage"
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("separation", 2)
	row.add_child(center)
	var outfit_heading := _label(_tr("PERSONAGEM", "OUTFIT"), 12, Color(0.72, 0.61, 0.91))
	outfit_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.add_child(outfit_heading)
	var mount := Control.new()
	mount.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mount.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mount.custom_minimum_size.y = 320
	center.add_child(mount)
	_preview_mounts["play"] = mount
	var preview := _make_preview()
	mount.add_child(preview)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_skin_title = _label("MR. SHADOW", 25)
	_skin_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.add_child(_skin_title)
	_skin_subtitle = _label(_tr("LENDÁRIO · PERSONAGEM", "LEGENDARY · OUTFIT"), 11, ORANGE)
	_skin_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.add_child(_skin_subtitle)
	_skin_title.hide()
	_skin_subtitle.hide()
	var emote := _action(_tr("EMOTES", "EMOTES"))
	emote.name = "OpenEmotes"
	emote.custom_minimum_size = Vector2(150,38)
	emote.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	emote.add_theme_font_size_override("font_size", 13)
	emote.pressed.connect(_open_emote_wheel)
	center.add_child(emote)
	var right := _panel(Color(0.05, 0.025, 0.12, 0.74), 20)
	right.name = "LobbyQueuePanel"
	right.custom_minimum_size.x = 300
	row.add_child(right)
	var queue := VBoxContainer.new()
	queue.add_theme_constant_override("separation", 12)
	right.add_child(queue)
	queue.add_child(_label(_tr("MODO", "MODE"), 11, MUTED))
	_mode_title = _label("EXPLORAÇÃO", 25)
	_mode_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	queue.add_child(_mode_title)
	_mode_description = _label("", 14, Color(0.80, 0.75, 0.90))
	_mode_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mode_description.custom_minimum_size = Vector2(230, 76)
	queue.add_child(_mode_description)
	_pvp_settings_button=_action(_tr("CONFIGURAR PVP","PVP SETTINGS"))
	_pvp_settings_button.custom_minimum_size.y=42
	_pvp_settings_button.add_theme_font_size_override("font_size",13)
	_pvp_settings_button.pressed.connect(_open_pvp_settings)
	queue.add_child(_pvp_settings_button)
	var progress_heading := _label(_tr("PROGRESSO DO PERFIL", "PROFILE PROGRESS"), 11, MUTED)
	queue.add_child(progress_heading)
	_xp_bar = ProgressBar.new()
	_xp_bar.max_value = 500
	_xp_bar.show_percentage = false
	_xp_bar.custom_minimum_size.y = 7
	_xp_bar.modulate = ORANGE
	queue.add_child(_xp_bar)
	var level_hint := _label(_tr("Ganhe XP derrotando jogadores e zumbis.", "Earn XP by defeating players and zombies."), 12, MUTED)
	level_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	queue.add_child(level_hint)
	var stats_button := _action(_tr("ESTATÍSTICAS E MISSÕES", "STATS AND MISSIONS"))
	stats_button.name = "StatsMissions"
	stats_button.custom_minimum_size.y = 40
	stats_button.add_theme_font_size_override("font_size", 13)
	stats_button.pressed.connect(_open_stats)
	queue.add_child(stats_button)
	var filler := Control.new()
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	queue.add_child(filler)
	start_button = _action(_tr("JOGAR", "PLAY"), true)
	start_button.name = "PlaySolo"
	start_button.custom_minimum_size.y = 68
	start_button.add_theme_font_size_override("font_size", 24)
	start_button.pressed.connect(func():
		if _next_game_mode == "pvp":
			open_online_lobby()
		else:
			start_current_game())
	queue.add_child(start_button)
	online_button = _action(_tr("JOGAR COM AMIGOS", "PLAY WITH FRIENDS"))
	online_button.name = "PlayOnline"
	online_button.add_theme_font_size_override("font_size", 14)
	online_button.pressed.connect(open_online_lobby)
	queue.add_child(online_button)
	var account_note := _label(_tr("PERFIL LOCAL", "LOCAL PROFILE"), 10, MUTED)
	account_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	queue.add_child(account_note)


func _make_preview() -> Control:
	if is_instance_valid(_shared_preview):
		return _shared_preview
	var source: Script = load("res://scripts/skin_preview.gd")
	_shared_preview = source.new()
	_shared_preview.name = "SharedCosmeticPreview"
	_shared_preview.set_skin(Profile.get_selected("skin"))
	_shown_skin = Profile.get_selected("skin")
	_previews.append(_shared_preview)
	return _shared_preview


func _build_locker(parent: Control) -> void:
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 18)
	parent.add_child(row)
	var stage := VBoxContainer.new()
	stage.custom_minimum_size.x = 320
	stage.name = "LockerPreviewStage"
	stage.add_theme_constant_override("separation", 8)
	row.add_child(stage)
	stage.add_child(_label(_tr("ITEM SELECIONADO", "SELECTED ITEM"), 17))
	var mount := Control.new()
	mount.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mount.custom_minimum_size.y = 170
	mount.name = "LockerPreviewMount"
	stage.add_child(mount)
	_preview_mounts["locker"] = mount
	var rotate := _label(_tr("Arraste para girar 360° · ajuste o zoom", "Drag to rotate 360° · adjust zoom"), 12, MUTED)
	rotate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stage.add_child(rotate)
	var view_controls := HBoxContainer.new()
	view_controls.alignment = BoxContainer.ALIGNMENT_CENTER
	view_controls.name = "PreviewZoomControls"
	view_controls.z_index = 2
	mount.add_child(view_controls)
	view_controls.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	view_controls.offset_left = -146
	view_controls.offset_top = -36
	view_controls.offset_right = -4
	view_controls.offset_bottom = -2
	for spec in [["−", -0.12], ["↺", 0.0], ["+", 0.12]]:
		var view_button := _action(str(spec[0]))
		view_button.name = "PreviewView_" + str(spec[0])
		view_button.custom_minimum_size = Vector2(46, 34)
		view_button.add_theme_font_size_override("font_size", 19)
		view_controls.add_child(view_button)
		var amount: float = float(spec[1])
		view_button.pressed.connect(func():
			if not is_instance_valid(_shared_preview): return
			if is_zero_approx(amount): _shared_preview.reset_view()
			else: _shared_preview.set_zoom(_shared_preview._zoom + amount))
	_cosmetic_status = _label("", 16, Color.WHITE)
	_cosmetic_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stage.add_child(_cosmetic_status)
	_locker_description = _label("", 12, MUTED)
	_locker_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_locker_description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_locker_description.custom_minimum_size.y = 30
	stage.add_child(_locker_description)
	_equipped_notice = _label("", 12, MUTED)
	_equipped_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stage.add_child(_equipped_notice)
	_equip_button = _action(_tr("EQUIPAR", "EQUIP"), true)
	_equip_button.name = "EquipCosmetic"
	_equip_button.custom_minimum_size.y = 40
	_equip_button.pressed.connect(func(): _equip(_locker_tab, _candidate(_locker_tab)))
	stage.add_child(_equip_button)
	_music_preview_button = _action(_tr("OUVIR PRÉVIA", "PREVIEW MUSIC"))
	_music_preview_button.name = "PreviewLobbyMusic"
	_music_preview_button.pressed.connect(func(): _audio.preview_music(_candidate("music")))
	stage.add_child(_music_preview_button)
	_wheel_row = VBoxContainer.new()
	stage.add_child(_wheel_row)
	var slot_line := HBoxContainer.new()
	_wheel_row.add_child(slot_line)
	var slot_label := _label(_tr("Roda: 1", "Slot: 1"), 12, MUTED)
	slot_line.add_child(slot_label)
	_wheel_slot = HSlider.new()
	_wheel_slot.name = "EmoteWheelSlot"
	_wheel_slot.min_value = 0
	_wheel_slot.max_value = 7
	_wheel_slot.step = 1
	_wheel_slot.custom_minimum_size.y = 32
	_wheel_slot.value_changed.connect(func(value: float): slot_label.text = _tr("Roda: %d", "Slot: %d") % (int(value) + 1))
	_wheel_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot_line.add_child(_wheel_slot)
	_ui_controls.append(_wheel_slot)
	var assign := _action(_tr("USAR NESTA POSIÇÃO", "ASSIGN TO SLOT"))
	assign.name = "AssignEmoteWheel"
	assign.custom_minimum_size.y = 34
	assign.add_theme_font_size_override("font_size", 13)
	assign.pressed.connect(_assign_wheel_slot)
	_wheel_row.add_child(assign)
	_stop_emote_button = _action(_tr("PARAR EMOTE", "STOP EMOTE"))
	_stop_emote_button.name = "StopEmote"
	_stop_emote_button.custom_minimum_size.y = 34
	_stop_emote_button.add_theme_font_size_override("font_size", 12)
	_stop_emote_button.pressed.connect(func(): _play_emote(""))
	stage.add_child(_stop_emote_button)
	var panel := _panel(PANEL, 16)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	_locker_heading = _label(_tr("SUA COLEÇÃO", "YOUR COLLECTION"), 20)
	column.add_child(_locker_heading)
	var tabs := GridContainer.new()
	tabs.name = "LockerCategories"
	tabs.columns = 3
	tabs.add_theme_constant_override("h_separation", 6)
	tabs.add_theme_constant_override("v_separation", 6)
	column.add_child(tabs)
	for pair in [["skin", _tr("PERSONAGENS", "OUTFITS")], ["melee", _tr("FACAS", "KNIVES")], ["wrap", _tr("ENVELOPES", "WRAPS")], ["emote", _tr("EMOTES", "EMOTES")], ["glider_color", _tr("PLANADORES", "GLIDERS")], ["music", _tr("MÚSICAS DO LOBBY", "LOBBY MUSIC")]]:
		var kind := str(pair[0])
		var tab := _action(str(pair[1]))
		tab.name = "LockerTab_" + kind
		tab.add_theme_font_size_override("font_size", 12)
		tab.custom_minimum_size.y = 38
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(func(): _show_locker_tab(kind))
		tabs.add_child(tab)
		_locker_tabs[kind] = tab
	var scroll := ScrollContainer.new()
	scroll.name = "LockerScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var contents := VBoxContainer.new()
	contents.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(contents)
	for kind in ["skin", "melee", "wrap", "emote", "glider_color", "music"]:
		var grid := GridContainer.new()
		grid.name = "Inventory_" + kind
		grid.columns = 3
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 10)
		contents.add_child(grid)
		_locker_pages[kind] = grid
		_cosmetic_buttons[kind] = {}
		for id in (Weapons.all_ids() if kind == "weapon" else Profile.get_owned(kind)):
			_build_cosmetic_card(grid, kind, str(id))
	_show_locker_tab("skin")


func _cosmetic_entry(kind: String, id: String) -> Dictionary:
	match kind:
		"skin": return Cosmetics.get_skin(id)
		"wrap": return Cosmetics.get_wrap(id)
		"melee": return Cosmetics.get_melee(id)
		"music": return Cosmetics.get_music(id)
		"glider_color": return Cosmetics.get_glider_color(id)
		"weapon":
			var entry := Weapons.get_weapon(id)
			entry["id"] = id
			entry["rarity"] = "common"
			return entry
		_: return Cosmetics.get_emote(id)


func _cosmetic_name(kind: String, id: String) -> String:
	if str(Settings.get_value("language", "pt")) == "en":
		return {"classic": "Omega Edge" if kind == "melee" else "Classic", "ember": "Cracked Magma", "arctic": "Digital Glacier", "nebula": "Galaxy X", "circuit": "Neon Claw", "solstice": "Aurora", "wave": "Greeting", "orbit_step": "Orbit step", "shuffle_x": "Shuffle X", "original": "Omega X Original — Classic", "remix": "Omega X Remix", "shuffle_011": "Turbo Steps", "robot_011": "Mime Wall", "moonwalk_011": "Cowboy Lasso", "disco_011": "Air Guitar", "sync_011": "Jumping Jacks", "hiphop_011": "Electric Wave", "festival_011": "Cheer", "fusion_011": "Floating Meditation"}.get(id, str(_cosmetic_entry(kind, id).name))
	return str(_cosmetic_entry(kind, id).name)


func _build_cosmetic_card(parent: GridContainer, kind: String, id: String) -> void:
	var entry := _cosmetic_entry(kind, id)
	var rarity := str(entry.get("rarity", "common"))
	var color: Color = Cosmetics.rarity_color(rarity)
	var card := _action("")
	card.name = "Cosmetic_" + kind + "_" + id
	card.toggle_mode = true
	card.custom_minimum_size = Vector2(150, 196)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.set_meta("rarity_color", color)
	card.set_meta("cosmetic_kind", kind)
	card.set_meta("cosmetic_id", id)
	for state in ["normal", "hover", "pressed", "focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.075, 0.04, 0.14) if state == "normal" else color.darkened(0.78 if state == "hover" else 0.68)
		style.border_color = color.darkened(0.5) if state == "normal" else color
		style.set_border_width_all(1 if state == "normal" else 2)
		style.border_width_bottom = 4
		style.set_corner_radius_all(14)
		style.corner_detail = 8
		card.add_theme_stylebox_override(state, style)
	card.pressed.connect(func(): _select_cosmetic(kind, id))
	parent.add_child(card)
	_cosmetic_buttons[kind][id] = card
	if kind == "skin":
		_skin_buttons[id] = card
	var inside := VBoxContainer.new()
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inside.offset_left = 10
	inside.offset_right = -10
	inside.offset_top = 8
	inside.offset_bottom = -8
	card.add_child(inside)
	var thumbnail_path := "res://art/ui/wardrobe/%s_%s.png" % [kind, id]
	if kind != "music":
		var portrait := TextureRect.new()
		portrait.name = "ModelThumbnail"
		if ResourceLoader.exists(thumbnail_path): portrait.texture = load(thumbnail_path)
		elif kind == "skin": portrait.texture = load(str(entry.portrait))
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.custom_minimum_size.y = 126
		portrait.size_flags_vertical = Control.SIZE_EXPAND_FILL
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait.set_meta("model_render", thumbnail_path)
		inside.add_child(portrait)
	else:
		var icon := _label("♫", 58, color)
		icon.size_flags_vertical = Control.SIZE_EXPAND_FILL
		icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		inside.add_child(icon)
	var name_label := _label(_cosmetic_name(kind, id), 14)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inside.add_child(name_label)
	card.set_meta("name_label", name_label)
	if kind == "music" and bool(entry.get("default", false)):
		inside.add_child(_label(_tr("PADRÃO", "DEFAULT"), 11, MUTED))
	inside.add_child(_label(Cosmetics.rarity_name(rarity, str(Settings.get_value("language", "pt"))).to_upper(), 11, color))


func _show_locker_tab(kind: String) -> void:
	if not _locker_pages.has(kind):
		return
	_cancel_pointer()
	_locker_tab = kind
	for key in _locker_pages:
		_locker_pages[key].visible = key == kind
		_locker_tabs[key].modulate = ACCENT if key == kind else Color.WHITE
	_stop_emote_button.visible = kind == "emote"
	_music_preview_button.visible = kind == "music"
	_wheel_row.visible = kind == "emote"
	if kind != "music" and is_instance_valid(_audio) and _audio.is_previewing():
		_audio.play_selected_music()
	if is_instance_valid(_shared_preview):
		_play_emote("")
		if _shared_preview.has_method("set_equipment"):
			_shared_preview.set_equipment(kind, Profile.get_selected("wrap"), Profile.get_selected("melee"))
	_select_cosmetic(kind, _candidate(kind), false)


func _candidate(kind: String) -> String:
	return str(_preview_selection.get(kind, "rifle" if kind == "weapon" else Profile.get_selected(kind)))


func _select_cosmetic(kind: String, id: String, preview_audio: bool = true) -> void:
	if not (Weapons.is_valid(id) if kind == "weapon" else Profile.owns(kind, id)):
		return
	_preview_selection[kind] = id
	if is_instance_valid(_shared_preview):
		if kind == "skin":
			_shared_preview.set_skin(id)
			_shown_skin = id
		_shared_preview.set_weapon(_candidate("weapon"))
		_shared_preview.set_glider_color(_candidate("glider_color"))
		_shared_preview.set_equipment(kind, _candidate("wrap"), _candidate("melee"))
		if kind == "emote":
			_play_emote(id)
	if kind == "music" and preview_audio:
		_audio.preview_music(id)
	_refresh_cosmetic_selection()


func _assign_wheel_slot() -> void:
	var wheel := Profile.get_emote_wheel()
	var id := _candidate("emote")
	var previous := wheel.find(id)
	var next := clampi(int(_wheel_slot.value), 0, wheel.size() - 1)
	if previous >= 0:
		var displaced: String = wheel[next]
		wheel[next] = id
		wheel[previous] = displaced
		Profile.set_emote_wheel(wheel)
		_audio.play("confirm")
	_refresh_cosmetic_selection()


func _refresh_cosmetic_selection() -> void:
	for kind in _cosmetic_buttons:
		var equipped := Profile.get_selected(kind)
		for id in _cosmetic_buttons[kind]:
			var card: Button = _cosmetic_buttons[kind][id]
			card.set_pressed_no_signal(id == _candidate(kind))
			var label: Label = card.get_meta("name_label")
			label.text = ("✓ " if id == equipped else "") + _cosmetic_name(kind, id)
	if is_instance_valid(_cosmetic_status):
		var id := _candidate(_locker_tab)
		var entry := _cosmetic_entry(_locker_tab, id)
		_cosmetic_status.text = _cosmetic_name(_locker_tab, id)
		_cosmetic_status.modulate = Cosmetics.rarity_color(str(entry.get("rarity", "common")))
		var equipped := id == Profile.get_selected(_locker_tab)
		_equip_button.visible = _locker_tab != "weapon"
		_locker_description.text = "" if _locker_tab == "skin" else str(entry.get("description", ""))
		if _locker_tab == "glider_color": _locker_description.text = _tr("Painéis metálicos e energia em duas cores. Visível para todos na partida.", "Metallic panels and two energy hues. Visible to everyone in the match.")
		elif _locker_tab == "weapon": _locker_description.text = _tr("Modelo de combate · envelope equipado aplicado", "Combat model · equipped wrap applied")
		elif _locker_tab == "emote": _locker_description.text = _tr("Prévia completa · escolha uma posição na roda", "Full preview · choose an emote wheel slot")
		_locker_description.visible = not _locker_description.text.is_empty()
		_locker_heading.text = _tr("SUA COLEÇÃO", "YOUR COLLECTION") + "  /  " + str(_cosmetic_buttons[_locker_tab].size())
		_equipped_notice.text = _tr("INSPECIONAR", "INSPECT") if _locker_tab == "weapon" else (_tr("EQUIPADO", "EQUIPPED") if equipped else _tr("Selecionado", "Selected"))
		_equip_button.text = _tr("EQUIPADO", "EQUIPPED") if equipped else _tr("EQUIPAR", "EQUIP")
		_equip_button.disabled = equipped
		if _locker_tab == "emote":
			_wheel_slot.value = maxi(0, Profile.get_emote_wheel().find(id))


func _build_friends(parent: Control) -> void:
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 18)
	parent.add_child(row)
	var panel := _panel(PANEL, 20)
	panel.custom_minimum_size.x = 360
	row.add_child(panel)
	var friends_column := VBoxContainer.new()
	friends_column.add_theme_constant_override("separation", 10)
	panel.add_child(friends_column)
	friends_column.add_child(_label(_tr("AMIGOS", "FRIENDS"), 23))
	_friends_notice = _label(_tr("Amigos salvos neste aparelho. O status online é atualizado quando vocês estão na mesma sala.", "Friends saved on this device. Online status updates when you share a room."), 13, MUTED)
	_friends_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_friends_notice.custom_minimum_size.x = 300
	friends_column.add_child(_friends_notice)
	var list_scroll := ScrollContainer.new()
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	friends_column.add_child(list_scroll)
	_friends_list = VBoxContainer.new()
	_friends_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_friends_list.add_theme_constant_override("separation", 8)
	list_scroll.add_child(_friends_list)
	var join := _action(_tr("ABRIR SALAS E CONVITES", "OPEN ROOMS AND INVITES"), true)
	join.add_theme_font_size_override("font_size", 14)
	join.pressed.connect(open_online_lobby)
	friends_column.add_child(join)
	var chat := _panel(Color(0.04, 0.02, 0.10, 0.94), 20)
	chat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(chat)
	var chat_column := VBoxContainer.new()
	chat_column.add_theme_constant_override("separation", 12)
	chat.add_child(chat_column)
	chat_column.add_child(_label(_tr("CONVERSA DA SALA", "ROOM CHAT"), 22))
	_chat_log = RichTextLabel.new()
	_chat_log.bbcode_enabled = false
	_chat_log.selection_enabled = true
	_chat_log.scroll_following = true
	_chat_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chat_log.text = _tr("Entre em uma sala para conversar com seus amigos.\n", "Join a room to chat with your friends.\n")
	chat_column.add_child(_chat_log)
	var compose := HBoxContainer.new()
	chat_column.add_child(compose)
	_chat_input = LineEdit.new()
	_chat_input.placeholder_text = _tr("Escreva uma mensagem…", "Write a message…")
	_chat_input.max_length = 180
	_chat_input.custom_minimum_size.y = 46
	_chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_input.text_submitted.connect(func(_text: String): _send_chat())
	_ui_controls.append(_chat_input)
	compose.add_child(_chat_input)
	var send := _action(_tr("ENVIAR", "SEND"), true)
	send.custom_minimum_size = Vector2(110, 46)
	send.add_theme_font_size_override("font_size", 14)
	send.pressed.connect(_send_chat)
	compose.add_child(send)


func _build_settings(parent: Control) -> void:
	var panel := _panel(PANEL, 20)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(panel)
	_menu_scroll = ScrollContainer.new()
	_menu_scroll.name = "LauncherScroll"
	_menu_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(_menu_scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 12)
	_menu_scroll.add_child(column)
	column.add_child(_label(_tr("CONFIGURAÇÕES GERAIS", "GENERAL SETTINGS"), 24))
	var language := _choice(column, _tr("IDIOMA", "LANGUAGE"), ["PORTUGUÊS", "ENGLISH"])
	language.select(1 if str(Settings.get_value("language", "pt")) == "en" else 0)
	language.selection_changed.connect(func(index: int):
		Settings.set_value("language", "en" if index == 1 else "pt")
		_rebuild_lobby.call_deferred())
	column.add_child(_label(_tr("CONTROLES", "CONTROLS"), 20))
	var aim := _choice(column, _tr("MODO DE MIRA", "AIM MODE"), [_tr("SEGURAR PARA MIRAR", "HOLD TO AIM"), _tr("TOCAR PARA MIRAR", "TAP TO AIM")])
	aim.name = "AimModeChoice"
	aim.select(1 if str(Settings.get_value("aim_mode")) == "toggle" else 0)
	aim.selection_changed.connect(func(index: int): Settings.set_value("aim_mode", "toggle" if index == 1 else "hold"))
	_setting_slider(column, _tr("Câmera: sensibilidade horizontal", "Camera: horizontal sensitivity"), "camera_sensitivity_x", 0.1, 3.0, 0.05)
	_setting_slider(column, _tr("Câmera: sensibilidade vertical", "Camera: vertical sensitivity"), "camera_sensitivity_y", 0.1, 3.0, 0.05)
	_setting_slider(column, _tr("Mira: sensibilidade horizontal", "Aim: horizontal sensitivity"), "aim_sensitivity_x", 0.1, 3.0, 0.05)
	_setting_slider(column, _tr("Mira: sensibilidade vertical", "Aim: vertical sensitivity"), "aim_sensitivity_y", 0.1, 3.0, 0.05)
	_setting_slider(column, _tr("Assistência de mira (0 = desligada)", "Aim assist (0 = off)"), "aim_assist", 0.0, 1.0, 0.05)
	_setting_toggle(column, _tr("Permitir corrida automática", "Enable auto-run"), "auto_run_enabled")
	_setting_toggle(column, _tr("Coletar munição automaticamente", "Automatically collect ammo"), "auto_pickup_ammo")
	_setting_toggle(column, _tr("Deslizar ao agachar correndo", "Slide when crouching while running"), "slide_enabled")
	_setting_toggle(column, _tr("Indicadores de acerto", "Hit markers"), "hit_markers")
	_setting_toggle(column, _tr("HUD com alto contraste", "High-contrast HUD"), "high_contrast_hud")
	_setting_slider(column, _tr("Raio de detecção de zumbis (m)", "Zombie detection radius (m)"), "zombie_detection_radius", 10.0, 160.0, 10.0)
	_setting_slider(column, _tr("Altura do marcador azul (m)", "Blue marker height (m)"), "marker_height", 30.0, 140.0, 5.0)
	_setting_slider(column, _tr("Espessura do marcador azul (m)", "Blue marker width (m)"), "marker_width", 1.5, 6.0, 0.1)
	var fps := CheckBox.new()
	fps.text = _tr("Mostrar FPS", "Show FPS")
	fps.custom_minimum_size.y = 44
	fps.set_pressed_no_signal(bool(Settings.get_value("show_fps", false)))
	fps.toggled.connect(func(value: bool): Settings.set_value("show_fps", value))
	column.add_child(fps)
	_ui_controls.append(fps)
	var fps_limit := _choice(column, _tr("LIMITE DE FPS", "FPS LIMIT"), ["30 FPS", "60 FPS", "90 FPS", "120 FPS", _tr("ILIMITADO", "UNLIMITED")])
	fps_limit.name = "FrameLimit016"
	fps_limit.select(maxi(0, Settings.FPS_LIMITS.find(int(Settings.get_value("fps_limit", 60)))))
	fps_limit.selection_changed.connect(func(index: int): Settings.set_value("fps_limit", Settings.FPS_LIMITS[index]))
	_setting_toggle(column, _tr("Sincronização vertical (VSync)", "Vertical synchronization (VSync)"), "vsync")
	_setting_toggle(column, _tr("Central de diagnóstico (FPS, rede, erros, relatório de bug)", "Diagnostics hub (FPS, network, errors, bug report)"), "diagnostics_overlay")
	_setting_slider(column, _tr("Volume da música", "Music volume"), "music_volume", 0.0, 1.0, 0.05)
	_setting_slider(column, _tr("Volume dos efeitos", "Sound effects volume"), "sfx_volume", 0.0, 1.0, 0.05)
	_setting_slider(column, _tr("Volume da interface", "Interface volume"), "ui_volume", 0.0, 1.0, 0.05)
	_setting_slider(column, _tr("Volume do ambiente", "Ambience volume"), "ambient_volume", 0.0, 1.0, 0.05)
	column.add_child(_label(_tr("GRÁFICOS E AMBIENTE", "GRAPHICS AND ENVIRONMENT"), 20))
	quality_option = _choice(column, _tr("QUALIDADE VISUAL", "VISUAL QUALITY"), [_tr("MÍNIMO", "MINIMUM"), _tr("EQUILIBRADO", "BALANCED"), _tr("ALTO", "HIGH"), _tr("ULTRA", "ULTRA")])
	status_label = _label("", 14, MUTED)
	status_label.custom_minimum_size.y = 30
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(status_label)
	distance_option = _choice(column, _tr("DISTÂNCIA DO MUNDO", "WORLD DISTANCE"), ["120 m", "220 m", "360 m", "480 m"])
	grass_option = _choice(column, _tr("DISTÂNCIA DA GRAMA", "GRASS DISTANCE"), ["16 m", "32 m", "48 m", "64 m", "96 m", "128 m"])
	_build_graphics_overrides(column)
	_clock_settings = TimeSettings.new()
	_clock_settings.name = "LauncherWorldClock016"
	_clock_settings.configure(get_node_or_null("/root/Session"), _next_game_mode)
	column.add_child(_clock_settings)
	column.add_child(_label(_tr("CONTA", "ACCOUNT"), 20))
	_google_button = _action(_tr("LOGIN GOOGLE · EM PREPARAÇÃO", "GOOGLE SIGN-IN · COMING LATER"))
	_google_button.disabled = true
	_google_button.pressed.connect(_begin_google_login)
	column.add_child(_google_button)
	_account_notice = _label(_tr("Este perfil é salvo no aparelho. Ao excluir o jogo, o progresso pode ser perdido. Login Google e reserva global de nick serão ativados quando o serviço de contas estiver configurado.", "This profile is saved on your device. Uninstalling the game may erase progress. Google sign-in and global nickname reservation will be enabled once the account service is configured."), 14, MUTED)
	_account_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_account_notice)
	var about := _action(_tr("SOBRE A PROJECT X", "ABOUT PROJECT X"))
	about.name = "ProjectXAboutButton"
	about.custom_minimum_size.y = 44
	about.pressed.connect(_open_about)
	column.add_child(about)


## 0.1.9: opções gráficas individuais; "AUTO" segue a qualidade visual escolhida.
func _build_graphics_overrides(column: VBoxContainer) -> void:
	var saved := GraphicsOverrides019.load_all()
	var auto := _tr("AUTO", "AUTO")
	var off := _tr("DESLIGADO", "OFF")
	var on := _tr("LIGADO", "ON")
	for spec in [
		["shadows", _tr("SOMBRAS", "SHADOWS"), [auto, off, on]],
		["resolution", _tr("RESOLUÇÃO 3D", "3D RESOLUTION"), [auto, "50%", "75%", "100%"]],
		["antialias", _tr("ANTISSERRILHADO", "ANTI-ALIASING"), [auto, off, "2x", "4x"]],
		["effects", _tr("EFEITOS DE LUZ (BRILHO E COR)", "LIGHT EFFECTS (GLOW AND COLOR)"), [auto, off, on]],
		["water", _tr("ÁGUA", "WATER"), [auto, _tr("SIMPLES", "SIMPLE"), _tr("COMPLETA", "FULL")]]]:
		var key := str(spec[0])
		var choice := _choice(column, str(spec[1]), spec[2])
		choice.name = "Graphics019_" + key
		choice.select(maxi(0, GraphicsOverrides019.OPTIONS[key].find(str(saved[key]))))
		choice.selection_changed.connect(func(index: int): GraphicsOverrides019.set_value(key, GraphicsOverrides019.OPTIONS[key][index]))
	var hint := _label(_tr("Vale na próxima partida. Desligar sombras e efeitos e usar resolução 75% ou 50% deixa o jogo mais leve.", "Applies to the next match. Turning shadows and effects off and using 75% or 50% resolution makes the game lighter."), 13, MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(hint)


func _setting_toggle(parent: VBoxContainer, caption: String, key: String) -> void:
	var toggle := CheckBox.new()
	toggle.name = "Setting_" + key
	toggle.text = caption
	toggle.custom_minimum_size.y = 44
	toggle.set_pressed_no_signal(bool(Settings.get_value(key)))
	toggle.toggled.connect(func(value: bool): Settings.set_value(key, value))
	parent.add_child(toggle)
	_ui_controls.append(toggle)


func _can_choose_time() -> bool:
	var session := get_node_or_null("/root/Session")
	var in_room: bool = session != null and session.is_in_room()
	return TimeRules.can_choose_time(_next_game_mode, in_room, in_room and int(session.peer_id) == int(session.room_owner))


func _update_time_permission() -> void:
	if is_instance_valid(_clock_settings): _clock_settings.refresh(_next_game_mode)


func _setting_slider(parent: VBoxContainer, caption: String, key: String, low: float, high: float, step: float) -> void:
	var heading := HBoxContainer.new()
	parent.add_child(heading)
	var label := _label(caption, 14, MUTED)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(label)
	var value_label := _label("%.2f" % float(Settings.get_value(key)), 14)
	heading.add_child(value_label)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = float(Settings.get_value(key))
	slider.custom_minimum_size.y = 40
	slider.value_changed.connect(func(value: float): Settings.set_value(key, value); value_label.text = "%.2f" % value)
	parent.add_child(slider)
	_ui_controls.append(slider)


func _show_page(key: String) -> void:
	if is_instance_valid(_online_panel):
		var dialog: Control = _online_panel.get_active_dialog()
		if dialog != null: dialog.hide()
	if key != "locker" and is_instance_valid(_audio) and _audio.is_previewing():
		_audio.play_selected_music()
	_cancel_pointer()
	_current_page = key
	for page_key in _pages:
		_pages[page_key].visible = page_key == key
	for tab_key in _tabs:
		_tabs[tab_key].modulate = ACCENT if tab_key == key else Color.WHITE
	if key == "friends":
		_refresh_friends()
	if key == "settings":
		_update_time_permission()
	if is_instance_valid(_online_panel): _online_panel.set_online_active(key == "online")
	_sync_preview()


func _sync_preview() -> void:
	if not is_instance_valid(_shared_preview):
		return
	var active := not _leaving and _modal == null and _current_page in ["play", "online", "locker"]
	if _preview_mounts.has(_current_page):
		var mount: Control = _preview_mounts[_current_page]
		if _shared_preview.get_parent() != mount:
			_shared_preview.reparent(mount, false)
			_shared_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if _shared_preview.has_method("set_equipment"):
			_shared_preview.set_equipment(_locker_tab if _current_page == "locker" else "skin", Profile.get_selected("wrap"), Profile.get_selected("melee"))
	if _shared_preview.has_method("set_active"):
		_shared_preview.set_active(active)
	else:
		_shared_preview.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	_shared_preview.set_process_input(active)
	if _shared_preview.has_method("set_rotation_enabled"):
		_shared_preview.set_rotation_enabled(_current_page == "locker")
	if _shared_preview.has_method("set_identity"):
		_shared_preview.set_identity(Profile.get_nick(), Profile.get_level(), _current_page in ["play", "online"])
	if _shared_preview.has_method("set_party"):
		var session := get_node_or_null("/root/Session")
		_shared_preview.set_party(session.get_player_profiles() if _current_page == "online" and session != null and session.is_in_room() else [], int(session.peer_id) if session != null else 0, int(session.room_owner) if session != null else 0)
	if _current_page in ["play", "online"]:
		_play_emote("")
		_shared_preview.set_skin(Profile.get_selected("skin"))
		_shown_skin = Profile.get_selected("skin")
	elif _current_page == "locker":
		_select_cosmetic(_locker_tab, _candidate(_locker_tab), false)


func _select_mode(mode: String) -> void:
	_next_game_mode = mode if mode in ["explore", "zombies", "pvp", "battle_royale"] else "explore"
	for key in _mode_buttons:
		_mode_buttons[key].modulate = ACCENT if key == _next_game_mode else Color.WHITE
	_mode_title.text = {"explore": _tr("EXPLORAÇÃO", "EXPLORATION"), "zombies": _tr("SOBREVIVÊNCIA", "ZOMBIE SURVIVAL"), "pvp": "PVP", "battle_royale": "BATTLE ROYALE"}[_next_game_mode]
	_mode_description.text = {"explore": _tr("Mapa livre, sem ondas de zumbis.", "Free exploration, without zombie waves."), "zombies": _tr("Ondas de zumbis.", "Zombie waves."), "pvp": _tr("De 2 a 32 jogadores. Todos contra todos ou equipes.", "2 to 32 players. Free for all or teams."), "battle_royale": _tr("26 participantes. Encontre equipamento e seja o último sobrevivente.", "26 participants. Find equipment and be the last survivor.")}[_next_game_mode]
	start_button.text = _tr("ENCONTRAR SALA", "FIND A ROOM") if mode == "pvp" else _tr("JOGAR", "PLAY")
	get_tree().set_meta("game_mode", _next_game_mode)
	_update_time_permission()
	_update_br_difficulty()
	if is_instance_valid(_pvp_settings_button):_pvp_settings_button.visible=_next_game_mode=="pvp"


func _update_br_difficulty() -> void:
	if not is_instance_valid(_br_difficulty_button): return
	_br_difficulty_button.visible = _next_game_mode == "battle_royale"
	var captions := {"easy": _tr("FÁCIL", "EASY"), "normal": "NORMAL", "hard": _tr("DIFÍCIL", "HARD")}
	_br_difficulty_button.text = "BOTS: " + str(captions.get(_br_difficulty, "NORMAL"))


func _update_profile() -> void:
	var profile: Dictionary = Profile.data()
	_nickname_label.text = str(profile.nick) if not str(profile.nick).is_empty() else _tr("NOVO JOGADOR", "NEW PLAYER")
	_level_label.text = _tr("NÍVEL %d  ·  %d XP", "LEVEL %d  ·  %d XP") % [int(profile.level), int(profile.xp)]
	_xp_bar.value = int(profile.xp) % 500
	_skin_title.text = ""
	if is_instance_valid(_shared_preview) and _shared_preview.has_method("set_identity"):
		_shared_preview.set_identity(str(profile.nick), int(profile.level), _current_page in ["play", "online"])
	if is_instance_valid(_shared_preview) and _shown_skin != str(profile.skin):
		_shared_preview.set_skin(str(profile.skin))
		_shown_skin = str(profile.skin)
	_refresh_cosmetic_selection()
	var session := get_node_or_null("/root/Session")
	if session != null and session.has_method("set_local_profile"):
		session.call("set_local_profile", profile)


func _equip(kind: String, id: String) -> void:
	if Profile.set_selected(kind, id) != OK:
		return
	_preview_selection[kind] = id
	if is_instance_valid(_shared_preview): _shared_preview.set_glider_color(Profile.get_selected("glider_color"))
	_audio.play("confirm")
	if kind == "music":
		_audio.play_selected_music()
	_update_profile()
	if is_instance_valid(_shared_preview) and _shared_preview.has_method("set_equipment"):
		_shared_preview.set_equipment(kind, Profile.get_selected("wrap"), Profile.get_selected("melee"))
	if kind == "emote":
		_play_emote(Profile.get_selected("emote"))


func _play_emote(id: String) -> void:
	if not id.is_empty() and not Profile.owns("emote", id):
		return
	if is_instance_valid(_shared_preview):
		var previous: String = _shared_preview._emote
		_shared_preview.set_emote(id)
		if id != previous:
			EventAudio015.play_ui(self, &"emote_stop" if id.is_empty() else &"emote_start")
			var session := get_node_or_null("/root/Session")
			if session != null and session.is_in_room() and not session.match_running:
				session.send_emote(id)


func _bind_accounts() -> void:
	if not is_instance_valid(_account_service):
		return
	_account_service.connect("capabilities_changed", _on_account_capabilities)
	_account_service.connect("google_authorization_required", _on_google_authorization)
	_account_service.connect("signed_in", _on_account_signed_in)
	_account_service.connect("request_failed", _on_account_error)
	_account_service.connect("request_completed", _on_account_response)
	if _account_service.is_configured():
		if _account_service.get_capabilities().is_empty():
			_account_service.probe()
		else:
			_on_account_capabilities(_account_service.get_capabilities())


func _on_account_capabilities(_capabilities: Dictionary) -> void:
	_google_button.disabled = not _account_service.can_google_sign_in()
	if not _google_button.disabled:
		_google_button.text = _tr("ENTRAR COM GOOGLE", "SIGN IN WITH GOOGLE")
		_account_notice.text = _tr("Conecte sua conta no navegador para recuperar o nick e o progresso salvos.", "Connect your account in the browser to restore your saved nickname and progress.")


func _begin_google_login() -> void:
	if _modal != null or not _account_service.can_google_sign_in():
		return
	var column := _open_modal("google", _tr("CONECTAR CONTA GOOGLE", "CONNECT GOOGLE ACCOUNT"))
	_google_status = _label(_tr("Preparando acesso seguro…", "Preparing secure sign-in…"), 16, MUTED)
	_google_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_google_status)
	var cancel := _action(_tr("CANCELAR", "CANCEL"))
	cancel.pressed.connect(func(): _account_service.cancel_authorization(); _close_modal())
	column.add_child(cancel)
	_account_service.begin_google_sign_in()


func _on_google_authorization(details: Dictionary) -> void:
	if _modal_kind != "google" or not is_instance_valid(_google_status):
		_account_service.cancel_authorization()
		return
	_google_status.text = _tr("Abra o navegador para entrar na sua conta Google. Depois, volte ao Omega X.", "Open your browser to sign in with Google. Then return to Omega X.")
	var code := str(details.get("user_code", ""))
	if not code.is_empty():
		_google_status.text += "\n" + _tr("Código: ", "Code: ") + code
	var open := _action(_tr("ABRIR LOGIN GOOGLE", "OPEN GOOGLE SIGN-IN"), true)
	open.pressed.connect(func(): _account_service.open_authorization_page())
	_google_status.get_parent().add_child(open)


func _on_account_signed_in(profile: Dictionary) -> void:
	var result: Dictionary = Profile.apply_cloud_profile(profile)
	if not bool(result.ok):
		_on_account_error("profile", str(result.error))
		return
	if _modal_kind == "google":
		_close_modal()
	_update_profile()
	_account_notice.text = _tr("Conta conectada. Seu nick e progresso foram restaurados.", "Account connected. Your nickname and progress have been restored.")
	_google_button.text = _tr("CONTA GOOGLE CONECTADA", "GOOGLE ACCOUNT CONNECTED")
	_google_button.disabled = true
	_audio.play("confirm")


func _on_account_error(_request_action: String, message: String) -> void:
	if _modal_kind == "google" and is_instance_valid(_google_status):
		_google_status.text = message
	elif is_instance_valid(_account_notice):
		_account_notice.text = message


func _on_account_response(action: String, response: Dictionary) -> void:
	if action == "profile" and _account_service.is_signed_in():
		var profile: Variant = response.get("profile", response)
		if profile is Dictionary:
			_on_account_signed_in(profile)


func _bind_session() -> void:
	var session := get_node_or_null("/root/Session")
	if session == null:
		return
	if session.has_signal("game_mode_changed"):
		session.connect("game_mode_changed", _select_mode)
	if session.has_signal("chat_message_received"):
		session.connect("chat_message_received", _on_chat_message)
	if session.has_signal("social_updated"):
		session.connect("social_updated", func(_state: Dictionary): _refresh_friends())
	if session.has_signal("squad_invite_received"):
		session.connect("squad_invite_received", _on_squad_invite)


func _refresh_friends() -> void:
	if _friends_list == null:
		return
	for child in _friends_list.get_children():
		child.queue_free()
	var session := get_node_or_null("/root/Session")
	var friends: Array = Profile.get_friends()
	if session != null and session.has_method("get_friends"):
		friends = session.call("get_friends")
	if friends.is_empty():
		var empty := _label(_tr("Nenhum amigo salvo.\nAdicione jogadores pela lista da sala.", "No saved friends.\nAdd players from the room list."), 15, MUTED)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_friends_list.add_child(empty)
	for friend in friends:
		if not friend is Dictionary:
			continue
		var row := VBoxContainer.new()
		row.add_child(_label(str(friend.get("nick", "Jogador")), 17))
		var online := bool(friend.get("online", false))
		row.add_child(_label(_tr("● Na sala", "● In room") if online else _tr("○ Fora desta sala", "○ Outside this room"), 12, Color(0.5, 0.96, 0.56) if online else MUTED))
		_friends_list.add_child(row)
		if online and int(friend.get("peer_id", 0)) > 0:
			var invite := _action(_tr("CONVIDAR PARA EQUIPE", "INVITE TO SQUAD"))
			invite.custom_minimum_size.y = 40
			invite.add_theme_font_size_override("font_size", 13)
			var peer_id := int(friend.peer_id)
			invite.pressed.connect(func():
				if session.has_method("invite_squad"):
					session.call("invite_squad", peer_id))
			row.add_child(invite)


func _send_chat() -> void:
	var text := _chat_input.text.strip_edges()
	if text.is_empty():
		return
	var session := get_node_or_null("/root/Session")
	if session == null or not session.has_method("is_in_room") or not session.is_in_room():
		_chat_log.append_text(_tr("Entre em uma sala para enviar mensagens.\n", "Join a room to send messages.\n"))
		return
	if session.has_method("send_chat"):
		session.call("send_chat", text)
		_chat_input.clear()


func _on_chat_message(message: Dictionary) -> void:
	if is_instance_valid(_chat_log):
		_chat_log.append_text(str(message.get("nick", "Jogador")) + ": " + str(message.get("text", "")) + "\n")


func _on_squad_invite(invite: Dictionary) -> void:
	if _current_page == "online" or _modal != null:
		return
	var column := _open_modal("invite", _tr("CONVITE DE EQUIPE", "SQUAD INVITATION"))
	var description := _label(str(invite.get("nick", "Jogador")) + _tr(" quer formar uma equipe com você.", " wants to form a squad with you."), 17)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(description)
	for accept in [true, false]:
		var button := _action(_tr("ACEITAR", "ACCEPT") if accept else _tr("RECUSAR", "DECLINE"), accept)
		button.pressed.connect(func():
			var session := get_node_or_null("/root/Session")
			if session != null and session.has_method("respond_squad_invite"):
				session.call("respond_squad_invite", int(invite.get("id", 0)), accept)
			_close_modal())
		column.add_child(button)


func _on_start_pressed() -> void:
	_select_mode("explore")
	start_current_game()


func _on_zombies_pressed() -> void:
	_select_mode("zombies")
	start_current_game()


func _on_online_pressed() -> void:
	open_online_lobby()


func start_current_game() -> void:
	if not Profile.has_nick():
		_open_nick_dialog()
		return
	_cancel_pointer()
	_apply_game_preferences()
	_suspend_lobby()
	var session := get_node_or_null("/root/Session")
	if session != null:
		if session.is_in_room():
			session.leave_room()
		if session.has_method("set_game_mode"):
			session.set_game_mode(_next_game_mode)
		if session.has_method("set_local_profile"):
			session.call("set_local_profile", Profile.data())
	get_tree().set_meta("game_mode", _next_game_mode)
	get_tree().set_meta("br_bot_count", 25)
	get_tree().set_meta("br_difficulty", _br_difficulty)
	Loader.go(get_tree(), GAME_SCENE, _tr("Pré-carregando sua partida…", "Preloading your match…"))


func open_online_lobby() -> void:
	if not Profile.has_nick():
		_open_nick_dialog()
		return
	_cancel_pointer()
	_apply_game_preferences()
	var session := get_node_or_null("/root/Session")
	if session != null and not session.is_in_room():
		session.set_game_mode(_next_game_mode)
		session.set_local_profile(Profile.data())
	_show_page("online")


func _build_online(parent: Control) -> void:
	_online_panel = OnlinePanel016.new()
	_online_panel.name = "IntegratedOnline016"
	_online_panel.embedded = true
	_online_panel.party_changed.connect(_on_party_updated)
	_online_panel.return_to_play.connect(func(): _show_page("play"))
	parent.add_child(_online_panel)
	_preview_mounts["online"] = _online_panel.preview_mount
	_online_panel._lobby_audio = _audio
	_online_panel.set_online_active(false)
	var clock_button: Button = _online_panel._new_button(_tr("HORÁRIO DA SALA", "ROOM TIME"), func(): _show_page("settings"))
	_online_panel._clock_mount.add_child(clock_button)
	var open_emotes := _action(_tr("EMOTES", "EMOTES"))
	open_emotes.name = "OpenEmotesOnline"
	open_emotes.custom_minimum_size = Vector2(150, 38)
	open_emotes.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	open_emotes.add_theme_font_size_override("font_size", 13)
	open_emotes.pressed.connect(_open_emote_wheel)
	_online_panel.preview_mount.get_parent().add_child(open_emotes)


func _open_emote_wheel() -> void:
	if not is_instance_valid(_emote_selector):
		_emote_selector = preload("res://scripts/online_dialog_016.gd").new()
		_emote_selector.title = _tr("EMOTES", "EMOTES")
		_emote_selector.min_size = Vector2i(480, 520)
		add_child(_emote_selector)
		_lobby_emote_wheel = preload("res://scripts/emote_wheel_016.gd").new()
		_lobby_emote_wheel.custom_minimum_size = Vector2(400, 400)
		_emote_selector.body.add_child(_lobby_emote_wheel)
		_lobby_emote_wheel.selected.connect(func(id: String): _play_emote(id); _emote_selector.hide())
		_lobby_emote_wheel.closed.connect(func(): _emote_selector.hide())
		_ui_controls.append_array(_emote_selector.get_controls())
	_lobby_emote_wheel.refresh()
	_emote_selector.popup_centered()


func _on_party_updated(profiles: Array) -> void:
	if _current_page != "online" or not is_instance_valid(_shared_preview): return
	var session := get_node_or_null("/root/Session")
	if session != null and _shared_preview.has_method("set_party"):
		_shared_preview.set_party(profiles, int(session.peer_id), int(session.room_owner))


func _open_nick_dialog() -> void:
	if _modal != null:
		return
	var column := _open_modal("nick", _tr("CRIAR NICK", "CREATE NICKNAME"))
	var intro := _label(_tr("Escolha seu nick permanente. Use de 3 a 20 letras, números ou _. Ele não poderá ser alterado neste perfil.", "Choose your permanent nickname. Use 3 to 20 letters, numbers or _. It cannot be changed for this profile."), 15, MUTED)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(intro)
	_nick_input = LineEdit.new()
	_nick_input.placeholder_text = _tr("Seu nick", "Your nickname")
	_nick_input.max_length = 20
	_nick_input.custom_minimum_size.y = 52
	_nick_input.add_theme_font_size_override("font_size", 23)
	_nick_input.text_submitted.connect(func(_value: String): _create_nick())
	column.add_child(_nick_input)
	_ui_controls.append(_nick_input)
	_nick_error = _label("", 13, Color(1, 0.5, 0.5))
	_nick_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_nick_error)
	var confirm := _action(_tr("CONFIRMAR NICK PERMANENTE", "CONFIRM PERMANENT NICKNAME"), true)
	confirm.add_theme_font_size_override("font_size", 16)
	confirm.pressed.connect(_create_nick)
	column.add_child(confirm)
	var local_info := _label(_tr("Perfil local: salvo neste aparelho. A exclusividade do nick é conferida ao entrar em uma sala; a reserva global chegará com o serviço de contas.", "Local profile: saved on this device. Nickname uniqueness is checked when joining a room; global reservation will arrive with the account service."), 12, MUTED)
	local_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(local_info)


var _nick_loading := false

func _create_nick() -> void:
	if _nick_loading or not is_instance_valid(_nick_input):
		return
	_nick_loading = true
	var nickname := _nick_input.text
	DisplayServer.virtual_keyboard_hide()
	var overlay := ColorRect.new()
	overlay.color = Color(0.025, 0.008, 0.065, 0.96)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.z_index = 100
	overlay.modulate.a = 0.0
	add_child(overlay)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 16)
	center.add_child(column)
	var spinner := _label("◌", 48)
	spinner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	spinner.custom_minimum_size = Vector2(80, 80)
	spinner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(spinner)
	var caption := _label(_tr("CARREGANDO...", "LOADING..."), 18)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(caption)
	await get_tree().process_frame
	spinner.pivot_offset = spinner.size * 0.5
	var spin := create_tween().set_loops()
	spin.tween_property(spinner, "rotation", TAU, 0.9).from(0.0)
	var fade := create_tween()
	fade.tween_property(overlay, "modulate:a", 1.0, 0.22)
	await fade.finished
	await get_tree().process_frame
	var result: Dictionary = Profile.create_nick(nickname)
	if bool(result.ok):
		_close_modal()
		_update_profile()
		_audio.play("confirm")
	else:
		_nick_error.text = str(result.error)
	await get_tree().process_frame
	var reveal := create_tween()
	reveal.tween_property(overlay, "modulate:a", 0.0, 0.3)
	await reveal.finished
	spin.kill()
	remove_child(overlay)
	overlay.queue_free()
	_nick_loading = false


func _open_modal(kind: String, title: String) -> VBoxContainer:
	_cancel_pointer()
	# A prévia recebe _input antes do Control pai; um diálogo deve tomar a frente.
	if is_instance_valid(_shared_preview):
		_shared_preview.set_process_input(false)
		if _shared_preview.has_method("set_active"):
			_shared_preview.set_active(false)
	_modal_kind = kind
	_modal = Control.new()
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_modal)
	var shade := ColorRect.new()
	shade.color = Color(0.005, 0.002, 0.02, 0.87)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal.add_child(center)
	var panel := _panel(Color(0.07, 0.035, 0.15), 26)
	panel.custom_minimum_size.x = minf(570,get_viewport_rect().size.x-24)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = minf(500,get_viewport_rect().size.x-80)
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	var heading := _label(title, 24)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(heading)
	return column


func _close_modal() -> void:
	_cancel_pointer()
	if _modal_kind == "google" and is_instance_valid(_account_service):
		_account_service.cancel_authorization()
	if is_instance_valid(_modal):
		# Remove dialog controls before freeing them: stale references break touch hit testing.
		for index in range(_ui_controls.size() - 1, -1, -1):
			var candidate = _ui_controls[index]
			if not is_instance_valid(candidate) or candidate == _modal or _modal.is_ancestor_of(candidate):
				_ui_controls.remove_at(index)
		_modal.hide()
		_modal.queue_free()
		_modal = null
	_modal_kind = ""
	_sync_preview()


func _open_pause() -> void:
	if _modal != null:
		return
	var column := _open_modal("pause", _tr("MENU RÁPIDO", "QUICK MENU"))
	var resume := _action(_tr("CONTINUAR", "CONTINUE"), true)
	resume.pressed.connect(_close_modal)
	column.add_child(resume)
	var config := _action(_tr("CONFIGURAÇÕES", "SETTINGS"))
	config.pressed.connect(func(): _close_modal(); _show_page("settings"))
	column.add_child(config)
	var quit := _action(_tr("SAIR DO JOGO", "EXIT GAME"))
	quit.pressed.connect(func(): get_tree().quit())
	column.add_child(quit)


func _rebuild_lobby() -> void:
	_apply_game_preferences()
	get_tree().reload_current_scene()


func _label(text_value: String, font_size: int = 16, color := Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _panel(color: Color, padding: int = 20) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = Color(1, 1, 1, 0.08)
	style.set_border_width_all(1)
	style.set_corner_radius_all(18)
	style.corner_detail = 8
	style.shadow_color = Color(0, 0, 0, 0.22)
	style.shadow_size = 10
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding
	style.content_margin_bottom = padding
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _action(text_value: String, primary: bool = false) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size.y = 48
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_color_override("font_color", INK if primary else Color.WHITE)
	button.add_theme_color_override("font_hover_color", INK if primary else Color.WHITE)
	button.add_theme_color_override("font_pressed_color", INK if primary else Color.WHITE)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = ACCENT if primary else Color(0.13, 0.075, 0.25, 0.82)
		if state in ["hover", "pressed"]:
			style.bg_color = style.bg_color.lightened(0.09 if state == "hover" else 0.16)
		if state == "disabled":
			style.bg_color = Color(0.075, 0.04, 0.13, 0.55)
		style.content_margin_left = 12
		style.content_margin_right = 12
		style.border_color = Color(1, 1, 1, 0.10) if not primary else Color(1, 0.93, 0.62, 0.0)
		style.set_border_width_all(1 if state != "focus" else 2)
		style.set_corner_radius_all(14)
		style.corner_detail = 8
		if state == "focus":
			style.border_color = Color(1, 1, 1, 0.75)
		button.add_theme_stylebox_override(state, style)
	button.mouse_entered.connect(func():
		if not button.disabled:
			_audio.play("hover"))
	button.pressed.connect(func(): _audio.play("select"))
	_buttons.append(button)
	_ui_controls.append(button)
	return button


func _choice(parent: VBoxContainer, title: String, items: Array, row_height: int = 44) -> InlineChoice:
	var group := VBoxContainer.new()
	group.add_theme_constant_override("separation", 5)
	parent.add_child(group)
	group.add_child(_label(title, 13, MUTED))
	var choice := InlineChoice.new()
	for text_value in items:
		choice.add_item(str(text_value))
	for button in choice.buttons:
		button.custom_minimum_size.y = row_height
		button.pressed.connect(func(): _audio.play("select"))
	group.add_child(choice)
	_buttons.append_array(choice.buttons)
	_ui_controls.append_array(choice.buttons)
	choice.selection_changed.connect(_on_options_changed)
	return choice


func _process(delta: float) -> void:
	_fps_time += delta
	if _fps_time >= 0.35 and _fps != null:
		_fps_time = 0
		_fps.text = "%d FPS" % Engine.get_frames_per_second() if bool(Settings.get_value("show_fps", false)) else ""


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		var online_dialog: Control = _online_panel.get_active_dialog() if is_instance_valid(_online_panel) else null
		if online_dialog != null:
			online_dialog.hide()
		elif _modal == null:
			_open_pause()
		elif _modal_kind != "nick":
			_close_modal()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			if _active_touch != -99:
				get_viewport().set_input_as_handled()
				return
			_touch_control = _control_at(event.position)
			_touch_scroll = _scroll_at(event.position, _touch_control)
			if _touch_control == null and _touch_scroll == null:
				if _modal != null:
					get_viewport().set_input_as_handled()
				return
			_active_touch = event.index
			_touch_origin = event.position
			_touch_scroll_origin = _touch_scroll.scroll_vertical if _touch_scroll != null else 0
			_touch_scrolling = false
			_touch_slider = false
			if _touch_control is LineEdit:
				_mouse_for_line(event.position, true)
		if event.index != _active_touch:
			return
		get_viewport().set_input_as_handled()
		if not event.pressed or event.canceled:
			var control := _touch_control
			var activate: bool = not event.canceled and not _touch_scrolling and is_instance_valid(control) \
					and control == _control_at(event.position)
			if control is LineEdit:
				_mouse_for_line(event.position, false)
			_cancel_pointer()
			if activate and control is OptionButton:
				control.show_popup()
			elif activate and control is BaseButton:
				if control.toggle_mode:
					control.button_pressed = not control.button_pressed
				control.pressed.emit()
			elif activate and control is HSlider:
				_move_slider(control, event.position)
	elif event is InputEventScreenDrag and event.index == _active_touch:
		var movement: Vector2 = event.position - _touch_origin
		if not _touch_slider and _touch_scroll != null and absf(movement.y) > 12 and absf(movement.y) > absf(movement.x):
			_touch_scrolling = true
		if not _touch_scrolling and _touch_control is HSlider and absf(movement.x) > 12 and absf(movement.x) > absf(movement.y):
			_touch_slider = true
		if _touch_scrolling:
			_touch_scroll.scroll_vertical = _touch_scroll_origin + roundi(_touch_origin.y - event.position.y)
		elif _touch_slider:
			_move_slider(_touch_control, event.position)
		get_viewport().set_input_as_handled()


func _mouse_for_line(point: Vector2, pressed: bool) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.position = point
	mouse.global_position = point
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = pressed
	mouse.device = InputEvent.DEVICE_ID_EMULATION
	get_viewport().push_input(mouse, true)


func _control_at(point: Vector2) -> Control:
	if is_instance_valid(_emote_selector) and _emote_selector.visible:
		var emote_controls: Array[Control] = _emote_selector.get_controls()
		for index in range(emote_controls.size()-1, -1, -1):
			var candidate: Control = emote_controls[index]
			if candidate.is_visible_in_tree() and candidate.get_global_rect().has_point(point): return candidate
		return _emote_selector
	var controls := _ui_controls.duplicate()
	if is_instance_valid(_clock_settings): controls.append_array(_clock_settings.get_controls())
	if is_instance_valid(_online_panel) and _current_page == "online":
		var dialog: Control = _online_panel.get_active_dialog()
		if dialog != null: controls = dialog.get_controls()
		else: controls.append_array(_online_panel.get_ui_controls())
	for index in range(controls.size() - 1, -1, -1):
		var candidate = controls[index]
		if not is_instance_valid(candidate) or not candidate is Control:
			continue
		var control: Control = candidate
		if not control.is_visible_in_tree() or not control.get_global_rect().has_point(point):
			continue
		if _modal != null and not _modal.is_ancestor_of(control):
			continue
		if control is BaseButton and control.disabled:
			continue
		var parent := control.get_parent()
		var clipped := false
		while parent is Control:
			if parent.clip_contents and not parent.get_global_rect().has_point(point):
				clipped = true
				break
			parent = parent.get_parent()
		if not clipped:
			return control
	return null


func _scroll_at(point: Vector2, control: Control) -> ScrollContainer:
	var parent: Node = control
	while parent != null:
		if parent is ScrollContainer and parent.get_v_scroll_bar().max_value > parent.get_v_scroll_bar().page:
			return parent
		parent = parent.get_parent()
	for scroll in find_children("*", "ScrollContainer", true, false):
		if scroll.is_visible_in_tree() and scroll.get_v_scroll_bar().max_value > scroll.get_v_scroll_bar().page and scroll.get_global_rect().has_point(point) \
				and (_modal == null or _modal.is_ancestor_of(scroll)):
			return scroll
	return null


func _move_slider(slider: HSlider, point: Vector2) -> void:
	var rect := slider.get_global_rect()
	slider.value = lerpf(slider.min_value, slider.max_value, clampf((point.x - rect.position.x) / maxf(rect.size.x, 1), 0, 1))


func _cancel_pointer() -> void:
	_active_touch = -99
	_touch_control = null
	_touch_scroll = null
	_touch_scrolling = false
	_touch_slider = false


func _notification(what: int) -> void:
	if not is_node_ready():
		return
	if what in [NOTIFICATION_WM_GO_BACK_REQUEST, NOTIFICATION_WM_CLOSE_REQUEST]:
		_open_pause()
	elif what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_cancel_pointer()
		_show_pause_on_resume = true
	elif what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED]:
		if _show_pause_on_resume:
			_show_pause_on_resume = false
			_open_pause.call_deferred()


func _apply_game_preferences() -> void:
	_save_preferences()
	get_tree().set_meta("graphics_quality", QUALITY_IDS[quality_option.selected])
	get_tree().set_meta("view_distance", VIEW_DISTANCES[distance_option.selected])
	get_tree().set_meta("grass_quality", grass_option.selected)
	get_tree().set_meta("graphics_from_launcher", true)


## 0.2.3: se o aparelho não deixa o jogo guardar nada (memória cheia, por exemplo),
## as opções e a instalação de conteúdo se perdem ao fechar. Agora isso aparece.
func _check_storage() -> void:
	if not is_inside_tree() or SafeConfig.storage_works():
		return
	var warning := Label.new()
	warning.name = "StorageWarning023"
	warning.text = _tr("O celular não deixou o jogo salvar suas opções. Libere espaço no armazenamento e abra o jogo de novo.",
		"Your phone did not let the game save your options. Free up storage and open the game again.")
	warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	warning.add_theme_font_size_override("font_size", 16)
	warning.add_theme_color_override("font_color", Color(1.0, 0.86, 0.35))
	warning.add_theme_constant_override("outline_size", 6)
	warning.add_theme_color_override("font_outline_color", Color(0.06, 0.015, 0.12))
	warning.mouse_filter = Control.MOUSE_FILTER_IGNORE
	warning.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	warning.offset_top = 8
	warning.offset_left = 60
	warning.offset_right = -60
	warning.z_index = 200
	add_child(warning)


func _save_preferences() -> void:
	var config := ConfigFile.new()
	SafeConfig.read(config, SETTINGS_PATH)
	# Remove a preferência antiga sem apagar as outras configurações do usuário.
	if config.has_section_key("graphics", "renderer"):
		config.erase_section_key("graphics", "renderer")
	config.set_value("graphics", "quality", QUALITY_IDS[quality_option.selected])
	config.set_value("graphics", "view_distance", VIEW_DISTANCES[distance_option.selected])
	config.set_value("graphics", "grass_quality", grass_option.selected)
	SafeConfig.write(config, SETTINGS_PATH)


func _load_preferences() -> void:
	_loading_preferences = true
	var config := ConfigFile.new()
	var has_saved_preferences := FileAccess.file_exists(SETTINGS_PATH) or FileAccess.file_exists(SETTINGS_PATH + ".bak")
	SafeConfig.read(config, SETTINGS_PATH)
	var quality := str(config.get_value("graphics", "quality", "balanced"))
	var distance := int(config.get_value("graphics", "view_distance", 220))
	var grass_quality := int(config.get_value("graphics", "grass_quality", 1))
	# Importa argumentos de templates antigos só no primeiro uso. Depois disso,
	# o menu salva a preferência atual, inclusive em APKs Gradle já personalizados.
	if not has_saved_preferences:
		for argument in OS.get_cmdline_user_args():
			if argument.begins_with("--plano-quality="):
				quality = argument.trim_prefix("--plano-quality=")
			elif argument.begins_with("--omega-view-distance="):
				distance = int(argument.trim_prefix("--omega-view-distance="))
			elif argument.begins_with("--omega-grass-quality="):
				grass_quality = int(argument.trim_prefix("--omega-grass-quality="))
	if get_tree().has_meta("graphics_quality"):
		quality = str(get_tree().get_meta("graphics_quality"))
	if get_tree().has_meta("view_distance"):
		distance = int(get_tree().get_meta("view_distance"))
	if get_tree().has_meta("grass_quality"):
		grass_quality = int(get_tree().get_meta("grass_quality"))
	quality_option.select(QUALITY_IDS.find(quality) if quality in QUALITY_IDS else 1)
	distance_option.select(VIEW_DISTANCES.find(distance) if distance in VIEW_DISTANCES else 1)
	grass_option.select(clampi(grass_quality, 0, GRASS_DISTANCES.size() - 1))
	_loading_preferences = false
	_update_quality_hint()
	_update_time_permission()


func _nearest_time(hours: float) -> int:
	if not is_finite(hours):
		return 1
	var wrapped := fposmod(hours, 24.0)
	var best := 1
	var nearest := INF
	for index in TIME_HOURS.size():
		var delta := absf(wrapped - TIME_HOURS[index])
		delta = minf(delta, 24.0 - delta)
		if delta < nearest:
			nearest = delta
			best = index
	return best


func _on_options_changed(_index: int) -> void:
	_update_quality_hint()
	if not _loading_preferences:
		_apply_game_preferences()


func _update_quality_hint() -> void:
	if is_instance_valid(status_label) and is_instance_valid(quality_option):
		var english := ["Lightweight vegetation and economical shadows.", "Balanced clarity and performance.", "Dynamic lighting, wind, detailed textures and soft shadows.", "Sharper shadows, rich vegetation and full atmosphere."]
		status_label.text = _tr(QUALITY_HINTS[quality_option.selected], str(english[quality_option.selected]))


func _suspend_lobby() -> void:
	_leaving = true
	set_process(false)
	if is_instance_valid(_shared_preview):
		_shared_preview.set_process_input(false)
		if _shared_preview.has_method("set_active"):
			_shared_preview.set_active(false)
	if is_instance_valid(_audio) and _audio.has_method("stop_all"):
		_audio.stop_all()
	if is_instance_valid(_account_service):
		_account_service.cancel_authorization()


func _exit_tree() -> void:
	_suspend_lobby()


func _open_pvp_settings()->void:
	if _modal!=null:return
	var column:=_open_modal("pvp",_tr("PVP · CONFIGURAÇÃO DA SALA","PVP · ROOM SETTINGS"))
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size=Vector2(0,minf(340,get_viewport_rect().size.y*.48))
	column.add_child(scroll)
	var options:=PvpOptions.new()
	options.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.add_child(options)
	var register:=func():
		for control in options.get_controls():
			if control not in _ui_controls:_ui_controls.append(control)
	options.controls_changed.connect(register)
	options.configure(get_node_or_null("/root/Session"))
	register.call()
	var close:=_action(_tr("CONCLUÍDO","DONE"),true)
	close.custom_minimum_size.y=44
	close.pressed.connect(_close_modal)
	column.add_child(close)


## 0.1.9: estatísticas permanentes, histórico e missões diárias/semanais.
func _open_stats() -> void:
	if _modal != null: return
	var column := _open_modal("stats", _tr("ESTATÍSTICAS E MISSÕES", "STATS AND MISSIONS"))
	var scroll := ScrollContainer.new()
	scroll.name = "StatsScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, minf(360, get_viewport_rect().size.y * 0.52))
	column.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 6)
	scroll.add_child(body)
	var totals := PlayerStats019.get_totals()
	var minutes := int(float(totals.survival_seconds) / 60.0)
	body.add_child(_label(_tr("TOTAL", "TOTALS"), 13, MUTED))
	for line in [
		_tr("Partidas: %d   ·   Vitórias: %d", "Matches: %d   ·   Wins: %d") % [int(totals.matches), int(totals.wins)],
		_tr("Abates: %d   ·   Zumbis derrotados: %d", "Kills: %d   ·   Zombies defeated: %d") % [int(totals.kills), int(totals.zombie_kills)],
		_tr("Tempo sobrevivido: %d min   ·   Top 10: %d", "Time survived: %d min   ·   Top 10: %d") % [minutes, int(totals.top10)],
		_tr("Melhor colocação no Battle Royale: %s", "Best Battle Royale placement: %s") % ("#%d" % int(totals.best_placement) if int(totals.best_placement) > 0 else "—")]:
		body.add_child(_label(line, 15))
	body.add_child(_label(_tr("MISSÕES", "MISSIONS"), 13, MUTED))
	for mission in PlayerStats019.get_missions():
		var period := _tr("Diária", "Daily") if mission.kind == "daily" else _tr("Semanal", "Weekly")
		var status := _tr("CONCLUÍDA", "DONE") if bool(mission.done) else "%d/%d" % [int(mission.progress), int(mission.goal)]
		var row := _label("%s · %s — %s  (+%d XP)" % [period, str(mission.pt if _tr("pt", "en") == "pt" else mission.en), status, int(mission.xp)], 14, ORANGE if bool(mission.done) else Color.WHITE)
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(row)
	body.add_child(_label(_tr("ÚLTIMAS PARTIDAS", "RECENT MATCHES"), 13, MUTED))
	var history := PlayerStats019.get_history()
	if history.is_empty():
		body.add_child(_label(_tr("Nenhuma partida concluída ainda.", "No finished matches yet."), 14, MUTED))
	var mode_names := {"battle_royale": "Battle Royale", "pvp": "PvP", "zombies": _tr("Zumbis", "Zombies")}
	for entry in history:
		var result := _tr("Vitória", "Win") if bool(entry.won) else (("#%d" % int(entry.placement)) if int(entry.placement) > 0 else _tr("Derrota", "Defeat"))
		var kills := int(entry.zombie_kills) if str(entry.mode) == "zombies" else int(entry.kills)
		var date := Time.get_datetime_string_from_unix_time(int(entry.at)).left(10) if int(entry.at) > 0 else ""
		body.add_child(_label("%s  ·  %s  ·  %s  ·  %d %s  ·  %d min" % [date, str(mode_names.get(str(entry.mode), entry.mode)), result,
			kills, _tr("abates", "kills"), int(float(entry.survival_seconds) / 60.0)], 13))
	var close := _action(_tr("VOLTAR", "BACK"), true)
	close.custom_minimum_size.y = 44
	close.pressed.connect(_close_modal)
	column.add_child(close)


func _open_about() -> void:
	if _modal != null: return
	var column := _open_modal("about",_tr("SOBRE A PROJECT X","ABOUT PROJECT X"))
	column.add_child(ProjectXAbout.new())
	var close := _action(_tr("VOLTAR","BACK"),true)
	close.custom_minimum_size.y = 44
	close.pressed.connect(_close_modal)
	column.add_child(close)
