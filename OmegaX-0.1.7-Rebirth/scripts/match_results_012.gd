extends Control
## Apresentação apenas: XP e resultado já vêm da autoridade e do recibo salvo.
## 0.1.8: telas de vitória e derrota refeitas no estilo de vidro do HUD 0.1.7.
## O mundo continua visível; o resultado fica num cartão inferior com três
## números grandes (colocação, eliminações, tempo), a barra de XP animada e as
## ações. A vitória mantém a faixa OMEGAX! original; a derrota usa um título
## limpo com acento vermelho.
signal lobby_requested
signal replay_requested
const EventAudio = preload("res://scripts/event_audio_014.gd")
const Layout = preload("res://scripts/hud_layout.gd")
const Settings = preload("res://scripts/user_settings.gd")
const Music = preload("res://scripts/music_director_015.gd")
const Style = preload("res://scripts/hud_style_017.gd")
const VICTORY_MARK: Texture2D = preload("res://art/ui/omega_victory_mark.svg")
const WORD_SHADER: Shader = preload("res://shaders/victory_word_015.gdshader")
const BannerGeometry = preload("res://scripts/victory_banner_015.gd")
const VICTORY_SHADER: Shader = preload("res://shaders/victory_012.gdshader")
const XP_PER_LEVEL := 500
const VICTORY_TINT := Color(1.0, 0.82, 0.28)
const DEFEAT_TINT := Color(1.0, 0.36, 0.33)

var result: Dictionary = {}
var _panel: Panel
var _title: Label
var _banner: Panel
var _rank: Label
var _victory_caption: Label
var _mark: TextureRect
var _mark_shadow: TextureRect
var _word_effect: ShaderMaterial
var _banner_geometry: Control
var _banner_effect: ShaderMaterial
var _intro_tween: Tween
var _music_director: Node
var _subtitle: Label
var _xp_label: Label
var _column: VBoxContainer
var _bar: ProgressBar
var _level: Label
var _replay: Button
var _lobby: Button
var _tween: Tween
var _buttons: Array[Button] = []
var _finger := -99
var _pressed: Button
var _receipt_id := ""
var _clock := 0.0
var _redraw_clock := 0.0
var _root_column: VBoxContainer
var _scroll: ScrollContainer
var _scroll_origin := 0
var _touch_origin := Vector2.ZERO
var _transition_pending := false
var _actions: HBoxContainer
var _tiles: HBoxContainer
var _tile_values: Array[Label] = []
var _tile_captions: Array[Label] = []
var _xp_row: HBoxContainer
var _accent := VICTORY_TINT
var _won := false
var _xp_total := 0
var _reveal := 1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 200
	# Faixa da vitória: arte vetorial original OMEGAX! (0.1.5) sem caixa ao redor.
	_banner = Panel.new()
	_banner.name = "OmegaVictoryBanner"
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	add_child(_banner)
	_banner_effect = ShaderMaterial.new()
	_banner_effect.shader = VICTORY_SHADER
	_banner_effect.set_shader_parameter("banner_mode", 1.0)
	_banner_geometry = BannerGeometry.new()
	_banner.add_child(_banner_geometry)
	_mark_shadow = _mark_rect(Color(.32, .03, .64, .78), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
	_mark = _mark_rect(Color.WHITE, TextureRect.STRETCH_SCALE)
	_word_effect = ShaderMaterial.new()
	_word_effect.shader = WORD_SHADER
	_mark.material = _word_effect
	_rank = _label(self, "#1 • OMEGA X", 14, Style.TEXT)
	_victory_caption = _label(self, "VITÓRIA", 14, VICTORY_TINT)
	_victory_caption.hide()
	# Título semântico: "OMEGAX!" na vitória (oculto atrás da arte), "ELIMINADO" na derrota.
	_title = _label(self, "OMEGAX!", 40, Style.TEXT)
	_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	_title.clip_text = true
	_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, .55))
	_title.add_theme_constant_override("shadow_offset_y", 3)
	_subtitle = _label(self, "", 15, Style.TEXT_DIM)
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_OFF
	_subtitle.clip_text = true
	# Cartão de resultado.
	_panel = Panel.new()
	_panel.name = "ResultCard"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", Style.box(Color(0.03, 0.04, 0.065, 0.78), 18, Color(1, 1, 1, 0.12), 1))
	add_child(_panel)
	_root_column = VBoxContainer.new()
	_root_column.add_theme_constant_override("separation", 10)
	_root_column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(_root_column)
	_tiles = HBoxContainer.new()
	_tiles.add_theme_constant_override("separation", 8)
	_root_column.add_child(_tiles)
	for index in 3:
		var tile := PanelContainer.new()
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_theme_stylebox_override("panel", Style.box(Color(1, 1, 1, 0.06), 12))
		_tiles.add_child(tile)
		var stack := VBoxContainer.new()
		stack.add_theme_constant_override("separation", 0)
		stack.alignment = BoxContainer.ALIGNMENT_CENTER
		tile.add_child(stack)
		_tile_values.append(_label(stack, "", 26, Style.TEXT))
		_tile_captions.append(_label(stack, "", 11, Style.TEXT_DIM))
	_xp_row = HBoxContainer.new()
	_root_column.add_child(_xp_row)
	_xp_label = _label(_xp_row, "", 18, VICTORY_TINT)
	_xp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_xp_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_xp_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_level = _label(_xp_row, "", 13, Style.TEXT)
	_level.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_level.autowrap_mode = TextServer.AUTOWRAP_OFF
	_bar = ProgressBar.new()
	_bar.custom_minimum_size.y = 8
	_bar.show_percentage = false
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_column.add_child(_bar)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root_column.add_child(_scroll)
	_column = VBoxContainer.new()
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_column.add_theme_constant_override("separation", 0)
	_scroll.add_child(_column)
	_actions = HBoxContainer.new()
	_actions.add_theme_constant_override("separation", 10)
	_root_column.add_child(_actions)
	_lobby = _button(_actions, "VOLTAR AO LOBBY", func(): _queue_transition("lobby"))
	_replay = _button(_actions, "JOGAR NOVAMENTE", func(): _queue_transition("replay"))
	resized.connect(_place)
	visibility_changed.connect(_on_visibility_changed)
	_place()
	hide()
	set_process(false)


