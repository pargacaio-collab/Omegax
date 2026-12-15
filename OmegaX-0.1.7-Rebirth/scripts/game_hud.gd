class_name GameHUD
extends Control
## HUD leve, inventário e editor compartilham uma única geometria de entrada.

signal leave_requested
signal weapon_selected(id: String)
signal inventory_reordered(order: Array)
signal aim_mode_changed(enabled: bool)
signal inventory_open_changed(opened: bool)

const EventAudio = preload("res://scripts/event_audio_014.gd")
const LayoutScript = preload("res://scripts/hud_layout.gd")
const HudEditorScript = preload("res://scripts/hud_editor.gd")
const Icons = preload("res://scripts/weapon_icons.gd")
const Catalog = preload("res://scripts/weapon_catalog.gd")
const ItemIcons = preload("res://scripts/item_icons_011.gd")
const ItemCatalog = preload("res://scripts/item_catalog_011.gd")
const TimeRules = preload("res://scripts/time_rules_011.gd")
const Settings = preload("res://scripts/user_settings.gd")
const HEADER_RECT := Rect2(0, 0, 356, 190)
const INVENTORY_FILE := "user://omega_x_inventory.cfg"
const SafeConfig = preload("res://scripts/safe_config_023.gd")
const INVENTORY_IDS := ["melee", "rifle", "smg", "shotgun", "sniper", "heavy"]
const SLOT_NAMES := {"melee": "Faca", "rifle": "Rifle", "smg": "SMG", "shotgun": "Escopeta", "sniper": "Sniper", "heavy": "Pesada"}
const SLOT_COLORS := {"melee": Color(0.55, 0.62, 0.67), "rifle": Color(0.27, 0.72, 0.44),
	"smg": Color(0.22, 0.63, 0.92), "shotgun": Color(0.85, 0.43, 0.24),
	"sniper": Color(0.65, 0.37, 0.91), "heavy": Color(0.94, 0.69, 0.20)}

var _connection_mode := "online"
var _direct_host := false
var _direct_port := 7000
var _room_panel: PanelContainer
var _health_panel: PanelContainer
var _ammo_panel: PanelContainer
var _room_label: Label
var _count_label: Label
var _health_label: Label
var _health_bar: ProgressBar
var _shield_panel: PanelContainer
var _shield_label: Label
var _shield_bar: ProgressBar
var _shield_target := 0
var _shield_flash := 0.0
var _ammo_reserve := 90
var _stage: Node
var _stage_slots: Array = []
var _stage_action := {}
var _interaction := {}
var _action_rects := {}
var _drag_from := -1
var _drag_pointer := -99
var _drag_started := 0.0
var _drag_origin := Vector2.ZERO
var _drag_at := Vector2.ZERO
var _dragging := false
var _discard_armed_until := 0.0
var _discard_armed_slot := -1
var _discard_rect := Rect2()
var _replace_rect := Rect2()
var _replace_armed_until := 0.0
var _replace_armed_slot := -1
var _replace_armed_target := -1
var _item_icons: Script = ItemIcons
var _leave_button: Button
var _respawn_label: Label
var _damage_overlay: ColorRect
var _hit_marker: Label
var _ammo_label: Label
var _reload_label: Label
var _weapon_label: Label
var _last_health := 100
var _external_death_ui := false
var _unarmed := false
var _damage_time := 0.0
var _hit_time := 0.0
var _touch_id := -1
var _touch_on_leave := false
var _pointer_actions: Dictionary = {}
var _pointer_origins: Dictionary = {}
var _active_touches: Dictionary = {}
var _inventory: Array = INVENTORY_IDS.duplicate()
var _selected_weapon := "rifle"
var _inventory_editing := false
var _aim_toggle_enabled := false
var _hotbar_rect := Rect2()
# 0.2.6: dedos que já trocaram a arma ao encostar; a soltura deles só é descartada.
var _hotbar_fingers: Dictionary = {}
var _slot_refused_index := -1
var _slot_refused_until := 0.0
var _slot_rects: Array = []
var _edit_rect := Rect2()
var _settings_rect := Rect2()
var _left_rect := Rect2()
var _right_rect := Rect2()
var _aim_option_rect := Rect2()
var _zombie_panel: PanelContainer
var _zombie_label: Label
var _zombie_status_key := ""
var _zombie_full_text := "Zumbis no mapa: 0"
var _zombie_compact_text := "Zumbis · 0"
var _zombie_active := false
var _flight_caption_key := ""
var _room_active := false
var _alive := true
var _ammo_current := 30
var _ammo_reloading := false
var _ammo_remaining := 0.0
var hud_layout: HudLayout
var _editor: Control
var _controls: MobileControls
var _widgets: Dictionary = {}
var _pause_owned := false
var _previous_paused := false
var _inventory_panel_rect := Rect2()
var _modal_factor := 1.0
var _health_state_key := ""
var _room_state_key := ""
var _spectator_read_only := false
var _applying_observed := false
var _observed_actor := 0
var _observed_selected := 0


func _t(portuguese: String, english: String) -> String:
	return Settings.tr_text(portuguese, english)


func _weapon_name(id: String) -> String:
	if str(Settings.get_value("language", "pt")) == "en":
		return str({"melee": "Knife", "rifle": "Assault rifle", "smg": "Submachine gun", "shotgun": "Shotgun", "sniper": "Sniper", "heavy": "Heavy machine gun",
			"dmr": "Omega marksman rifle", "tactical_shotgun": "Tactical shotgun", "compact_smg": "Compact SMG"}.get(id, id))
	return str(Catalog.get_weapon(id).name)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_load_preferences()
	_aim_toggle_enabled = str(Settings.get_value("aim_mode", "hold")) == "toggle"
	_zombie_full_text = _t("Zumbis no mapa: 0", "Zombies on map: 0")
	_zombie_compact_text = _t("Zumbis · 0", "Zombies · 0")
	_build_interface()
	hud_layout = LayoutScript.new()
	for sibling in get_parent().get_children():
		if sibling is MobileControls:
			_controls = sibling
			_controls.configure_hud_layout(hud_layout)
			break
	hud_layout.changed.connect(_on_layout_changed)
	resized.connect(_layout_inventory)
	_layout_inventory()
	configure_room("", 1)
	set_health(100)
	set_shield(0)
	set_ammo(30)
	_health_bar.value = 100
	_shield_bar.value = 0
	set_process(false)


func _make_panel(panel_name: String, dimensions: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = panel_name
	panel.size = dimensions
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := HudStyle.box(HudStyle.GLASS, 10, HudStyle.EDGE, 1).duplicate() as StyleBoxFlat
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 5
	style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	return panel


func _label(parent_node: Node, font_size: int, centered: bool = false) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.clip_text = true
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_shadow_color", Color(0, 0.02, 0.06, 0.85))
	label.add_theme_constant_override("shadow_offset_y", 1)
	if centered:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent_node.add_child(label)
	return label


func _column(parent_node: Node) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 0)
	parent_node.add_child(column)
	return column


func _build_interface() -> void:
	_damage_overlay = ColorRect.new()
	_damage_overlay.color = Color(0.85, 0.04, 0.03, 0)
	_damage_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_damage_overlay)
	_health_panel = _make_panel("Health", Vector2(246, 44))
	var health_column := _column(_health_panel)
	_health_label = _label(health_column, 14)
	_health_bar = ProgressBar.new()
	_health_bar.custom_minimum_size = Vector2(222, 6)
	_health_bar.max_value = 100
	_health_bar.show_percentage = false
	_health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var health_styles := HudStyle.bar_styles(HudStyle.HEALTH)
	_health_bar.add_theme_stylebox_override("background", health_styles[0])
	_health_bar.add_theme_stylebox_override("fill", health_styles[1])
	health_column.add_child(_health_bar)
	_shield_panel = _make_panel("Shield", Vector2(246, 44))
	var shield_column := _column(_shield_panel)
	_shield_label = _label(shield_column, 14)
	_shield_label.text = _t("ESCUDO  0 / 100", "SHIELD  0 / 100")
	_shield_bar = ProgressBar.new()
	_shield_bar.custom_minimum_size = Vector2(222, 6)
	_shield_bar.max_value = 100
	_shield_bar.show_percentage = false
	_shield_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shield_styles := HudStyle.bar_styles(HudStyle.SHIELD)
	_shield_bar.add_theme_stylebox_override("background", shield_styles[0])
	_shield_bar.add_theme_stylebox_override("fill", shield_styles[1])
	shield_column.add_child(_shield_bar)
	_room_panel = _make_panel("Room", Vector2(218, 52))
	var room_column := _column(_room_panel)
	_room_label = _label(room_column, 15)
	_count_label = _label(room_column, 13)
	_leave_button = Button.new()
	_leave_button.name = "LeaveRoom"
	_leave_button.text = _t("SAIR", "LEAVE")
	_leave_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_leave_button.add_theme_font_size_override("font_size", 14)
	OmegaMatchUI._apply_glass_button(_leave_button)
	add_child(_leave_button)
	_respawn_label = _label(self, 29, true)
	_respawn_label.text = ""
	_hit_marker = _label(self, 36, true)
	_hit_marker.text = "×"
	_hit_marker.add_theme_color_override("font_color", Color(1, 0.84, 0.3))
	_ammo_panel = _make_panel("AmmoPanel", Vector2(280, 38))
	var ammo_column := HBoxContainer.new()
	ammo_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ammo_panel.add_child(ammo_column)
	_weapon_label = _label(ammo_column, 13)
	_weapon_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weapon_label.custom_minimum_size.x = 114
	_weapon_label.name = "EquippedWeapon"
	_weapon_label.text = _weapon_name("rifle")
	_ammo_label = _label(ammo_column, 21, true)
	_ammo_label.custom_minimum_size.x = 116
	_ammo_label.name = "AmmoCount"
	_reload_label = _label(ammo_column, 13, true)
	_reload_label.name = "ReloadStatus"
	_zombie_panel = _make_panel("ZombieStatus", Vector2(250, 60))
	_zombie_label = _label(_zombie_panel, 14, true)
	_zombie_label.name = "WaveStatus"
	_zombie_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Label com autowrap e clip_text pode reportar altura mínima de 1 px.
	# Preencher a área do painel mantém o contador legível após mostrar o CanvasLayer.
	_zombie_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_zombie_label.add_theme_color_override("font_color", Color(0.83, 1, 0.7))
	_widgets = {"health": [_health_panel, Vector2(246, 44)], "shield": [_shield_panel, Vector2(246, 44)], "room": [_room_panel, Vector2(218, 52)],
		"leave": [_leave_button, Vector2(70, 38)], "ammo": [_ammo_panel, Vector2(280, 38)],
		"zombies": [_zombie_panel, Vector2(250, 60)], "respawn": [_respawn_label, Vector2(540, 95)],
		"hit_marker": [_hit_marker, Vector2(48, 48)], "damage": [_damage_overlay, Vector2(1280, 720)]}


