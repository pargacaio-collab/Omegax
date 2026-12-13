extends Control
## Apresentação apenas: XP e resultado já vêm da autoridade e do recibo salvo.
signal lobby_requested
signal replay_requested
const EventAudio = preload("res://scripts/event_audio_014.gd")
const Layout = preload("res://scripts/hud_layout.gd")
const Settings = preload("res://scripts/user_settings.gd")
const Music = preload("res://scripts/music_director_015.gd")
const VICTORY_MARK: Texture2D = preload("res://art/ui/omega_victory_mark.svg")
const WORD_SHADER: Shader = preload("res://shaders/victory_word_015.gdshader")
const BannerGeometry = preload("res://scripts/victory_banner_015.gd")
const VICTORY_SHADER: Shader = preload("res://shaders/victory_012.gdshader")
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
var _xp_label:Label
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
var _shade: ColorRect
var _backdrop: ShaderMaterial
var _root_column:VBoxContainer
var _scroll: ScrollContainer
var _scroll_origin := 0
var _touch_origin := Vector2.ZERO
var _transition_pending := false
var _actions: HBoxContainer
var _details: Button
var _details_open := false
var _banner_energy: ColorRect
var _modal_panel_style: StyleBox
var _modal_banner_style: StyleBox

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 200
	var shade := ColorRect.new()
	_shade = shade
	shade.color = Color(0.012, 0.006, 0.035, 0.88)
	var backdrop := ShaderMaterial.new()
	backdrop.shader = VICTORY_SHADER
	_backdrop = backdrop
	shade.material = backdrop
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	_panel = Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.016, 0.08, 0.0)
	style.border_color = Color(0.67, 0.26, 1.0)
	style.set_border_width_all(0)
	style.set_corner_radius_all(9)
	style.set_content_margin_all(20)
	_modal_panel_style = style
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	var root_column := VBoxContainer.new()
	_root_column=root_column
	root_column.add_theme_constant_override("separation", 10)
	_panel.add_child(root_column)
	root_column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_column.offset_left = 20
	root_column.offset_top = 20
	root_column.offset_right = -20
	root_column.offset_bottom = -20
	_banner = Panel.new()
	_banner.name = "OmegaVictoryBanner"
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.clip_contents = true
	_banner.resized.connect(func(): _place.call_deferred())
	var banner_style := StyleBoxFlat.new()
	banner_style.bg_color = Color(0.10, 0.025, 0.19, 0.96)
	banner_style.border_color = Color(0.58, 0.24, 0.95, 0.75)
	banner_style.set_border_width_all(2)
	banner_style.set_corner_radius_all(22)
	_modal_banner_style = banner_style
	_banner.add_theme_stylebox_override("panel", banner_style)
	root_column.add_child(_banner)
	var banner_energy := ColorRect.new()
	_banner_energy = banner_energy
	banner_energy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_energy.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_banner_effect = ShaderMaterial.new()
	_banner_effect.shader = VICTORY_SHADER
	_banner_effect.set_shader_parameter("banner_mode", 1.0)
	banner_energy.material = _banner_effect
	_banner.add_child(banner_energy)
	_banner_geometry = BannerGeometry.new()
	_banner.add_child(_banner_geometry)
	_rank = _label(_banner, "#1 • OMEGA X", 20, Color(0.95, 0.86, 1.0))
	_rank.add_theme_color_override("font_shadow_color", Color(.02,.005,.05,.9))
	_rank.add_theme_constant_override("shadow_offset_y", 2)
	# A single authored sports mark keeps its gradient continuous across all letters.
	_mark_shadow = TextureRect.new()
	_mark_shadow.texture = VICTORY_MARK
	_mark_shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mark_shadow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_mark_shadow.modulate = Color(.32,.03,.64,.78)
	_mark_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_child(_mark_shadow)
	_mark = TextureRect.new()
	_mark.texture = VICTORY_MARK
	_mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mark.stretch_mode = TextureRect.STRETCH_SCALE
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_word_effect = ShaderMaterial.new()
	_word_effect.shader = WORD_SHADER
	_mark.material = _word_effect
	_banner.add_child(_mark)
	# Retain the semantic title and the separate elimination layout.
	_title = _label(_banner, "OMEGAX!", 36, Color(.95,.9,1))
	_title.clip_text = true
	_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	_victory_caption = _label(_banner, "VITÓRIA", 23, Color(1.0, 0.95, 1.0))
	_victory_caption.add_theme_color_override("font_shadow_color", Color(.04,.006,.08,.95))
	_victory_caption.add_theme_constant_override("shadow_offset_y", 2)
	_subtitle = _label(root_column, "", 17, Color(0.81, 0.78, 0.9))
	_xp_label=_label(root_column,"",30,Color(.82,.53,1))
	var scroll := ScrollContainer.new()
	_scroll = scroll
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 0
	root_column.add_child(scroll)
	_column = VBoxContainer.new()
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_column.add_theme_constant_override("separation", 8)
	scroll.add_child(_column)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size.y = 13
	_bar.show_percentage = false
	_bar.modulate = Color(0.72, 0.28, 1.0)
	root_column.add_child(_bar)
	_level = _label(root_column, "", 15, Color(0.91, 0.84, 1.0))
	var actions := HBoxContainer.new()
	_actions = actions
	actions.add_theme_constant_override("separation", 12)
	root_column.add_child(actions)
	_details = _button(actions, "DETALHES", _toggle_details)
	_details.hide()
	_lobby = _button(actions, "VOLTAR AO LOBBY", func(): _queue_transition("lobby"))
	_replay = _button(actions, "JOGAR NOVAMENTE", func(): _queue_transition("replay"))
	resized.connect(_place)
	visibility_changed.connect(_on_visibility_changed)
	_place()
	hide()
	set_process(false)

