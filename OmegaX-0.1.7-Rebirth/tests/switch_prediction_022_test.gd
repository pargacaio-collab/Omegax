extends SceneTree
## 0.2.2: a troca de arma prevista não é desfeita por um snapshot antigo da
## autoridade (servidor/anfitrião), que chega depois do toque mas foi feito antes.
const Profile=preload("res://scripts/profile_009.gd")
const Catalog=preload("res://scripts/item_catalog_011.gd")
var passed:=0
var failed:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
	if ok:passed+=1
	else:failed+=1;print("FALHA: ",label)
func frames(n:int)->void:
	for i in n:await process_frame
func run()->void:
	set_meta("graphics_quality","economy");set_meta("grass_quality",0)
	if not Profile.has_nick():Profile.create_nick("Switch022")
	root.get_node("Session").set_game_mode("battle_royale")
	var world:Node=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
	await frames(60)
	var battle:Node=world.battle
	battle.rules.phase="active"
	battle.registry.get_state(2).protected_until=1.0e9
	for id in battle.rules.actors:battle.rules.actors[id].flight_state="ground"
	var land_at: Vector3 = battle.rules._landing_point(2)
	for settle in 3:
		await process_frame
		battle.registry.get_state(2).position = land_at
		world.player.global_position = land_at + Vector3.UP * 0.2
		world.player.velocity = Vector3.ZERO
	var inv:RefCounted=battle.authority.inventories[2]
	inv.slots[0]=Catalog.make_stack("rifle",1);inv.slots[0].magazine=30
	inv.slots[1]=Catalog.make_stack("smg",1);inv.slots[1].magazine=35
	inv.selected=0
	battle.authority.revision+=1;world.stage_one.publish_external_state()
	await frames(10)
	var stage:Node=world.stage_one
	var ow:Node=world.online_world
	var stale:Dictionary=stage._state.duplicate(true)
	check(int(stale.selected)==0 and str(ow._weapon_id)=="rifle","começa com o rifle")
	check(stage.select_slot(1),"toque no espaço 2 aceito")
	check(str(ow._weapon_id)=="smg","SMG na mão logo após o toque")
	# Snapshot antigo (feito antes da troca) chegando depois do toque. Em rede a
	# troca não muda a revisão do estado, então ele tem a mesma revisão do atual.
	stale.revision=int(stage._state.get("revision",0))
	stage._on_stage_state(stale)
	await frames(2)
	check(int(stage.get_selected_slot())==1 and str(ow._weapon_id)=="smg","snapshot antigo não desfaz a troca")
	# A autoridade confirma a troca: a previsão termina.
	var confirmed:Dictionary=stale.duplicate(true);confirmed.selected=1
	stage._on_stage_state(confirmed)
	check(stage._pending_select.is_empty(),"confirmação encerra a previsão")
	# Depois disso, uma mudança real da autoridade (ex.: troca vinda do servidor) é aceita.
	var later:Dictionary=confirmed.duplicate(true);later.selected=0;later.revision=int(later.get("revision",0))+1
	stage._on_stage_state(later)
	await frames(2)
	check(int(stage.get_selected_slot())==0 and str(ow._weapon_id)=="rifle","mudança real da autoridade continua valendo")
	# Previsão vencida (autoridade nunca respondeu) não fica presa para sempre.
	check(stage.select_slot(1),"segunda troca aceita")
	stage._elapsed+=stage.PENDING_SELECT_SECONDS+0.1
	var old:Dictionary=later.duplicate(true);old.revision=int(stage._state.get("revision",0))
	stage._on_stage_state(old)
	check(stage._pending_select.is_empty() and int(stage.get_selected_slot())==0,"previsão expira e segue a autoridade")
	print("SWITCH_PREDICTION_022 ",passed,"/",passed+failed)
	quit(1 if failed else 0)