func _register_defaults() -> void:
	if hud_layout == null or size.x <= 0 or size.y <= 0:
		return
	var factor := size.y / 720.0
	var origin := Vector2(20, 18) * factor
	hud_layout.register("shield", _t("Escudo roxo", "Purple shield"), LayoutScript.default_rect("shield", size), size)
	hud_layout.register("health", _t("Vida", "Health"), Rect2(origin, Vector2(218, 48) * factor), size)
	hud_layout.register("room", _t("Informações da sala", "Room information"), Rect2(origin + Vector2(0, 56) * factor, Vector2(218, 52) * factor), size)
	hud_layout.register("leave", _t("Sair da sala", "Leave room"), Rect2(origin + Vector2(226, 61) * factor, Vector2(70, 38) * factor), size)
	var full_ammo := hud_layout.get_option("ammo_mode") == 2
	var ammo_base := Vector2(210, 78) if full_ammo else Vector2(152, 38)
	hud_layout.register("ammo", _t("Arma e munição", "Weapon and ammo"), Rect2(Vector2(size.x * 0.5 - ammo_base.x * factor * 0.5, size.y - (164 if full_ammo else 126) * factor), ammo_base * factor), size)
	var zombie_base := Vector2(280, 66) if hud_layout.get_option("zombie_mode") == 2 else Vector2(250, 36)
	hud_layout.register("zombies", _t("Zumbis e ondas", "Zombies and waves"), Rect2(Vector2((size.x - zombie_base.x * factor) * 0.5, 16 * factor), zombie_base * factor), size)
	hud_layout.register("respawn", _t("Aviso de renascimento", "Respawn notice"), Rect2(size * 0.5 - Vector2(270, 95) * factor, Vector2(540, 95) * factor), size)
	hud_layout.register("hit_marker", _t("Confirmação de acerto", "Hit confirmation"), Rect2(size * 0.5 - Vector2(24, 24) * factor, Vector2(48, 48) * factor), size)
	hud_layout.register("damage", _t("Efeito de dano na tela", "Screen damage effect"), Rect2(Vector2.ZERO, size), size)
	hud_layout.register("inventory", _t("Abrir inventário", "Open inventory"), Rect2(Vector2(size.x * 0.5 - 67 * factor, size.y - 205 * factor), Vector2(134, 34) * factor), size)
	hud_layout.register("hud_settings", _t("Personalizar HUD", "Customize HUD"), Rect2(Vector2(20, 140) * factor, Vector2(118, 34) * factor), size)
	hud_layout.register("aim_mode", _t("Mira alternável", "Toggle aim"), Rect2(Vector2(146, 140) * factor, Vector2(164, 34) * factor), size)
	for id in ["interact", "consume", "grenade"]:
		hud_layout.register(id, {"interact": _t("Interagir/coletar", "Interact/collect"), "consume": _t("Usar consumível", "Use consumable"), "grenade": _t("Lançar granada", "Throw grenade")}[id], LayoutScript.default_rect(id, size), size)
	var width := minf(size.x * 0.38, 456 * factor)
	var slot_width := (width - 5 * 5 * factor) / 6
	for index in range(6):
		hud_layout.register("slot_%d" % index, _t("Atalho de arma %d", "Weapon slot %d") % (index + 1), Rect2(Vector2((size.x - width) * 0.5 + index * (slot_width + 5 * factor), size.y - 76 * factor), Vector2(slot_width, 62 * factor)), size)


func _layout_inventory() -> void:
	_cancel_touch()
	_register_defaults()
	_apply_layout()


func _layout_zombie_panel() -> void:
	_apply_layout()


func _on_layout_changed(_id: String) -> void:
	_register_defaults()
	_apply_layout()


func _apply_layout() -> void:
	if hud_layout == null:
		return
	_widgets["ammo"][1] = Vector2(280, 38)
	_widgets["zombies"][1] = Vector2(250, 40)
	_zombie_label.add_theme_font_size_override("font_size", 12 if hud_layout.get_option("zombie_mode") == 2 else 14)
	for id in _widgets:
		var entry: Array = _widgets[id]
		var node: Control = entry[0]
		var base: Vector2 = entry[1]
		var rect := hud_layout.get_rect(id, size)
		node.position = rect.position
		node.size = base
		node.scale = rect.size / base
		node.modulate.a = hud_layout.get_opacity(id)
		node.visible = hud_layout.is_visible(id) and not _inventory_editing
	# O modo solo não anuncia uma contagem de jogadores, mesmo com preferências antigas.
	_room_panel.visible = _room_panel.visible and _room_active and hud_layout.get_option("room_mode") > 0
	_leave_button.visible = _leave_button.visible and _room_active
	_respawn_label.visible = _respawn_label.visible and not _alive and not _external_death_ui and get_parent().get_node_or_null("MatchUI009") == null
	_hit_marker.visible = _hit_marker.visible and _hit_time > 0
	var ammo_mode := hud_layout.get_option("ammo_mode")
	_ammo_panel.visible = _ammo_panel.visible and ammo_mode > 0
	_weapon_label.visible = true
	_reload_label.visible = false
	_zombie_panel.visible = _zombie_panel.visible and (_zombie_active or hud_layout.get_option("show_empty_zombies") > 0) and hud_layout.get_option("zombie_mode") > 0
	_zombie_label.text = _zombie_full_text if hud_layout.get_option("zombie_mode") == 2 else _zombie_compact_text
	_slot_rects.clear()
	_hotbar_rect = Rect2()
	for index in range(6):
		var rect := hud_layout.get_rect("slot_%d" % index, size)
		_slot_rects.append(rect)
		_hotbar_rect = rect if index == 0 else _hotbar_rect.merge(rect)
	_edit_rect = hud_layout.get_rect("inventory", size)
	_settings_rect = hud_layout.get_rect("hud_settings", size)
	_aim_option_rect = hud_layout.get_rect("aim_mode", size)
	for id in ["interact", "consume", "grenade"]:
		_action_rects[id] = hud_layout.get_rect(id, size)
	_modal_factor = minf(size.x / 1280, size.y / 720)
	_inventory_panel_rect = Rect2((size - Vector2(1000, 560) * _modal_factor) * 0.5, Vector2(1000, 560) * _modal_factor)
	if _inventory_editing:
		_slot_rects.clear()
		for index in range(6):
			_slot_rects.append(_modal_rect(Rect2(30 + index * 158, 324, 148, 128)))
		_edit_rect = _modal_rect(Rect2(820, 18, 150, 42))
		_left_rect = _modal_rect(Rect2(318, 482, 174, 44))
		_right_rect = _modal_rect(Rect2(508, 482, 174, 44))
		_discard_rect = _modal_rect(Rect2(760, 482, 210, 44))
		_replace_rect = _modal_rect(Rect2(540, 228, 414, 52))
	if _spectator_read_only:
		for entry in _widgets:
			var observed_widget: Control = _widgets[entry][0]
			observed_widget.visible = entry in ["health", "shield", "ammo"]
		_damage_overlay.hide()
		_hit_marker.hide()
	_update_reserved_rects()
	queue_redraw()


func _update_reserved_rects() -> void:
	if not is_instance_valid(_controls):
		return
	var rectangles: Array = []
	for id in ["health", "shield", "room", "leave", "ammo", "zombies"]:
		var node: Control = _widgets[id][0]
		if node.visible:
			rectangles.append(hud_layout.get_rect(id, size))
	for id in ["inventory", "hud_settings", "aim_mode"]:
		if hud_layout.is_visible(id):
			rectangles.append(hud_layout.get_rect(id, size))
	for index in range(6):
		if hud_layout.is_visible("slot_%d" % index):
			rectangles.append(hud_layout.get_rect("slot_%d" % index, size))
	for id in _action_rects:
		if _stage_action_visible(id):
			rectangles.append(_action_rects[id])
	for sibling in get_parent().get_children():
		if sibling != self and sibling.has_method("get_reserved_rects"):
			rectangles.append_array(sibling.get_reserved_rects())
	_controls.set_reserved_rects(rectangles)
	_controls._inventory_rect = get_inventory_reserved_rect()


