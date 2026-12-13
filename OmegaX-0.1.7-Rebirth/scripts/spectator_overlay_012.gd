extends Control
## Informação observacional; nunca controla o personagem acompanhado.
## 0.1.8: cabeçalho em cartão de vidro (legenda, apelido, caveira + eliminações)
## e ações no rodapé com o mesmo estilo dos botões do HUD. O cabeçalho termina
## antes da linha da tempestade, que o MatchUI desce para y+151 neste modo.
signal lobby_requested
signal replay_requested
const EventAudio = preload("res://scripts/event_audio_014.gd")
const Layout = preload("res://scripts/hud_layout.gd")
const Glyph = preload("res://scripts/skull_glyph_015.gd")
const Items = preload("res://scripts/item_catalog_011.gd")
const Settings = preload("res://scripts/user_settings.gd")
const Style = preload("res://scripts/hud_style_017.gd")
const HEADER_TOP := 46.0
const HEADER_LIMIT := 146.0
var state: Dictionary = {}
var _caption: Label
var _title: Label
var _detail: Label
var _card := Rect2()
var _skull_rect := Rect2()
var _skull_scale := 0.42
var _actions: HBoxContainer
var _lobby: Button
var _replay: Button
var _touch := -99
var _pressed: Button
var _transition_pending := false
var _accent := Style.ACTIVE
var _dying := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 160
	_caption = _label(11, Style.ACTIVE)
	_title = _label(22, Style.TEXT)
	_title.clip_text = true
	_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, .5))
	_title.add_theme_constant_override("shadow_offset_y", 2)
	_detail = _label(15, Style.TEXT_DIM)
	# Contador compacto: sem quebra de linha, para o centro óptico não variar
	# depois de mudar a resolução.
	_detail.autowrap_mode = TextServer.AUTOWRAP_OFF
	_actions = HBoxContainer.new()
	_actions.add_theme_constant_override("separation", 12)
	add_child(_actions)
	_lobby = _button("VOLTAR AO LOBBY", func(): _queue_transition("lobby"))
	_replay = _button("JOGAR NOVAMENTE", func(): _queue_transition("replay"))
	resized.connect(_place)
	_place()
	hide()


func _label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


