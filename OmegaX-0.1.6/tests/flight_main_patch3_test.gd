extends SceneTree
## Cena real com autoridade10Hz, física60Hz e comandos durante toda a descida.
const Profile = preload("res://scripts/profile_009.gd")
const RemoteScene = preload("res://scenes/remote_player.tscn")
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;push_error(label)
func run()->void:
 root.size=Vector2i(1280,720)
 set_meta("graphics_quality","economy");set_meta("grass_quality",0);set_meta("view_distance",120)
 if not Profile.has_nick():Profile.create_nick("FlightPatch3")
 root.get_node("Session").set_game_mode("battle_royale")
 var world:Node3D=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
 await process_frame
 Engine.max_fps=0
 var player:Node3D=world.player
 var bridge:Node=world.battle
 var jumped:=false
 var saw_fall:=false
 var saw_glide:=false
 var saw_ground:=false
 var airborne_again:=0
 var maximum_step:=0.0
 var maximum_fall:=0.0
 var maximum_drift:=0.0
 var first_ground:=-1.0
 var steps:=0
 var previous:Vector3=player.global_position
 var prior_state:=str(player.flight_state)
 var start:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-start<48000:
  await physics_frame
  steps+=1
  var flight:=str(player.flight_state)
  if not jumped and bool(bridge.rules.route.get("jump_enabled",false)) and Vector2(player.global_position.x,player.global_position.z).length()<220.0:
   player.request_jump();jumped=true
  if flight in ["fall","glide"]:
   saw_fall=saw_fall or flight=="fall";saw_glide=saw_glide or flight=="glide"
   # Genuine mobile movement state; the production flight presentation forwards
   # steering packets and the authority advances independently at10Hz.
   var at:Vector3=player.global_position
   var toward:=Vector3(-at.x,0,-at.z).normalized()
   if Vector2(at.x,at.z).length()<65:toward=Vector3.ZERO
   var local:=Basis(Vector3.UP,world.camera_rig.get_movement_yaw()).inverse()*toward
   world.controls.move_vector=Vector2(local.x,local.z)
   if prior_state in ["fall","glide"]:maximum_step=maxf(maximum_step,player.global_position.distance_to(previous))
   maximum_fall=maxf(maximum_fall,-player.velocity.y)
   maximum_drift=maxf(maximum_drift,player.global_position.distance_to(bridge.registry.get_state(2).position))
   if saw_ground:airborne_again+=1
  if jumped and flight=="ground":
   world.controls.move_vector=Vector2.ZERO
   if not saw_ground:first_ground=bridge.elapsed
   saw_ground=true
   if bridge.elapsed-first_ground>2.0:break
  if not world.online_world.is_local_alive():break
  previous=player.global_position;prior_state=flight
 check(jumped and saw_fall and saw_glide,"Nave, salto, queda e planador executados no fluxo real")
 check(saw_ground,"Colisão física real chega ao pouso")
 check(airborne_again==0,"Nenhum snapshot aéreo ressuscita a queda depois do pouso")
 check(not player._awaiting_landing_ack and bridge.rules.actors[2].flight_state=="ground","Autoridade confirma o pouso previsto e libera latch")
 check(maximum_step<0.9,"Trajetória física sem salto de posição maior0.9m: "+str(maximum_step))
 check(maximum_fall<=18.01,"Queda configurada limitada18m/s: "+str(maximum_fall))
 check(maximum_drift<8.0,"Previsão acompanha autoridade dentro do limite de pouso: "+str(maximum_drift))
 var remote:Node3D=RemoteScene.instantiate();world.add_child(remote)
 remote.set_process(false);remote.set_flight_state("fall",false);remote.set_flight_motion(Vector3(3,-24,0));remote.set_snapshot(Vector3(10,100,10),0,3,100,true,1)
 for i in 60:remote._process(1.0/60.0)
 var predicted:Vector3=remote.global_position
 for i in 120:remote._process(1.0/60.0)
 check(predicted.distance_to(remote.global_position)<.01,"Perda de pacotes para previsão no horizonte, não atravessa casas indefinidamente")
 check(remote.global_position.y>94.9,"Sem pacote novo réplica não cai60metros")
 var at_before:Vector3=remote.global_position
 remote.set_snapshot(Vector3(11,90,10),0,3,100,true,1);remote._process(1.0/60.0)
 check(remote.global_position.distance_to(at_before)<.8,"Retorno do pacote recupera trajetória suavemente")
 print("FLIGHT_PATCH3_MAIN ",JSON.stringify({"steps":steps,"elapsed":bridge.elapsed,"jumped":jumped,"fall":saw_fall,"glide":saw_glide,"ground":saw_ground,"airborne_again":airborne_again,"max_step":maximum_step,"max_fall":maximum_fall,"max_drift":maximum_drift}))
 world.queue_free();await process_frame;await process_frame
 print("FlightMainPatch3: ",checks-failures,"/",checks)
 quit(1 if failures else 0)
