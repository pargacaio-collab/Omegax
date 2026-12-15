extends SceneTree
## 0.2.3: a barra de itens não depende de nenhum bloqueio que possa ficar preso no
## meio da partida (chat, mapa, painéis, botões que encostam nela).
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
	if not Profile.has_nick():Profile.create_nick("Hotbar023")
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
	var mu:Node=world.get_node("HUD/MatchUI009")
	var mc:Node=ow._controls
	await tap(0);check(selected_is(0),"base: toque troca")
	# 1) Bloqueio geral dos controles preso (ex.: algum evento não liberou).
	mc.set_input_blocked(true)
	await tap(1);check(selected_is(1),"bloqueio preso dos controles não mata a barra")
	await tap(2);check(selected_is(2),"segundo toque com bloqueio preso")
	mc.set_input_blocked(false)
	# 2) Chat com foco (teclado aberto) também não trava a troca.
	mu.set_chat_visible(true);mu._chat_input.grab_focus();mu._update_input_block();await frames(2)
	await tap(0);check(selected_is(0),"com o chat em foco a barra ainda troca")
	mu.set_chat_visible(false);await frames(2)
	await tap(1);check(selected_is(1),"chat fechado: troca normal")
	# 3) Botão de ação (COLETAR/USAR) posto em cima da barra num HUD personalizado.
	var saved_rect:Rect2=hud._action_rects["consume"]
	await tap(3) # escudo na mão: botão USAR aparece
	check(hud._stage_action_visible("consume"),"USAR visível com o escudo na mão")
	hud._action_rects["consume"]=hud._slot_rects[1].grow(4)
	await tap(1);check(selected_is(1),"botão encostado na barra não rouba o toque do espaço")
	hud._action_rects["consume"]=saved_rect
	# 4) Controle da camada da partida encostado na barra não engole o toque.
	var stats_button:Control=null
	for control in mu._interactive:
		if control is BaseButton and control.is_visible_in_tree(): stats_button=control;break
	if stats_button!=null:
		var old_pos:=stats_button.global_position
		stats_button.global_position=hud._slot_rects[2].position
		check(mu._ui_at(center(2)),"controle movido para cima da barra (cenário de HUD personalizado)")
		await tap(2);check(selected_is(2),"controle da partida por cima da barra não engole a troca")
		stats_button.global_position=old_pos
	# 5) Dedo preso na camada da partida.
	mu._touch_id=5
	await tap(0);check(selected_is(0),"dedo preso na camada da partida não engole a barra")
	mu._touch_id=-99
	# 6) Painel de verdade por cima (mapa grande): aí a barra espera, como deve.
	mu.minimap.set_expanded(true);mu._update_input_block();await frames(2)
	await tap(1);check(selected_is(0),"com o mapa grande aberto o toque é do mapa")
	mu.minimap.set_expanded(false);mu._update_input_block();await frames(2)
	await tap(1);check(selected_is(1),"mapa fechado: troca volta na hora")
	# 7) Morto: a barra não age.
	hud._alive=false
	mc.set_input_blocked(true)
	check(not hud._hotbar_open(),"morto: barra fechada")
	hud._alive=true;mc.set_input_blocked(false)
	# 8) Vários toques seguidos com outro dedo segurando durante bloqueio preso.
	mc.set_input_blocked(true)
	var ok:=true
	for slot in [0,2,1,0]:
		touch(1,Vector2(hud.size.x*0.3,hud.size.y*0.6),true)
		await tap(slot,2)
		touch(1,Vector2(hud.size.x*0.3,hud.size.y*0.6),false);await frames(1)
		ok=ok and selected_is(slot)
	check(ok,"com bloqueio preso e outro dedo na tela, todas as trocas funcionam")
	mc.set_input_blocked(false)
	print("RESULT hotbar_touch_023 %d/%d"%[passed,passed+failed])
	quit(0 if failed==0 else 1)
