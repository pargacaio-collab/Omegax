extends SceneTree
## 0.2.1: grava art/navigation_021.json (com os locais novos). Rodar: godot --headless --script res://tools/bake_navigation_015.gd
const Profile=preload("res://scripts/profile_009.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
 set_meta("graphics_quality","economy");set_meta("grass_quality",0);set_meta("view_distance",120.0)
 if not Profile.has_nick():Profile.create_nick("FreezeProbe015")
 root.get_node("Session").set_game_mode("battle_royale")
 var world=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
 # 0.2.1: espera baús e corpos entrarem na física antes de validar os trechos.
 for i in 90:await physics_frame
 world.battle.set_process(false)
 var rules=world.battle.rules
 var building=world.settlements._buildings[0]
 var from:Vector3=building.transform*Vector3(.475,0,building.size.y*.16+1.1)
 from.y=world.settlements.get_walkable_height(from.x,from.z)+.05
 var to:Vector3=building.transform*Vector3(0,0,-building.size.y*.5-7)
 to.y=world.settlements.get_walkable_height(to.x,to.z)+.05
 rules._callbacks.navigation_cache_id=""
 rules._navigation_built=false
 var start=Time.get_ticks_usec()
 var path=rules._find_navigation_path(from,to)
 var build_ms=(Time.get_ticks_usec()-start)/1000.0
 print("NAV_FIRST_MS ",build_ms," points=",rules._navigation_points.size()," path=",path.size())
 var points:Array=[];var edges:Array=[]
 for i in rules._navigation_points.size():
  var v:Vector3=rules._navigation_points[i];points.append([v.x,v.y,v.z])
  for other in rules._navigation.get_point_connections(i):
   if other>i:edges.append([i,other])
 var f=FileAccess.open("res://art/navigation_021.json",FileAccess.WRITE)
 f.store_string(JSON.stringify({"map_id":"omega_island_021","sample_step":.35,"clearance":.28,"wall_epsilon":.005,"points":points,"edges":edges}));f.close()
 print("BAKED_GRAPH ",points.size()," points ",edges.size()," edges")

 world.queue_free();await process_frame;await process_frame
 quit()
