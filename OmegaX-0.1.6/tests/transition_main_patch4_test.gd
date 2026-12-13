extends SceneTree
## Toques reais nos botões conectados às transições da própria cena main.
## Eliminações são fixtures para abrir a interface, não uma partida natural.
const Profile = preload("res://scripts/profile_009.gd")
var checks:=0
var failures:=0
var world:Node3D
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;push_error(label)
func frames(count:int=3)->void:
 for index in count:await process_frame
func tap(button:Button)->void:
 var at:=button.get_global_rect().get_center()
 var press:=InputEventScreenTouch.new();press.index=21;press.position=at;press.pressed=true
 root.push_input(press,true)
 var release:=InputEventScreenTouch.new();release.index=21;release.position=at;release.pressed=false
 root.push_input(release,true)
func scenario(spectating:bool,replay:bool)->void:
 var session:Node=root.get_node("Session")
 session.set_game_mode("battle_royale")
 world=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
 await frames(3)
 var bridge:Node=world.battle
 bridge.set_process(false);bridge.rules.phase="active";bridge.elapsed=49.0
 for id in bridge.rules.actors:
  bridge.rules.actors[id].flight_state="ground"
  bridge.registry.get_state(id).protected_until=0.0
 var at:Vector3=world.terrain.get_spawn_position()
 bridge.registry.get_state(2).position=at
 world.player.global_position=at;world.player.set_flight_state("ground",at)
 var ui:Control
 if spectating:
  bridge.registry.damage_player(2,100,bridge.elapsed,100001)
  bridge._process(.11);world.spectator._process(1.1)
  ui=world.match_ui._spectator_overlay
 else:
  for id in bridge.rules.actors:
   if int(id)!=2:bridge.eliminate(int(id),"transition_fixture",2)
  bridge._process(.11)
  ui=world.match_ui._results
 await frames(3)
 check(ui.visible,"Interface real visível para tocar: "+str([spectating,replay]))
 var button:Button=ui._replay if replay else ui._lobby
 check(not button.disabled,"Ação real habilitada conforme regra do modo")
 tap(button)
 var before:=world.get_instance_id()
 var deadline:=Time.get_ticks_msec()+40000
 var reached:=false
 while Time.get_ticks_msec()<deadline:
  await process_frame
  if current_scene==null:continue
  if replay and current_scene.scene_file_path=="res://scenes/main.tscn" and current_scene.get_instance_id()!=before:
   if bool(current_scene.get("_prepared_for_gameplay")) and root.get_node_or_null("LoadingOverlay010")==null:reached=true;break
  elif not replay and current_scene.scene_file_path=="res://scenes/launcher.tscn":reached=true;break
 check(reached,"Botão troca cena real sem usar objeto/viewport removido: "+str([spectating,replay]))
 if replay and reached:
  check(current_scene.battle.rules.actors.size()==26 and current_scene._result.is_empty(),"Replay cria uma autoridade nova com26participantes sem resultado antigo")
 if current_scene!=null:current_scene.queue_free()
 await frames(4)
func run()->void:
 root.size=Vector2i(1280,720);root.content_scale_size=root.size
 Input.emulate_mouse_from_touch=false
 set_meta("graphics_quality","economy");set_meta("grass_quality",0)
 if not Profile.has_nick():Profile.create_nick("TouchTransitions")
 await scenario(true,false)
 await scenario(true,true)
 await scenario(false,false)
 await scenario(false,true)
 print("TransitionMainPatch4: ",checks-failures,"/",checks)
 quit(1 if failures else 0)
