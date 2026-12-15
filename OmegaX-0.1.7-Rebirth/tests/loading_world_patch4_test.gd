extends SceneTree
## Fluxo real: loading.tscn -> main.tscn, sem mostrar HUD incompleto.
const Loader = preload("res://scripts/scene_loader.gd")
const Profile = preload("res://scripts/profile_009.gd")
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;push_error(label)
func run()->void:
 root.size=Vector2i(1280,720)
 var ultra := "--ultra" in OS.get_cmdline_user_args()
 set_meta("graphics_quality","ultra" if ultra else "economy");set_meta("grass_quality",5 if ultra else 0)
 if not Profile.has_nick():Profile.create_nick("LoadingPatch3")
 root.get_node("Session").set_game_mode("battle_royale")
 var before:=Time.get_ticks_msec()
 check(Loader.go(self,"res://scenes/main.tscn")==OK,"Carregador abre cena existente")
 var saw_overlay:=false
 var saw_held:=false
 var held_correctly:=true
 while Time.get_ticks_msec()-before<90000:
  await process_frame
  var overlay:=root.get_node_or_null("LoadingOverlay010")
  saw_overlay=saw_overlay or overlay!=null
  if current_scene!=null and "battle" in current_scene:
   var world:Node3D=current_scene
   if world.battle!=null and world.get_meta("loading_visuals",false):
    saw_held=true
    held_correctly=held_correctly and world.battle.elapsed==0 and not world.battle.is_physics_processing()
   if world.get("_prepared_for_gameplay") and overlay==null:break
 var world:Node3D=current_scene
 check(saw_overlay and saw_held and held_correctly,"Tela opaca e nave solo parada durante preparação procedural")
 check(world.battle._configured and world.battle.rules!=null and world.battle.rules.actors.size()==26,"Autoridade real criada sem falhas de compilação")
 check(world._prepared_for_gameplay,"Preparação finaliza antes de liberar partida")
 check(world.match_ui.minimap.is_map_ready(),"Minimapa completo ao mostrar HUD")
 check(world.grass.is_initial_prepared(),"Área inicial pronta sem bloquear toda a ilha")
 check(not world.controls.input_blocked and world.battle.is_physics_processing(),"Controles e nave liberados somente ao concluir")
 var fast_ready_ms:=Time.get_ticks_msec()-before
 var stats:Dictionary=world.grass.get_preload_stats()
 check(fast_ready_ms<15000,"Área inicial é liberada sem esperar os25s da ilha completa")
 # 0.1.6+: a ilha inteira não é mais preenchida durante o voo (atrasava o
 # quadro físico); só a vista atual e a próxima célula, sob demanda, abaixo.
 check(not stats.ready and stats.initial_ready,"Restante da ilha fica em preparação distribuída, sem bloquear a nave")
 var before_jobs:=int(stats.background_builds)
 world.battle.set_physics_process(false);world.player.set_physics_process(false)
 # A área à frente ganha prioridade e é preparada sob orçamento durante o voo.
 world.grass.set_aerial_view(false)
 for point in [Vector3(-160,0,-160),Vector3(160,0,160),Vector3(100,0,-100),Vector3(-100,0,100)]:
  world.player.global_position=point
  world.grass._queue_near_priority(point)
  while not world.grass._priority_keys.is_empty():world.grass._process_background(1500)
  world.grass._refresh()
  while world.grass.get_pending_chunk_count()>0:world.grass._refresh()
 check(int(world.grass.get_preload_stats().background_builds)>before_jobs,"Áreas seguintes são preparadas em tarefas limitadas")
 check(stats.bytes<90000000,"Cache de grama abaixo de90MB mesmo com limites móveis")
 print("LOADING_PATCH3_STATS ",JSON.stringify(stats)," ready_ms=",fast_ready_ms," total_ms=",Time.get_ticks_msec()-before)
 world.queue_free();await process_frame;await process_frame
 print("LoadingPatch4: ",checks-failures,"/",checks)
 quit(1 if failures else 0)
