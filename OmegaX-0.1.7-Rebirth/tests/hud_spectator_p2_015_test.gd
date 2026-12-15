extends SceneTree
const HUD = preload("res://scripts/game_hud.gd")
const Match = preload("res://scripts/match_ui_009.gd")
const Profile = preload("res://scripts/profile_009.gd")
var checks := 0
var failures := 0
class StageStub:
	extends Node
	var writes := 0
	func get_selected_slot() -> int: return 0
	func select_slot(_index: int) -> void: writes += 1
	func move_slot(_from: int,_to: int) -> void: writes += 1
	func interact_nearest() -> void: writes += 1
class CombatStub:
	extends Node
	func local_actor_id() -> int: return 2
func _initialize() -> void: call_deferred("run")
func check(ok: bool, text: String) -> void:
	checks += 1
	if not ok: failures += 1;push_error(text)
func frames() -> void:
	for _frame in 3: await process_frame
func info(actor: int = 100001) -> Dictionary:
	return {"active":true,"phase":"spectating","peer_id":actor,"nick":"RafaRush","health":73,"shield":41,"kills":2,"weapon_id":"sniper","ammo":5,"alive":12,"can_replay":true,"inventory":{"selected":2,"reserves":{"heavy":22,"medium":60},"slots":[{"id":"rifle","count":1,"magazine":19,"rarity":"epic"},{"id":"mini_shield","count":3,"rarity":"rare"},{"id":"sniper","count":1,"magazine":5,"rarity":"legendary"},{"id":"medkit","count":2,"rarity":"rare"},{"id":"grenade","count":4,"rarity":"uncommon"},{}]}}