func _button(caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 48
	button.clip_text = true
	button.add_theme_font_size_override("font_size", 14)
	button.mouse_entered.connect(func(): EventAudio.play_ui(self, &"ui_hover"))
	button.pressed.connect(callback)
	_actions.add_child(button)
	return button


func _place() -> void:
	if _title == null: return
	var safe := Layout.safe_rect(size).grow(-14)
	var factor := clampf(size.y / 720.0, .5, 1.2)
	var caption_size := roundi(clampf(size.y * .016, 9, 12))
	var title_size := roundi(clampf(size.y * .031, 14, 24))
	var detail_size := roundi(clampf(size.y * .021, 11, 15))
	_caption.add_theme_font_size_override("font_size", caption_size)
	_title.add_theme_font_size_override("font_size", title_size)
	_detail.add_theme_font_size_override("font_size", detail_size)
	for button in [_lobby, _replay]: button.add_theme_font_size_override("font_size", roundi(clampf(size.y * .021, 10, 14)))
	# --- cabeçalho: largura pelo maior texto, dentro de limites
	var title_font := _title.get_theme_font("font")
	var detail_font := _detail.get_theme_font("font")
	var title_w := title_font.get_string_size(_title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x
	var detail_w := ceilf(detail_font.get_string_size(_detail.text, HORIZONTAL_ALIGNMENT_LEFT, -1, detail_size).x)
	var pad := roundf(clampf(16 * factor, 8, 18))
	var card_w := clampf(maxf(title_w, detail_w + 40 * factor) + pad * 2, 220 * factor, minf(safe.size.x, 520))
	var top := safe.position.y + HEADER_TOP * clampf(factor, .7, 1.0)
	var caption_h := caption_size * 1.5
	var title_h := title_size * 1.35
	var detail_h := detail_size * 1.7
	var card_h := minf(caption_h + title_h + detail_h + pad, safe.position.y + HEADER_LIMIT - top)
	_card = Rect2(Vector2(safe.get_center().x - card_w * .5, top), Vector2(card_w, card_h))
	var y := top + pad * .45
	_caption.position = Vector2(_card.position.x, y); _caption.size = Vector2(card_w, caption_h)
	y += caption_h - 2
	_title.position = Vector2(_card.position.x + pad, y); _title.size = Vector2(card_w - pad * 2, title_h)
	y += title_h - 2
	_detail.position = Vector2(_card.position.x, y); _detail.size = Vector2(card_w, detail_h)
	# Caveira e texto como um grupo centralizado (sem deriva em telas pequenas).
	_skull_rect = Rect2()
	if not _dying:
		_skull_scale = float(detail_size) / 35.0
		var mark_size := Vector2(54.0, 40.0) * _skull_scale
		var gap := maxf(5.0, roundf(detail_size * 0.45))
		var group_left := safe.get_center().x - (mark_size.x + gap + detail_w) * 0.5
		_skull_rect = Rect2(Vector2(group_left, _detail.position.y + (_detail.size.y - mark_size.y) * 0.5), mark_size)
		_detail.position.x = _skull_rect.end.x + gap
		_detail.size.x = detail_w
	# --- rodapé: entre os controles, acima das vitais e dos seis espaços
	var actions_width := minf(maxf(440.0 * factor, 330.0), safe.size.x)
	var actions_height := clampf(44.0 * factor, 32, 48)
	_actions.add_theme_constant_override("separation", maxi(6, roundi(12 * factor)))
	for button in [_lobby, _replay]: button.custom_minimum_size.y = actions_height
	_actions.position = Vector2(safe.get_center().x - actions_width * .5, safe.end.y - 140 * factor)
	_actions.size = Vector2(actions_width, actions_height)
	queue_redraw()


func set_state(data: Dictionary) -> void:
	var opening := not visible and bool(data.get("active", false))
	state = data.duplicate(true)
	visible = bool(state.get("active", false))
	if opening:
		_transition_pending = false
		_touch = -99
		_pressed = null
		set_process_input(true)
		_lobby.disabled = false
	if not visible: return
	var nick := str(state.get("nick", state.get("spectating_nick", ""))).left(24)
	_dying = str(state.get("phase", "")) == "death"
	_accent = Style.DANGER if _dying else Style.ACTIVE
	_caption.add_theme_color_override("font_color", _accent)
	if _dying:
		_caption.text = Settings.tr_text("ELIMINADO POR", "ELIMINATED BY")
		_title.text = str(state.get("killer_nick", state.get("killer", nick))).left(24)
		_detail.text = Settings.tr_text("COLOCAÇÃO #%d  ·  +%d XP", "PLACEMENT #%d  ·  +%d XP") % [int(state.get("placement", 0)), int(state.get("xp", 0))]
	else:
		_caption.text = Settings.tr_text("ASSISTINDO", "WATCHING")
		_title.text = nick if not nick.is_empty() else Settings.tr_text("PROCURANDO SOBREVIVENTE…", "FINDING SURVIVOR…")
		_detail.text = Settings.tr_text("%d ELIMS", "%d ELIMS") % int(state.get("kills", 0))
	_lobby.text = Settings.tr_text("VOLTAR AO LOBBY", "RETURN TO LOBBY")
	_replay.text = Settings.tr_text("JOGAR NOVAMENTE", "PLAY AGAIN")
	_replay.disabled = not bool(state.get("can_replay", false))
	Style.style_button(_lobby, _accent, false)
	Style.style_button(_replay, Style.ACCENT, true)
	_place()
	queue_redraw()


func _draw() -> void:
	if not visible or _detail == null: return
	Style.panel(self, _card, Style.GLASS_STRONG, 16, Style.EDGE, 1)
	# Acento: traço curto no topo do cartão.
	var lw := _card.size.x * .22
	draw_rect(Rect2(Vector2(_card.get_center().x - lw * .5, _card.position.y - 1), Vector2(lw, 3)), Color(_accent, .95))
	if _dying: return
	# A arte da caveira tem centro óptico a -1,5 px no próprio sistema.
	# Sem rotação: nenhuma transformação herdada do impacto.
	Glyph.draw_glyph(self, _skull_rect.get_center() + Vector2(0, 1.5 * _skull_scale), _skull_scale, Color("BF82FF"))


func _input(event: InputEvent) -> void:
	if not visible: return
	if event is InputEventScreenTouch:
		if event.pressed and _touch < 0:
			for button in [_lobby, _replay]:
				if not button.disabled and button.get_global_rect().has_point(event.position):
					_touch = event.index; _pressed = button; get_viewport().set_input_as_handled(); break
		elif not event.pressed and event.index == _touch:
			var button := _pressed
			_touch = -99; _pressed = null
			# A ação pode retirar a cena da árvore; nunca consultar o viewport depois de emiti-la.
			get_viewport().set_input_as_handled()
			if not event.canceled and is_instance_valid(button) and button.get_global_rect().has_point(event.position): button.pressed.emit()


func _queue_transition(action: String) -> void:
	if _transition_pending or (action == "replay" and _replay.disabled): return
	EventAudio.play_ui(self, &"ui_back" if action == "lobby" else &"ui_confirm")
	_transition_pending = true
	_lobby.disabled = true
	_replay.disabled = true
	set_process_input(false)
	_emit_transition.call_deferred(action)


func _emit_transition(action: String) -> void:
	if not is_inside_tree(): return
	# Emissão é a última operação: o receptor pode trocar/liberar esta cena.
	if action == "lobby": lobby_requested.emit()
	else: replay_requested.emit()
