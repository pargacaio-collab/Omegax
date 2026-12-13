extends SceneTree
const UI=preload("res://scripts/match_ui_009.gd")
const HUD=preload("res://scripts/game_hud.gd")
const Layout=preload("res://scripts/hud_layout.gd")
const Launcher=preload("res://scripts/launcher.gd")
const Profile=preload("res://scripts/profile_009.gd")
class InputControls extends Node:
	var input_blocked:=false
	func set_input_blocked(value:bool):input_blocked=value
class Actor extends Node3D:
	var controls:Node
class Mode extends Node:
	var game_mode:="explore"
	var room:=false
	var peer_id:=1
	var player_profiles:={}
	var last_states:={}
	func is_in_room():return room
	func get_player_profiles():return []
class Terrain extends Node3D:
	func get_height(_x:float,_z:float):return 0.0
	func get_map_half_extent():return 288.0
class FlightCaption extends Node:
	var last:Dictionary={}
	func set_flight_status(data:Dictionary):last=data
	func set_spectator_state(_data:Dictionary):pass
var checks:=0
var failures:=0
var ui:Control
var mode:Node
var player:Node3D
var terrain:Node3D
var lobby_requests:=0
var replay_requests:=0
func _initialize():call_deferred("run")
func check(ok:bool,text:String):
	checks+=1
	if not ok:failures+=1;push_error(text)
func frames(n:int=3):
	for _i in n:await process_frame
