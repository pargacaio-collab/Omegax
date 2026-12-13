extends SceneTree
## Main-scene loading clock and the same authoritative route used online.
const Profile = preload("res://scripts/profile_009.gd")
const Coast = preload("res://scripts/coastline_012.gd")
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;push_error(label)
func run()->void:
 root.size=Vector2i(1280,720)
 set_meta("graphics_quality","economy");set_meta("grass_quality",0)
 if not Profile.has_nick():Profile.create_nick("ShipPatch4")
 root.get_node("Session").set_game_mode("battle_royale")
 var world:Node3D=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
 await process_frame
 var bridge:Node=world.battle
 bridge.set_process(false);bridge.set_physics_process(false);world.player.set_physics_process(false)
 world.flight.set_process(false);world.flight.set_physics_process(false)
 world.set_meta("loading_visuals",true)
 var origin:Vector3=bridge.rules.route.start
 for frame in 2400:world.flight._process(1.0/60.0)
 # A autoridade roda um tick antes de o teste congelá-la; o relógio visual
 # fica preso ao último carimbo dela durante todo o carregamento.
 check(world.flight._render_server_time<=world.flight._last_server_time+0.02 and world.flight._last_server_time<0.2,"Carregamento simulado40s não avança relógio visual da autoridade parada")
 check(world.flight.ship.global_position.distance_to(origin)<.01,"Nave continua na entrada mesmo após carregamento longo")
 world.set_meta("loading_visuals",false)
 world.flight._process(1.0/60.0)
 check(world.flight.ship.global_position.distance_to(origin)<.01,"Primeiro quadro liberado não salta para o fim do mapa")
 var rules:RefCounted=bridge.rules
 rules.storm.stop(0)
 for id in rules.actors:rules.actors[id].next_think=INF
 var now:=0.0
 var automatic_count:=0
 var auto_point:=Vector3.INF
 var largest_ship_step:=0.0
 var previous:Vector3=world.flight.ship.global_position
 var exited:=false
 for index in 600:
  now+=.1
  bridge.registry.tick(now)
  var events:Array=rules.step(.1,now)
  for event in events:
   if event.kind=="jumped" and int(event.player)==2 and bool(event.get("automatic",false)):
    automatic_count+=1;auto_point=Vector3(event.position[0],event.position[1],event.position[2])
  world.flight.apply_snapshot(rules.snapshot(now,2))
  for frame in 6:
   # Offline, o relógio nativo da nave avança no passo físico (como no jogo).
   world.flight._physics_process(1.0/60.0)
   world.flight._process(1.0/60.0)
   var point:Vector3=world.flight.ship.global_position
   largest_ship_step=maxf(largest_ship_step,point.distance_to(previous));previous=point
  if rules.actors[2].flight_state!="ship":exited=true
 check(automatic_count==1 and exited,"Participante que não toca salta automaticamente exatamente uma vez")
 check(auto_point.is_finite() and Coast.contains(auto_point.x,auto_point.z,17.9),"Salto obrigatório acontece sobre terra antes do oceano")
 check(rules.phase=="active" and world.flight.ship.visible,"Nave vazia permanece visível em movimento após o transporte")
 check(world.flight.ship.global_position.distance_to(rules.route.end)>60.0,"Nave atravessa a borda da rota sem parar ou retornar")
 check(largest_ship_step<.8,"Trajetória contínua durante entrada, auto-salto e partida: "+str(largest_ship_step))
 check(world.camera_rig._transport_enabled==false,"Câmera se desprende da nave no salto obrigatório")
 var final_time:float=rules._flight_started_at+(origin.distance_to(rules.route.end)+float(rules.route.departure_distance))/float(rules.config.ship_speed)+.1
 rules.step(.1,final_time)
 var final_snapshot:Dictionary=rules.snapshot(final_time,2)
 check(not final_snapshot.route.ship_visible,"Autoridade remove nave somente após distância além do horizonte")
 world.flight.apply_snapshot(final_snapshot)
 check(not world.flight.ship.visible,"Cliente segue remoção da nave da autoridade")
 check(final_snapshot.route.drop_position is Array,"Posição de salto obrigatório é serializável e compartilhada")
 print("SHIP_PATCH4_STATS ",JSON.stringify({"automatic_count":automatic_count,"max_step":largest_ship_step,"drop":str(auto_point),"despawn_at":final_time}))
 world.queue_free();await process_frame;await process_frame;await create_timer(.1).timeout
 print("ShipPatch4: ",checks-failures,"/",checks)
 quit(1 if failures else 0)
