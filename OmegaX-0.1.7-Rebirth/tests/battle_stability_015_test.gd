extends SceneTree
## Real scene / registered colliders and real elimination-to-spectator pipeline.
const Profile=preload("res://scripts/profile_009.gd")
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;push_error(label)
func run()->void:
 set_meta("graphics_quality","economy");set_meta("grass_quality",0);set_meta("view_distance",120.0)
 if not Profile.has_nick():Profile.create_nick("Stability015")
 root.get_node("Session").set_game_mode("battle_royale")
 var world:Node3D=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
 for i in 5:await physics_frame
 var bridge:Node=world.battle;bridge.set_process(false)
 var rules:RefCounted=bridge.rules
 var start:=Time.get_ticks_usec()
 var path:PackedVector3Array=rules._find_navigation_path(Vector3(1.249,3.276,-45.238),Vector3(0,.05,0))
 var first_ms:float=(Time.get_ticks_usec()-start)/1000.0
 check(rules.navigation_loaded_from_cache and path.size()>0,"Production map uses installed collision-validated graph")
 var before_queries:int=rules.navigation_queries
 rules._now=123.4
 for id in rules.actors:
  if not rules.actors[id].bot:continue
  var actor:Dictionary=rules.actors[id];actor.flight_state="ground";actor.nav_path=PackedVector3Array();actor.nav_until=0.0;actor.nav_goal=Vector3.INF
  bridge.registry.get_state(id).position=Vector3(1.249,3.276,-45.238)
  rules._move_bot(id,Vector3(0,.05,0),.1)
 check(rules.navigation_queries-before_queries<=1,"25 simultaneous bots cannot stack route solves in one authority tick")
 var retained:int=rules._navigation_links.size()
 rules._find_navigation_path(Vector3(1.249,3.276,-45.238),Vector3(0,.05,0))
 check(rules._navigation_links.size()==retained and retained<=256,"Endpoint links are reused and bounded")
 rules.phase="active";bridge.elapsed=130.0
 for id in rules.actors:
  rules.actors[id].flight_state="ground"
  bridge.registry.get_state(id).protected_until=0.0
 bridge._publish()
 check(bridge.eliminate(2,"test_chain",100001),"Authoritative local elimination enters the real result pipeline")
 world.spectator._process(1.1)
 check(world.spectator.active and world.spectator.target_id==100001,"Real spectator observes the killer")
 var worst_ms:=0.0
 for id in range(100001,100011):
  start=Time.get_ticks_usec()
  var accepted:bool=bridge.eliminate(id,"test_chain",id+1)
  world.spectator._process(.016)
  world.spectator._process(.9)
  worst_ms=maxf(worst_ms,(Time.get_ticks_usec()-start)/1000.0)
  check(accepted and world.spectator.target_id==id+1,"Observed bot death transfers camera without restarting the match")
  await process_frame
 check(world.camera_rig.get_spectator_target()==world.flight.get_actor(100011),"Camera ends on the actual living replicated target")
 print("STABILITY015 ",JSON.stringify({"first_route_ms":first_ms,"max_death_handoff_ms":worst_ms,"cached_graph":rules.navigation_loaded_from_cache,"link_cache":rules._navigation_links.size(),"transfers":world.spectator.history.size()}))
 world.queue_free();await process_frame;await process_frame
 print("Battle stability0.1.5: ",checks-failures,"/",checks)
 quit(1 if failures else 0)
