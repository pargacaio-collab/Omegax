extends SceneTree
## 0.2.6: toque na barra de armas como acontece num celular Android de verdade.
## O jogo roda em tela cheia (modo imersivo) e a barra fica na borda de baixo, a
## mesma faixa que o Android vigia para o gesto de "ir para a tela inicial". Se o
## dedo mexe um pouco ali, o Android toma o toque e o Godot entrega um "toque
## cancelado". Antes a troca só acontecia ao soltar normalmente, e o cancelamento
## a perdia. Também cobre o dedo que cai na fresta entre dois espaços ou logo abaixo.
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

func cancel(index:int,at:Vector2)->void:
	var e:=InputEventScreenTouch.new();e.index=index;e.position=at;e.pressed=false;e.canceled=true
	root.push_input(e,true)

func press_at(at:Vector2,finger:=0)->void:
	touch(finger,at,true);await frames(1);touch(finger,at,false);await frames(3)

func tap(slot:int,finger:=0)->void:
	touch(finger,center(slot),true);await frames(1);touch(finger,center(slot),false);await frames(3)

func selected_is(slot:int)->bool:
	var want:=str(inv.slots[slot].id)
	return int(inv.selected)==slot and (not Catalog.is_weapon(want) or (str(ow._weapon_id)==want and str(battle.registry.get_state(2).weapon_id)==want))

func run()->void:
	set_meta("graphics_quality","economy");set_meta("grass_quality",0)
	root.size=Vector2i(1600,720)
	if not Profile.has_nick():Profile.create_nick("Hotbar026")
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
	inv.slots[3]=Catalog.make_stack("mini_shield",3)
	inv.slots[4]=Catalog.make_stack("medkit",2)
	inv.reserves.medium=100;inv.reserves.light=100;inv.reserves.shells=30
	battle.authority.revision+=1;world.stage_one.publish_external_state()
	await frames(10)
	hud=world.online_world._hud;ow=world.online_world
	var mc:Node=ow._controls
	var refused_before:=0
	await tap(0);check(selected_is(0),"base: toque normal troca")
	# 1) Android cancela o toque (gesto do sistema na borda de baixo).
	touch(0,center(1),true);await frames(1);cancel(0,center(1));await frames(3)
	check(selected_is(1),"toque cancelado pelo Android ainda troca a arma")
	# 2) Com o joystick seguro, o cancelamento derruba todos os dedos de uma vez.
	touch(0,mc._rest_origin,true);await frames(1)
	touch(1,center(2),true);await frames(1);cancel(0,mc._rest_origin);cancel(1,center(2));await frames(3)
	check(selected_is(2),"cancelamento geral com o joystick seguro ainda troca")
	# 3) O dedo arrasta para cima (início do gesto) e solta longe do espaço.
	touch(0,center(0),true);await frames(1);drag(0,center(0)-Vector2(0,60));await frames(1);touch(0,center(0)-Vector2(0,60),false);await frames(3)
	check(selected_is(0),"dedo que escorrega para cima depois de encostar ainda troca")
	# 4) Fresta entre o espaço 1 e o 2: vale o espaço mais perto.
	var gap:=Vector2((hud._slot_rects[1].end.x+hud._slot_rects[2].position.x)*0.5-0.5,center(1).y)
	check(hud.hotbar_slot_at(gap)>=0,"a fresta entre dois espaços conta como toque na barra")
	await press_at(gap);check(selected_is(1),"toque na fresta troca para o espaço mais perto")
	# 5) Logo abaixo do espaço, entre ele e a borda da tela.
	var below:=Vector2(center(2).x,hud._slot_rects[2].end.y+4.0)
	await press_at(below);check(selected_is(2),"toque logo abaixo do espaço (borda da tela) troca")
	# 6) Um pouco acima do espaço, ainda fora de outro botão.
	var above:=Vector2(center(0).x,hud._slot_rects[0].position.y-5.0)
	await press_at(above);check(selected_is(0),"toque um pouco acima do espaço troca")
	# 7) A tolerância não rouba outros botões: o botão INVENTÁRIO continua dele.
	var inv_button:Rect2=hud._edit_rect
	check(hud.hotbar_slot_at(inv_button.get_center())<0,"o botão INVENTÁRIO ao lado não vira espaço da barra")
	check(hud.hotbar_slot_at(hud._slot_rects[5].end+Vector2(40,-20))<0 or hud._slot_rects[5].end.x+40>hud.size.x,"longe da barra não conta")
	# 8) Soltar o dedo depois não troca de novo nem dispara outra coisa.
	touch(0,center(1),true);await frames(1)
	check(selected_is(1),"a troca acontece já ao encostar")
	await tap(2,1)
	touch(0,center(1),false);await frames(3)
	check(selected_is(2),"soltar o primeiro dedo depois não desfaz a troca feita por outro dedo")
	# 9) Espaço vazio: o toque chega e a barra mostra que não há o que equipar.
	inv.slots[5]={};battle.authority.revision+=1;world.stage_one.publish_external_state();await frames(3)
	await tap(5)
	check(selected_is(2),"espaço vazio não troca")
	check(int(hud.get("_slot_refused_index"))==5,"espaço vazio pisca para mostrar que o toque chegou")
	# 10) Com o inventário aberto, arrastar para reorganizar continua igual.
	hud._set_inventory_open(true);await frames(2)
	touch(0,hud._slot_rects[0].get_center(),true);await frames(1)
	check(int(inv.selected)==2,"no inventário aberto, encostar não troca sozinho (é para arrastar)")
	touch(0,hud._slot_rects[0].get_center(),false);await frames(3)
	hud._set_inventory_open(false);await frames(2)
	print("RESULT hotbar_android_026 %d/%d"%[passed,passed+failed])
	quit(0 if failed==0 else 1)
