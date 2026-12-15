extends SceneTree
## 0.2.1: troca de arma pelo inventário nunca "morre" e o botão GRANADA lança
## o tipo de granada que o jogador escolheu (comum ou de impulso).
const Profile=preload("res://scripts/profile_009.gd")
const Catalog=preload("res://scripts/item_catalog_011.gd")
var passed:=0
var failed:=0
var world:Node
var battle:Node
var hud:Node
var ow:Node
var inv:RefCounted

func _initialize()->void:call_deferred("run")

func check(ok:bool,label:String)->void:
	if ok:passed+=1
	else:failed+=1;print("FALHA: ",label)

func touch(index:int,at:Vector2,pressed:bool)->void:
	var e:=InputEventScreenTouch.new();e.index=index;e.position=at;e.pressed=pressed
	root.push_input(e,true)

func drag(index:int,at:Vector2)->void:
	var e:=InputEventScreenDrag.new();e.index=index;e.position=at
	root.push_input(e,true)

func frames(n:int)->void:
	for i in n:await process_frame

func center(slot:int)->Vector2:
	return hud._slot_rects[slot].get_center()

func tap(slot:int,finger:=0)->void:
	touch(finger,center(slot),true);await frames(1);touch(finger,center(slot),false);await frames(3)

func selected_is(slot:int)->bool:
	var want:=str(inv.slots[slot].id)
	return int(inv.selected)==slot and (not Catalog.is_weapon(want) or (str(ow._weapon_id)==want and str(battle.registry.get_state(2).weapon_id)==want))

func run()->void:
	set_meta("graphics_quality","economy");set_meta("grass_quality",0)
	if not Profile.has_nick():Profile.create_nick("Switch021")
	root.get_node("Session").set_game_mode("battle_royale")
	world=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
	await frames(60)
	battle=world.battle
	battle.rules.phase="active"
	battle.registry.get_state(2).protected_until=1.0e9
	for id in battle.rules.actors:battle.rules.actors[id].flight_state="ground"
	# 0.2.1: o jogador começa sobre a rota da nave; põe em terra firme para o oceano não eliminá-lo.
	var land_at: Vector3 = battle.rules._landing_point(2)
	battle.registry.get_state(2).position = land_at
	for settle in 3:
		await process_frame
		battle.registry.get_state(2).position = land_at
		world.player.global_position = land_at + Vector3.UP * 0.2
		world.player.velocity = Vector3.ZERO
	await frames(1)
	inv=battle.authority.inventories[2]
	inv.slots[0]=Catalog.make_stack("rifle",1);inv.slots[0].magazine=30
	inv.slots[1]=Catalog.make_stack("smg",1);inv.slots[1].magazine=35
	inv.slots[2]=Catalog.make_stack("shotgun",1);inv.slots[2].magazine=6
	inv.slots[3]=Catalog.make_stack("grenade",2)
	inv.slots[4]=Catalog.make_stack("impulse_grenade",2)
	inv.reserves.medium=100;inv.reserves.light=100;inv.reserves.shells=30
	battle.authority.revision+=1;world.stage_one.publish_external_state()
	await frames(10)
	hud=world.online_world._hud;ow=world.online_world
	var mu:Node=world.get_node("HUD/MatchUI009")
	# 1) Toques normais e com outro dedo segurado (mover/atirar).
	var seq:=[0,1,2,0,2,1]
	var ok:=true
	for slot in seq:
		await tap(slot)
		ok=ok and selected_is(slot)
	check(ok,"toques simples trocam de arma")
	ok=true
	for slot in seq:
		touch(1,Vector2(hud.size.x*0.85,hud.size.y*0.45),true)
		await tap(slot,2)
		touch(1,Vector2(hud.size.x*0.85,hud.size.y*0.45),false);await frames(1)
		ok=ok and selected_is(slot)
	check(ok,"troca com outro dedo segurando a tela")
	# 2) Soltura perdida durante pausa não trava os próximos toques.
	touch(0,center(1),true);await frames(1)
	paused=true;touch(0,center(1),false);await frames(1);paused=false;await frames(1)
	check(hud._pointer_actions.is_empty(),"soltar durante a pausa limpa o ponteiro do HUD")
	await tap(2);check(selected_is(2),"troca funciona depois da pausa")
	# 3) Soltura perdida pelo sistema (mesmo índice pressiona de novo).
	touch(0,center(0),true);await frames(1)
	await tap(1);check(selected_is(1),"novo toque com o mesmo dedo não é engolido")
	# 4) Dedo escorrega um pouco para fora do espaço ao soltar.
	touch(0,center(0),true);await frames(1)
	var edge:Vector2=center(0)+Vector2(hud._slot_rects[0].size.x*0.5+8,0)
	touch(0,edge,false);await frames(3)
	check(selected_is(0),"toque que escorrega na borda ainda troca")
	# 5) MatchUI com toque preso não engole o HUD.
	mu._touch_id=0
	await tap(2);check(selected_is(2) and mu._touch_id==-99,"toque preso da tela de partida é descartado")
	# 6) Inventário aberto: toque lento que vira 'arrastar' e volta ao mesmo espaço seleciona.
	hud._set_inventory_open(true);await frames(2)
	var from:Vector2=center(1)
	touch(0,from,true);await frames(1)
	hud._drag_started-=0.5
	drag(0,from+Vector2(12,0));await frames(1)
	check(hud._dragging,"arrasto iniciado no inventário")
	touch(0,from+Vector2(12,0),false);await frames(3)
	check(int(inv.selected)==1 and str(inv.slots[1].id)=="smg","toque lento no inventário seleciona a arma")
	hud._set_inventory_open(false);await frames(2)
	# 7) Granada: sem escolha lança a comum; segurando a de impulso lança a de impulso.
	var stage:Node=world.stage_one
	await tap(0)
	check(stage.grenade_choice()=="grenade","sem escolha, a granada comum vem primeiro")
	check(hud._grenade_caption().begins_with("GRANADA") or hud._grenade_caption().begins_with("GRENADE"),"botão mostra GRANADA")
	await tap(4)
	check(stage.grenade_choice()=="impulse_grenade","segurando a de impulso, o botão escolhe impulso")
	check(hud._grenade_caption().begins_with("IMPULS"),"botão mostra IMPULSO")
	await tap(0)
	check(selected_is(0) and stage.grenade_choice()=="impulse_grenade","voltar para a arma lembra a granada escolhida")
	var before:int=battle.authority.grenades.size()
	hud._activate_action("stage:grenade")
	await frames(2)
	var thrown:Array=battle.authority.grenades.values().filter(func(g):return str(g.item)=="impulse_grenade")
	check(battle.authority.grenades.size()==before+1 and thrown.size()==1,"GRANADA lança a de impulso escolhida")
	check(stage.grenade_count("impulse_grenade")==1 and stage.grenade_count("grenade")==2,"gastou só a de impulso")
	await tap(3)
	hud._activate_action("stage:grenade");await frames(2)
	check(stage.grenade_count("grenade")==1 and stage.grenade_count("impulse_grenade")==1,"segurando a comum, lança a comum")
	# Acabou a escolhida: cai para a outra disponível.
	await tap(4)
	hud._activate_action("stage:grenade");await frames(2)
	check(stage.grenade_count("impulse_grenade")==0 and stage.grenade_choice()=="grenade","sem a de impulso, volta para a comum")
	print("RESULT input_switch_grenade_021 %d/%d"%[passed,passed+failed])
	quit(0 if failed==0 else 1)