func _tr(pt: String, en: String) -> String:
	return Settings.tr_text(pt, en)


func _mark_rect(tint: Color, stretch: int) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = VICTORY_MARK
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = stretch
	rect.modulate = tint
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_child(rect)
	return rect


func _label(parent: Node, text_value: String, font_size: int, color: Color) -> Label:
	var node := Label.new()
	node.text = text_value
	node.set_meta("base_font_size", font_size)
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.add_theme_font_size_override("font_size", font_size)
	node.add_theme_color_override("font_color", color)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	return node


func _button(parent: Node, caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 46
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 14)
	button.clip_text = true
	button.mouse_entered.connect(func(): EventAudio.play_ui(self, &"ui_hover"))
	button.pressed.connect(callback)
	parent.add_child(button)
	_buttons.append(button)
	return button


func _restyle() -> void:
	Style.style_button(_lobby, _accent, false)
	Style.style_button(_replay, _accent, true)
	var track := Style.box(Color(1, 1, 1, 0.10), 4)
	var fill := Style.box(_accent, 4)
	_bar.add_theme_stylebox_override("background", track)
	_bar.add_theme_stylebox_override("fill", fill)
	_xp_label.add_theme_color_override("font_color", _accent)
	_tile_values[0].add_theme_color_override("font_color", _accent)


