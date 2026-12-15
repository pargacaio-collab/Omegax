extends SceneTree
const PvpPanel=preload("res://scripts/pvp_options_012.gd")
const Results=preload("res://scripts/match_results_012.gd")
const Spectator=preload("res://scripts/spectator_overlay_012.gd")
const Storm=preload("res://scripts/storm_presentation_012.gd")
const Minimap=preload("res://scripts/minimap_009.gd")
const Layout=preload("res://scripts/hud_layout.gd")
const Rules=preload("res://network/pvp_rules_012.gd")
class MockSession extends Node:
	signal pvp_options_changed(options:Dictionary)
	signal social_updated(data:Dictionary)
	var room:=true
	var peer_id:=7
	var room_owner:=7
	var match_running:=false
	var options:Dictionary={"max_players":8,"team_mode":"manual","team_count":2,"assignments":{}}
	var profiles:Array=[{"id":7,"nick":"Host"},{"id":19,"nick":"Guest"}]
	func is_in_room()->bool:return room
	func get_pvp_options()->Dictionary:return options.duplicate(true)
	func get_player_profiles()->Array:return profiles.duplicate(true)
	func set_pvp_options(data:Dictionary)->void:
		options=Rules.clean_options(data)
		pvp_options_changed.emit(get_pvp_options())
	func assign_pvp_team(peer:int,team:int)->bool:
		if peer_id!=room_owner or team<1 or team>int(options.team_count):return false
		options.assignments[peer]=team
		pvp_options_changed.emit(get_pvp_options())
		return true
class World extends Node3D:
	var player:Node3D
var checks:=0
var failures:=0
var capture:=false
func _initialize()->void:call_deferred("run")
func check(value:bool,message:String)->void:
	checks+=1
	if not value:failures+=1;push_error(message)
func frames(count:int=3)->void:
	for _frame in count:
		await process_frame
		if capture:await RenderingServer.frame_post_draw
func save_image(name:String)->void:
	if not capture:return
	var directory:="res://docs/validacao-patch-012/ui"
	DirAccess.make_dir_recursive_absolute(directory)
	check(root.get_texture().get_image().save_png(directory+"/"+name+".png")==OK,"GL capture "+name)