func set_zombie_status(wave: int, alive: int, remaining: int, countdown: float, mode: String = "zombies", max_waves: int = 10, completed: bool = false) -> void:
	if mode == "battle_royale": return
	var safe_wave := maxi(0, wave)
	var safe_alive := maxi(0, alive)
	var safe_remaining := maxi(safe_alive, maxi(0, remaining))
	var pending_spawn := maxi(0, safe_remaining - safe_alive)
	var seconds := ceili(maxf(0, countdown)) if safe_remaining == 0 else 0
	completed = completed and safe_remaining == 0
	var key := "%s:%s:%d:%d:%d:%d:%d:%s" % [str(Settings.get_value("language", "pt")), mode, safe_wave, safe_alive, safe_remaining, seconds, max_waves, completed]
	if key == _zombie_status_key:
		return
	_zombie_status_key = key
	_zombie_active = mode == "zombies" or safe_alive > 0
	if mode != "zombies":
		_zombie_full_text = _t("Zumbis no mapa: %d", "Zombies on map: %d") % safe_alive
		_zombie_compact_text = _t("Zumbis · %d", "Zombies · %d") % safe_alive
	elif completed:
		_zombie_full_text = _t("TODAS AS ONDAS CONCLUÍDAS", "ALL WAVES COMPLETED")
		_zombie_compact_text = _t("ONDA %d / %d · CONCLUÍDA", "WAVE %d / %d · COMPLETE") % [max_waves, max_waves]
	elif seconds > 0:
		_zombie_full_text = _t("ONDA %d / %d · Próxima em %d s\nZumbis: %d · Restantes: %d", "WAVE %d / %d · Next in %d s\nZombies: %d · Remaining: %d") % [maxi(1, safe_wave), max_waves, seconds, safe_alive, safe_remaining]
		_zombie_compact_text = _t("ONDA %d / %d · %ds · %d restantes", "WAVE %d / %d · %ds · %d remaining") % [maxi(1, safe_wave), max_waves, seconds, safe_remaining]
	else:
		_zombie_full_text = _t("ONDA %d / %d · %d restantes\nVivos: %d · A surgir: %d", "WAVE %d / %d · %d remaining\nAlive: %d · To spawn: %d") % [maxi(1, safe_wave), max_waves, safe_remaining, safe_alive, pending_spawn]
		_zombie_compact_text = _t("ONDA %d / %d · %d restantes", "WAVE %d / %d · %d remaining") % [maxi(1, safe_wave), max_waves, safe_remaining]
		if safe_wave == max_waves:
			_zombie_compact_text = _t("ÚLTIMA ONDA · %d restantes", "FINAL WAVE · %d remaining") % safe_remaining
	_apply_layout()


func set_flight_status(state: Dictionary) -> void:
	var phase := str(state.get("flight_state", state.get("state", state.get("phase", "ground"))))
	var seconds := ceili(float(state.get("jump_countdown", state.get("countdown", 0))))
	var caption_key := "%s:%d" % [phase, seconds]
	if caption_key == _flight_caption_key: return
	_flight_caption_key = caption_key
	_zombie_active = phase in ["ship", "transport", "intro", "fall", "freefall", "glide"]
	if phase in ["ship", "transport", "intro"]:
		_zombie_compact_text = _t("NAVE · SALTO EM %ds", "SHIP · JUMP IN %ds") % seconds if seconds > 0 else _t("NAVE · SALTO LIBERADO", "SHIP · JUMP READY")
	elif phase in ["fall", "freefall"]:
		_zombie_compact_text = _t("QUEDA LIVRE · PLANADOR DISPONÍVEL", "FREEFALL · GLIDER AVAILABLE")
	elif phase == "glide":
		_zombie_compact_text = _t("PLANADOR GRAVITACIONAL OMEGA", "OMEGA GRAVITY GLIDER")
	else:
		_zombie_compact_text = ""
	_zombie_full_text = _zombie_compact_text
	_apply_layout()


func set_external_death_ui(active: bool = true) -> void:
	_external_death_ui = active
	_apply_layout()


func set_unarmed(active: bool = true) -> void:
	if _spectator_read_only and not _applying_observed: return
	_unarmed = active
	_refresh_ammo()


func set_connection_mode(mode: String, host: bool = false, port: int = 7000) -> void:
	_connection_mode = mode
	_direct_host = host
	_direct_port = port


func configure_room(code: String, count: int) -> void:
	var key := "%s:%d:%s:%s" % [code, count, _connection_mode, str(Settings.get_value("language", "pt"))]
	if key == _room_state_key:
		return
	_room_state_key = key
	_room_active = not code.is_empty()
	var session := get_node_or_null("/root/Session")
	var capacity := 2 if session != null and str(session.get("game_mode")) == "pvp" else RoomRegistry.MAX_PLAYERS
	_room_label.text = ("IP/VPN · host :%d" % _direct_port if _direct_host else _t("IP/VPN · conectado", "IP/VPN · connected")) if _connection_mode == "direct" else ((_t("Rede local · host", "LAN · host") if _direct_host else _t("Rede local", "LAN")) if _connection_mode == "lan" else (_t("Sala pública", "Public room") if code == "PUBLIC" else _t("Sala %s", "Room %s") % code))
	_count_label.text = _t("Jogadores: %d / %d", "Players: %d / %d") % [clampi(count, 0, capacity), capacity]
	_count_base_text = _count_label.text
	if code.is_empty():
		_room_label.text = _t("Modo solo", "Solo mode")
		_count_label.text = ""
		_count_base_text = ""
	_apply_connection_suffix()
	_apply_layout()
	if code.is_empty():
		_cancel_touch()


func set_health(health: int, alive: bool = true, respawn_remaining: float = 0) -> void:
	if _spectator_read_only and not _applying_observed: return
	var hp := clampi(health, 0, 100)
	var key := "%d:%s:%d" % [hp, alive, ceili(respawn_remaining)]
	if key == _health_state_key:
		return
	_health_state_key = key
	if hp < _last_health:
		_damage_overlay.color = Color(0.85, 0.04, 0.03, 0.18)
		_damage_time = 0.24
		set_process(true)
	_last_health = hp
	_alive = alive
	_health_label.text = _t("VIDA  %d / 100", "HEALTH  %d / 100") % hp
	set_process(true)
	var session := get_node_or_null("/root/Session")
	var pvp := session != null and str(session.get("game_mode")) == "pvp" and _room_active
	_respawn_label.text = _t("Você morreu\nEscolha espectar ou renascer.", "You were eliminated\nChoose spectate or respawn.") if pvp else _t("Você morreu\nToque em RENASCER para voltar.", "You were eliminated\nTap RESPAWN to return.")
	_apply_layout()


func set_hit_feedback(kind: String = "normal") -> void:
	if _spectator_read_only: return
	if not bool(Settings.get_value("hit_markers", true)):
		return
	_hit_marker.text = "✕" if kind == "elimination" else "×"
	_hit_marker.add_theme_color_override("font_color", Color("A335EE") if kind == "shield" else (Color("FFAA22") if kind == "elimination" else Color.WHITE))
	_hit_time = 0.26 if kind == "elimination" else 0.16
	_apply_layout()
	set_process(true)


func set_ammo(current: int, reloading: bool = false, remaining: float = 0) -> void:
	if _spectator_read_only and not _applying_observed: return
	_ammo_current = maxi(0, current)
	_ammo_reloading = reloading
	_ammo_remaining = maxf(0, remaining)
	_refresh_ammo()


func _refresh_ammo() -> void:
	if not is_instance_valid(_ammo_label):
		return
	var selected := _selected_stage_item()
	if not selected.is_empty() and not ItemCatalog.is_weapon(str(selected.get("id", ""))):
		_weapon_label.text = ItemCatalog.display_name(str(selected.id))
		_weapon_label.modulate = ItemCatalog.color(str(selected.id))
		_ammo_label.text = "× %d" % int(selected.get("count", 0))
	elif _unarmed:
		_weapon_label.text = _t("SEM EQUIPAMENTO", "NO EQUIPMENT")
		_weapon_label.modulate = Color.WHITE
		_ammo_label.text = "—"
	else:
		_ammo_label.text = "—" if _selected_weapon == "melee" else ("↻ %.1f" % _ammo_remaining if _ammo_reloading else "%d / %d" % [_ammo_current, _ammo_reserve])
		_weapon_label.modulate = ItemCatalog.color(_selected_weapon)
	_reload_label.text = "" if _selected_weapon == "melee" else (_t("Recarregando · %.1f s", "Reloading · %.1f s") % _ammo_remaining if _ammo_reloading else _t("Reserva %d", "Reserve %d") % _ammo_reserve)
	if hud_layout != null:
		_weapon_label.visible = true
		_reload_label.visible = false
		_ammo_label.modulate = Color(1, 0.86, 0.4) if _ammo_reloading else Color.WHITE
	queue_redraw()


func _process(delta: float) -> void:
	var weight := 1.0 - exp(-delta * 15.0)
	_health_bar.value = lerpf(_health_bar.value, float(_last_health), weight)
	_shield_bar.value = lerpf(_shield_bar.value, float(_shield_target), weight)
	_shield_flash = maxf(0.0, _shield_flash - delta)
	_shield_panel.modulate = Color(1.0 + _shield_flash * 0.4, 1.0, 1.0 + _shield_flash * 0.6, hud_layout.get_opacity("shield"))
	_damage_time = maxf(0, _damage_time - delta)
	_hit_time = maxf(0, _hit_time - delta)
	_damage_overlay.color.a = 0.18 * _damage_time / 0.24
	_hit_marker.visible = not _spectator_read_only and _hit_time > 0 and hud_layout.is_visible("hit_marker") and not _inventory_editing
	var refusal_flash := _slot_refused_index >= 0
	if refusal_flash:
		queue_redraw()
		if Time.get_ticks_msec() * 0.001 >= _slot_refused_until:
			_slot_refused_index = -1
			refusal_flash = false
	if not refusal_flash and _damage_time <= 0 and _hit_time <= 0 and _shield_flash <= 0 and absf(_health_bar.value - _last_health) < 0.05 and absf(_shield_bar.value - _shield_target) < 0.05:
		_health_bar.value = _last_health
		_shield_bar.value = _shield_target
		set_process(false)