func _place() -> void:
	if _panel == null: return
	var safe := Layout.safe_rect(size).grow(-8)
	var f := clampf(safe.size.y / 700.0, 0.48, 1.15)
	var compact := safe.size.y < 480
	var cx := safe.get_center().x
	# --- cabeçalho
	var header_bottom := safe.position.y
	if _won:
		var width := minf(safe.size.x * 0.62, 760.0)
		var height := clampf(safe.size.y * 0.21, 64.0, 150.0)
		_banner.position = Vector2(cx - width * 0.5, safe.position.y + 4.0)
		_banner.size = Vector2(width, height)
		_banner.pivot_offset = _banner.size * 0.5
		var mark_height := height * 0.62
		var mark_width := minf(mark_height * 1140.0 / 220.0, width)
		mark_height = mark_width * 220.0 / 1140.0
		_mark.size = Vector2(mark_width, mark_height)
		_mark.position = Vector2((width - mark_width) * 0.5, height * 0.5 - mark_height * 0.5)
		_mark_shadow.size = _mark.size
		_mark_shadow.position = _mark.position + Vector2(0, maxf(2.0, height * 0.02))
		_word_effect.set_shader_parameter("mark_size", _mark.size)
		_banner_effect.set_shader_parameter("aspect_ratio", width / maxf(1.0, height))
		header_bottom = _banner.position.y + height
		_rank.position = Vector2(cx - width * 0.5, _banner.position.y - 2)
		_rank.size = Vector2(width, maxf(16, height * 0.16))
		_rank.add_theme_font_size_override("font_size", roundi(clampf(13 * f, 10, 15)))
		_subtitle.position = Vector2(cx - width * 0.5, header_bottom - 4)
		_subtitle.size = Vector2(width, roundf(22 * f) + 4)
	else:
		var width := minf(safe.size.x - 16, 760.0)
		var title_size := roundi(clampf(54 * f, 26, 60))
		_title.add_theme_font_size_override("font_size", title_size)
		_title.position = Vector2(cx - width * 0.5, safe.position.y + 18 * f)
		_title.size = Vector2(width, title_size * 1.3)
		_subtitle.position = Vector2(cx - width * 0.5, _title.position.y + _title.size.y - 4 * f)
		_subtitle.size = Vector2(width, roundf(22 * f) + 4)
		header_bottom = _subtitle.position.y + _subtitle.size.y
	_subtitle.add_theme_font_size_override("font_size", roundi(clampf(16 * f, 11, 18)))
	# --- cartão inferior
	var card_width := minf(safe.size.x - 8, maxf(520.0 * f, 300.0) if not compact else safe.size.x - 8)
	card_width = minf(card_width, 640.0)
	var pad := roundf(clampf(16 * f, 8, 18))
	var gap := roundf(clampf(10 * f, 4, 12))
	var tile_h := roundf(clampf(66 * f, 38, 76))
	var button_h := roundf(clampf(48 * f, 34, 52))
	var breakdown_lines := _column.get_child_count()
	var line_font := roundi(clampf(13 * f, 10, 14))
	var line_h := ceilf(line_font * 1.6)
	var room := safe.end.y - header_bottom - 10.0
	var fixed := pad * 2 + tile_h + gap + roundf(22 * f) + gap + 8 + gap + button_h
	var breakdown_h := floorf(clampf(room - fixed - gap, 0.0, breakdown_lines * line_h) / line_h) * line_h
	_scroll.visible = breakdown_h >= line_h
	var card_height := fixed + (breakdown_h + gap if _scroll.visible else 0.0)
	_panel.size = Vector2(card_width, card_height)
	_panel.position = Vector2(cx - card_width * 0.5, safe.end.y - card_height)
	_panel.modulate.a = _reveal
	_root_column.offset_left = pad; _root_column.offset_right = -pad
	_root_column.offset_top = pad; _root_column.offset_bottom = -pad
	_root_column.add_theme_constant_override("separation", int(gap))
	_scroll.custom_minimum_size.y = breakdown_h
	_tiles.custom_minimum_size.y = tile_h
	for value in _tile_values: value.add_theme_font_size_override("font_size", roundi(clampf(28 * f, 16, 32)))
	for caption in _tile_captions: caption.add_theme_font_size_override("font_size", roundi(clampf(11 * f, 8, 12)))
	_xp_label.add_theme_font_size_override("font_size", roundi(clampf(19 * f, 12, 21)))
	_level.add_theme_font_size_override("font_size", roundi(clampf(14 * f, 10, 15)))
	for label in _column.get_children():
		if label is Label:
			label.add_theme_font_size_override("font_size", line_font)
			label.custom_minimum_size.y = line_h
	for button in _buttons:
		button.custom_minimum_size.y = button_h
		button.add_theme_font_size_override("font_size", roundi(clampf(14 * f, 11, 15)))
	queue_redraw()


