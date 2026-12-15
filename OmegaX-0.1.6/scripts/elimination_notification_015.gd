extends Control
## Original vector artwork and bounded presentation only; no combat/XP mutation.
signal presented(data: Dictionary)
const Glyph = preload("res://scripts/skull_glyph_015.gd")
const Settings = preload("res://scripts/user_settings.gd")
const EventAudio = preload("res://scripts/event_audio_014.gd")
const NORMAL = preload("res://audio/sfx/ui/sfx_elimination_confirm_01.wav")
const HEADSHOT = preload("res://audio/sfx/ui/sfx_elimination_headshot_01.wav")
const DURATION := 1.85
var last_event: Dictionary = {}
var presentations := 0
var _elapsed := DURATION
var _voice: AudioStreamPlayer
var _title: Label
var _victim: Label
var _accent := Color("B56CFF")

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 170
	_title = Label.new()
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_theme_constant_override("outline_size", 4)
	_title.add_theme_color_override("font_outline_color", Color(.025,.01,.055,.85))
	add_child(_title)
	_victim = Label.new()
	_victim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_victim.add_theme_constant_override("outline_size", 4)
	_victim.add_theme_color_override("font_outline_color", Color(.025,.01,.055,.85))
	add_child(_victim)
	resized.connect(_layout)
	_layout()
	hide()
	set_process(false)

func present(data: Dictionary) -> void:
	last_event = data.duplicate(true)
	presentations += 1
	_elapsed = 0.0
	var count := maxi(1,int(data.get("sequence",1)))
	var headshot := bool(data.get("headshot",false))
	_accent = Color("F373B5") if headshot else Color("B56CFF")
	var title := Settings.tr_text("ELIMINAÇÃO", "ELIMINATION")
	if bool(data.get("first",false)): title = Settings.tr_text("PRIMEIRO ABATE", "FIRST ELIMINATION")
	if count == 2: title = Settings.tr_text("ELIMINAÇÃO DUPLA", "DOUBLE ELIMINATION")
	elif count == 3: title = Settings.tr_text("ELIMINAÇÃO TRIPLA", "TRIPLE ELIMINATION")
	elif count >= 4: title = Settings.tr_text("SEQUÊNCIA ×%d", "ELIMINATION STREAK ×%d") % count
	if headshot: title += Settings.tr_text(" · NA CABEÇA", " · HEADSHOT")
	_title.text = title
	_title.add_theme_color_override("font_color", _accent.lightened(.18))
	_victim.text = Settings.tr_text("Você eliminou ", "You eliminated ") + str(data.get("victim_nick", "")).replace("\n", " ").replace("\r", " ").left(24)
	if bool(data.get("spectating",false)):
		_victim.text = str(data.get("killer_nick", "")).left(20) + Settings.tr_text(" eliminou ", " eliminated ") + str(data.get("victim_nick", "")).left(24)
	# Playback belongs to a root service, so removing the victim or replacing
	# a toast cannot cut the confirmation. Only authority-approved IDs enter.
	var identity := str(data.get("elimination_id",data.get("event_id","")))
	if not identity.is_empty(): identity = str(data.get("match_id","")) + ":" + identity
	_voice = EventAudio.play_elimination(self,headshot,count,identity)
	_layout()
	show()
	set_process(true)
	presented.emit(last_event)

func _layout() -> void:
	if _title == null: return
	var factor := clampf(size.y/720.0,.65,1.18)
	var center := Vector2(size.x*.5,size.y*.5 + 82.0*factor)
	var width := minf(410.0*factor,size.x*.68)
	_title.position = Vector2(center.x-width*.5+33*factor,center.y-21*factor)
	_title.size = Vector2(width-30*factor,24*factor)
	_title.add_theme_font_size_override("font_size",roundi(16*factor))
	_victim.position = _title.position + Vector2(0,24*factor)
	_victim.size = Vector2(width+36*factor,25*factor)
	_victim.add_theme_font_size_override("font_size",roundi(17*factor))

func _process(delta: float) -> void:
	_elapsed += maxf(0,delta)
	if _elapsed >= DURATION:
		hide()
		set_process(false)
		return
	var alpha := minf(1,_elapsed/.10)*clampf((DURATION-_elapsed)/.38,0,1)
	_title.modulate.a = alpha
	_victim.modulate.a = alpha
	queue_redraw()

func _draw() -> void:
	if not visible: return
	var factor := clampf(size.y/720.0,.65,1.18)
	var base := Vector2(size.x*.5- minf(410*factor,size.x*.68)*.5+3*factor,size.y*.5+82*factor)
	var settle := 1.0+ .24*pow(1.0-clampf(_elapsed/.20,0,1),2)
	var alpha := minf(1,_elapsed/.10)*clampf((DURATION-_elapsed)/.38,0,1)
	draw_set_transform(base,0,Vector2.ONE*factor*settle)
	var glow := Color(_accent,alpha)
	if _elapsed < .46:
		var wave := clampf(_elapsed/.46,0,1)
		draw_arc(Vector2.ZERO,20+30*wave,0,TAU,64,Color(_accent,(1-wave)*.4*alpha),2,true)
		for index in 10:
			var phase := index*TAU/10.0+.12
			var at := Vector2(cos(phase),sin(phase))*(22+wave*38)
			draw_line(at,at+at.normalized()*3,Color(_accent,(1-wave)*alpha),1.4,true)
	Glyph.draw_glyph(self,base,factor*settle,glow)
	draw_set_transform(Vector2.ZERO)