func get_reserved_rect() -> Rect2:
	return hud_layout.get_rect("health", size).merge(hud_layout.get_rect("shield", size)) if hud_layout != null else HEADER_RECT


func get_inventory_reserved_rect() -> Rect2:
	return _inventory_panel_rect if _inventory_editing else _hotbar_rect


func get_slot_rect(index: int) -> Rect2:
	return _slot_rects[index] if index >= 0 and index < _slot_rects.size() else Rect2()


func _input(event: InputEvent) -> void:
	if _spectator_read_only: return
	# 0.2.6: a barra de armas é atendida antes de tudo e no instante do toque.
	if _hotbar_touch(event): return
	if is_instance_valid(_controls) and _controls.input_blocked and not _inventory_editing and not is_instance_valid(_editor):
		if not _hotbar_input(event):
			_cancel_touch_except_hotbar()
		return
	if event is InputEventKey:
		var focus := get_viewport().gui_get_focus_owner()
		if focus is LineEdit or focus is TextEdit:
			return
		if is_instance_valid(_controls) and _controls.input_blocked and not _inventory_editing and not is_instance_valid(_editor):
			return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_ESCAPE, KEY_H] and close_active_overlay():
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_H:
			open_hud_editor()
			get_viewport().set_input_as_handled()
			return
		if event.keycode in [KEY_TAB, KEY_I] and not is_instance_valid(_editor):
			_set_inventory_open(not _inventory_editing)
			get_viewport().set_input_as_handled()
			return
	if is_instance_valid(_editor):
		return
	if get_tree().paused and not _inventory_editing:
		# Soltar o dedo durante uma pausa ainda precisa liberar o ponteiro; senão
		# o próximo toque com o mesmo índice era engolido e a troca de arma "morria".
		if event is InputEventScreenTouch and not event.pressed:
			_active_touches.erase(event.index)
			_forget_pointer(event.index)
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_forget_pointer(-2)
		return
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			_active_touches[event.index] = event.position
			if _active_touches.size() >= 3 and _recovery_gesture():
				open_hud_editor()
				get_viewport().set_input_as_handled()
				return
			_begin_hud_pointer(event.index, event.position)
		else:
			_active_touches.erase(event.index)
			_end_hud_pointer(event.index, event.position, event.canceled)
	elif event is InputEventScreenDrag and _pointer_actions.has(event.index):
		_update_drag(event.index, event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _pointer_actions.has(-2):
		_update_drag(-2, event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if event.pressed:
			_begin_hud_pointer(-2, event.position)
		else:
			_end_hud_pointer(-2, event.position, false)


## 0.2.6: a troca de arma acontece quando o dedo ENCOSTA no espaço, não ao soltar.
## No celular o jogo roda em tela cheia e a barra fica na borda de baixo, a faixa
## que o Android vigia para o gesto de "ir para a tela inicial". Um dedo que mexe
## um pouco ali vira gesto do sistema, e o Android cancela todos os toques; antes
## a troca esperava uma soltura normal e o cancelamento a perdia. A soltura (ou o
## cancelamento) desse dedo agora só é descartada.
func _hotbar_touch(event: InputEvent) -> bool:
	var id := -99
	var point := Vector2.ZERO
	var pressed := false
	if event is InputEventScreenTouch:
		id = event.index; point = event.position; pressed = event.pressed and not event.canceled
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		id = -2; point = event.position; pressed = event.pressed
	elif event is InputEventScreenDrag and _hotbar_fingers.has(event.index):
		get_viewport().set_input_as_handled()
		return true
	else:
		return false
	if not pressed:
		if not _hotbar_fingers.has(id): return false
		_hotbar_fingers.erase(id)
		_active_touches.erase(id)
		get_viewport().set_input_as_handled()
		return true
	_hotbar_fingers.erase(id)
	if _inventory_editing or not _hotbar_open(): return false
	var slot := hotbar_slot_at(point)
	if slot < 0: return false
	if _pointer_actions.has(id): _forget_pointer(id)
	_hotbar_fingers[id] = true
	_activate_action("slot:%d" % slot)
	get_viewport().set_input_as_handled()
	return true


## Com os controles bloqueados, só toques que começam num espaço da barra seguem.
func _hotbar_input(event: InputEvent) -> bool:
	if not _hotbar_open(): return false
	var id := -99
	var point := Vector2.ZERO
	var pressed := false
	if event is InputEventScreenTouch:
		id = event.index; point = event.position; pressed = event.pressed and not event.canceled
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		id = -2; point = event.position; pressed = event.pressed
	else:
		return event is InputEventScreenDrag or event is InputEventMouseMotion
	if pressed:
		if _pointer_actions.has(id): _forget_pointer(id)
		if hotbar_slot_at(point) < 0: return false
		_pointer_actions[id] = "slot:%d" % hotbar_slot_at(point)
		_pointer_origins[id] = point
		get_viewport().set_input_as_handled()
		return true
	if not _pointer_actions.has(id) or not str(_pointer_actions[id]).begins_with("slot:"): return false
	_active_touches.erase(id)
	_end_hud_pointer(id, point, event is InputEventScreenTouch and event.canceled)
	return true


func _recovery_gesture() -> bool:
	# Três dedos no topo, fora da área de combate; nunca sequestra mover + olhar + atirar.
	for point in _active_touches.values():
		if Vector2(point).y > size.y * 0.15:
			return false
	return true


func _forget_pointer(id: int) -> void:
	_pointer_actions.erase(id)
	_pointer_origins.erase(id)
	if id == _drag_pointer:
		_dragging = false
		_drag_pointer = -99
		_drag_from = -1
		queue_redraw()


func _begin_hud_pointer(id: int, point: Vector2) -> void:
	# Um novo "pressionar" com o mesmo índice prova que a soltura anterior se
	# perdeu (pausa, troca de cena, sistema). Descarta o resto em vez de engolir.
	if _pointer_actions.has(id):
		_forget_pointer(id)
	var action := _action_at(point)
	if action.is_empty():
		return
	_pointer_actions[id] = action
	_pointer_origins[id] = point
	if _inventory_editing and action.begins_with("slot:"):
		_drag_pointer = id
		_drag_from = int(action.trim_prefix("slot:"))
		_drag_started = Time.get_ticks_msec() * 0.001
		_drag_origin = point
		_drag_at = point
		_dragging = false
	get_viewport().set_input_as_handled()


func _end_hud_pointer(id: int, point: Vector2, canceled: bool) -> void:
	if not _pointer_actions.has(id):
		return
	var action := str(_pointer_actions[id])
	var origin: Vector2 = _pointer_origins.get(id, point)
	_pointer_actions.erase(id)
	_pointer_origins.erase(id)
	if _dragging and id == _drag_pointer:
		var moved := false
		if not canceled:
			for destination in range(_slot_rects.size()):
				if _slot_rects[destination].has_point(point) and destination != _drag_from:
					_move_inventory_slot(_drag_from, destination)
					moved = true
					break
		var from := _drag_from
		_dragging = false
		_drag_pointer = -99
		_drag_from = -1
		queue_redraw()
		get_viewport().set_input_as_handled()
		# Arrastar e soltar no mesmo espaço é um toque lento: seleciona a arma.
		if not moved and not canceled and from >= 0 and from < _slot_rects.size() and _slot_rects[from].grow(18.0).has_point(point):
			_activate_action("slot:%d" % from)
		return
	_drag_pointer = -99
	get_viewport().set_input_as_handled()
	if canceled:
		return
	if action == _action_at(point):
		_activate_action(action)
	elif action.begins_with("slot:"):
		# O dedo escorrega alguns pixels ao tocar o espaço; tolera a borda.
		var index := int(action.trim_prefix("slot:"))
		if index >= 0 and index < _slot_rects.size() and (_slot_rects[index].grow(18.0).has_point(point) or point.distance_to(origin) < 24.0):
			_activate_action(action)


func _action_at(point: Vector2) -> String:
	if _spectator_read_only: return ""
	if _inventory_editing:
		if _edit_rect.has_point(point):
			return "edit"
		if _left_rect.has_point(point):
			return "left"
		if _right_rect.has_point(point):
			return "right"
		if is_instance_valid(_stage) and not _selected_stage_item().is_empty() and not bool(_selected_stage_item().get("permanent_tool", false)) and _discard_rect.has_point(point):
			return "discard"
		if _can_replace_nearby() and _replace_rect.has_point(point):
			return "replace"
		for index in range(_slot_rects.size()):
			if _slot_rects[index].has_point(point):
				return "slot:%d" % index
		return "reserved"
	# 0.2.3: o espaço do inventário vem primeiro. Antes, COLETAR/ABRIR/USAR/GRANADA
	# (que aparecem e somem durante a partida) eram testados antes e, num HUD
	# personalizado em que encostassem na barra, roubavam o toque da troca de arma.
	var slot := hotbar_slot_at(point)
	if slot >= 0:
		return "slot:%d" % slot
	for stage_id in _action_rects:
		if _stage_action_visible(stage_id) and Rect2(_action_rects[stage_id]).has_point(point):
			return "stage:" + stage_id
	if _leave_button.is_visible_in_tree() and hud_layout.get_rect("leave", size).has_point(point):
		return "leave"
	for pair in [["hud_settings", _settings_rect, "hud_settings"], ["inventory", _edit_rect, "edit"], ["aim_mode", _aim_option_rect, "aim_mode"]]:
		if hud_layout.is_visible(str(pair[0])) and Rect2(pair[1]).has_point(point):
			return str(pair[2])
	for id in ["health", "shield", "room", "ammo", "zombies"]:
		if _widgets[id][0].visible and hud_layout.get_rect(id, size).has_point(point):
			return "reserved"
	return ""


func _activate_action(action: String) -> void:
	if _spectator_read_only: return
	if action.begins_with("stage:") and is_instance_valid(_stage):
		match action.trim_prefix("stage:"):
			"interact": _stage.interact_nearest()
			"consume":
				if not _stage_action.is_empty(): _stage.cancel_action()
				else: _stage.use_slot(_stage.get_selected_slot())
			"grenade": _stage.throw_grenade()
		return
	if action == "replace" and _can_replace_nearby():
		var slot := int(_stage.get_selected_slot())
		var target := int(_interaction.get("id", -1))
		var now := Time.get_ticks_msec() * 0.001
		if now <= _replace_armed_until and slot == _replace_armed_slot and target == _replace_armed_target:
			_stage.replace_with_nearest(slot)
			_replace_armed_until = 0.0
		else:
			_replace_armed_until = now + 2.5
			_replace_armed_slot = slot
			_replace_armed_target = target
		queue_redraw()
		return
	if action == "discard" and is_instance_valid(_stage):
		var now := Time.get_ticks_msec() * 0.001
		if now <= _discard_armed_until and _discard_armed_slot == int(_stage.get_selected_slot()):
			_stage.drop_slot(_stage.get_selected_slot())
			_discard_armed_until = 0.0
		else:
			_discard_armed_until = now + 2.0
			_discard_armed_slot = int(_stage.get_selected_slot())
		queue_redraw()
		return
	if action == "leave":
		leave_requested.emit()
	elif action == "hud_settings":
		open_hud_editor()
	elif action == "aim_mode":
		set_aim_toggle_enabled(not is_aim_toggle_enabled())
		aim_mode_changed.emit(_aim_toggle_enabled)
	elif action == "edit":
		_set_inventory_open(not _inventory_editing)
	elif action == "left":
		move_selected_slot(-1)
	elif action == "right":
		move_selected_slot(1)
	elif action.begins_with("slot:"):
		var index := int(action.trim_prefix("slot:"))
		if index >= 0 and index < _inventory.size():
			if is_instance_valid(_stage):
				if not bool(_stage.select_slot(index)) and int(_stage.get_selected_slot()) != index:
					# O toque chegou, mas não há o que equipar (vazio, caído...): mostra.
					_slot_refused_index = index
					_slot_refused_until = Time.get_ticks_msec() * 0.001 + 0.45
					set_process(true)
				var item := _selected_stage_item()
				if ItemCatalog.is_weapon(str(item.get("id", ""))):
					# 0.2.8: envia a arma que está de fato no espaço. Antes ia
					# _selected_weapon, que não aceitava as 3 armas da 0.1.9 (DMR,
					# Escopeta Tática, SMG Compacta) e ficava com a arma anterior;
					# o mundo então voltava para o espaço da arma anterior na hora.
					set_selected_weapon(str(item.id))
					weapon_selected.emit(str(item.id))
				_refresh_ammo()
				queue_redraw()
			else:
				set_selected_weapon(str(_inventory[index]))
				weapon_selected.emit(_selected_weapon)


func _set_modal_blocked(blocked: bool) -> void:
	var session := get_node_or_null("/root/Session")
	var in_room: bool = session != null and session.has_method("is_in_room") and session.is_in_room()
	var mode := str(session.get("game_mode")) if session != null else str(get_tree().get_meta("game_mode", "explore"))
	if blocked and not _pause_owned and TimeRules.can_pause_simulation(mode, in_room):
		_previous_paused = get_tree().paused
		_pause_owned = true
		get_tree().paused = true
	elif not blocked and _pause_owned:
		get_tree().paused = _previous_paused
		_pause_owned = false
	if is_instance_valid(_controls):
		_controls.set_input_blocked(blocked)
		_controls.visible = not _inventory_editing
	if not blocked:
		for sibling in get_parent().get_children():
			if sibling != self and sibling.has_method("refresh_input_block"):
				sibling.refresh_input_block()
	_cancel_touch()


func _set_inventory_open(opened: bool) -> void:
	if _spectator_read_only: return
	if opened != _inventory_editing:
		EventAudio.play_ui(self, &"inventory_open" if opened else &"inventory_close")
	var changed := _inventory_editing != opened
	_inventory_editing = opened
	_set_modal_blocked(opened or is_instance_valid(_editor))
	_apply_layout()
	if changed: inventory_open_changed.emit(opened)


func open_hud_editor() -> void:
	if _spectator_read_only: return
	if is_instance_valid(_editor):
		return
	var was_inventory_open := _inventory_editing
	_inventory_editing = false
	if was_inventory_open: inventory_open_changed.emit(false)
	_editor = HudEditorScript.new()
	_editor.configure(hud_layout)
	_editor.close_requested.connect(func(): close_active_overlay())
	add_child(_editor)
	_set_modal_blocked(true)
	_apply_layout()


func close_active_overlay() -> bool:
	if is_instance_valid(_editor):
		if hud_layout.save() != OK:
			push_warning("Não foi possível salvar o HUD; layout mantido nesta partida.")
		_editor.queue_free()
		_editor = null
		_set_modal_blocked(false)
		_apply_layout()
		return true
	if _inventory_editing:
		_set_inventory_open(false)
		return true
	return false


func _exit_tree() -> void:
	if _pause_owned:
		get_tree().paused = _previous_paused
	if is_instance_valid(_controls):
		_controls.set_input_blocked(false)
		_controls.show()


func _notification(what: int) -> void:
	if is_node_ready() and what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_cancel_touch()


## Índice do espaço do inventário sob o ponto (-1 se nenhum). Usado também pela
## MatchUI para nunca engolir um toque na barra de itens.
func hotbar_slot_at(point: Vector2) -> int:
	if _spectator_read_only or _inventory_editing or not is_visible_in_tree() or hud_layout == null: return -1
	var nearest := -1
	var nearest_distance := INF
	for index in range(_slot_rects.size()):
		if not hud_layout.is_visible("slot_%d" % index): continue
		var rect: Rect2 = _slot_rects[index]
		if rect.has_point(point):
			return index
		# 0.2.6: o espaço tem uns 6 mm no celular. A fresta entre dois espaços, a
		# faixa até a borda da tela e uma margem curta em volta também contam.
		var margin := maxf(6.0, rect.size.y * 0.22)
		var area := rect.grow_individual(margin, margin, margin, margin)
		if size.y - rect.end.y <= rect.size.y * 0.6:
			area.end.y = maxf(area.end.y, size.y)
		if area.has_point(point):
			var distance := absf(point.x - rect.get_center().x) / maxf(1.0, rect.size.x) + absf(point.y - rect.get_center().y) / maxf(1.0, rect.size.y)
			if distance < nearest_distance:
				nearest_distance = distance
				nearest = index
	if nearest < 0 or _other_control_at(point): return -1
	return nearest


## Na margem tolerante, nenhum outro botão perde o toque para a barra.
func _other_control_at(point: Vector2) -> bool:
	for stage_id in _action_rects:
		if _stage_action_visible(stage_id) and Rect2(_action_rects[stage_id]).has_point(point): return true
	for pair in [["inventory", _edit_rect], ["hud_settings", _settings_rect], ["aim_mode", _aim_option_rect]]:
		if hud_layout.is_visible(str(pair[0])) and Rect2(pair[1]).has_point(point): return true
	if _leave_button.is_visible_in_tree() and hud_layout.get_rect("leave", size).has_point(point): return true
	for id in ["health", "shield", "room", "ammo", "zombies"]:
		if _widgets[id][0].visible and hud_layout.get_rect(id, size).has_point(point): return true
	if is_instance_valid(_controls) and _controls.has_method("_in_action_button") and (bool(_controls._in_action_button(point)) or bool(_controls._in_joystick_region(point))): return true
	var ui := get_parent().get_node_or_null("MatchUI009") if get_parent() != null else null
	return is_instance_valid(ui) and ui.has_method("_ui_at") and bool(ui._ui_at(point))


## 0.2.3: a troca de arma pela barra não depende do bloqueio geral dos controles.
## O bloqueio liga por vários motivos (chat com foco, mapa, carregamento, painéis)
## e, se algum deles ficasse preso, a barra inteira morria no meio da partida.
## A barra só exige o que a troca precisa de verdade: estar vivo e sem pausa.
func _hotbar_open() -> bool:
	if not _alive or _spectator_read_only or get_tree().paused or is_instance_valid(_editor): return false
	var ui := get_parent().get_node_or_null("MatchUI009") if get_parent() != null else null
	return not (is_instance_valid(ui) and ui.has_method("blocks_hotbar") and bool(ui.blocks_hotbar()))


func _cancel_touch_except_hotbar() -> void:
	var kept := {}
	for id in _pointer_actions:
		if str(_pointer_actions[id]).begins_with("slot:") and _hotbar_open(): kept[id] = _pointer_origins.get(id, Vector2.ZERO)
	var actions := {}
	for id in kept: actions[id] = _pointer_actions[id]
	_cancel_touch()
	_pointer_actions = actions
	_pointer_origins = kept


func _cancel_touch() -> void:
	_hotbar_fingers.clear()
	_dragging = false
	_drag_pointer = -99
	_drag_from = -1
	_touch_id = -1
	_touch_on_leave = false
	_pointer_actions.clear()
	_pointer_origins.clear()
	_active_touches.clear()


func get_inventory_order() -> Array:
	return _inventory.duplicate()


func is_aim_toggle_enabled() -> bool:
	return str(Settings.get_value("aim_mode", "hold")) == "toggle"


func set_aim_toggle_enabled(enabled: bool) -> void:
	if _aim_toggle_enabled == enabled and is_aim_toggle_enabled() == enabled:
		return
	_aim_toggle_enabled = enabled
	Settings.set_value("aim_mode", "toggle" if enabled else "hold")
	_save_preferences()
	queue_redraw()


func set_inventory(order: Array, selected: String = "") -> void:
	if _spectator_read_only and not _applying_observed: return
	var clean: Array = []
	for item in order:
		var id := str(item)
		if INVENTORY_IDS.has(id) and not clean.has(id):
			clean.append(id)
	for id in INVENTORY_IDS:
		if not clean.has(id):
			clean.append(id)
	var changed := clean != _inventory
	_inventory = clean
	if INVENTORY_IDS.has(selected):
		_selected_weapon = selected
	if changed:
		_save_preferences()
	_refresh_ammo()


func set_selected_weapon(id: String) -> void:
	if _spectator_read_only and not _applying_observed: return
	# 0.2.8: qualquer arma válida do jogo (a lista antiga só tinha as 6 originais).
	if _inventory.has(id) or ItemCatalog.is_weapon(id):
		_selected_weapon = id
		_weapon_label.text = _weapon_name(id)
		_refresh_ammo()


func set_weapon_name(weapon_name: String) -> void:
	if _spectator_read_only and not _applying_observed: return
	if is_instance_valid(_weapon_label):
		_weapon_label.text = _weapon_name(_selected_weapon) if str(Settings.get_value("language", "pt")) == "en" else weapon_name


func move_selected_slot(direction: int) -> void:
	if is_instance_valid(_stage):
		var selected := int(_stage.get_selected_slot())
		_move_inventory_slot(selected, selected + clampi(direction, -1, 1))
		return
	var index := _inventory.find(_selected_weapon)
	var destination := index + clampi(direction, -1, 1)
	if index < 0 or destination < 0 or destination >= _inventory.size() or destination == index:
		return
	var displaced: Variant = _inventory[destination]
	_inventory[destination] = _selected_weapon
	_inventory[index] = displaced
	_save_preferences()
	inventory_reordered.emit(_inventory.duplicate())
	queue_redraw()


func _load_preferences() -> void:
	var config := ConfigFile.new()
	if SafeConfig.read(config, INVENTORY_FILE) != OK:
		return
	_aim_toggle_enabled = str(Settings.get_value("aim_mode", "hold")) == "toggle"
	var saved_order: Variant = config.get_value("inventory", "order", INVENTORY_IDS)
	if not saved_order is Array:
		return
	_inventory.clear()
	for item in saved_order:
		var id := str(item)
		if INVENTORY_IDS.has(id) and not _inventory.has(id):
			_inventory.append(id)
	for id in INVENTORY_IDS:
		if not _inventory.has(id):
			_inventory.append(id)


func _save_preferences() -> void:
	var config := ConfigFile.new()
	config.set_value("controls", "aim_toggle", _aim_toggle_enabled)
	config.set_value("inventory", "order", _inventory)
	SafeConfig.write(config, INVENTORY_FILE)


func _draw() -> void:
	if not is_node_ready() or hud_layout == null:
		return
	var font := ThemeDB.fallback_font
	if _inventory_editing:
		_draw_inventory(font)
		return
	for index in range(_slot_rects.size()):
		var key := "slot_%d" % index
		if hud_layout.is_visible(key):
			_draw_slot(font, _slot_rects[index], _slot_id(index), index, false, hud_layout.get_opacity(key))
	for id in _action_rects:
		if _stage_action_visible(id):
			var caption := (_t("ABRIR", "OPEN") if str(_interaction.get("kind", "")) == "chest" else _t("COLETAR", "COLLECT")) if id == "interact" else (_grenade_caption() if id == "grenade" else (_t("PARAR", "CANCEL") if not _stage_action.is_empty() else _t("USAR", "USE")))
			_draw_small_button(font, _action_rects[id], caption, not _stage_action.is_empty() and id == "consume", hud_layout.get_opacity(id))
			if id == "consume" and not _stage_action.is_empty():
				var progress := 1.0 - float(_stage_action.get("remaining", 0.0)) / maxf(0.01, float(_stage_action.get("duration", 1.0)))
				var action_rect: Rect2 = _action_rects[id]
				HudStyle.panel(self, Rect2(action_rect.position + Vector2(6, action_rect.size.y - 4), Vector2((action_rect.size.x - 12) * clampf(progress, 0, 1), 3)), HudStyle.ACCENT, 1.5, Color(0, 0, 0, 0), 0)
	if not _interaction.is_empty() and not str(_interaction.get("label", "")).is_empty():
		var notice := str(_interaction.get("notice", _interaction.get("label", "")))
		var notice_rect := Rect2(Vector2(size.x * 0.5 - 180, size.y * 0.72), Vector2(360, 30))
		_draw_small_button(font, notice_rect, notice, false, 0.92)
	if not _spectator_read_only and hud_layout.is_visible("inventory"):
		_draw_small_button(font, _edit_rect, _t("INVENTÁRIO", "INVENTORY"), false, hud_layout.get_opacity("inventory"))
	if not _spectator_read_only and hud_layout.is_visible("hud_settings"):
		_draw_small_button(font, _settings_rect, _t("EDITAR HUD", "EDIT HUD"), false, hud_layout.get_opacity("hud_settings"))
	if not _spectator_read_only and hud_layout.is_visible("aim_mode"):
		_draw_small_button(font, _aim_option_rect, _t("MIRA: ALTERNAR", "AIM: TOGGLE") if is_aim_toggle_enabled() else _t("MIRA: SEGURAR", "AIM: HOLD"), is_aim_toggle_enabled(), hud_layout.get_opacity("aim_mode"))


func _draw_slot(font: Font, rect: Rect2, id: String, index: int, detailed: bool, opacity: float) -> void:
	var selected := index == _observed_selected if _spectator_read_only else (index == int(_stage.get_selected_slot()) if is_instance_valid(_stage) else id == _selected_weapon)
	var color: Color = ItemCatalog.color(id) if not id.is_empty() else Color(0.25, 0.29, 0.35)
	if index < _stage_slots.size() and not id.is_empty():
		color = ItemCatalog.COLORS.get(str(_stage_slots[index].get("rarity",ItemCatalog.rarity(id))), color)
	var radius := minf(10.0, rect.size.y * 0.18)
	var fill := HudStyle.GLASS_STRONG if selected else HudStyle.GLASS
	if not id.is_empty():
		fill = fill.lerp(Color(color.darkened(0.55), fill.a), 0.35)
	HudStyle.panel(self, rect, HudStyle.fade(fill, opacity), radius, HudStyle.fade(HudStyle.ACCENT if selected else HudStyle.EDGE, opacity), 2 if selected else 1)
	if not detailed and index == _slot_refused_index and Time.get_ticks_msec() * 0.001 < _slot_refused_until:
		HudStyle.panel(self, rect, Color(0.85, 0.12, 0.1, 0.32 * opacity), radius, Color(1.0, 0.3, 0.25, opacity), 2)
	if not id.is_empty():
		# Raridade: um traço discreto na base, no lugar do bloco colorido antigo.
		var stripe := Rect2(rect.position + Vector2(rect.size.x * 0.22, rect.size.y - maxf(3, rect.size.y * 0.05) - 3), Vector2(rect.size.x * 0.56, maxf(3, rect.size.y * 0.05)))
		HudStyle.panel(self, stripe, Color(color, 0.95 * opacity), 2, Color(0, 0, 0, 0), 0)
	var icon_rect := Rect2(rect.position + Vector2(rect.size.x * 0.03, rect.size.y * 0.08), Vector2(rect.size.x * 0.94, rect.size.y * (0.72 if detailed else 0.84)))
	if not id.is_empty():
		if ItemCatalog.is_weapon(id):
			Icons.draw_icon(self, id, icon_rect, Color(1, 1, 1, opacity))
		elif _item_icons != null:
			_item_icons.draw_icon(self, id, icon_rect, Color(1, 1, 1, opacity))
		if (is_instance_valid(_stage) or _spectator_read_only) and index < _stage_slots.size() and not _stage_slots[index].is_empty():
			var count := int(_stage_slots[index].get("count", 1))
			if count > 1:
				draw_string(font, rect.end - Vector2(22, 7), "×%d" % count, HORIZONTAL_ALIGNMENT_LEFT, 40, 13, Color.WHITE)
	var text_size := maxi(8, roundi(rect.size.y * (0.12 if detailed else 0.20)))
	draw_string(font, rect.position + Vector2(6, text_size + 4), str(index + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, text_size, Color(1, 1, 1, 0.55 * opacity))
	if detailed:
		var caption := ItemCatalog.display_name(id) if not id.is_empty() else _t("Vazio", "Empty")
		var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x
		draw_string(font, Vector2(rect.get_center().x - width * 0.5, rect.end.y - 12 * _modal_factor), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size, Color(1, 1, 1, opacity))


func _draw_small_button(font: Font, rect: Rect2, caption: String, active: bool, opacity: float = 1) -> void:
	var fill := Color(HudStyle.ACTIVE, 0.72) if active else HudStyle.GLASS
	HudStyle.pill(self, rect, HudStyle.fade(fill, opacity), HudStyle.fade(Color(1, 1, 1, 0.30) if active else HudStyle.EDGE, opacity))
	var font_size := maxi(8, mini(13, roundi(rect.size.y * 0.34)))
	HudStyle.text_centered(self, font, rect.get_center(), caption, font_size, HudStyle.fade(HudStyle.TEXT, opacity), rect.size.x - 14)


func _modal_rect(rect: Rect2) -> Rect2:
	return Rect2(_inventory_panel_rect.position + rect.position * _modal_factor, rect.size * _modal_factor)


func _modal_text(font: Font, point: Vector2, caption: String, font_size: int, color: Color = Color.WHITE) -> void:
	draw_string(font, _inventory_panel_rect.position + point * _modal_factor, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(8, roundi(font_size * _modal_factor)), color)


func get_inventory_details() -> Dictionary:
	var data: Dictionary = Catalog.get_weapon(_selected_weapon)
	data["id"] = _selected_weapon
	data["current_ammo"] = _ammo_current
	data["reserve"] = _ammo_reserve
	return data


func _draw_inventory(font: Font) -> void:
	if is_instance_valid(_stage):
		_draw_stage_inventory(font)
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.005, 0.015, 0.72))
	HudStyle.panel(self, _inventory_panel_rect, Color(0.045, 0.055, 0.085, 0.94), 18 * _modal_factor, Color(1, 1, 1, 0.12), 1)
	_modal_text(font, Vector2(30, 45), _t("EQUIPAMENTO", "EQUIPMENT"), 27)
	_modal_text(font, Vector2(30, 72), _t("Selecione uma arma · use as setas para organizar os atalhos", "Select a weapon · use the arrows to arrange slots"), 15, Color(0.65, 0.82, 1))
	var data := get_inventory_details()
	var color: Color = SLOT_COLORS.get(_selected_weapon, Catalog.get_weapon(_selected_weapon).color)
	HudStyle.panel(self, _modal_rect(Rect2(30, 96, 418, 202)), Color(color.darkened(0.72), 0.9), 14 * _modal_factor, Color(color, 0.45), 1)
	Icons.draw_icon(self, _selected_weapon, _modal_rect(Rect2(52, 120, 370, 134)))
	_modal_text(font, Vector2(52, 278), _weapon_name(_selected_weapon).to_upper(), 22)
	_modal_text(font, Vector2(480, 124), _t("DADOS DA ARMA", "WEAPON STATS"), 19, Color(0.5, 0.78, 1))
	var entries := [[_t("Dano", "Damage"), "%d%s" % [int(data.damage), " × %d" % int(data.pellets) if int(data.pellets) > 1 else ""], minf(float(data.damage) / 110, 1)],
		[_t("Alcance", "Range"), "%.0f m" % float(data.range), minf(float(data.range) / 240, 1)],
		[_t("Cadência", "Fire rate"), "%.1f / s" % (1.0 / float(data.interval)), minf(0.1 / float(data.interval), 1)],
		[_t("Recarga", "Reload"), "%.1f s" % float(data.reload_time) if _selected_weapon != "melee" else "—", minf(float(data.reload_time) / 4.4, 1)]]
	for index in range(entries.size()):
		var row: Array = entries[index]
		var top := 151 + index * 35
		_modal_text(font, Vector2(480, top), str(row[0]), 15, Color(0.8, 0.89, 1))
		_modal_text(font, Vector2(606, top), str(row[1]), 16)
		HudStyle.panel(self, _modal_rect(Rect2(760, top - 12, 195, 6)), Color(1, 1, 1, 0.10), 3, Color(0, 0, 0, 0), 0)
		HudStyle.panel(self, _modal_rect(Rect2(760, top - 12, maxf(6, 195 * float(row[2])), 6)), color, 3, Color(0, 0, 0, 0), 0)
	_modal_text(font, Vector2(480, 300), _t("Munição  %s  ·  Pente %d  ·  Reserva ∞", "Ammo  %s  ·  Magazine %d  ·  Reserve ∞") % ["∞" if _selected_weapon == "melee" else str(_ammo_current), int(data.capacity)], 16, Color(1, 0.9, 0.5))
	for index in range(_slot_rects.size()):
		_draw_slot(font, _slot_rects[index], str(_inventory[index]), index, true, 1)
	_draw_small_button(font, _edit_rect, _t("VOLTAR", "BACK"), false)
	_draw_small_button(font, _left_rect, _t("← MOVER", "← MOVE"), false)
	_draw_small_button(font, _right_rect, _t("MOVER →", "MOVE →"), false)
	_modal_text(font, Vector2(30, 550), _t("A ordem é salva automaticamente.   Tab / I abre · Esc volta", "Order saves automatically.   Tab / I opens · Esc returns"), 13, Color(0.6, 0.77, 0.95))


func set_vitals(health: int, shield: int, alive: bool = true) -> void:
	set_health(health, alive)
	set_shield(shield)


func set_shield(value: int) -> void:
	if _spectator_read_only and not _applying_observed: return
	var target := clampi(value, 0, 100)
	if target != _shield_target:
		_shield_flash = 0.45
		if target < _shield_target:
			_damage_time = 0.24
			_damage_overlay.color = Color(0.5, 0.1, 0.88, 0.18)
	_shield_target = target
	if is_instance_valid(_shield_label):
		_shield_label.text = _t("ESCUDO  %d / 100", "SHIELD  %d / 100") % target
		set_process(true)


func set_hostile_target(value: bool) -> void:
	if is_instance_valid(_controls) and _controls.has_method("set_crosshair_hostile"):
		_controls.set_crosshair_hostile(value)


func set_ammo_reserve(value: int) -> void:
	if _spectator_read_only and not _applying_observed: return
	_ammo_reserve = maxi(0, value)
	_refresh_ammo()


func bind_stage_one(controller: Node) -> void:
	_stage = controller
	if ResourceLoader.exists("res://scripts/item_icons_011.gd"):
		_item_icons = load("res://scripts/item_icons_011.gd")
	for pair in [["inventory_changed", _on_stage_inventory], ["vitals_changed", _on_stage_vitals], ["action_changed", _on_stage_action], ["interaction_changed", _on_stage_interaction]]:
		if controller.has_signal(pair[0]) and not controller.is_connected(pair[0], pair[1]):
			controller.connect(pair[0], pair[1])
	_on_stage_inventory(controller.get_slots())


func _on_stage_inventory(slots: Array) -> void:
	if _spectator_read_only: return
	_stage_slots = slots.duplicate(true)
	if is_instance_valid(_stage):
		_unarmed = true
		for stack in _stage_slots:
			if ItemCatalog.is_weapon(str(stack.get("id", ""))):
				_unarmed = false
				break
	_refresh_ammo()
	_update_reserved_rects()
	queue_redraw()


func _on_stage_vitals(health: int, shield: int) -> void:
	if _spectator_read_only: return
	set_vitals(health, shield, health > 0)


func _on_stage_action(info: Dictionary) -> void:
	if _spectator_read_only: return
	_stage_action = info.duplicate(true)
	queue_redraw()


func _on_stage_interaction(info: Dictionary) -> void:
	if _spectator_read_only: return
	_interaction = info.duplicate(true)
	_update_reserved_rects()
	queue_redraw()


func _selected_stage_item() -> Dictionary:
	if _spectator_read_only:
		return _stage_slots[_observed_selected] if _observed_selected >= 0 and _observed_selected < _stage_slots.size() else {}
	if not is_instance_valid(_stage):
		return {}
	var selected := int(_stage.get_selected_slot())
	return _stage_slots[selected] if selected >= 0 and selected < _stage_slots.size() else {}


func _slot_id(index: int) -> String:
	if is_instance_valid(_stage) or _spectator_read_only:
		return str(_stage_slots[index].get("id", "")) if index < _stage_slots.size() else ""
	return str(_inventory[index]) if index < _inventory.size() else ""


func _stage_action_visible(id: String) -> bool:
	if _spectator_read_only: return false
	if not is_instance_valid(_stage) or _inventory_editing or not hud_layout.is_visible(id) or not _alive:
		return false
	if id == "interact":
		return str(_interaction.get("kind", "")) in ["drop", "chest"]
	if id == "consume":
		return not _stage_action.is_empty() or str(ItemCatalog.get_item(str(_selected_stage_item().get("id", ""))).get("kind", "")) == "consumable"
	if id == "grenade":
		for item in _stage_slots:
			if str(item.get("id", "")) in ["grenade", "impulse_grenade"] and int(item.get("count", 0)) > 0:
				return true
	return false


func _grenade_caption() -> String:
	var choice := str(_stage.grenade_choice()) if is_instance_valid(_stage) and _stage.has_method("grenade_choice") else "grenade"
	var count := int(_stage.grenade_count(choice)) if is_instance_valid(_stage) and _stage.has_method("grenade_count") else 0
	var caption := _t("IMPULSO", "IMPULSE") if choice == "impulse_grenade" else _t("GRANADA", "GRENADE")
	return "%s x%d" % [caption, count] if count > 1 else caption


func _update_drag(pointer: int, at: Vector2) -> void:
	if pointer != _drag_pointer or not _inventory_editing:
		return
	_drag_at = at
	var held := Time.get_ticks_msec() * 0.001 - _drag_started
	if at.distance_to(_drag_origin) > 8.0 and held >= (0.08 if pointer == -2 else 0.24):
		_dragging = true
	queue_redraw()


func _move_inventory_slot(from: int, to: int) -> void:
	if _spectator_read_only: return
	if from < 0 or to < 0 or from >= 6 or to >= 6 or from == to:
		return
	if is_instance_valid(_stage):
		_stage.move_slot(from, to)
	else:
		var swap: Variant = _inventory[to]
		_inventory[to] = _inventory[from]
		_inventory[from] = swap
		_save_preferences()
		inventory_reordered.emit(_inventory.duplicate())
	queue_redraw()


func _draw_stage_inventory(font: Font) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.005, 0.015, 0.72))
	HudStyle.panel(self, _inventory_panel_rect, Color(0.05, 0.045, 0.08, 0.94), 18 * _modal_factor, Color(1, 1, 1, 0.12), 1)
	_modal_text(font, Vector2(30, 46), _t("INVENTÁRIO", "INVENTORY"), 27)
	_modal_text(font, Vector2(30, 78), _t("Segure e arraste para trocar slots. Soltar fora não descarta.", "Hold and drag to swap slots. Releasing outside does not drop items."), 15, Color(0.8, 0.78, 0.9))
	var item := _selected_stage_item()
	var item_id := str(item.get("id", ""))
	var title := ItemCatalog.display_name(item_id) if not item_id.is_empty() else _t("Slot vazio", "Empty slot")
	var color := ItemCatalog.color(item_id)
	_modal_text(font, Vector2(40, 138), title, 25, color)
	var data := ItemCatalog.get_item(item_id)
	if not item.is_empty():
		_modal_text(font, Vector2(40, 178), _t("Quantidade: %d", "Quantity: %d") % int(item.get("count", 1)), 18)
		if ItemCatalog.is_weapon(item_id):
			_modal_text(font, Vector2(40, 216), _t("Dano %d · Alcance %.0f m", "Damage %d · Range %.0f m") % [int(data.get("damage",0)), float(data.get("range",0))], 17)
			_modal_text(font, Vector2(40, 251), _t("Pente %d · Reserva %d", "Magazine %d · Reserve %d") % [int(item.get("magazine",0)), _ammo_reserve], 17)
		else:
			_modal_text(font, Vector2(40, 216), _t("Selecione e use o botão USAR durante a partida.", "Select and use the USE button during the match."), 17)
	for index in range(_slot_rects.size()):
		_draw_slot(font, _slot_rects[index], _slot_id(index), index, true, 1)
	if _dragging and _drag_from >= 0:
		for index in range(_slot_rects.size()):
			if _slot_rects[index].has_point(_drag_at) and index != _drag_from:
				HudStyle.panel(self, _slot_rects[index].grow(3), Color(0, 0, 0, 0), 12, HudStyle.ACCENT, 2)
		_draw_slot(font, Rect2(_drag_at - Vector2(54, 36), Vector2(108, 72)), _slot_id(_drag_from), _drag_from, false, 0.8)
	_draw_small_button(font, _edit_rect, _t("VOLTAR", "BACK"), false)
	_draw_small_button(font, _left_rect, _t("← MOVER", "← MOVE"), false)
	_draw_small_button(font, _right_rect, _t("MOVER →", "MOVE →"), false)
	if not item.is_empty() and not bool(item.get("permanent_tool", false)):
		_draw_small_button(font, _discard_rect, _t("CONFIRMAR DESCARTE", "CONFIRM DROP") if Time.get_ticks_msec() * 0.001 <= _discard_armed_until and _discard_armed_slot == int(_stage.get_selected_slot()) else _t("DESCARTAR ITEM", "DROP ITEM"), false)
	if _can_replace_nearby():
		_modal_text(font, Vector2(540, 154), _t("NO CHÃO", "ON THE GROUND"), 15, Color(0.65, 0.8, 1))
		_modal_text(font, Vector2(540, 185), str(_interaction.get("label", "")), 18)
		var armed: bool = Time.get_ticks_msec() * 0.001 <= _replace_armed_until and _replace_armed_slot == int(_stage.get_selected_slot()) and _replace_armed_target == int(_interaction.get("id", -1))
		_draw_small_button(font, _replace_rect, _t("CONFIRMAR TROCA", "CONFIRM SWAP") if armed else _t("TROCAR PELO SLOT %d", "SWAP WITH SLOT %d") % (int(_stage.get_selected_slot()) + 1), armed)