func present(data: Dictionary) -> void:
	if data.is_empty(): return
	var id := str(data.get("match_id", data.get("id", "")))
	if visible and id == _receipt_id: return
	_receipt_id = id
	_scroll.scroll_vertical = 0
	_transition_pending = false
	set_process_input(true)
	_lobby.disabled = false
	_finger = -99
	_pressed = null
	result = data.duplicate(true)
	for child in _column.get_children():
		_column.remove_child(child)
		child.queue_free()
	var won := bool(data.get("won", data.get("victory", false)))
	_won = won
	_accent = VICTORY_TINT if won else DEFEAT_TINT
	_title.text = "OMEGAX!" if won else _tr("ELIMINADO", "ELIMINATED")
	_title.visible = not won
	_banner.visible = won
	_rank.visible = won
	_banner_geometry.victory = won
	_victory_caption.text = _tr("VITÓRIA", "VICTORY")
	_banner_effect.set_shader_parameter("victory", 1.0 if won else 0.0)
	_banner_effect.set_shader_parameter("intro", 0.0)
	_title.add_theme_color_override("font_color", Style.TEXT)
	var mode := str(data.get("mode", "explore"))
	var mode_name: String = {"battle_royale": "BATTLE ROYALE", "zombies": _tr("SOBREVIVÊNCIA", "SURVIVAL"), "pvp": "PVP", "explore": _tr("EXPLORAÇÃO", "EXPLORATION")}.get(mode, mode.to_upper())
	var seconds := int(data.get("survival_seconds", data.get("duration", data.get("survival_time", 0))))
	var kills := int(data.get("kills", data.get("eliminations", data.get("zombie_kills", 0))))
	var placement_mode := mode in ["battle_royale", "pvp"]
	var placement := int(data.get("placement", 1 if won else 0)) if placement_mode else 0
	# Sobrevivência e exploração nunca inventam uma colocação de batalha.
	if won:
		_rank.text = ("#%d  ·  " % maxi(1, placement) if placement_mode else "") + mode_name
		_subtitle.text = _tr("ÚLTIMO SOBREVIVENTE", "LAST SURVIVOR") if mode == "battle_royale" else (_tr("OBJETIVO CONCLUÍDO", "OBJECTIVE COMPLETE") if mode == "zombies" else _tr("PARTIDA CONCLUÍDA", "MATCH COMPLETE"))
	else:
		var killer := str(data.get("killer_nick", data.get("killer", "")))
		_subtitle.text = (_tr("por ", "by ") + killer + "  ·  " + mode_name) if not killer.is_empty() else mode_name
	# Três números principais.
	var time_text := "%02d:%02d" % [int(seconds / 60.0), seconds % 60]
	if mode == "zombies":
		var waves := int(data.get("waves_completed", data.get("wave", 0)))
		var max_waves := int(data.get("max_waves", 10))
		_set_tile(0, "%d/%d" % [waves, max_waves], _tr("ONDAS", "WAVES"))
	elif placement > 0:
		_set_tile(0, "#%d" % placement, _tr("COLOCAÇÃO", "PLACEMENT"))
	else:
		_set_tile(0, mode_name.left(12), _tr("MODO", "MODE"))
	_set_tile(1, str(kills), _tr("ELIMINAÇÕES", "ELIMINATIONS"))
	_set_tile(2, time_text, _tr("TEMPO", "TIME"))
	var receipt: Dictionary = data.get("reward_receipt", data.get("receipt", {}))
	var xp := int(receipt.get("xp", data.get("xp", data.get("xp_awarded", 0))))
	_xp_total = xp
	var receipt_rejected := bool(receipt.get("duplicate", false)) or not str(receipt.get("error", "")).is_empty()
	if bool(receipt.get("duplicate", false)):
		_subtitle.text = _tr("Recompensa já registrada.", "Reward already recorded.")
	elif not str(receipt.get("error", "")).is_empty():
		_subtitle.text = str(receipt.error)
	_set_xp_text(0.0)
	var breakdown: Dictionary = data.get("xp_breakdown", data.get("breakdown", data.get("rewards", {})))
	var captions := {"victory_xp": _tr("Vitória", "Victory"), "kill_xp": _tr("Eliminações", "Eliminations"), "placement_xp": _tr("Colocação", "Placement"), "survival_xp": _tr("Sobrevivência", "Survival"), "wave_xp": _tr("Ondas", "Waves"), "final_wave_xp": _tr("Onda final", "Final wave")}
	for key in breakdown:
		if receipt_rejected: break
		if str(key) in ["xp", "total_xp", "already_credited_xp"]: continue
		if typeof(breakdown[key]) in [TYPE_INT, TYPE_FLOAT]:
			var amount := int(breakdown[key])
			if str(key) == "kill_xp": amount = maxi(0, amount - int(breakdown.get("already_credited_xp", 0)))
			if amount > 0:
				var line := _label(_column, "%s  +%d" % [str(captions.get(str(key), str(key).replace("_", " ").capitalize())), amount], 13, Style.TEXT_DIM)
				line.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var before := int(receipt.get("before_level", data.get("before_level", data.get("level", 1))))
	var after := int(receipt.get("after_level", data.get("after_level", before)))
	_level.text = _tr("NÍVEL %d → %d", "LEVEL %d → %d") % [before, after] if after > before else _tr("NÍVEL %d", "LEVEL %d") % after
	_bar.max_value = XP_PER_LEVEL
	var before_xp := int(receipt.get("before_xp", data.get("before_xp", 0)))
	var after_xp := int(receipt.get("after_xp", data.get("after_xp", before_xp + xp)))
	_bar.value = before_xp % XP_PER_LEVEL
	_lobby.text = _tr("VOLTAR AO LOBBY", "RETURN TO LOBBY")
	_replay.text = _tr("JOGAR NOVAMENTE", "PLAY AGAIN")
	_replay.disabled = not bool(data.get("can_replay", true))
	_replay.tooltip_text = _tr("Uma nova partida online depende do anfitrião e dos participantes.", "A new online match requires the host and participants.") if _replay.disabled else ""
	_restyle()
	show()
	set_process(true)
	_clock = 0.0
	_reveal = 0.0
	_place()
	if is_instance_valid(_intro_tween): _intro_tween.kill()
	_banner.scale = Vector2(0.87, 0.87) if won else Vector2.ONE
	_banner.modulate.a = 0.45 if won else 1.0
	_title.modulate.a = 0.0
	_intro_tween = create_tween().set_parallel(true)
	_intro_tween.tween_property(_banner, "modulate:a", 1.0, 0.13)
	_intro_tween.tween_property(_banner, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_intro_tween.tween_property(_title, "modulate:a", 1.0, 0.22)
	_intro_tween.tween_method(_set_intro, 0.0, 1.0, 0.32)
	_intro_tween.tween_method(_set_reveal, 0.0, 1.0, 0.34).set_delay(0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_music_director = Music.get_service(self)
	if won: _music_director.play_music("remix", get_instance_id(), false, 1.0, true)
	else: _music_director.release(get_instance_id())
	if is_instance_valid(_tween): _tween.kill()
	_tween = create_tween()
	_tween.tween_interval(0.35)
	_tween.tween_method(_set_xp_text, 0.0, 1.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var bar := create_tween()
	bar.tween_interval(0.35)
	if after > before:
		bar.tween_property(_bar, "value", float(XP_PER_LEVEL), 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		bar.tween_callback(func(): _bar.value = 0)
		bar.tween_property(_bar, "value", float(after_xp % XP_PER_LEVEL), 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		bar.tween_property(_bar, "value", float(after_xp % XP_PER_LEVEL), 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var sound_key := "result:" + (id if not id.is_empty() else str(hash(data)))
	EventAudio.play_ui(self, &"victory" if won else &"defeat", sound_key)
	if not receipt_rejected and xp > 0:
		EventAudio.play_ui(self, &"level_up" if after > before else &"xp_gain", sound_key + ":xp")
	queue_redraw()


func _set_tile(index: int, value: String, caption: String) -> void:
	_tile_values[index].text = value
	_tile_captions[index].text = caption


func _set_xp_text(progress: float) -> void:
	_xp_label.text = _tr("+%d XP", "+%d XP") % roundi(_xp_total * progress)


func _set_reveal(value: float) -> void:
	_reveal = value
	if _panel == null: return
	_place()


func _set_intro(value: float) -> void:
	_banner_effect.set_shader_parameter("intro", value)
	_word_effect.set_shader_parameter("intro", value)
	_banner_geometry.intro = value
	_banner_geometry.queue_redraw()


func _draw() -> void:
	if not visible: return
	# Vinheta suave em cima e embaixo: o texto fica legível e o mundo continua à vista.
	var top := Color(0.01, 0.012, 0.03, 0.62 if _won else 0.72)
	var clear := Color(top, 0.0)
	var bottom := Color(0.01, 0.012, 0.03, 0.78)
	var w := size.x
	var h := size.y
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.34), Vector2(0, h * 0.34)]), PackedColorArray([top, top, clear, clear]))
	draw_polygon(PackedVector2Array([Vector2(0, h * 0.45), Vector2(w, h * 0.45), Vector2(w, h), Vector2(0, h)]), PackedColorArray([Color(bottom, 0.0), Color(bottom, 0.0), bottom, bottom]))
	if not _won:
		# Derrota: leve dessaturação vermelha nas bordas.
		var edge := Color(0.35, 0.02, 0.03, 0.22)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.02, 0.03, 0.18))
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w * 0.18, 0), Vector2(w * 0.18, h), Vector2(0, h)]), PackedColorArray([edge, Color(edge, 0), Color(edge, 0), edge]))
		draw_polygon(PackedVector2Array([Vector2(w * 0.82, 0), Vector2(w, 0), Vector2(w, h), Vector2(w * 0.82, h)]), PackedColorArray([Color(edge, 0), edge, edge, Color(edge, 0)]))
		# Traço de acento sob o título.
		var line_w := clampf(size.x * 0.08, 40, 96) * _reveal
		var y := _subtitle.position.y + _subtitle.size.y + 4
		draw_rect(Rect2(Vector2(size.x * 0.5 - line_w * 0.5, y), Vector2(line_w, 3)), Color(DEFEAT_TINT, 0.9))
	# Faixa fina do acento no topo do cartão.
	if _panel.visible:
		var r := _panel.get_rect()
		var lw := r.size.x * 0.28
		draw_rect(Rect2(Vector2(r.get_center().x - lw * 0.5, r.position.y - 1), Vector2(lw, 3)), Color(_accent, 0.95 * _reveal))


