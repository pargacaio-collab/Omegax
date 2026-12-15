extends SceneTree
const Rooms = preload("res://network/room_registry.gd")
const Stage = preload("res://scripts/stage_authority_011.gd")
const Battle = preload("res://network/battle_royale_rules_012.gd")
const Items = preload("res://scripts/item_catalog_011.gd")
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;push_error(label)
func height(_x:float,_z:float)->float:return 0.0
func blocked(a:Vector3,b:Vector3)->float:return a.distance_to(b)
func run()->void:
 var rooms:=Rooms.new();rooms.configure(height,blocked)
 var room:Dictionary=rooms.create_room(2,0)
 var stage:=Stage.new();stage.configure(303,"battle_royale",[Vector3(20,0,0)],height)
 var rules:=Battle.new();rules.configure(rooms,stage,str(room.code),303,"normal",{"height":height,"blocked":blocked})
 rules.start(0,[2],1)
 var bot:=100001
 var actor:Dictionary=rules.actors[bot]
 var state:Dictionary=rooms.get_state(bot)
 var inventory:RefCounted=stage.inventories[bot]
 inventory.add_item(Items.make_stack("melee"),0)
 state.position=Vector3(0,.05,0);actor.flight_state="ground"
 stage.chests={1:{"id":1,"position":Vector3(20,.025,0),"opened":false}}
 rules._now=10
 rules._tick_bot(bot,.1,10)
 check(actor.goal_kind=="chest" and actor.goal_id==1,"Só ferramenta corpo a corpo não bloqueia busca por arma")
 check(actor.move_intent and state.position.x>.3,"Bot com ferramenta realmente se desloca ao loot")
 var first:Vector3=actor.move_target
 for tick in 10:
  rules._now=10+tick*.1
  rules._tick_bot(bot,.1,rules._now)
 check(actor.move_target==first,"Destino útil permanece estável entre decisões")
 check(state.position.x>4.0 and absf(state.position.z)<.001,"Progresso real sem vagar ou girar no espaço livre")
 rules.cleanup()
 print("BotGoalPatch3: ",checks-failures,"/",checks)
 quit(1 if failures else 0)