func is_inventory_open() -> bool:
	return _inventory_editing


func is_modal_open() -> bool:
	return _inventory_editing or is_instance_valid(_editor)


func _can_replace_nearby() -> bool:
	if not is_instance_valid(_stage) or not _stage.has_method("replace_with_nearest") or str(_interaction.get("kind", "")) != "drop":
		return false
	if bool(_selected_stage_item().get("permanent_tool", false)):
		return false
	for item in _stage_slots:
		if item.is_empty():
			return false
	return true


func set_spectator_state(info: Dictionary) -> void:
	var active := bool(info.get("active", false))
	var was_observing := _spectator_read_only
	_spectator_read_only = active
	if not active:
		if was_observing:
			_observed_actor = 0
			_stage_slots.clear()
			_stage_action.clear()
			set_process_input(true)
			hide()
		return
	# This is the same normal HUD, populated only from the authority-approved
	# actor's inventory. Never read the eliminated local controller as fallback.
	_observed_actor = int(info.get("peer_id", 0))
	_inventory_editing = false
	_cancel_touch()
	if _pause_owned:
		get_tree().paused = _previous_paused
		_pause_owned = false
	if is_instance_valid(_editor):
		_editor.queue_free()
		_editor = null
	set_process_input(false)
	if is_instance_valid(_controls):
		_controls.reset_input()
		_controls.set_input_blocked(true)
		_controls.hide()
	var inventory: Dictionary = info.get("inventory", {}) if info.get("inventory", {}) is Dictionary else {}
	var supplied: Array = inventory.get("slots", []) if inventory.get("slots", []) is Array else []
	_stage_slots.clear()
	for index in 6:
		_stage_slots.append(supplied[index].duplicate(true) if index < supplied.size() and supplied[index] is Dictionary else {})
	_observed_selected = clampi(int(inventory.get("selected", 0)),0,5)
	_stage_action = info.get("action", {}).duplicate(true) if info.get("action", {}) is Dictionary else {}
	_interaction.clear()
	_applying_observed = true
	var item := _selected_stage_item()
	_selected_weapon = str(item.get("id", info.get("weapon_id", "")))
	_unarmed = _selected_weapon.is_empty()
	set_vitals(int(info.get("health", 0)), int(info.get("shield", 0)), int(info.get("health",0)) > 0)
	var ammo_kind := str(ItemCatalog.get_item(_selected_weapon).get("caliber", ""))
	var reserves: Dictionary = inventory.get("reserves", {}) if inventory.get("reserves", {}) is Dictionary else {}
	set_ammo_reserve(int(reserves.get(ammo_kind,0)))
	set_ammo(int(info.get("ammo", item.get("magazine", 0))), bool(info.get("reloading",false)), float(info.get("reload_remaining",0)))
	if ItemCatalog.is_weapon(_selected_weapon): _weapon_label.text = _weapon_name(_selected_weapon)
	_applying_observed = false
	_apply_layout()
	visible = _observed_actor > 0 and str(info.get("phase","spectating")) != "death"
	queue_redraw()