func _process(delta: float) -> void:
	if not visible:
		set_process(false)
		return
	_clock += delta
	_redraw_clock += delta
	if _won and _redraw_clock >= 1.0 / 30.0:
		_redraw_clock = 0.0
		_banner_geometry.clock = _clock
		_banner_geometry.queue_redraw()


func _button_at(point: Vector2) -> Button:
	for button in _buttons:
		if button.is_visible_in_tree() and not button.disabled and button.get_global_rect().has_point(point): return button
	return null


func _input(event: InputEvent) -> void:
	if not visible: return
	if event is InputEventScreenTouch:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.canceled:
			if _finger == -99:
				_finger = event.index
				_pressed = _button_at(event.position)
				_touch_origin = event.position
				_scroll_origin = _scroll.scroll_vertical
		elif event.index == _finger:
			var chosen := _pressed
			_finger = -99
			_pressed = null
			if not event.canceled and chosen != null and chosen == _button_at(event.position): chosen.pressed.emit()
	elif event is InputEventScreenDrag:
		if event.index == _finger and _pressed != null and not _pressed.get_global_rect().has_point(event.position): _pressed = null
		if event.index == _finger and _pressed == null and _scroll.is_visible_in_tree():
			_scroll.scroll_vertical = _scroll_origin + roundi(_touch_origin.y - event.position.y)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		get_viewport().set_input_as_handled()


func _queue_transition(action: String) -> void:
	if _transition_pending or (action == "replay" and _replay.disabled): return
	EventAudio.play_ui(self, &"ui_back" if action == "lobby" else &"ui_confirm")
	_transition_pending = true
	_stop_victory_music()
	_lobby.disabled = true
	_replay.disabled = true
	set_process_input(false)
	_emit_transition.call_deferred(action)


func _emit_transition(action: String) -> void:
	if not is_inside_tree(): return
	if action == "lobby": lobby_requested.emit()
	else: replay_requested.emit()


func _stop_victory_music() -> void:
	if is_instance_valid(_music_director): _music_director.release(get_instance_id(), 0.25)


func _on_visibility_changed() -> void:
	if not visible: _stop_victory_music()


func _exit_tree() -> void:
	_stop_victory_music()
	if is_instance_valid(_intro_tween): _intro_tween.kill()
	if is_instance_valid(_tween): _tween.kill()
