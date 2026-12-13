extends SceneTree
## Existing ENet stage-packet adapter, real PvP rules and real private inventories.
const Rooms = preload("res://network/room_registry.gd")
const Stage = preload("res://scripts/stage_authority_011.gd")
const Direct = preload("res://network/direct_peer.gd")
const Pvp = preload("res://network/pvp_rules_012.gd")
const Items = preload("res://scripts/item_catalog_011.gd")
var checks:=0
var failures:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures+=1;push_error(label)
func run()->void:
	var registry:=Rooms.new()
	registry.configure(func(_x,_z):return 0.0,func(from,to):return from.distance_to(to))
	var room:Dictionary=registry.create_room(2,0)
	for id in [3,4,5,6]: registry.join_room(id,room.code,0)
	registry.game_mode="pvp"
	var stage:=Stage.new()
	stage.configure(1522,"pvp",[Vector3.ZERO],func(_x,_z):return 0.0)
	var mapping:Dictionary={222:2,333:3,444:4,555:5,666:6}
	var pvp:=Pvp.new()
	var started:Dictionary=pvp.start(registry,mapping,{"team_mode":"ffa","max_players":8},1,func(_x,_z):return 0.0,func(_x,_z):return true)
	check(bool(started.get("ok",false)),"Real PvP starts with five human participants")
	var direct:=Direct.new()
	direct._rules=registry;direct._stage=stage;direct._stage_ready=true;direct._pvp=pvp;direct.match_started=true;direct.game_mode="pvp"
	direct._peer_to_actor=mapping;direct._actor_to_peer={2:222,3:333,4:444,5:555,6:666}
	for peer in mapping:
		var id:int=mapping[peer]
		var state:Dictionary=registry.get_state(id)
		state.nick="Pvp%d"%id;state.protected_until=0.0;state.weapon_id="sniper";state.ammo=3
		direct._social.register(int(peer),{"nick":state.nick})
		stage.ensure_player(id,state)
		var inventory:RefCounted=stage.inventories[id]
		inventory.slots=[Items.make_stack("rifle"),Items.make_stack("sniper"),Items.make_stack("big_shield",2),Items.make_stack("medkit",3),Items.make_stack("grenade",4),Items.make_stack("shotgun")]
		inventory.slots[1].magazine=5;inventory.slots[1].rarity="legendary";inventory.selected=1
		inventory.reserves={"medium":117,"heavy":8,"shells":20,"light":61,"belt":70}
	check(not bool(direct._stage_snapshot(222).spectator.active) and direct._stage_snapshot(999).is_empty(),"Living or unknown ENet peers cannot inspect private inventory")
	registry.damage_player(2,100,10,3)
	registry.get_state(3).health=62;registry.get_state(3).shield=48;registry.get_state(3).reload_until=15.0
	stage.actions[3]={"item":"medkit","slot":3,"started":10.0,"duration":8.0,"position":Vector3(1,0,2),"damage_revision":2}
	var observed:Dictionary=direct._pvp_spectator_state(2,11.5)
	check(observed.active and observed.peer_id==333 and observed.nick=="Pvp3" and observed.health==62 and observed.shield==48 and observed.alive==4,"Dead PvP viewer receives the real human killer with wire ID and vitals")
	check(observed.inventory.slots.size()==6 and observed.inventory.selected==1 and observed.inventory.slots[1].rarity=="legendary" and observed.inventory.slots[1].magazine==3 and observed.ammo==3 and observed.inventory.reserves.medium==117,"Same six-slot inventory preserves selection, rarity, current magazine and reserves")
	check(is_equal_approx(observed.reload_remaining,3.5) and observed.reloading and is_equal_approx(observed.action.remaining,6.5) and not observed.action.has("position") and not observed.action.has("damage_revision"),"Reload and consumption presentation use authoritative timing without internal fields")
	observed.inventory.slots[2].count=999;observed.inventory.reserves.heavy=0;observed.action.item="modified"
	check(stage.inventories[3].slots[2].count==2 and stage.inventories[3].reserves.heavy==8 and stage.actions[3].item=="medkit","Private payload is a deep copy of the same real inventory and action")
	var packet:Dictionary=direct._stage_snapshot(222)
	check(packet.spectator.peer_id==333 and not bool(direct._stage_snapshot(444).spectator.active),"Existing stage packet delivers approval only to the eliminated viewer")
	registry.get_state(3).shield=0
	registry.damage_player(3,100,12,4)
	check(direct._pvp_spectator_state(2,12).peer_id==444,"PvP spectator follows the next human killer")
	registry.eliminate_player(4,13,0,"ocean")
	check(direct._pvp_spectator_state(2,13).peer_id==555,"Environmental death falls back to a living human")
	direct._pvp_spectator_targets.erase(2);registry.get_state(2).knocked_by=3;registry.get_state(3).knocked_by=4;registry.get_state(4).knocked_by=3
	check(direct._pvp_spectator_state(2,13).peer_id==555,"Cyclic dead-killer metadata terminates safely")
	pvp.finished=true
	check(not bool(direct._stage_snapshot(222).spectator.active),"Terminal PvP clears the private observation")
	direct._pvp=null;direct._stage=null;direct._rules=null;direct.free()
	print("PvpSpectatorP2: ",checks-failures,"/",checks)
	quit(1 if failures else 0)
