extends Control
## Informação observacional; nunca controla o personagem acompanhado.
signal lobby_requested
signal replay_requested
const EventAudio = preload("res://scripts/event_audio_014.gd")
const Layout = preload("res://scripts/hud_layout.gd")
const Glyph = preload("res://scripts/skull_glyph_015.gd")
const Items=preload("res://scripts/item_catalog_011.gd")
const Settings = preload("res://scripts/user_settings.gd")
var state: Dictionary = {}
var _title: Label
var _detail: Label
var _skull_rect := Rect2()
var _skull_scale := 0.42
var _actions: HBoxContainer
var _lobby: Button
var _replay: Button
var _touch := -99
var _pressed: Button
var _transition_pending := false
func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 160
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size",22)
	_title.add_theme_color_override("font_outline_color",Color(0.025,0.01,0.05))
	_title.add_theme_constant_override("outline_size",7)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_title)
	_detail = Label.new()
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_detail.add_theme_font_size_override("font_size",15)
	_detail.add_theme_constant_override("outline_size",5)
	# This is a single compact counter, not a wrapping paragraph. Wrapping
	# briefly at the previous viewport width can retain a tall minimum size
	# and move the counter's optical centre after a resolution change.
	_detail.autowrap_mode=TextServer.AUTOWRAP_OFF
	_detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_detail)
	_actions = HBoxContainer.new()
	_actions.add_theme_constant_override("separation",12)
	add_child(_actions)
	_lobby = _button("VOLTAR AO LOBBY",func():_queue_transition("lobby"))
	_replay = _button("JOGAR NOVAMENTE",func():_queue_transition("replay"))
	resized.connect(_place)
	_place()
	hide()
func _button(caption:String,callback:Callable)->Button:
	var button:=Button.new()
	button.text=caption
	button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y=52
	button.add_theme_font_size_override("font_size",14)
	var style:=StyleBoxFlat.new()
	style.bg_color=Color(0.09,0.035,0.16,.88)
	style.border_color=Color(.65,.36,.95,.9)
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	button.add_theme_stylebox_override("normal",style)
	var pressed:=style.duplicate() as StyleBoxFlat
	pressed.bg_color=Color(.3,.1,.5,.95)
	button.add_theme_stylebox_override("pressed",pressed)
	button.mouse_entered.connect(func(): EventAudio.play_ui(self, &"ui_hover"))
	button.pressed.connect(callback)
	_actions.add_child(button)
	return button
func _place()->void:
	if _title==null:return
	var safe:=Layout.safe_rect(size).grow(-14)
	var width:=minf(650,safe.size.x)
	var factor := clampf(size.y / 720.0, .5, 1.2)
	_title.position=Vector2(safe.get_center().x-width*.5,safe.position.y+51)
	_title.size=Vector2(width,34)
	_title.add_theme_font_size_override("font_size",roundi(clampf(size.y*.034,16,23)))
	_detail.add_theme_font_size_override("font_size",roundi(clampf(size.y*.022,11,15)))
	for button in [_lobby,_replay]:button.add_theme_font_size_override("font_size",roundi(clampf(size.y*.021,11,14)))
	_detail.position=_title.position+Vector2(0,35)
	_detail.size=Vector2(width,35)
	# Lay out the mark and the text as one centred group. The old fixed y+13
	# and fixed scale drifted above the text at smaller viewport/font sizes.
	_skull_rect = Rect2()
	if str(state.get("phase", "")) != "death":
		var font := _detail.get_theme_font("font")
		var font_size := _detail.get_theme_font_size("font_size")
		var text_width := ceilf(font.get_string_size(_detail.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
		_skull_scale = float(font_size) / 35.0
		var mark_size := Vector2(54.0, 40.0) * _skull_scale
		var gap := maxf(5.0, roundf(font_size * 0.45))
		var group_left := safe.get_center().x - (mark_size.x + gap + text_width) * 0.5
		_skull_rect = Rect2(Vector2(group_left, _detail.position.y + (_detail.size.y - mark_size.y) * 0.5), mark_size)
		_detail.position.x = _skull_rect.end.x + gap
		_detail.size.x = text_width
	var actions_width := minf(440.0*factor,safe.size.x)
	var actions_height := clampf(44.0*factor,32,48)
	_actions.add_theme_constant_override("separation",maxi(6,roundi(12*factor)))
	for button in [_lobby,_replay]: button.custom_minimum_size.y = actions_height
	_actions.position=Vector2(safe.get_center().x-actions_width*.5,safe.end.y-140*factor)
	_actions.size=Vector2(actions_width,actions_height)
	queue_redraw()
func set_state(data:Dictionary)->void:
	var opening := not visible and bool(data.get("active",false))
	state=data.duplicate(true)
	visible=bool(state.get("active",false))
	if opening:
		_transition_pending = false
		_touch = -99
		_pressed = null
		set_process_input(true)
		_lobby.disabled = false
	if not visible:return
	var nick:=str(state.get("nick",state.get("spectating_nick",""))).left(24)
	var dying:=str(state.get("phase",""))=="death"
	_title.text=Settings.tr_text("ELIMINADO POR: ","ELIMINATED BY: ")+str(state.get("killer_nick",state.get("killer",nick))) if dying else Settings.tr_text("ESPECTANDO: ","WATCHING: ")+nick
	if nick.is_empty() and not dying:_title.text=Settings.tr_text("PROCURANDO SOBREVIVENTE…","FINDING SURVIVOR…")
	_detail.text=Settings.tr_text("%d ELIMINAÇÕES", "%d ELIMINATIONS") % int(state.get("kills",0))
	if dying:_detail.text=Settings.tr_text("COLOCAÇÃO #%d  ·  XP +%d","PLACEMENT #%d  ·  XP +%d") % [int(state.get("placement",0)),int(state.get("xp",0))]
	_lobby.text=Settings.tr_text("VOLTAR AO LOBBY","RETURN TO LOBBY")
	_replay.text=Settings.tr_text("JOGAR NOVAMENTE","PLAY AGAIN")
	_replay.disabled=not bool(state.get("can_replay",false))
	_place()
	queue_redraw()

func _draw() -> void:
	if not visible or _detail == null or str(state.get("phase","")) == "death": return
	# Glyph artwork has a -1.5 px optical centre in its own coordinates.
	# All drawing stays at rotation0; no parent/notification impact transform.
	Glyph.draw_glyph(self,_skull_rect.get_center()+Vector2(0,1.5*_skull_scale),_skull_scale,Color("BF82FF"))

func _input(event:InputEvent)->void:
	if not visible:return
	if event is InputEventScreenTouch:
		if event.pressed and _touch<0:
			for button in [_lobby,_replay]:
				if not button.disabled and button.get_global_rect().has_point(event.position):
					_touch=event.index;_pressed=button;get_viewport().set_input_as_handled();break
		elif not event.pressed and event.index==_touch:
			var button:=_pressed
			_touch=-99;_pressed=null
			# A ação pode retirar a cena da árvore; nunca consultar viewport após emiti-la.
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