func run()->void:
	capture="--capture" in OS.get_cmdline_user_args()
	root.size=Vector2i(1280,720);root.content_scale_size=root.size
	var background:=ColorRect.new();background.color=Color(.09,.16,.22);background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);root.add_child(background)
	var mock:=MockSession.new();root.add_child(mock)
	var panel:=PvpPanel.new();root.add_child(panel);panel.configure(mock);panel.position=Vector2(340,80);panel.size=Vector2(600,430)
	await frames()
	check(panel._capacity.item_count==31,"PVP capacity supports every integer 2..32")
	check(panel._teams.item_count==15,"PVP supports team counts 2..16")
	check(panel._members.get_child_count()==2,"Manual dropdown for each real participant")
	check(not panel.is_valid_start(),"Unassigned participants block Start")
	mock.assign_pvp_team(7,1);mock.assign_pvp_team(19,2);await frames()
	check(panel.is_valid_start(),"Valid opposing manual teams permit Start")
	var dropdown:Control=panel._members.get_child(1).get_child(1)
	dropdown.select(1);dropdown.item_selected.emit(1);await frames()
	check(int(mock.options.assignments[19])==1 and not panel.is_valid_start(),"Dropdown updates real peer ID and rejects empty opposing team")
	mock.assign_pvp_team(19,2);await frames()
	mock.peer_id=19;panel.refresh();await frames()
	check(panel._capacity.disabled and panel._mode.disabled and panel._teams.disabled,"Guests cannot edit host settings")
	for row in panel._members.get_children():check(row.get_child(1).disabled,"Guest cannot assign participant")
	mock.peer_id=7;panel.refresh();await frames()
	save_image("pvp-manual-host-1280")
	panel.hide()
	var results:=Results.new();root.add_child(results)
	var spectator:=Spectator.new();root.add_child(spectator)
	var xp_before:int=load("res://scripts/profile_009.gd").get_xp()
	for dimensions in [Vector2i(1280,720),Vector2i(960,540),Vector2i(640,360),Vector2i(960,720)]:
		root.size=dimensions;root.content_scale_size=dimensions
		Layout.safe_area_override=Rect2(18,0,604,352) if dimensions.x==640 else Rect2()
		for won in [true,false]:
			results.present({"match_id":str(dimensions)+str(won),"mode":"battle_royale","won":won,"killer_nick":"RealKiller","placement":1 if won else 12,"kills":4,"xp":3400,"survival_seconds":330,"reward_receipt":{"before_level":1,"after_level":7,"before_xp":0,"after_xp":3400}})
			await frames(6)
			if capture:await create_timer(.55,true).timeout
			var safe:=Layout.safe_rect(Vector2(dimensions))
			check(safe.encloses(results._panel.get_global_rect()),"Result panel inside safe area "+str(dimensions))
			check(safe.encloses(results._lobby.get_global_rect()) and safe.encloses(results._replay.get_global_rect()),"Result touch actions fit "+str(dimensions))
			check(safe.encloses(results._xp_label.get_global_rect()),"XP summary remains visible "+str(dimensions))
			check(not results._lobby.get_global_rect().intersects(results._replay.get_global_rect()),"Result actions never overlap "+str(dimensions))
			if dimensions.x in [1280,640]:save_image(("victory-" if won else "defeat-")+str(dimensions.x))
		results.hide()
		spectator.set_state({"active":true,"phase":"death","killer":19,"killer_nick":"RealKiller","placement":12,"xp":90,"can_replay":false})
		await frames()
		check(spectator._title.text.contains("RealKiller"),"Death shows killer nickname")
		check(spectator._replay.disabled,"Spectator replay requires authority")
		spectator.set_state({"active":true,"phase":"spectating","nick":"Survivor","peer_id":19,"health":67,"shield":35,"kills":3,"weapon_id":"rifle","alive":12,"can_replay":true})
		await frames()
		check(Layout.safe_rect(Vector2(dimensions)).encloses(spectator._actions.get_global_rect()),"Spectator footer fits safe area "+str(dimensions))
		# Contrato 0.1.5 p2 (hud_spectator_p2_015): o cabeçalho mostra só apelido e eliminações;
		# vida/escudo do observado aparecem nas barras reais do HUD, não no cabeçalho.
		check(spectator._detail.text.contains("3") and not spectator._detail.text.contains("67") and spectator._title.text.contains("Survivor"),"Spectator exposes authoritative target state")
		if dimensions.x in [1280,640]:save_image("spectator-"+str(dimensions.x))
		spectator.hide()
	check(load("res://scripts/profile_009.gd").get_xp()==xp_before,"Presentation never mutates XP")
	Layout.safe_area_override=Rect2()
	results.queue_free();spectator.queue_free();panel.queue_free();mock.queue_free();background.queue_free();await frames()
	root.size=Vector2i(1280,720);root.content_scale_size=root.size
	var world:=World.new();world.player=Node3D.new();world.add_child(world.player);root.add_child(world)
	var storm:=Storm.new();world.add_child(storm);storm.configure(world)
	root.get_node("Session").set_game_mode("battle_royale")
	var state:={"state":"SHRINKING","center":[10,20],"current_radius":140,"next_center":[0,0],"next_radius":70,"remaining":30,"damage_per_second":2,"active":true}
	storm.apply_snapshot(state)
	check(storm.visible and storm._wall.scale.x==140 and storm._wall.position.x==10 and storm._wall.position.z==20,"Storm wall follows authority center/radius")
	check(storm._wall.mesh.radial_segments==96 and not storm._wall.mesh.cap_top and not storm._wall.mesh.cap_bottom,"Storm uses bounded open mesh")
	check(storm._audio.stream.loop_mode==AudioStreamWAV.LOOP_FORWARD,"Original storm ambience loops")
	var camera:=Camera3D.new();camera.position=Vector3(0,28,65);world.add_child(camera);camera.look_at(Vector3(10,35,-120));camera.current=true;camera.far=1800
	var environment:=WorldEnvironment.new();environment.environment=Environment.new();environment.environment.background_mode=Environment.BG_COLOR;environment.environment.background_color=Color(.09,.13,.24);world.add_child(environment)
	var map:=Minimap.new();root.add_child(map);map.set_collapsed_rect(Rect2(24,24,250,284));map.set_storm_state(state)
	await frames(6)
	check(map._storm_state.current_radius==140,"Minimap shares authority storm state")
	save_image("storm-wall-minimap-1280")
	root.get_node("Session").set_game_mode("pvp");storm.apply_snapshot(state)
	check(not storm.visible and not storm._audio.playing,"Storm disabled outside Battle Royale")
	map.queue_free();world.queue_free();await frames()
	print("UI_PATCH_012 ",checks-failures,"/",checks," checks passed")
	quit(1 if failures else 0)