func run() -> void:
	root.size = Vector2i(1280,720);root.content_scale_size=root.size
	var session := root.get_node("Session")
	session.game_mode = "battle_royale"
	set_meta("game_mode","battle_royale")
	var stage := StageStub.new();root.add_child(stage)
	var combat := CombatStub.new();root.add_child(combat)
	var hud := HUD.new();root.add_child(hud)
	hud._stage = stage
	var ui := Match.new();root.add_child(ui)
	ui._session = session;ui._online_world = combat;ui._game_hud=hud
	await frames()
	ui.set_spectator_state(info())
	check(hud.visible and hud._spectator_read_only and not hud.is_processing_input(),"Same normal HUD becomes visible and strictly read-only")
	check(hud._last_health==73 and hud._shield_target==41 and hud._ammo_current==5 and hud._ammo_reserve==22,"Vitals and ammo belong to observed actor")
	check(hud._stage_slots.size()==6 and hud._observed_selected==2 and hud._selected_weapon=="sniper","Six actual slots and equipped index are displayed")
	check(hud._stage_slots[1].count==3 and hud._stage_slots[2].rarity=="legendary" and hud._stage_slots[3].count==2,"Quantities and individual rarities preserved")
	check(not hud._inventory_editing and not hud._stage_action_visible("consume"),"No editable inventory or consumable controls in spectator mode")
	hud._activate_action("slot:0");hud._activate_action("stage:interact");hud._move_inventory_slot(0,1);hud._set_inventory_open(true)
	check(stage.writes==0 and not hud._inventory_editing,"Spectator inputs cannot select, swap, use, or collect")
	hud.set_health(0,false);hud.set_shield(0);hud.set_ammo(0);hud.set_ammo_reserve(0);hud._on_stage_inventory([{"id":"melee"}])
	check(hud._last_health==73 and hud._shield_target==41 and hud._ammo_current==5 and hud._stage_slots[2].id=="sniper","Eliminated local snapshots cannot overwrite watched HUD")
	var changed := info();changed.health=31;changed.shield=0;changed.ammo=2;changed.inventory.reserves.heavy=17
	ui.set_spectator_state(changed)
	check(hud._last_health==31 and hud._shield_target==0 and hud._ammo_current==2 and hud._ammo_reserve==17,"Damage and reloading/ammo refresh in real time")
	changed.reloading=true;changed.reload_remaining=1.2;ui.set_spectator_state(changed)
	check(hud._ammo_reloading and is_equal_approx(hud._ammo_remaining,1.2),"Real reload state is visible without any control")
	changed=info(100002);changed.nick="NovaTarget";changed.inventory={"selected":0,"reserves":{},"slots":[{"id":"big_shield","count":2,"rarity":"rare"}]};changed.ammo=0
	ui.set_spectator_state(changed)
	check(hud._observed_actor==100002 and hud._stage_slots[0].id=="big_shield" and hud._stage_slots[1].is_empty() and hud._stage_slots[5].is_empty(),"Target switch replaces all slots immediately with no stale actor data")
	check(hud._ammo_label.text=="× 2" and hud._selected_weapon=="big_shield","A watched consumable displays its actual count")
	check(not ui._spectator_overlay._detail.text.contains("VIDA") and not ui._spectator_overlay._detail.text.contains("ESCUDO") and ui._spectator_overlay._detail.text.contains("2"),"Header contains only observed nickname and elimination count")
	for resolution in [Vector2i(1280,720),Vector2i(960,540),Vector2i(640,360)]:
		root.size=resolution;root.content_scale_size=resolution;await frames();ui._spectator_overlay._place()
		var actions: Rect2=ui._spectator_overlay._actions.get_global_rect()
		var clear := true
		for widget in [hud._health_panel,hud._shield_panel,hud._ammo_panel]:clear=clear and not actions.intersects(widget.get_global_rect())
		for rect in hud._slot_rects:clear=clear and not actions.intersects(rect)
		check(clear,"Spectator return/replay actions avoid health,shield,ammo and all6slots at "+str(resolution))
	ui.set_spectator_state({"active":false});ui._stats.kills=1;ui._stats.alive=true
	var kill:Dictionary={"kind":"kill","confirmed":true,"killer_id":2,"victim_id":100003,"victim_nick":"NexusK7","elimination_id":"match:100003:1","total_kills":1}
	check(ui.notify_elimination(kill),"Confirmed personal elimination presents once")
	check(ui._elimination_notice.last_event.first and ui._elimination_notice.last_event.sequence==1,"First elimination variant")
	check(not ui.notify_elimination(kill),"Duplicate authority/feed event is ignored")
	var other:=kill.duplicate(true);other.elimination_id="match:other";other.killer_id=100001
	check(not ui.notify_elimination(other),"Other players' eliminations are not personal notifications")
	other=kill.duplicate(true);other.elimination_id="match:down";other.kind="downed"
	check(not ui.notify_elimination(other),"Knockdown is never a confirmed elimination")
	other.kind="zombie_kill";check(not ui.notify_elimination(other),"Zombie kills never spam personal notifications")
	for total in [2,3,4]:
		other=kill.duplicate(true);other.elimination_id="match:streak%d"%total;other.total_kills=total;other.headshot=total==2
		check(ui.notify_elimination(other) and ui._elimination_notice.last_event.sequence==total,"Consecutive elimination variant "+str(total))
		if total==2:check(ui._elimination_notice.last_event.headshot and ui._elimination_notice._voice.stream.resource_path.contains("headshot"),"Headshot has matching distinct audio")
	ui._time += 5;other.elimination_id="match:after-window";other.total_kills=5
	check(ui.notify_elimination(other) and ui._elimination_notice.last_event.sequence==1 and not ui._elimination_notice.last_event.first,"Sequence expires while total personal kills remain intact")
	ui.set_spectator_state(info());var xp:=Profile.get_xp();var kills_before:int=int(ui._stats.kills)
	other=kill.duplicate(true);other.elimination_id="match:watched";other.killer_id=100001;other.killer_nick="RafaRush";other.total_kills=3
	check(ui.notify_elimination(other) and ui._elimination_notice.last_event.spectating,"Watched participant receives presentation-only elimination feedback")
	check(Profile.get_xp()==xp and ui._stats.kills==kills_before,"Spectator receives no XP or local kills")
	other.elimination_id="match:dead-local";other.killer_id=2
	check(not ui.notify_elimination(other),"Dead local actor cannot trigger watched combat notifications")
	ui._elimination_notice._process(2.0)
	check(not ui._elimination_notice.visible and not ui._elimination_notice.is_processing(),"Notification releases processing after1.85seconds")
	ui.free();hud.free();combat.free();stage.free();await frames()
	print("HUD Spectator P2 0.1.5: ",checks-failures,"/",checks)
	quit(1 if failures else 0)
