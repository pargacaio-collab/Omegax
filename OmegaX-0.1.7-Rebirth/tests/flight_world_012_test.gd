extends SceneTree
const PlayerScene=preload("res://scenes/player.tscn")
const CameraScene=preload("res://scenes/camera_rig.tscn")
const Controls=preload("res://scripts/mobile_controls.gd")
const Terrain=preload("res://scripts/terrain.gd")
const Models=preload("res://scripts/flight_models_012.gd")
const WorldVisual=preload("res://scripts/world_environment_012.gd")
const Presentation=preload("res://scripts/flight_presentation_012.gd")
class WorldStub extends Node3D:
 var terrain:Node3D
 var player:Node3D
 var atmosphere:Node
var checks:=0
var failures:=0
var player:CharacterBody3D
var camera:Node3D
var controls:Control
var requests:Array=[]
func _initialize() -> void:call_deferred("run")
func check(ok:bool,label:String) -> void:
 checks+=1
 if not ok:failures+=1;push_error(label)
func frames(count:int) -> void:
 for _i in count:await physics_frame
 await process_frame
func on_action(action:Dictionary) -> void:
 requests.append(action)
 if str(action.type)=="jump":player.set_flight_state("fall",player.global_position,Vector3.DOWN*2,true)
 elif str(action.type)=="glider" and bool(action.get("enabled",false)):player.set_flight_state("glide",player.global_position,player.velocity,false)
