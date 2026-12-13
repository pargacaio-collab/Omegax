extends SceneTree
## Static real-world colliders + real authority bot motions. No teleports are
## injected after each trajectory starts; roof exits use its short-fall state.
const Profile = preload("res://scripts/profile_009.gd")
var checks := 0
var failures := 0
var world: Node3D
var maximum_ground_y := 0.0
var maximum_air_y := 0.0
var maximum_xz := 0.0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
 checks += 1
 print("PASS " if ok else "FAIL ",label)
 if not ok: failures += 1
func reset_actor(rules: RefCounted, state: Dictionary, actor: Dictionary, at: Vector3) -> void:
 state.position = at
 actor.flight_state="ground";actor.ground_fall=false;actor.velocity=Vector3.ZERO
 actor.nav_path=PackedVector3Array();actor.nav_goal=Vector3.INF;actor.nav_until=0.0
 actor.stuck=0.0;actor.path_progress_distance=INF;actor.roof_exit_target=Vector3.INF
 actor.detour_until=0.0;actor.detour_angle=0.0
func route(rules: RefCounted, state: Dictionary, actor: Dictionary, goal: Vector3, limit: int, base_time: float) -> Dictionary:
 var crossed_wall:=false
 var airborne:=false
 for tick in limit:
  rules._now = base_time+tick*.1
  var before: Vector3 = state.position
  var falling: bool = bool(actor.ground_fall)
  if falling:
   airborne=true
   rules._tick_short_bot_fall(100001,.1,rules._now)
  else:rules._move_bot(100001,goal,.1)
  var after: Vector3 = state.position
  var dy:=absf(after.y-before.y)
  maximum_xz=maxf(maximum_xz,Vector2(after.x-before.x,after.z-before.z).length())
  if falling:maximum_air_y=maxf(maximum_air_y,dy)
  else:maximum_ground_y=maxf(maximum_ground_y,dy)
  if not falling and not rules._walking_clear(before,after): crossed_wall=true
  if after.distance_to(goal)<.65:return {"reached":true,"crossed":crossed_wall,"airborne":airborne,"ticks":tick}
 return {"reached":false,"crossed":crossed_wall,"airborne":airborne,"position":str(state.position),"goal":str(goal),"path":str(actor.nav_path)}
func run() -> void:
 root.size=Vector2i(1280,720)
 set_meta("graphics_quality","economy");set_meta("grass_quality",0);set_meta("view_distance",120.0)
 if not Profile.has_nick():Profile.create_nick("BotHeightPatch3")
 root.get_node("Session").set_game_mode("battle_royale")
 world=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
 for _i in 5:await physics_frame
 world.battle.set_process(false)
 var rules: RefCounted=world.battle.rules
 var state: Dictionary=world.battle.registry.get_state(100001)
 var actor: Dictionary=rules.actors[100001]
 var count:=0
 for index in world.settlements._buildings.size():
  var building: Dictionary=world.settlements._buildings[index]
  var transform: Transform3D=building.transform
  var size: Vector2=building.size
  var inside: Vector3=transform*Vector3(.475,0,size.y*.16+1.1)
  inside.y=world.settlements.get_walkable_height(inside.x,inside.z)+.05
  var outside: Vector3=transform*Vector3(0,0,-size.y*.5-7.0)
  outside.y=world.settlements.get_walkable_height(outside.x,outside.z)+.05
  for direction in 2:
   reset_actor(rules,state,actor,inside if direction==0 else outside)
   var result:=route(rules,state,actor,outside if direction==0 else inside,500,float(index*1000+direction*500))
   print("PATCH3_HOUSE ",index," direction=",direction," ",JSON.stringify(result))
   check(bool(result.reached) and not bool(result.crossed),"Casa%d: porta e piso contínuos direção%d"%[index,direction])
  var x:=transform.origin.x;var z:=transform.origin.z
  var start:=Vector3(x,transform.origin.y+16,z)
  var end:=Vector3(x,transform.origin.y-1,z)
  var hit: Dictionary=world.stage_one._world_collision(start,end)
  check(not hit.is_empty() and (hit.normal as Vector3).y>.45,"Telhado físico real%d detectado"%index)
  if hit.is_empty():continue
  var roof: Vector3=hit.position+Vector3.UP*.05
  reset_actor(rules,state,actor,roof)
  var result:=route(rules,state,actor,outside,700,float(index*1000+15000))
  print("PATCH3_ROOF ",index," ",JSON.stringify(result))
  check(bool(result.reached) and bool(result.airborne),"Casa%d: saiu do telhado caindo de verdade e alcançou saída"%index)
  count+=1
 check(count==9,"Todos os nove telhados exercitados")
 check(maximum_ground_y<.51,"Sem salto vertical no piso: maiorpasso="+str(maximum_ground_y))
 check(maximum_air_y<2.45,"Queda física limitada, sem salto vertical: maiorpasso="+str(maximum_air_y))
 check(maximum_xz<.53,"Deslocamento horizontal limitado em todos os27trajetos: "+str(maximum_xz))
 print("PATCH3_BOT_HEIGHT_STATS ",JSON.stringify({"houses":count,"maxGroundY":maximum_ground_y,"maxAirY":maximum_air_y,"maxXZ":maximum_xz}))
 world.queue_free();await process_frame;await process_frame
 print("BotHeightPatch3: ",checks-failures,"/",checks)
 quit(1 if failures else 0)