func run():
	root.size=Vector2i(1280,720);root.content_scale_size=root.size
	mode=Mode.new();root.add_child(mode)
	player=Actor.new();player.controls=InputControls.new();root.add_child(player);player.add_child(player.controls)
	terrain=Terrain.new();root.add_child(terrain)
	ui=UI.new();root.add_child(ui)
	ui.lobby_requested.connect(func():lobby_requests+=1)
	ui.replay_requested.connect(func():replay_requests+=1)
	ui.configure(player,terrain,null,mode,Layout.new())
	for dimensions in [Vector2i(1280,720),Vector2i(960,540),Vector2i(960,720)]:
		root.size=dimensions;root.content_scale_size=dimensions
		await frames()
		for selected_mode in ["explore","zombies","pvp","battle_royale"]:
			mode.game_mode=selected_mode
			ui.set_match_stats({"alive":false,"can_respawn":selected_mode!="battle_royale","respawn_remaining":2.0,"respawns_remaining":2,"placement":12,"mode":selected_mode})
			ui._place();await frames()
			var safe:=Layout.safe_rect(Vector2(dimensions))
			check(safe.encloses(ui._death_panel.get_global_rect()),"Death panel entirely inside "+str(dimensions)+" "+selected_mode)
			check(ui._death_panel.get_global_rect().size.y<300,"Death panel doesn't become tall column")
			check(ui._respawn_button.text=="RENASCER","Respawn caption literal intact")
			check(ui._respawn_button.visible==(selected_mode!="battle_royale"),"Respawn permission respects mode")
			if ui._respawn_button.visible:
				check(ui._respawn_button.get_global_rect().size.y>=50,"Respawn touchbutton large enough")
				check(ui._death_panel.get_global_rect().encloses(ui._respawn_button.get_global_rect()),"Respawn button inside panel")
			check(player.controls.input_blocked,"Dead actor controls blocked")
			ui.set_match_stats({"alive":true});await frames()
			check(not ui._death_panel.visible and not player.controls.input_blocked,"Respawn closes panel and releases controls")
	mode.game_mode="explore"
	ui.set_match_stats({"alive":false,"can_respawn":true,"respawn_remaining":0.0})
	await frames(20)
	paused=true;await frames()
	check(not ui._death_panel.visible,"Real offline pause temporarily yields death panel to settings")
	paused=false;ui.refresh_input_block();await frames()
	check(ui._death_panel.visible and ui._respawn_button.visible and player.controls.input_blocked,"Closing pause restores ready RENASCER without changing life state")
	ui.set_match_stats({"alive":true})
	mode.game_mode="battle_royale"
	ui.set_match_stats({"alive":true,"participants_alive":26,"kills":3})
	# Desde a 0.1.5 os vivos ficam num rótulo próprio, separado das eliminações.
	check(ui._living_label.text.contains("26"),"BR shows real 26 participants")
	ui._place()
	check(not ui._chat_toggle.visible,"Solo BR has no chat without other players")
	mode.room=true;ui._place()
	check(ui._chat_toggle.visible,"Online BR chat remains available")
	mode.room=false;ui._place()
	var flight_caption:=FlightCaption.new();root.add_child(flight_caption);ui._game_hud=flight_caption
	ui.set_flight_state({"alive":26,"route":{"countdown":5.5},"participants":[{"id":2,"flight_state":"ship"}]})
	check(flight_caption.last.flight_state=="ship" and flight_caption.last.countdown==5.5,"Authority flight state/countdown forwarded to HUD")
	ui.set_flight_state({"alive":26,"route":{},"participants":[{"id":2,"flight_state":"ground"}]})
	check(flight_caption.last.flight_state=="ground","Landing clears airborne header without moving HUD")
	flight_caption.queue_free()
	var before:=Profile.get_xp()
	var result={"match_id":"test_012","mode":"battle_royale","won":true,"placement":1,"kills":5,"xp":3400,"survival_seconds":321,"rewards":{"victory_xp":3000,"kill_xp":400},"reward_receipt":{"before_level":1,"after_level":7,"before_xp":0,"after_xp":3400}}
	ui.show_match_result(result);await frames()
	check(ui._results.visible and ui._results._title.text=="OMEGAX!","Official victory screen shown")
	check(player.controls.input_blocked,"Victory blocks combat")
	check(Profile.get_xp()==before,"UI never grants XP")
	var reward_labels:=""
	for child in ui._results._column.get_children():reward_labels+=child.text+"\n"
	check(reward_labels.contains("Vitória  +3000") and reward_labels.contains("Eliminações  +400"),"Root-authority rewards breakdown is displayed")
	var count:int=ui._results.get_child_count()
	ui.show_match_result(result);await frames()
	check(ui._results.get_child_count()==count and Profile.get_xp()==before,"Repeated result doesn't duplicate UI or rewards")
	check(Layout.safe_rect(ui.size).encloses(ui._results._panel.get_global_rect()),"Results fit small safe viewport")
	_touch_result(ui._results._lobby.get_global_rect().get_center());await frames()
	check(lobby_requests==1,"One touch invokes lobby once")
	# Uma tela aceita só uma transição; o replay é testado numa nova apresentação.
	ui.clear_match_result();result.match_id="test_012_replay";ui.show_match_result(result);await frames()
	_touch_result(ui._results._replay.get_global_rect().get_center());await frames()
	check(replay_requests==1,"Offline replay touch invokes once")
	mode.room=true
	ui.clear_match_result();ui.show_match_result({"match_id":"online_012","won":true,"xp":3000});await frames()
	check(ui._results._replay.disabled,"Online replay requires explicit authorization")
	_touch_result(ui._results._replay.get_global_rect().get_center());await frames()
	check(replay_requests==1,"Unauthorized online replay cannot invoke restart")
	_touch_result(Vector2(3,3));await frames()
	check(lobby_requests==1 and replay_requests==1,"Outside overlay touches cannot activate buttons")
	ui.queue_free();player.queue_free();terrain.queue_free();mode.queue_free()
	await frames();await create_timer(0.3,true).timeout
	if not Profile.has_nick():Profile.create_nick("UITest_012")
	var menu:=Launcher.new();root.add_child(menu);await frames()
	check(menu._mode_buttons.has("battle_royale"),"BR is actual lobby mode")
	menu._select_mode("battle_royale")
	check(menu._next_game_mode=="battle_royale" and menu._br_difficulty_button.visible,"BR bot difficulty available")
	check(not menu._can_choose_time(),"BR has no manual hour selector")
	menu._br_difficulty_button.pressed.emit()
	check(str(get_meta("br_difficulty",""))!="normal","Difficulty stores actual selection")
	menu.queue_free();await frames();await create_timer(0.3,true).timeout
	print("UI/results0.1.5: ",checks-failures,"/",checks," checks passed.")
	quit(1 if failures else 0)
# A transição é emitida com call_deferred (correção de travamento da 0.1.2 patch4):
# as verificações aguardam um quadro depois do toque.
func _touch_result(point:Vector2):
	for pressed in [true,false]:
		var event:=InputEventScreenTouch.new();event.index=0;event.position=point;event.pressed=pressed
		ui._results._input(event)
