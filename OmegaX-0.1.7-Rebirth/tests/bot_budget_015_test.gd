extends SceneTree
## Measures the real 25-bot authority against the installed world colliders.
const Profile = preload("res://scripts/profile_009.gd")
var rays := 0
var heights := 0
var safe_queries := 0
var world: Node3D
func _initialize() -> void: call_deferred("run")
func height(x: float,z: float) -> float:
 heights += 1
 return world.battle._height(x,z)
func blocked(a: Vector3,b: Vector3) -> float:
 rays += 1
 return world.battle._blocked(a,b)
func safe(x: float,z: float) -> bool:
 safe_queries += 1
 return world.battle._safe(x,z)
func run() -> void:
 set_meta("graphics_quality","economy");set_meta("grass_quality",0);set_meta("view_distance",120.0)
 if not Profile.has_nick():Profile.create_nick("BotBudget015")
 root.get_node("Session").set_game_mode("battle_royale")
 world=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
 for _i in 5:await physics_frame
 var bridge:Node=world.battle;bridge.set_process(false);bridge.set_physics_process(false)
 var baseline_mode := "--baseline" in OS.get_cmdline_user_args()
 var previous: RefCounted = bridge.rules
 var callbacks: Dictionary = previous._callbacks.duplicate()
 previous.cleanup()
 var points: Array = bridge.authority._candidates.duplicate(true)
 bridge.authority.configure(1515,"battle_royale",points,bridge.authority._height_at,bridge.authority._collision_at)
 var rules:RefCounted
 if baseline_mode:
  var original:=GDScript.new()
  original.source_code=FileAccess.get_file_as_string("/workspace/Omega-X-0.1.5/network/battle_royale_rules_012.gd").replace("class_name BattleRoyaleRules012\n", "")
  if original.reload()!=OK:quit(2);return
  rules=original.new()
 else:rules=load("res://network/battle_royale_rules_012.gd").new()
 bridge.rules=rules
 rules.configure(bridge.registry,bridge.authority,bridge._code,1515,"normal",callbacks)
 rules.start(0.0,[2],25)
 rules._callbacks.height=height;rules._callbacks.blocked=blocked;rules._callbacks.safe=safe
 rules.phase="active";rules.storm.state="WAITING";rules.storm._until=100000.0
 var bots:=0
 for id in rules.actors:
  var actor:Dictionary=rules.actors[id];actor.flight_state="ground"
  var state:Dictionary=bridge.registry.get_state(id)
  var p:Vector3=actor.landing if bool(actor.bot) else Vector3(220,0,220)
  p.y=height(p.x,p.z)+.05;state.position=p;actor.last_position=p;state.protected_until=100000.0
  if bool(actor.bot):bots+=1
 var room_frames:Array[float]=[];var stage_frames:Array[float]=[];var rule_frames:Array[float]=[];var safe_frames:Array[int]=[];var work_frames:Array[int]=[];var max_samples:=0;var max_jobs:=0
 var frames:Array[float]=[];var ray_frames:Array[int]=[];var height_frames:Array[int]=[];var solves:=0
 var moved:Dictionary={}
 var max_step:=0.0;var collisions:=0
 for tick in 200:
  rays=0;heights=0;safe_queries=0
  var before:Dictionary={}
  for id in rules.actors:
   if rules.actors[id].bot:before[id]=bridge.registry.get_state(id).position
  var begun:=Time.get_ticks_usec()
  bridge.registry.tick(100.0+tick*.1)
  var room_done:=Time.get_ticks_usec()
  bridge.authority.step(.1,100.0+tick*.1)
  var stage_done:=Time.get_ticks_usec()
  rules.step(.1,100.0+tick*.1)
  var end:=Time.get_ticks_usec()
  room_frames.append((room_done-begun)/1000.0);stage_frames.append((stage_done-room_done)/1000.0);rule_frames.append((end-stage_done)/1000.0);safe_frames.append(safe_queries);work_frames.append(0 if baseline_mode else int(rules.navigation_work_usec))
  if not baseline_mode:
   max_samples=maxi(max_samples,int(rules.navigation_work_samples));max_jobs=maxi(max_jobs,rules._navigation_jobs.size())
  var duration:=float(end-begun)/1000.0
  frames.append(duration);ray_frames.append(rays);height_frames.append(heights)
  for id in before:
   var after:Vector3=bridge.registry.get_state(id).position
   var distance:float=(before[id] as Vector3).distance_to(after)
   max_step=maxf(max_step,distance)
   if distance>.02:moved[id]=true
   if str(rules.actors[id].flight_state)=="ground" and not rules._walking_clear(before[id],after):collisions+=1
  await physics_frame
 frames.sort();ray_frames.sort();height_frames.sort();room_frames.sort();stage_frames.sort();rule_frames.sort();safe_frames.sort();work_frames.sort()
 var total:=0.0
 for duration in frames:total+=duration
 print("BOT_BUDGET015 ",JSON.stringify({"ticks":frames.size(),"bots":bots,"moved_bots":moved.size(),"mean_ms":total/frames.size(),"p50_ms":frames[100],"p95_ms":frames[190],"p99_ms":frames[198],"max_ms":frames[-1],"rays_p95":ray_frames[190],"rays_max":ray_frames[-1],"heights_p95":height_frames[190],"heights_max":height_frames[-1],"navigation_queries":rules.navigation_queries,"max_step":max_step,"wall_crossings":collisions,"cache":rules.navigation_loaded_from_cache,"room_p95":room_frames[190],"stage_p95":stage_frames[190],"rules_p95":rule_frames[190],"safe_p95":safe_frames[190],"nav_work_p95_usec":work_frames[190],"nav_work_max_usec":work_frames[-1],"drops":bridge.authority.drops.size(),"chests":bridge.authority.chests.size(),"max_nav_samples":max_samples,"max_nav_jobs":max_jobs,"nav_jobs_finished":0 if baseline_mode else rules.navigation_jobs_finished,"nav_max_wait":0.0 if baseline_mode else rules.navigation_max_wait,"seed":1515,"baseline":baseline_mode}))
 world.queue_free();await process_frame;await process_frame;quit(0 if bots==25 and moved.size()==25 and collisions==0 and max_step<0.85 and max_samples<=192 and max_jobs<=25 else 1)