func _tr(pt: String, en: String) -> String:
	return Settings.tr_text(pt, en)

func _label(parent: Node, text_value: String, font_size: int, color: Color) -> Label:
	var node := Label.new()
	node.text = text_value
	node.set_meta("base_font_size",font_size)
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.add_theme_font_size_override("font_size", font_size)
	node.add_theme_color_override("font_color", color)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	return node

func _button(parent: Node, caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 48
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 14)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.22, 0.065, 0.38)
	normal.border_color = Color(0.69, 0.36, 0.97)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(4)
	button.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.38, 0.11, 0.58)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.mouse_entered.connect(func(): EventAudio.play_ui(self, &"ui_hover"))
	button.pressed.connect(callback)
	parent.add_child(button)
	_buttons.append(button)
	return button

func _place() -> void:
	if _panel == null: return
	if not bool(result.get("won",result.get("victory",false))):
		_place_defeat()
		return
	var safe := Layout.safe_rect(size).grow(-8)
	var width := minf(safe.size.x * 0.58, 800.0)
	var height := minf(safe.size.y * 0.22, 148.0)
	_banner.position = Vector2(safe.get_center().x - width * 0.5, safe.position.y + 8.0)
	_banner.size = Vector2(width, height)
	_banner.pivot_offset = _banner.size * 0.5
	var mark_height := height * 0.60
	var mark_width := mark_height * 1140.0 / 220.0
	_mark.size = Vector2(mark_width,mark_height)
	_mark.position = Vector2((width-mark_width)*0.5,height*0.53-mark_height*0.5)
	_mark_shadow.size = _mark.size
	_mark_shadow.position = _mark.position + Vector2(0,2)
	_word_effect.set_shader_parameter("mark_size",_mark.size)
	_rank.position = Vector2(8,0)
	_rank.size = Vector2(width-16,height*0.18)
	_rank.add_theme_font_size_override("font_size",roundi(clampf(height*.08,10,14)))
	_victory_caption.position = Vector2(8,height*0.84)
	_victory_caption.size = Vector2(width-16,height*0.16)
	_victory_caption.add_theme_font_size_override("font_size",roundi(clampf(height*.095,9,14)))
	var footer_width := minf(safe.size.x,640.0)
	_actions.position = Vector2(safe.get_center().x-footer_width*.5,safe.end.y-44.0)
	_actions.size = Vector2(footer_width,44)
	_actions.add_theme_constant_override("separation",8)
	for button in _buttons:
		button.custom_minimum_size.y = 44
		button.add_theme_font_size_override("font_size",11 if size.y<480 else 13)
	_panel.size = Vector2(minf(safe.size.x,460.0),minf(safe.size.y*.50,286.0))
	_panel.position = Vector2(safe.end.x-_panel.size.x,_actions.position.y-_panel.size.y-8.0)
	_root_column.offset_left=14;_root_column.offset_right=-14
	_root_column.offset_top=12;_root_column.offset_bottom=-12
	_root_column.add_theme_constant_override("separation",5)
	_subtitle.add_theme_font_size_override("font_size",12)
	_xp_label.add_theme_font_size_override("font_size",18)
	_level.add_theme_font_size_override("font_size",12)
	_column.add_theme_constant_override("separation",4)
	for label in _column.get_children():
		if label is Label:
			label.add_theme_font_size_override("font_size",12)
			label.visible = true
			if label.has_meta("full_text"): label.text = str(label.get_meta("full_text"))
	queue_redraw()