# --- 0.1.7 Rebirth: indicador de ping e qualidade da conexão ---
const QUALITY_COLORS := [Color(0.95, 0.32, 0.32), Color(1.0, 0.62, 0.25), Color(1.0, 0.86, 0.35), Color(0.45, 0.95, 0.55)]
var _count_base_text := ""
var _connection_suffix := ""
var _connection_quality := 3


## 0.1.9: aviso no meio da tela enquanto o jogo tenta voltar para a partida.
var _reconnect_panel: PanelContainer
var _reconnect_label: Label
var _reconnect_hide_at := -1.0
func set_reconnect_notice(text: String, hide_after: float = -1.0) -> void:
	if not is_instance_valid(_reconnect_panel):
		if text.is_empty(): return
		_reconnect_panel = PanelContainer.new()
		_reconnect_panel.name = "ReconnectNotice"
		_reconnect_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.06, 0.03, 0.12, 0.86)
		style.border_color = Color(0.75, 0.45, 1.0, 0.9)
		style.set_border_width_all(2)
		style.set_corner_radius_all(10)
		style.content_margin_left = 18; style.content_margin_right = 18
		style.content_margin_top = 8; style.content_margin_bottom = 8
		_reconnect_panel.add_theme_stylebox_override("panel", style)
		_reconnect_label = Label.new()
		_reconnect_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_reconnect_label.add_theme_font_size_override("font_size", 20)
		_reconnect_panel.add_child(_reconnect_label)
		add_child(_reconnect_panel)
		_reconnect_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_reconnect_label.text = text
	_reconnect_panel.visible = not text.is_empty()
	_reconnect_panel.reset_size()
	_reconnect_panel.position = Vector2((get_viewport_rect().size.x - _reconnect_panel.size.x) * 0.5, get_viewport_rect().size.y * 0.16)
	_reconnect_hide_at = Time.get_ticks_msec() / 1000.0 + hide_after if hide_after > 0.0 else -1.0
	if hide_after > 0.0:
		get_tree().create_timer(hide_after, false).timeout.connect(func():
			if is_instance_valid(_reconnect_panel) and Time.get_ticks_msec() / 1000.0 >= _reconnect_hide_at - 0.05:
				_reconnect_panel.visible = false)


func is_reconnect_notice_visible() -> bool:
	return is_instance_valid(_reconnect_panel) and _reconnect_panel.visible


func set_connection_quality(stats: Dictionary) -> void:
	var quality := clampi(int(stats.get("quality", 0)), 0, 3)
	var label := str(stats.get("label", ""))
	var loss := float(stats.get("loss", 0.0))
	var suffix := "" if label.is_empty() else "  ·  ● " + label + ("  %d%% perda" % int(round(loss * 100.0)) if loss >= 0.01 else "")
	if suffix == _connection_suffix and quality == _connection_quality:
		return
	_connection_suffix = suffix
	_connection_quality = quality
	_apply_connection_suffix()


func _apply_connection_suffix() -> void:
	if not is_instance_valid(_count_label) or _count_base_text.is_empty():
		return
	_count_label.text = _count_base_text + _connection_suffix
	_count_label.add_theme_color_override("font_color", QUALITY_COLORS[_connection_quality] if not _connection_suffix.is_empty() else Color(1, 1, 1))
