extends SceneTree
const Authority = preload("res://scripts/stage_authority_011.gd")
const Catalog = preload("res://scripts/item_catalog_011.gd")
const Loot = preload("res://scripts/loot_world_011.gd")
const Gun = preload("res://scripts/simple_gun.gd")
const Ui = preload("res://scripts/match_ui_009.gd")
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func visual_bottom(node: Node3D) -> float:
 var lowest:=INF
 var meshes:Array=node.find_children("*","MeshInstance3D",true,false)
 if node is MeshInstance3D:meshes.append(node)
 for mesh_node in meshes:
  var mesh_instance:MeshInstance3D=mesh_node
  if mesh_instance.mesh==null or not mesh_instance.is_visible_in_tree():continue
  var box:=mesh_instance.get_aabb()
  for corner in 8:
   lowest=minf(lowest,(mesh_instance.global_transform*box.get_endpoint(corner)).y)
 return lowest
func check(ok: bool,label: String) -> void:
 checks+=1
 if not ok: failures+=1;push_error(label)
func run() -> void:
 root.size=Vector2i(1280,720)
 var stage := Authority.new()
 stage.configure(31012,"zombies",[],func(_x,_z):return 10.0)
 var frequencies := {}
 for item in Catalog.AMMO_DROPS:frequencies[item]=0
 var emitted := 0
 for index in 10000:
  stage.drops.clear()
  var events := stage.on_zombie_killed({"id":index+1,"position":[3,12.4,7]},"shotgun")
  if events.is_empty():continue
  emitted+=1
  var drop:Dictionary=stage.drops.values()[0]
  frequencies[drop.item]+=1
  if not is_equal_approx(float(drop.position.y),10.025): failures+=1
 check(emitted>6000 and emitted<6400,"Chance de drop finita preservada em62%, independente da arma")
 check(frequencies.size()==5,"Zumbis deixam os cinco calibres existentes mesmo com escopeta equipada")
 for item in frequencies:
  check(absf(float(frequencies[item])/emitted-.2)<.025,"Chance uniforme de20% entre os drops: "+item)
 var last:Dictionary=stage.drops.values()[0] if not stage.drops.is_empty() else {}
 stage.drops.clear()
 stage._spawn_drop(Catalog.make_stack("ammo_shells",8),Vector3(1,18,1),0,Vector3(1,18,1))
 check(is_equal_approx(float(stage.drops.values()[0].position.y),10.025),"Y do evento de morte/cabeça nunca permanece como altura do item")
 var roof := Authority.new()
 roof.configure(31,"zombies",[],func(_x,_z):return 10.0,func(from,to):
  return {"position":Vector3(from.x,12,from.z),"normal":Vector3.UP} if from.y>12 and to.y<12 else {})
 roof._spawn_drop(Catalog.make_stack("ammo_light",40),Vector3(4,13.5,7),0,Vector3(4,13.5,7))
 check(is_equal_approx(float(roof.drops.values()[0].position.y),12.025),"Superfície sólida abaixo do alvo tem prioridade sobre terreno inferior")
 var world:=Node3D.new();root.add_child(world)
 var player:=Node3D.new();world.add_child(player)
 var presentation:=Loot.new();world.add_child(presentation);presentation.configure(null,player)
 stage._spawn_drop(Catalog.make_stack("rifle"),Vector3(3,12,2),0,Vector3(3,12,2))
 presentation.apply_state({"now":10,"drops":stage.snapshot(0).drops})
 presentation._refresh_details()
 for id in presentation._drops:
  # 0.1.5+: armas no chão são modelos com várias peças; mede a base visível de todas.
  var model:Node3D=presentation._drops[id]
  check(absf(visual_bottom(model)-10.025)<.002,"A base visível do item repousa no chão: "+str(model.name))
  var prior:=model.position
  presentation._time+=3.75;presentation._refresh_details()
  check(model.position.is_equal_approx(prior),"Loot assentado não continua flutuando/balançando verticalmente")
 var gun:SimpleGun=Gun.new();world.add_child(gun);gun.set_viewmodel(true)
 for skin in Gun.HAND_PALETTES:
  gun.set_skin(skin)
  var hand:MeshInstance3D=gun._hands.get_node("RightHand")
  var arm:MeshInstance3D=gun._hands.get_node("RightForearm")
  check((hand.material_override as StandardMaterial3D).albedo_color.is_equal_approx(Gun.HAND_PALETTES[skin].hand),"Cor da mão deriva do palette real: "+skin)
  check((arm.material_override as StandardMaterial3D).albedo_color.is_equal_approx(Gun.HAND_PALETTES[skin].arm),"Cor da manga/braço deriva da skin: "+skin)
  if skin in ["martin","tuneco"]:check(hand.has_node("FingerlessGlove"),"Luva sem dedos do traje preservada: "+skin)
  gun.set_weapon("shotgun")
  check(gun.get_cosmetics().skin==skin,"Troca de arma mantém identificação da mão: "+skin)
 var other:SimpleGun=Gun.new();world.add_child(other);other.set_skin("tuneco")
 var material:Material=other._hands.get_node("RightForearm").material_override
 gun.set_skin("maino")
 check((material as StandardMaterial3D).albedo_color.is_equal_approx(Gun.HAND_PALETTES.tuneco.arm),"Trocar skin local não recolore as mãos de outra réplica")
 set_meta("game_mode","battle_royale")
 var ui:Control=Ui.new();root.add_child(ui)
 ui.configure(null,null,null,null);ui._place()
 for index in 5:ui._on_feed({"kind":"kill","killer":"Hunter"+str(index),"victim":"Rival"+str(index)})
 check(ui._feed.size()==3,"Feed BR conserva somente três eliminações recentes")
 check(ui._feed_panel.get_theme_stylebox("panel") is StyleBoxEmpty,"Feed BR não mantém o painel escuro opaco")
 check(ui._feed_panel.size.y<65 and ui._feed_panel.size.x<450,"Feed discreto não cobre grande parte da visão")
 check(ui._feed_label.text.contains("Hunter4") and ui._feed_label.text.contains("Rival4"),"Feed preserva autor e vítima reais")
 ui._time=6.25;ui._process(.3)
 check(ui._feed.is_empty() and not ui._feed_panel.visible,"Mensagens saem após seis segundos em vez de permanecer sobre a visão")
 print("PATCH3_AMMO_DISTRIBUTION ",JSON.stringify(frequencies)," emitted=",emitted)
 ui.queue_free();world.queue_free();await process_frame;await process_frame
 print("Loot/mãos/feed Patch3: ",checks-failures,"/",checks)
 quit(1 if failures else 0)
