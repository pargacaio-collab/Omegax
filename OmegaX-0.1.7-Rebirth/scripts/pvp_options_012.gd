class_name PvpOptions012
extends VBoxContainer
## Host controls mirror authoritative PVP options; no match state is changed locally.
signal validation_changed(valid:bool)
signal controls_changed
const Rules=preload("res://network/pvp_rules_012.gd")
const Settings=preload("res://scripts/user_settings.gd")
const TouchChoice=preload("res://scripts/pvp_touch_choice_013.gd")
var _session:Node
var _capacity:PvpTouchChoice013
var _mode:PvpTouchChoice013
var _teams:PvpTouchChoice013
var _members:VBoxContainer
var _notice:Label
var _options:Dictionary={}
var _valid:=false
var _signature:=""
var _updating:=false

func _ready()->void:
	name="PvpHostSettings012"
	add_theme_constant_override("separation",7)
	var title:=Label.new()
	title.text=Settings.tr_text("CONFIGURAÇÃO PVP","PVP SETTINGS")
	title.add_theme_font_size_override("font_size",16)
	add_child(title)
	_capacity=_choice(Settings.tr_text("Capacidade","Capacity"))
	for count in range(2,33):_capacity.add_item(str(count),count)
	_capacity.item_selected.connect(func(_index:int):_submit())
	_mode=_choice(Settings.tr_text("Equipes","Teams"))
	for label in [Settings.tr_text("Todos contra todos","Free for all"),Settings.tr_text("Equipes automáticas","Automatic teams"),Settings.tr_text("Equipes manuais","Manual teams")]:_mode.add_item(label)
	_mode.item_selected.connect(func(_index:int):_submit())
	_teams=_choice(Settings.tr_text("Número de equipes","Team count"))
	for count in range(2,17):_teams.add_item(str(count),count)
	_teams.item_selected.connect(func(_index:int):_submit())
	_members=VBoxContainer.new()
	_members.add_theme_constant_override("separation",5)
	add_child(_members)
	_notice=Label.new()
	_notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_notice.add_theme_font_size_override("font_size",12)
	_notice.custom_minimum_size.x=200
	add_child(_notice)
	refresh()

func _choice(caption:String)->PvpTouchChoice013:
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",8)
	add_child(row)
	var label:=Label.new()
	label.text=caption
	label.add_theme_font_size_override("font_size",13)
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var choice:=TouchChoice.new()
	choice.custom_minimum_size=Vector2(245,44)
	choice.add_theme_font_size_override("font_size",13)
	choice.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	choice.fit_to_longest_item=false
	row.add_child(choice)
	return choice

func configure(session:Node)->void:
	_session=session
	if is_instance_valid(session):
		for signal_name in ["pvp_options_changed","social_updated","room_updated","room_joined","room_left"]:
			if session.has_signal(signal_name):
				var callback:=func(_a:Variant=null,_b:Variant=null):refresh()
				session.connect(signal_name,callback)
	if is_node_ready():refresh()

func set_mode(mode:String)->void:
	visible=mode=="pvp"
	if visible and is_node_ready():refresh()

func _host_can_edit()->bool:
	if not is_instance_valid(_session):return false
	if bool(_session.get("match_running")):return false
	return not _session.is_in_room() or int(_session.get("peer_id"))==int(_session.get("room_owner"))

func refresh()->void:
	if not is_node_ready() or _capacity==null:return
	_options=_session.get_pvp_options() if is_instance_valid(_session) and _session.has_method("get_pvp_options") else Rules.clean_options({})
	_updating=true
	_capacity.select(clampi(int(_options.get("max_players",32))-2,0,30))
	_mode.select(maxi(0,["ffa","auto","manual"].find(str(_options.get("team_mode","ffa")))))
	_teams.select(clampi(int(_options.get("team_count",2))-2,0,14))
	var can_edit:=_host_can_edit()
	for choice in [_capacity,_mode,_teams]:choice.disabled=not can_edit
	_teams.get_parent().visible=_mode.selected!=0
	var profiles:Array=_session.get_player_profiles() if is_instance_valid(_session) and _session.has_method("get_player_profiles") else []
	var peers:Array=[]
	for profile in profiles:peers.append(int(profile.get("id",0)))
	var signature:=str([_options,profiles,can_edit])
	if signature!=_signature:
		_signature=signature
		for child in _members.get_children():_members.remove_child(child);child.queue_free()
		if _mode.selected==2:
			for profile in profiles:
				var peer:=int(profile.get("id",0))
				var choice:=_member_choice(str(profile.get("nick","Player")).left(24),peer,can_edit)
				var assignments:Dictionary=_options.get("assignments",{})
				choice.select(clampi(int(assignments.get(peer,assignments.get(str(peer),0))),0,int(_options.get("team_count",2))))
		controls_changed.emit()
	var resolved:=Rules.resolve(_options,peers)
	_valid=bool(resolved.get("ok",false))
	_notice.text=str(resolved.get("error","")) if not _valid else Settings.tr_text("Sala pronta para o anfitrião iniciar.","Room ready for the host to start.")
	if profiles.is_empty():_notice.text=Settings.tr_text("Escolha as opções antes de criar a sala. PVP exige ao menos dois jogadores humanos.","Choose options before creating the room. PVP requires at least two human players.")
	elif not can_edit:_notice.text=Settings.tr_text("O anfitrião configura a sala. ","The host configures this room. ")+_notice.text
	_notice.modulate=Color(.92,.76,1) if _valid or profiles.is_empty() else Color(1,.69,.64)
	_updating=false
	validation_changed.emit(_valid)

func _member_choice(nick:String,peer:int,editable:bool)->PvpTouchChoice013:
	var row:=HBoxContainer.new()
	_members.add_child(row)
	var label:=Label.new()
	label.text=nick
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	label.clip_text=true
	row.add_child(label)
	var choice:=TouchChoice.new()
	choice.custom_minimum_size=Vector2(200,44)
	choice.add_item(Settings.tr_text("Escolher equipe…","Choose team…"),0)
	for team in range(1,int(_options.get("team_count",2))+1):choice.add_item(Settings.tr_text("Equipe %d","Team %d")%team,team)
	choice.disabled=not editable
	choice.item_selected.connect(func(index:int):
		if index<1:return
		if not _session.assign_pvp_team(peer,choice.get_item_id(index)):
			_notice.text=Settings.tr_text("Não foi possível atribuir a equipe. Atualize a sala.","Could not assign this team. Refresh the room.")
			refresh())
	row.add_child(choice)
	return choice

func _submit()->void:
	if _updating or not _host_can_edit():return
	var proposed:=_options.duplicate(true)
	proposed.max_players=_capacity.get_selected_id()
	proposed.team_mode=["ffa","auto","manual"][_mode.selected]
	proposed.team_count=_teams.get_selected_id()
	# Team count changes invalidate assignments outside the new range.
	var assignments:Dictionary=proposed.get("assignments",{})
	for key in assignments.keys():
		if int(assignments[key])>int(proposed.team_count):assignments.erase(key)
	proposed.assignments=assignments
	_session.set_pvp_options(proposed)

func is_valid_start()->bool:return _valid

func get_controls()->Array[Control]:
	var controls:Array[Control]=[]
	for choice in find_children("*","HBoxContainer",true,false):
		if choice is PvpTouchChoice013: controls.append_array(choice.get_controls())
	return controls
