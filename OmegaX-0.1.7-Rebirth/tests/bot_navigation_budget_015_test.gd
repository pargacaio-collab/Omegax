extends SceneTree
## Twenty-five concurrent real-wall requests must all receive bounded work.
const Profile = preload("res://scripts/profile_009.gd")
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
 print("PASS " if ok else "FAIL ",label)
 if not ok: failures += 1
func run() -> void:
 set_meta("graphics_quality","economy");set_meta("grass_quality",0);set_meta("view_distance",120.0)
 if not Profile.has_nick():Profile.create_nick("NavBudget015")
 root.get_node("Session").set_game_mode("battle_royale")
 var world:Node3D=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
 for _i in 5:await physics_frame
 world.battle.set_process(false);world.battle.set_physics_process(false)
 var rules:RefCounted=world.battle.rules
 rules._navigation_jobs.clear();rules._navigation_queue.clear();rules._navigation_cursor=0
 rules._now=100.0
 var origins:Dictionary={}
 for id in rules.actors:
  if not bool(rules.actors[id].bot):continue
  var origin:=Vector3(1.249+float(int(id)%25)*.001,3.276,-45.238)
  origins[id]=origin
  rules.actors[id].nav_path=PackedVector3Array()
  rules._queue_navigation_path(int(id),origin,Vector3(0,.05,0))
 var max_samples:=0;var max_usec:=0;var completed:=0;var one_completion:=true;var ticks:=0
 for tick in 200:
  rules._now=100.0+tick*.1
  rules._advance_navigation_jobs()
  max_samples=maxi(max_samples,int(rules.navigation_work_samples));max_usec=maxi(max_usec,int(rules.navigation_work_usec))
  var count:=0
  for id in origins:
   if not (rules.actors[id].nav_path as PackedVector3Array).is_empty():count+=1
  one_completion=one_completion and count-completed<=1
  completed=count;ticks=tick+1
  if rules._navigation_jobs.is_empty():break
 check(completed==25,"All 25 concurrent bot requests complete without actor-order starvation")
 check(max_samples<=rules.NAVIGATION_MAX_SAMPLES and one_completion,"Shared sample ceiling and one route completion apply to every tick")
 var valid:=true
 for id in origins:
  var previous:Vector3=origins[id]
  for point in rules.actors[id].nav_path:
   valid=valid and rules._navigation_segment(previous,point)
   previous=point
 check(valid,"Every accepted connector and graph edge still passes exact real-wall and terrain validation")
 check(rules.navigation_loaded_from_cache,"The validated 0.2.1 map graph (with the new sites) is installed from cache")
 print("NAV_BUDGET015 ",JSON.stringify({"requests":25,"completed":completed,"ticks":ticks,"max_samples":max_samples,"max_work_usec":max_usec,"max_wait":rules.navigation_max_wait,"valid":valid}))
 world.queue_free();await process_frame;await process_frame
 quit(1 if failures else 0)
