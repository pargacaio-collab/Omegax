extends SceneTree
const Layout = preload("res://scripts/loot_layout_012.gd")
const Authority = preload("res://scripts/stage_authority_011.gd")
const Presentation = preload("res://scripts/loot_world_011.gd")
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
 checks += 1
 if not ok: failures += 1; push_error(label)
func point(a: Array) -> Vector3: return Vector3(float(a[0]),float(a[1]),float(a[2]))
func run() -> void:
 var candidates: Array = JSON.parse_string(FileAccess.get_file_as_string("res://server_backend/chest_points_012.json"))
 for candidate in candidates:
  candidate.position = point(candidate.position)
  candidate.approach = point(candidate.approach)
 var signature := ""
 var fixed: Array = []
 for match_seed in [1,2,3,1515,99991,2147483646]:
  var map := Authority.new()
  map.configure(match_seed,"battle_royale",candidates)
  var current: Array = map.snapshot(0).chests
  var encoded := JSON.stringify(current)
  if signature.is_empty(): signature = encoded; fixed = current
  check(encoded == signature,"Every chest position, id and yaw is permanent across match seeds")
  # 0.1.9: os 28 baús originais continuam; os 11 dos novos locais do mapa (kind "poi") somam 39.
  check(current.size()==39 and current.filter(func(c):return c.kind!="poi").size()==28,"Reduced chest budget is exactly28 legacy plus 11 POI chests rather than random up-to64")
 var houses := {}; var regions := {}; var kinds := {}
 for chest in fixed:
  kinds[chest.kind] = true
  if chest.kind == "house": houses[chest.house_id] = int(houses.get(chest.house_id,0))+1
  elif chest.kind != "poi": regions[chest.region] = true
 check(houses.size()==9 and houses.values().all(func(n):return n==1),"All nine houses have exactly one chest")
 check(regions.size()==9 and kinds.has("forest") and kinds.has("mountain") and kinds.has("clearing"),"Fixed outdoor points retain nine sectors and forest, summit and clearings")
 var floors: Array = JSON.parse_string(FileAccess.get_file_as_string("res://server_backend/world.json")).floors
 var aligned := true
 for chest in fixed:
  if chest.kind != "house":continue
  aligned = aligned and absf(sin(2.0*(float(chest.yaw)-float(floors[int(chest.house_id)-1].yaw))))<0.00001
 check(aligned,"Indoor chest orientation is parallel to real house walls")
 var out := "res://docs/validacao-015-p2/chests"
 DirAccess.make_dir_recursive_absolute(out)
 var file := FileAccess.open(out+"/fixed-chests.json",FileAccess.WRITE)
 file.store_string(JSON.stringify(fixed,"\t"));file.close()
 var world := Node3D.new();root.add_child(world)
 var viewer := Node3D.new();world.add_child(viewer)
 var view := Presentation.new();world.add_child(view);view.configure(null,viewer);view.set_process(false)
 view.apply_state({"seed":71,"now":0.0,"drops":[]})
 view._process(12.0)
 var stage := Authority.new();stage.configure(71,"battle_royale",[Vector3.ZERO],func(_x,_z):return 0.0)
 stage.ensure_player(1,{"alive":true,"health":100,"shield":0,"position":Vector3(0,0,-2)})
 var opened: Dictionary = stage.action(1,{"type":"open_chest","id":1},0.0)
 check(opened.ok and stage.drops.size()==4,"Real chest opening creates exactly four valid existing loot stacks")
 var state: Dictionary = stage.snapshot(1)
 view.apply_state(state)
 check(view._moving_drops.size()==4,"A presentation clock12seconds ahead cannot skip a newly received launch")
 var event: Dictionary = opened.events[0]
 view.play_event(event);view.play_event(event)
 check(view._chest_cursor==1 and view._played_chest_events.size()==1,"Duplicated chest-open event produces one burst and one sound dispatch")
 var id: int = stage.drops.keys()[0]
 var model: Node3D = view._drops[id]
 var launch_y: float = model.position.y
 view._process(0.42)
 check(model.position.y>launch_y+0.45,"Real model visibly rises out of chest along authored ballistic arc")
 view.apply_state(state)
 view._process(0.75)
 check(view._moving_drops.is_empty(),"Repeated old snapshots cannot rewind the same launch or duplicate drops")
 check(is_equal_approx(model.position.y-float(model.get_meta("ground_offset")),0.025),"Model settles on the authoritative support floor")
 check(not stage.action(1,{"type":"open_chest","id":1},2.0).ok and stage.drops.size()==4,"Opening a chest twice cannot duplicate loot")
 var reconnect := Presentation.new();world.add_child(reconnect);reconnect.configure(null,viewer);reconnect.set_process(false)
 reconnect.apply_state(stage.snapshot(1,10.0))
 check(reconnect._moving_drops.is_empty() and reconnect._played_chest_events.is_empty(),"Late join reconstructs resting loot without replaying chest FX/audio")
 check(view._chest_rings.multimesh.instance_count==6 and view._chest_sparks.multimesh.instance_count==72,"Energy uses fixed small mobile pools, no per-open particle allocation")
 view._process(1.0)
 check(not view._chest_rings.visible and not view._chest_sparks.visible,"Completed energy effects stop rendering")
 var old_path := "/workspace/Omega-X-0.1.5-Corrigido/scripts/loot_world_011.gd"
 if FileAccess.file_exists(old_path):
  var script := GDScript.new();script.source_code=FileAccess.get_file_as_string(old_path).replace("class_name LootWorld011\n","")
  check(script.reload()==OK,"Previous presentation compiles for a direct before/after reproduction")
  var old: Node3D = script.new();world.add_child(old);old.configure(null,viewer);old.set_process(false)
  old.apply_state({"seed":71,"now":0.0,"drops":[]});old._process(12.0);old.apply_state(state)
  check(old._moving_drops.is_empty(),"Before correction, the same leading clock skips all chest launch arcs")
 world.queue_free();await process_frame
 print("Chest Patch2 0.1.5: ",checks-failures,"/",checks)
 quit(1 if failures else 0)