func _set_result_layout(won: bool) -> void:
	_details_open = false
	_shade.visible = not won
	_banner_energy.visible = not won
	_details.visible = won
	_details.text = _tr("DETALHES", "DETAILS")
	if won:
		if _banner.get_parent() != self: _banner.reparent(self)
		if _actions.get_parent() != self: _actions.reparent(self)
		_banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		_actions.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		_banner.custom_minimum_size = Vector2.ZERO
		_banner.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
		var card := StyleBoxFlat.new()
		card.bg_color = Color(.025,.015,.055,.94)
		card.border_color = Color(.48,.20,.72,.8)
		card.set_border_width_all(1);card.set_corner_radius_all(6)
		_panel.add_theme_stylebox_override("panel",card)
		_panel.hide()
	else:
		if _banner.get_parent() != _root_column:
			_banner.reparent(_root_column)
			_root_column.move_child(_banner,0)
		if _actions.get_parent() != _root_column: _actions.reparent(_root_column)
		_panel.add_theme_stylebox_override("panel",_modal_panel_style)
		_banner.add_theme_stylebox_override("panel",_modal_banner_style)
		_panel.show()


func _toggle_details() -> void:
	if _transition_pending or not bool(result.get("won",result.get("victory",false))): return
	_details_open = not _details_open
	_panel.visible = _details_open
	_details.text = _tr("FECHAR", "CLOSE") if _details_open else _tr("DETALHES", "DETAILS")
	EventAudio.play_ui(self,&"ui_open" if _details_open else &"ui_back")
	_place()


