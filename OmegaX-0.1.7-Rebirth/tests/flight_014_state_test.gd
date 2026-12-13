extends SceneTree
const PlayerScene = preload("res://scenes/player.tscn")
const CameraScene = preload("res://scenes/camera_rig.tscn")
const Controls = preload("res://scripts/mobile_controls.gd")
const Presentation = preload("res://scripts/flight_presentation_012.gd")
const BR = preload("res://network/battle_royale_rules_012.gd")
const Rooms = preload("res://network/room_registry.gd")
const Stage = preload("res://scripts/stage_authority_011.gd")
class FlatTerrain extends CartoonTerrain:
 func get_height(_x: float, _z: float) -> float: return 0.0
 func get_normal(_x: float, _z: float) -> Vector3: return Vector3.UP
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
 checks += 1
 if not ok: failures += 1; push_error(label)
func fixture() -> Dictionary:
 var registry := Rooms.new()
 registry.configure(func(_x,_z):return 0.0,func(a,b):return a.distance_to(b))
 var room: Dictionary = registry.create_room(2,0)
 var stage := Stage.new()
 stage.configure(1401,"battle_royale",[Vector3.ZERO],func(_x,_z):return 0.0)
 var rules := BR.new()
 rules.configure(registry,stage,str(room.code),1401,"normal",{"height":func(_x,_z):return 0.0,"blocked":func(a,b):return a.distance_to(b),"safe":func(x,z):return absf(x)<270 and absf(z)<270})
 rules.start(0,[2],1); rules.storm.stop(0)
 return {"rules":rules,"registry":registry}
func run() -> void:
 var manual := fixture()
 manual.rules.step(.1,9.0)
 var now := 9.057
 var direction: Vector3 = (manual.rules.route.end-manual.rules.route.start).normalized()
 var true_origin: Vector3 = manual.rules.route.start+direction*(now-manual.rules._flight_started_at)*14.0
 check(manual.rules.action(2,{"type":"jump"},now).ok,"Manual exit accepted between authority ticks")
 check(manual.registry.get_state(2).position.distance_to(true_origin)<.001,"Manual exit uses the current ship origin")
 var automatic := fixture()
 now=automatic.rules._flight_started_at+automatic.rules.route.start.distance_to(automatic.rules.route.drop_position)/14.0+.071
 automatic.rules.step(.1,now)
 check(automatic.rules.actors[2].flight_state=="fall","Automatic eject occurs once past the safe threshold")
 check(automatic.registry.get_state(2).position.distance_to(automatic.rules.route.position)<.001,"Automatic eject never returns to a historical threshold position")
 var world := Node3D.new();root.add_child(world)
 var terrain := FlatTerrain.new();world.add_child(terrain)
 var floor := StaticBody3D.new();world.add_child(floor)
 var shape := BoxShape3D.new();shape.size=Vector3(160,1,160)
 var collision := CollisionShape3D.new();collision.shape=shape;collision.position.y=-.5;floor.add_child(collision)
 var controls := Controls.new();root.add_child(controls)
 var player: FlatPlayer = PlayerScene.instantiate();world.add_child(player)
 var camera: OrbitCamera = CameraScene.instantiate();world.add_child(camera)
 player.configure(controls,camera,terrain);camera.configure(player,terrain)
 player.set_physics_process(false)
 player.set_flight_state("ship",Vector3(0,80,0),Vector3.ZERO,true)
 var visual := Presentation.new();world.add_child(visual);visual.set_process(false);visual.set_physics_process(false)
 visual._world=world;visual._player=player;visual.glider=Node3D.new();world.add_child(visual.glider)
 visual.ship=Node3D.new();world.add_child(visual.ship);visual._ship_target=Vector3(10,80,0)
 var physical_before := player.global_position
 visual._process(1.0/60.0)
 check(player.global_position==physical_before,"Render presentation never writes the physical passenger transform")
 player.set_transport_target(visual.ship);player._physics_flight(1.0/60.0)
 check(player.global_position==visual.ship.global_position,"Only the player's physics step moves the passenger")
 player.set_flight_state("fall",player.global_position,Vector3.DOWN,true)
 check(player.get_flight_phase_name()=="JUMPING","Leaving the ship enters JUMPING")
 for frame in 17:player._physics_process(1.0/60.0)
 check(player.get_flight_phase_name()=="FREEFALL","JUMPING advances to FREEFALL without a new snapshot")
 physical_before=player.global_position
 player.set_flight_state("ground",Vector3(player.global_position.x,0,player.global_position.z))
 check(player.flight_state=="fall" and player.global_position==physical_before,"An early authority landing cannot close flight or teleport a body in mid-air")
 player.global_position.y=.1;player.velocity=Vector3.DOWN
 player.set_physics_process(true)
 for frame in 60:
  await physics_frame
  if player.flight_state=="ground":break
 check(player.flight_state=="ground" and player.is_on_floor(),"Physical collision owns the actual landing")
 check(player.get_flight_phase_name()=="LANDING","Contact enters LANDING before GROUNDED")
 physical_before=player.global_position
 player.set_flight_state("fall",physical_before+Vector3.UP*3,Vector3.DOWN)
 check(player.flight_state=="ground" and player.global_position==physical_before,"An old airborne packet cannot reopen a landed body")
 player.set_flight_state("ground",physical_before)
 for frame in 25:await physics_frame
 check(not player._awaiting_landing_ack and player.get_flight_phase_name()=="GROUNDED","Ground acknowledgement releases the latch and finishes LANDING")
 print("Flight014State: ",checks-failures,"/",checks)
 controls.queue_free();world.queue_free();await process_frame
 quit(1 if failures else 0)
