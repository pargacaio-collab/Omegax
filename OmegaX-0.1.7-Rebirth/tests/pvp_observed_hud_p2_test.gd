extends SceneTree
const Match = preload("res://scripts/match_ui_009.gd")
class Host extends Node3D:
	var match_ui: Control
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, text: String) -> void:
	checks += 1
	if not ok: failures+=1; push_error(text)
func run() -> void:
	root.size=Vector2i(1280,720);root.content_scale_size=root.size
	var session:=root.get_node("Session")
	session.game_mode="pvp";session.room_code="PVPHUD";session.peer_id=2
	var host:=Host.new();root.add_child(host)
	var controls:=MobileControls.new();host.add_child(controls)
	var player:FlatPlayer=load("res://scenes/player.tscn").instantiate();host.add_child(player);player.set_physics_process(false)
	var camera:OrbitCamera=load("res://scenes/camera_rig.tscn").instantiate();host.add_child(camera);camera.set_process(false);camera.set_physics_process(false)
	var hud:=GameHUD.new();host.add_child(hud)
	var combat: Node3D = load("res://scripts/online_world.gd").new();host.add_child(combat);combat.set_process(false)
	combat._alive=false;combat._player=player;combat._camera=camera;combat._controls=controls;combat._hud=hud
	var ui:=Match.new();host.add_child(ui);host.match_ui=ui
	ui._session=session;ui._online_world=combat;ui._game_hud=hud
	var observed:Dictionary={"active":true,"phase":"spectating","peer_id":4,"nick":"RealPvPTarget","health":62,"shield":25,"kills":3,"weapon_id":"sniper","ammo":4,"reloading":false,"reload_remaining":0.0,"alive":5,"can_replay":false,"inventory":{"slots":[{"id":"sniper","count":1,"magazine":4,"rarity":"legendary"},{"id":"mini_shield","count":3,"rarity":"rare"},{},{},{},{}],"selected":0,"reserves":{"heavy":11}}}
	combat._on_stage_spectator_state({"spectator":observed})
	check(combat.is_authority_spectating() and combat._spectating_peer==0,"Approved target waits for its actual replica instead of following a different player")
	var target:=Node3D.new();host.add_child(target);combat._remotes[4]=target
	combat._apply_pvp_observation()
	check(combat._spectating_peer==4 and camera.get_spectator_target()==target,"PvP camera follows only server-approved observed peer")
	check(hud._spectator_read_only and hud._observed_actor==4 and hud.visible,"PvP uses the same real read-only HUD")
	check(hud._last_health==62 and hud._shield_target==25 and hud._ammo_current==4 and hud._ammo_reserve==11,"PvP target health,shield,magazine and reserve are real")
	check(hud._stage_slots.size()==6 and hud._stage_slots[0].rarity=="legendary" and hud._stage_slots[1].count==3,"PvP actual inventory preserves6slots, rarities and amounts")
	check(not controls.visible and controls.input_blocked,"PvP observer has no combat controls")
	ui.set_match_stats({"alive":false,"can_respawn":false,"spectating":4})
	check(not ui._death_panel.visible and not ui._death_overlay.visible and ui._spectator_overlay.visible,"Later local stats do not reintroduce the old death HUD")
	combat.spectate_next(-1)
	check(combat._spectating_peer==4,"Manual legacy cycling cannot override server-selected participant")
	var other:=Node3D.new();host.add_child(other);combat._remotes[8]=other
	observed.peer_id=8;observed.nick="NextKiller";observed.health=17;observed.shield=0;observed.weapon_id="medkit";observed.ammo=0;observed.inventory={"slots":[{"id":"medkit","count":2,"rarity":"rare"}],"selected":0,"reserves":{}}
	combat._on_stage_spectator_state({"spectator":observed})
	check(camera.get_spectator_target()==other and hud._observed_actor==8,"Camera and HUD transfer together to the next authority target")
	check(hud._stage_slots[0].id=="medkit" and hud._stage_slots[1].is_empty() and hud._last_health==17,"Switch immediately removes all previous target equipment and life")
	check(ui.minimap._player==other and ui.compass._player==other,"Map and compass target follow the approved PvP actor")
	combat._on_stage_spectator_state({"spectator":{"active":false}})
	check(not combat.is_authority_spectating() and not hud._spectator_read_only and not ui._spectator_overlay.visible,"Authority end clears read-only observation")
	host.queue_free();await process_frame;await process_frame
	session.room_code="";session.peer_id=0
	print("PvP observed HUD P2: ",checks-failures,"/",checks)
	quit(1 if failures else 0)
