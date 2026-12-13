extends SceneTree
const Profile=preload("res://scripts/profile_009.gd")
var checks:=0
var failures:=0
var session:Node
var world:Node3D
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;push_error(label)
func frames(count:int=3)->void:
 for i in count: await process_frame
func publish(direct:Node)->void:
 direct._battle_events(direct._battle.step(.001,direct._now()))
 direct._broadcast_battle();direct._broadcast_snapshot(true);direct._broadcast_stage(true)
 await frames()
func run()->void:
 set_meta("graphics_quality","economy");set_meta("grass_quality",0);set_meta("view_distance",120.0)
 if not Profile.has_nick():Profile.create_nick("NetworkAlpha016")
 session=root.get_node("Session")
 for round in 2:
  print("NETWORK016 round",round+1)
  session.set_game_mode("battle_royale");session.set_battle_options({"max_players":2,"bot_count":25,"difficulty":"normal"})
  check(session.host_direct(17816)==OK,"Real ENet socket opened")
  await frames()
  check(session.is_in_room() and session.is_direct_host(),"Host joined through real Session/DirectPeer")
  session.start_match();await frames()
  world=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
  # O mundo real carrega em etapas e só então confirma world_ready; espera a
  # autoridade criar a partida BR em vez de supor um número fixo de quadros.
  await frames(8)
  # Sem a tela de carregamento (Loader009), o teste confirma o mundo pronto
  # como loading_overlay_010 faz ao concluir a preparação.
  session.notify_world_ready()
  for _wait in 300:
   await process_frame
   if session._direct!=null and session._direct._battle!=null:break
  await frames(8)
  var direct:Node=session._direct
  direct.set_process(false)
  var rules:RefCounted=direct._battle
  check(rules!=null and rules.actors.size()==26,"BR real world has1human+25bots")
  rules.phase="active"
  for id in rules.actors:
   rules.actors[id].flight_state="ground";direct._rules.get_state(int(id)).protected_until=0.0
  var expected_drops:Dictionary={}
  for actor_id in [2,100001]:
   var inv:RefCounted=direct._stage.inventories[actor_id]
   for stack in [{"id":"rifle","count":1,"rarity":"rare","magazine":7},{"id":"sniper","count":1,"rarity":"legendary","magazine":3},{"id":"melee","count":1,"rarity":"common"},{"id":"mini_shield","count":3,"rarity":"rare"},{"id":"medkit","count":1,"rarity":"rare"},{"id":"grenade","count":2,"rarity":"uncommon"}]: inv.add_item(stack)
   inv.reserves.medium=45;inv.reserves.heavy=7
   var source_state:Dictionary=direct._rules.get_state(actor_id);source_state.weapon_id="rifle";source_state.ammo=7
   expected_drops[actor_id]=inv.drop_manifest()
  await publish(direct)
  var state:Dictionary=direct._rules.get_state(100001)
  # Real authoritative damage—not a fake feed—generates death/drop exactly once.
  state.shield=0;state.health=1
  check(bool(direct._rules.damage_player(100001,100,direct._now(),100002).get("killed",false)),"Bot kills another bot")
  await publish(direct)
  var bot_drops:Array=[]
  for drop in direct._stage.drops.values():
   if int(drop.get("source_player",0))==100001:bot_drops.append(drop)
  check(bot_drops.size()==expected_drops[100001].size(),"Full collected bot inventory drops once")
  var exact_items:Dictionary={}
  for drop in bot_drops:exact_items[str(drop.item)]={"count":int(drop.count),"magazine":int(drop.get("magazine",-1)),"rarity":str(drop.rarity)}
  check(exact_items.get("ammo_medium",{}).get("count",0)==45 and exact_items.get("ammo_heavy",{}).get("count",0)==7,"Exact ammo reserves survive elimination")
  check(exact_items.get("sniper",{}).get("magazine",0)==3 and exact_items.get("sniper",{}).get("rarity","")=="legendary","Weapon magazine and rarity survive elimination")

  var after_first:int=direct._stage.drops.size()
  direct._stage.on_player_eliminated(100001,0,direct._now(),"duplicate")
  check(direct._stage.drops.size()==after_first,"Duplicate death cannot duplicate loot")
  check(not bool(direct._rules.get_state(100001).alive),"Deadbot remains authoritative dead")
  check(rules.eliminate(2,"network_chain",direct._now(),100002),"Human eliminated by bot")
  await publish(direct);world.spectator._process(1.2)
  var human_drops:Array=[]
  for drop in direct._stage.drops.values():
   if int(drop.get("source_player",0))==2:human_drops.append(drop)
  check(human_drops.size()==expected_drops[2].size(),"Full human inventory drops before spectator")
  check(world.spectator.active and world.spectator.target_id==100002,"Camera follows actual bot killer")
  for victim in range(100002,100008):
   check(rules.eliminate(victim,"network_chain",direct._now(),victim+1),"Observedbot eliminated exactly once")
   await publish(direct);world.spectator._process(.9)
   check(world.spectator.target_id==victim+1,"Spectator camera/HUD chain follows next killer")
  check(world.camera_rig.get_spectator_target()==world.flight.get_actor(100008),"Camera points to actual living bot Node")
  var observed:Dictionary=rules._spectator_inventory(2,direct._now())
  check(int(observed.get("actor_id",0))==100008 and observed.get("inventory",{}).get("slots",[]).size()==6,"Authority publishes observed inventory")
  for id in rules.actors.keys():
   if id!=100025 and bool(direct._rules.get_state(int(id)).get("alive",false)):rules.eliminate(int(id),"finish",direct._now(),100025)
  await publish(direct)
  check(rules.phase=="finished" and not world.spectator.active,"Final result closes spectator")
  check(not session.get_match_result().is_empty(),"Real Session receives terminal result")
  var held:WeakRef=weakref(rules);rules=null
  world.online_world._leaving=true;session.leave_room();world.queue_free();world=null;current_scene=null
  await frames(8)
  check(held.get_ref()==null,"BR authority released after exiting round")
 print("NETWORK016 realENetworld ",checks-failures,"/",checks)
 session.leave_room();await frames();quit(1 if failures else 0)
