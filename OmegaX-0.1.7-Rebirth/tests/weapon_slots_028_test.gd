extends SceneTree
## 0.2.8: TODAS as armas do jogo, em TODOS os espaços, trocam com um toque de dedo.
## Bug real: a barra só conhecia as 6 armas originais. Com DMR, Escopeta Tática ou
## SMG Compacta no espaço, o toque trocava e a barra devolvia a arma anterior na hora
## (parecia que o espaço "não pegava"). Antes da correção: 30/48.
const Profile=preload("res://scripts/profile_009.gd")
const Catalog=preload("res://scripts/item_catalog_011.gd")
var passed:=0
var failed:=0
var world:Node;var battle:Node;var hud:Node;var ow:Node;var inv:RefCounted
func _initialize()->void:call_deferred("run")
func frames(n:int)->void:
 for i in n:await process_frame
func touch(index:int,at:Vector2,pressed:bool)->void:
 var e:=InputEventScreenTouch.new();e.index=index;e.position=at;e.pressed=pressed;root.push_input(e,true)
func tap(slot:int)->void:
 var c:Vector2=hud._slot_rects[slot].get_center()
 touch(0,c,true);await frames(1);touch(0,c,false);await frames(4)
func state(slot:int)->String:
 return "sel=%d ow=%s reg=%s" % [int(inv.selected),str(ow._weapon_id),str(battle.registry.get_state(2).weapon_id)]
func ok(slot:int)->bool:
 var want:=str(inv.slots[slot].id)
 return int(inv.selected)==slot and str(ow._weapon_id)==want and str(battle.registry.get_state(2).weapon_id)==want
func run()->void:
 set_meta("graphics_quality","economy");set_meta("grass_quality",0)
 root.size=Vector2i(1600,720)
 if not Profile.has_nick():Profile.create_nick("Slot3")
 root.get_node("Session").set_game_mode("battle_royale")
 world=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
 await frames(60)
 battle=world.battle
 battle.rules.phase="active"
 battle.registry.get_state(2).protected_until=1.0e9
 for id in battle.rules.actors:battle.rules.actors[id].flight_state="ground"
 var land_at:Vector3=battle.rules._landing_point(2)
 for s in 3:
  await process_frame
  battle.registry.get_state(2).position=land_at;world.player.global_position=land_at+Vector3.UP*0.2;world.player.velocity=Vector3.ZERO
 inv=battle.authority.inventories[2]
 hud=world.online_world._hud;ow=world.online_world
 var weapons:=["rifle","smg","shotgun","sniper","heavy","dmr","tactical_shotgun","compact_smg"]
 var fails:=0;var total:=0
 for w in weapons:
  for slot in 6:
   # preenche todos os espaços com outras armas, coloca 'w' no espaço testado
   var others:=weapons.filter(func(x):return x!=w)
   for i in 6:
    var id:String=w if i==slot else others[i%others.size()]
    inv.slots[i]=Catalog.make_stack(id,1);inv.slots[i].magazine=5
   inv.reserves.medium=100;inv.reserves.light=100;inv.reserves.shells=30;inv.reserves.heavy=50
   inv.selected=(slot+3)%6
   battle.authority.revision+=1;world.stage_one.publish_external_state();await frames(4)
   await tap((slot+3)%6)
   await tap(slot)
   total+=1
   if not ok(slot):
    fails+=1;print("FALHA arma=",w," espaço=",slot+1," ",state(slot))
   elif str(hud._selected_weapon)!=w:
    fails+=1;print("FALHA nome na barra arma=",w," barra=",hud._selected_weapon)
 print("RESULT weapon_slots_028 %d/%d"%[total-fails,total])
 quit(0 if fails==0 else 1)