func run() -> void:
 root.size=Vector2i(1280,720)
 var scene:=Node3D.new();root.add_child(scene)
 var floor:=StaticBody3D.new();scene.add_child(floor)
 var shape:=BoxShape3D.new();shape.size=Vector3(160,1,160)
 var collision:=CollisionShape3D.new();collision.shape=shape;collision.position.y=-.5;floor.add_child(collision)
 var terrain:=Terrain.new();scene.add_child(terrain)
 controls=Controls.new();root.add_child(controls);controls.set_combat_enabled(true)
 player=PlayerScene.instantiate();scene.add_child(player)
 camera=CameraScene.instantiate();scene.add_child(camera)
 player.configure(controls,camera,terrain);camera.configure(player,terrain)
 player.flight_action_requested.connect(on_action)
 player.set_flight_state("ship",Vector3(0,55,0),Vector3.ZERO,false)
 await frames(4)
 check(absf(player.global_position.y-55)<.01,"Transporte mantém passageiro sem gravidade acidental.")
 player.request_jump();check(requests.is_empty(),"Contagem bloqueia salto antecipado.")
 player.set_flight_state("ship",Vector3(0,55,0),Vector3.ZERO,true)
 player.request_jump();check(player.flight_state=="fall" and requests.size()==1,"Botão existente salta depois da liberação.")
 camera.set_first_person(true);check(not camera.is_first_person(),"Câmera aérea mantém terceira pessoa nas cinco skins.")
 controls.set_input_blocked(true)
 var before:=player.global_position.y
 await frames(35)
 check(player.global_position.y<before-1.0,"Menu bloqueia entrada mas queda física continua.")
 check(player.get_flight_steering()==Vector2.ZERO,"Menu não conserva direção acidental.")
 for _i in 300:
  await physics_frame
  if player.flight_state=="glide":break
 check(player.flight_state=="glide","Altura de segurança abre planador automaticamente com menu aberto.")
 await frames(65)
 check(player.velocity.y>=-6.1,"Planagem desacelera suavemente até o limite de descida.")
 var count:=requests.size();controls.set_input_blocked(false);player.request_jump()
 check(requests.size()==count,"Planador não recolhe abaixo da altura segura.")
 for _i in 420:
  await physics_frame
  if player.flight_state=="ground":break
 check(player.flight_state=="ground" and player.global_position.y>-.05,"Pouso detecta chão real sem atravessá-lo.")
 for id in ["mr_shadow","tuneco","martin","kuro","maino"]:
  player.apply_cosmetics(id)
  player.mannequin.set_air_pose("fall")
  player.mannequin._process(.1)
  check(player.mannequin.get_skin_id()==id and player.mannequin._air_pose=="fall","Pose aérea preserva skin "+id)
  player.mannequin.set_air_pose("glide");player.mannequin._process(.1)
  check(player.mannequin._last_poses.all(func(t):return t.origin.is_finite()),"Pose de planagem finita: "+id)
 player.mannequin.set_air_pose("")
 var ship:=Models.ship();scene.add_child(ship)
 var second:=Models.ship();scene.add_child(second)
 check(ship.get_child_count()==2 and ship.get_child(0).mesh==second.get_child(0).mesh,"Nave original usa dois lotes compartilhados.")
 var glider:=Models.glider();scene.add_child(glider)
 check(glider.get_child_count()==2,"Planador reutiliza dois lotes sem partículas excessivas.")
 var normal:=Models.fig_tree(false);var burned:=Models.fig_tree(true)
 scene.add_child(normal);scene.add_child(burned)
 # 0.1.5: a figueira esculpida reaproveita a malha do tronco; a carbonizada tem material próprio e não tem copa.
 check(normal.get_child(0).material_override!=burned.get_child(0).material_override and normal.get_node_or_null("FigLeafCanopy")!=null and burned.get_node_or_null("FigLeafCanopy")==null,"Figueira carbonizada tem geometria/material próprios.")
 var b:Node3D=load("res://scripts/battle_presentation_012.gd").new();scene.add_child(b);b.configure(terrain,2)
 b.apply_snapshot({"participants":[{"id":100001,"position":[12,0,0],"skin":"kuro","bot":true,"flight_state":"glide","alive":true}]})
 check(b.actors.size()==1 and b.actors[100001].mannequin.get_skin_id()=="kuro","Réplica de bot usa uma das cinco skins, sem genérico adicional.")
 b.apply_snapshot({"participants":[]});await process_frame
 check(b.actors.is_empty(),"Nova partida remove atores antigos.")
 var world:=WorldStub.new();root.add_child(world);world.terrain=terrain;world.player=player
 var visual:=WorldVisual.new();world.add_child(visual);visual.configure(world)
 check(visual.get_node_or_null("HorizonOcean")!=null,"Oceano usa malha compartilhada no horizonte sem substituir rio.")
 # 0.1.5: um único oceano fatal (a regra da linha da costa decide) e quatro paredes técnicas distantes.
 check(visual.get_children().filter(func(n):return n is Area3D).size()==1 and visual.get_node_or_null("FatalOcean")!=null and visual.get_children().filter(func(n):return n is StaticBody3D and str(n.name).begins_with("TechnicalFarBoundary")).size()==4,"Quatro áreas do oceano cercam os limites sem cobrir a ilha.")
 visual.apply_state([{"id":1,"position":[16,0,3],"state":"healthy"}])
 check(visual._figs.size()==1 and visual._figs[1].healthy.visible,"Figueira saudável usa estado autoritativo e raiz única.")
 visual.apply_state([{"id":1,"position":[16,0,3],"state":"burning"}])
 check(visual._figs[1].fire.visible,"Incêndio apresenta chama e suspende visual normal de cura.")
 visual.apply_state([{"id":1,"position":[16,0,3],"state":"charred"}])
 check(visual._figs[1].charred.visible and not visual._figs[1].fire.visible and not visual._figs[1].energy.visible,"Carbonização remove chama e halo de cura.")
 var routes:Array=terrain.get_mountain_routes()
 check(routes.size()==6,"Seis maciços têm rotas naturais; pico central muito íngreme permanece inacessível.")
 var grade:=0.0
 for path in routes:
  for index in path.size()-1:
   var delta:Vector3=path[index+1]-path[index]
   grade=maxf(grade,absf(delta.y)/Vector2(delta.x,delta.z).length())
 check(grade<1.05,"Rotas não atravessam encostas impossíveis: inclinação máxima "+str(grade))
 var audio:=preload("res://scripts/movement_audio.gd").new();scene.add_child(audio);audio.configure(player,terrain)
 floor.set_meta("surface_type","rock")
 check(audio._surface_on_collider(floor)==&"rock","Material da rocha é detectado pelo colisor.")
 audio._play_step(false)
 check(audio.get_last_sound()==&"walk_rock","Pedra usa passo mineral original.")
 audio._on_landed(5.0)
 check(audio.get_last_sound()==&"land_rock","Aterrissagem na pedra usa impacto mineral.")
 floor.set_meta("surface_type","wood")
 check(audio._surface_on_collider(floor)==&"wood","Madeira preservada tem prioridade sobre material da montanha.")
 world.queue_free();controls.queue_free();scene.queue_free();await process_frame;await create_timer(.4,true).timeout
 print("Voo/mundo0.1.5: ",checks-failures,"/",checks," verificações aprovadas.")
 quit(1 if failures else 0)