func _place_defeat() -> void:
	if _panel == null: return
	_root_column.offset_left = 20
	_root_column.offset_right = -20
	var safe := Layout.safe_rect(size).grow(-8)
	_panel.size = Vector2(minf(1040, safe.size.x), minf(710, safe.size.y))
	_panel.position = safe.position + (safe.size - _panel.size) * 0.5
	var won:=bool(result.get("won",result.get("victory",false)))
	_banner.custom_minimum_size.y = clampf(size.y * 0.34, 128.0, 250.0) if won else clampf(size.y * 0.15, 62.0, 100.0)
	_banner.pivot_offset = _banner.size * 0.5
	var width := maxf(160.0, _panel.size.x - 40.0)
	var height := _banner.custom_minimum_size.y
	_title.add_theme_font_size_override("font_size", roundi(clampf(size.y * 0.06, 21.0, 40.0)))
	_title.reset_size()
	_title.position = Vector2(16, 0)
	_title.size = Vector2(width - 32, height)
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Fit from the complete word's authored proportions, without Label minimum sizes.
	var mark_width := minf(width * .90, height * 4.60)
	var mark_height := mark_width * 220.0 / 1140.0
	_mark.position = Vector2((width-mark_width)*.5, height*.514-mark_height*.5)
	_mark.size = Vector2(mark_width,mark_height)
	_mark_shadow.position = _mark.position + Vector2(0,maxf(2.0,height*.022))
	_mark_shadow.size = _mark.size
	_word_effect.set_shader_parameter("mark_size", _mark.size)
	_rank.position = Vector2(12, height * .038)
	_rank.size = Vector2(width - 24, height * .17)
	_rank.add_theme_font_size_override("font_size", roundi(clampf(height * .086, 12, 21)))
	_victory_caption.position = Vector2(12, height * .805)
	_victory_caption.size = Vector2(width - 24, height * .16)
	_victory_caption.add_theme_font_size_override("font_size", roundi(clampf(height * .107, 15, 26)))
	_backdrop.set_shader_parameter("aspect_ratio", size.x / maxf(1.0, size.y))
	_banner_effect.set_shader_parameter("aspect_ratio", width / maxf(1.0, height))
	_subtitle.add_theme_font_size_override("font_size",13 if size.y<480 else 17)
	_xp_label.add_theme_font_size_override("font_size",23 if size.y<480 else 30)
	_level.add_theme_font_size_override("font_size",12 if size.y<480 else 15)
	_column.add_theme_constant_override("separation",4 if size.y<480 else 8)
	for label in _column.get_children():
		if label is Label:
			label.add_theme_font_size_override("font_size",roundi(float(label.get_meta("base_font_size",15))*(.8 if size.y<480 else 1.0)))
			label.visible = not (size.y < 480 and bool(label.get_meta("compact_hide", false)))
			if label.has_meta("full_text"): label.text = str(label.get_meta("compact_text" if size.y < 480 else "full_text"))
	_root_column.add_theme_constant_override("separation",5 if size.y<480 else 10)
	_root_column.offset_top=12 if size.y<480 else 20
	_root_column.offset_bottom=-12 if size.y<480 else -20
	for button in _buttons:
		button.custom_minimum_size.y=44 if size.y<480 else 48
		button.add_theme_font_size_override("font_size",11 if size.y<480 else 14)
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
	for child in _column.get_children(): child.queue_free()
	var won := bool(data.get("won", data.get("victory", false)))
	_title.text = "OMEGAX!" if won else _tr("VOCÊ FOI ELIMINADO", "YOU WERE ELIMINATED")
	_rank.visible = won
	_title.visible = not won
	_mark.visible = won
	_mark_shadow.visible = won
	_banner_geometry.victory = won
	_victory_caption.visible = won
	_victory_caption.text = _tr("VITÓRIA", "VICTORY")
	_banner_effect.set_shader_parameter("victory", 1.0 if won else 0.0)
	_banner_effect.set_shader_parameter("intro", 0.0)
	_subtitle.visible = not won
	_subtitle.text = "" if won else str(data.get("killer_nick",data.get("killer",_tr("Resultado final", "Final result"))))
	_backdrop.set_shader_parameter("victory",1.0 if won else 0.0)
	_title.add_theme_color_override("font_color",Color(.84,.53,1) if won else Color(.95,.9,1))
	var mode := str(data.get("mode", "explore"))
	var mode_name: String = {"battle_royale":"BATTLE ROYALE", "zombies":_tr("SOBREVIVÊNCIA", "SURVIVAL"), "pvp":"PVP", "explore":_tr("EXPLORAÇÃO", "EXPLORATION")}.get(mode, mode.to_upper())
	var mode_label := _label(_column, str(mode_name), 18, Color.WHITE)
	mode_label.set_meta("compact_hide", true)
	var seconds := int(data.get("survival_seconds", data.get("duration", data.get("survival_time", 0))))
	var kills := int(data.get("kills", data.get("eliminations", data.get("zombie_kills", 0))))
	var placement_mode := mode in ["battle_royale", "pvp"]
	var placement := int(data.get("placement", 1 if won else 0)) if placement_mode else 0
	# Survival and exploration never fabricate a battle placement.
	if won:
		_rank.text = "#%d • OMEGA X" % maxi(1,placement) if placement_mode else "OMEGA X • " + mode_name
		_subtitle.text = _tr("ÚLTIMO SOBREVIVENTE", "LAST SURVIVOR") if mode == "battle_royale" else (_tr("OBJETIVO CONCLUÍDO", "OBJECTIVE COMPLETE") if mode == "zombies" else _tr("PARTIDA CONCLUÍDA", "MATCH COMPLETE"))
	var stat_text := (_tr("COLOCAÇÃO  #%d   ·   ELIMINAÇÕES  %d", "PLACEMENT  #%d   ·   ELIMINATIONS  %d") % [placement, kills]) if placement > 0 else (_tr("ELIMINAÇÕES  %d", "ELIMINATIONS  %d") % kills)
	var stat_label := _label(_column, stat_text, 18, Color(0.89, 0.87, 0.96))
	stat_label.set_meta("full_text", stat_text)
	stat_label.set_meta("compact_text", mode_name + ("  ·  #%d" % placement if placement > 0 else "") + _tr("  ·  %d ELIMS", "  ·  %d ELIMS") % kills)
	var duration_label := _label(_column, _tr("TEMPO SOBREVIVIDO  %02d:%02d", "SURVIVAL TIME  %02d:%02d") % [int(seconds / 60.0), seconds % 60], 15, Color(0.76, 0.72, 0.85))
	if mode == "zombies":
		var waves := int(data.get("waves_completed", data.get("wave", 0)))
		var max_waves := int(data.get("max_waves", 10))
		var wave_label := _label(_column, _tr("ONDAS CONCLUÍDAS  %d / %d", "WAVES COMPLETED  %d / %d") % [waves, max_waves], 16, Color(0.8, 0.72, 0.99))
		wave_label.set_meta("compact_hide", true)
		duration_label.set_meta("full_text", duration_label.text)
		duration_label.set_meta("compact_text", _tr("TEMPO  %02d:%02d   ·   ONDAS  %d / %d", "TIME  %02d:%02d   ·   WAVES  %d / %d") % [int(seconds / 60.0), seconds % 60, waves, max_waves])
	var receipt: Dictionary = data.get("reward_receipt", data.get("receipt", {}))
	var xp := int(receipt.get("xp", data.get("xp", data.get("xp_awarded", 0))))
	var receipt_rejected := bool(receipt.get("duplicate", false)) or not str(receipt.get("error", "")).is_empty()
	if receipt_rejected: _subtitle.show()
	if bool(receipt.get("duplicate", false)):
		_subtitle.text = _tr("Recompensa já registrada.", "Reward already recorded.")
	elif not str(receipt.get("error", "")).is_empty():
		_subtitle.text = str(receipt.error)
	_xp_label.text=_tr("XP GANHO: +%d", "XP EARNED: +%d") % xp
	var breakdown: Dictionary = data.get("xp_breakdown", data.get("breakdown", data.get("rewards", {})))
	var captions := {"victory_xp": _tr("Vitória", "Victory"), "kill_xp": _tr("Eliminações", "Eliminations"), "placement_xp": _tr("Colocação", "Placement"), "survival_xp": _tr("Sobrevivência", "Survival"), "wave_xp": _tr("Ondas", "Waves"), "final_wave_xp": _tr("Onda final", "Final wave")}
	for key in breakdown:
		if receipt_rejected: break
		if str(key) in ["xp", "total_xp", "already_credited_xp"]: continue
		if typeof(breakdown[key]) in [TYPE_INT, TYPE_FLOAT]:
			var amount := int(breakdown[key])
			if str(key) == "kill_xp": amount = maxi(0, amount - int(breakdown.get("already_credited_xp", 0)))
			if amount > 0:
				_label(_column, "%s  +%d" % [str(captions.get(str(key), str(key).replace("_", " ").capitalize())), amount], 13, Color(0.73, 0.68, 0.82))
	var before := int(receipt.get("before_level", data.get("before_level", data.get("level", 1))))
	var after := int(receipt.get("after_level", data.get("after_level", before)))
	_level.text = _tr("NOVO NÍVEL!  LVL %d → %d", "LEVEL UP!  LVL %d → %d") % [before, after] if after > before else "LVL %d" % after
	_bar.max_value = 500
	var before_xp := int(receipt.get("before_xp", data.get("before_xp", 0)))
	var after_xp := int(receipt.get("after_xp", data.get("after_xp", before_xp + xp)))
	_bar.value = before_xp % 500
	_lobby.text = _tr("VOLTAR AO LOBBY", "RETURN TO LOBBY")
	_replay.text = _tr("JOGAR NOVAMENTE", "PLAY AGAIN")
	_replay.disabled = not bool(data.get("can_replay", true))
	_replay.tooltip_text = _tr("Uma nova partida online depende do anfitrião e dos participantes.", "A new online match requires the host and participants.") if _replay.disabled else ""
	_set_result_layout(won)
	show()
	set_process(won)
	_place()
	if is_instance_valid(_tween): _tween.kill()
	_clock = 0.0
	if is_instance_valid(_intro_tween): _intro_tween.kill()
	_banner.scale = Vector2(0.87, 0.87) if won else Vector2.ONE
	_banner.modulate.a = 0.45 if won else 0.0
	_intro_tween = create_tween().set_parallel(true)
	_intro_tween.tween_property(_banner, "modulate:a", 1.0, 0.13)
	_intro_tween.tween_property(_banner, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_intro_tween.tween_method(_set_intro, 0.0, 1.0, 0.32)
	_music_director = Music.get_service(self)
	if won: _music_director.play_music("remix", get_instance_id(), false, 1.0, true)
	else: _music_director.release(get_instance_id())
	_tween = create_tween().set_parallel(true)
	if after > before:
		_tween.tween_property(_bar, "value", 500.0, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_tween.chain().tween_callback(func(): _bar.value = 0)
		_tween.chain().tween_property(_bar, "value", float(after_xp % 500), 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		_tween.tween_property(_bar, "value", float(after_xp % 500), 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var sound_key := "result:" + (id if not id.is_empty() else str(hash(data)))
	EventAudio.play_ui(self, &"victory" if won else &"defeat", sound_key)
	if not receipt_rejected and xp > 0:
		EventAudio.play_ui(self, &"level_up" if after > before else &"xp_gain", sound_key + ":xp")
	queue_redraw()

func _set_intro(value: float) -> void:
	_banner_effect.set_shader_parameter("intro", value)
	_word_effect.set_shader_parameter("intro", value)
	_banner_geometry.intro = value
	_banner_geometry.queue_redraw()

func _draw() -> void:
	# Victory energy is clipped to its top ribbon; the world stays unobscured.
	pass

func _process(delta: float) -> void:
	if not visible:
		set_process(false)
		return
	_clock += delta
	_redraw_clock += delta
	if _redraw_clock >= 1.0 / 30.0:
		_redraw_clock = 0.0
		_banner_geometry.clock = _clock
		_banner_geometry.queue_redraw()
		queue_redraw()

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
