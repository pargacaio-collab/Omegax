extends SceneTree
const Cosmetics = preload("res://scripts/cosmetic_catalog.gd")
const BR = preload("res://network/battle_royale_rules_012.gd")
const Rooms = preload("res://network/room_registry.gd")
const Stage = preload("res://scripts/stage_authority_011.gd")
const Items = preload("res://scripts/item_catalog_011.gd")
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)
func make_battle(bots: int, seed_value := 1201) -> Dictionary:
	var registry := Rooms.new()
	registry.configure(func(_x,_z): return 0.0,func(from,to): return from.distance_to(to))
	var joined: Dictionary = registry.create_room(2,0)
	var stage := Stage.new()
	var points: Array = []
	for x in 5:
		for z in 5:points.append(Vector3(x*25-50,0,z*25-50))
	stage.configure(seed_value,"battle_royale",points,func(_x,_z): return 0.0)
	var battle := BR.new()
	battle.configure(registry,stage,str(joined.code),seed_value,"hard",{"height":func(_x,_z): return 0.0,"blocked":func(from,to): return from.distance_to(to),"safe":func(x,z): return absf(x)<270 and absf(z)<270})
	battle.start(0,[2],bots)
	return {"registry":registry,"stage":stage,"battle":battle}
func tick(fixture: Dictionary, now: float, delta := 0.1) -> Array:
	fixture.registry.tick(now)
	fixture.stage.step(delta,now)
	return fixture.battle.step(delta,now)
func ground_all(fixture: Dictionary) -> void:
	fixture.battle.phase="active"
	fixture.battle.route.progress=1.0
	for id in fixture.battle.actors:
		fixture.battle.actors[id].flight_state="ground"
		fixture.registry.get_state(id).position=Vector3(180,0.05,180)
func run() -> void:
	var f:=make_battle(25)
	var battle:RefCounted=f.battle
	check(battle.actors.size()==26 and battle.alive_count()==26,"Partida real começa com humano e25bots.")
	var appearances:Dictionary={}
	var empty_inventory:=true
	for id in battle.actors:
		appearances[battle.actors[id].skin]=true
		var state:Dictionary=f.registry.get_state(id)
		empty_inventory=empty_inventory and state.health==100 and state.shield==0 and state.weapon_id=="" and state.ammo==0
		for slot in f.stage.inventories[id].slots:empty_inventory=empty_inventory and slot.is_empty()
		for reserve in f.stage.inventories[id].reserves.values():empty_inventory=empty_inventory and reserve==0
	check(appearances.size()==Cosmetics.SKINS.size(),"Bots usam todas as skins existentes.")
	check(empty_inventory,"Todos começam100HP,0escudo,semarmas/consumíveis/munição.")
	battle._sync_bot_magazine(100001)
	check(f.stage.inventories[100001].slots[0].is_empty(),"Sincronizar arma vazia preserva slot realmente vazio.")
	check(not battle.action(2,{"type":"jump"},0).ok,"Não permite saltar antes da contagem.")
	var before:Vector3=battle.route.position
	battle.step(0.1,6)
	check((battle.route.position as Vector3).distance_to(before)>1 and not battle.route.jump_enabled,"Nave percorre rota enquantocontagemcorre.")
	battle.step(0.1,9)
	check(battle.route.jump_enabled and battle.action(2,{"type":"jump"},9).ok,"Contagem libera salto uma única vez.")
	check(not battle.action(2,{"type":"jump"},9).ok,"Salto duplicado rejeitado.")
	check(not battle.action(2,{"type":"steer","direction":[NAN,0]},9).ok,"Direção nãofinita rejeitada.")
	check(battle.action(2,{"type":"steer","direction":[0.2,0.3]},9).ok,"Direção aérea válida aceita.")
	check(not battle.validate_motion(2,Vector3(9000,8000,9000),9),"Pacote de previsão não teleporta passageiro.")
	check(not battle.can_attack(2),"Não permite combate na queda.")
	var state:Dictionary=f.registry.get_state(2)
	state.position=Vector3(0,20,0)
	battle.actors[2].velocity=Vector3(0,-36,0)
	battle.step(0.1,9.1)
	check(battle.actors[2].flight_state=="glide" and float(battle.actors[2].velocity.y)>-36.0 and float(battle.actors[2].velocity.y)<-4.0,"Planador abre automaticamente na altura segura.")
	check(not battle.action(2,{"type":"glider","enabled":false},9.1).ok,"Planador não recolhe perigosamentepertodochão.")
	state.position=Vector3(0,0.1,0)
	battle.step(0.1,9.2)
	check(battle.actors[2].flight_state=="ground" and state.position.y>=0,"Pouso alcança solo sematravessar.")
	check(battle.can_attack(2),"Pouso libera combate.")
	var snapshot:Dictionary=battle.snapshot(9.2,2)
	check(snapshot.participants.size()==26 and snapshot.flight_config.auto_glide_height==30,"Snapshot contém participantes eregras aéreas compartilhadas.")
	state.position=Vector3(0,20,0)
	battle.actors[2].flight_state="fall"
	check(not battle.action(2,{"type":"land","position":[0,20,0]},9.3).ok,"Confirmação forjada sem apoio físico é recusada.")
	state.position=Vector3(0,.05,0)
	check(battle.action(2,{"type":"land","position":[0,.05,0]},9.4).ok and battle.actors[2].flight_state=="ground","Colisão prevista válida recebe confirmação autoritativa de pouso.")
	var landing_events:int=battle._events.size()
	check(battle.action(2,{"type":"land","position":[0,.05,0]},9.4).ok and battle._events.size()==landing_events,"Reenvio do pouso é idempotente e não repete evento.")
	state.motion=2
	check(int(battle.snapshot(9.4,2).participants[0].motion)==2,"Snapshot BR transmite movimento terrestre real de amigos.")
	var copy:Dictionary=snapshot.duplicate(true)
	copy.participants.clear()
	check(battle.actors.size()==26,"Snapshot público não altera participantes.")
	# Fatal ocean bypasses HP/shield and emits one elimination.
	state.shield=100
	state.protected_until=1000
	check(battle.eliminate(2,"ocean",10) and not state.alive and state.health==0,"Oceano elimina mesmo com escudo eproteção.")
	check(not battle.eliminate(2,"ocean",10) and battle.result_for(2).placement==26,"Eliminação idempotente e colocação correta.")
	check(not f.registry.request_respawn(2,1001),"Battle Royale não permite renascimento indevido.")
	for id in battle.actors:
		if id!=100001:battle.eliminate(int(id),"test_combat",11)
	var ending:Array=battle.step(0.1,11)
	check(battle.phase=="finished" and battle.result_for(100001).victory,"Último sobrevivente recebe resultado de vitória.")
	var finals:=0
	for event in ending:
		if event.kind=="match_finished":finals+=1
	check(finals==1 and battle.step(0.1,12).is_empty(),"Fim de partida e recompensa são emitidos só uma vez.")
	check(not battle.can_attack(100001),"Combate bloqueado depois do resultado.")
	check(not battle.eliminate(100001,"ocean",12) and f.registry.get_state(100001).alive,"Resultado terminal preserva o vencedor contra eliminação tardia.")
	var id_before:String=battle.match_id
	battle.start(20,[2],25)
	check(battle.actors.size()==26 and battle.match_id!=id_before and battle.alive_count()==26,"Reinício remove atores antigos e cria nova partida.")
	battle.cleanup()
	check(f.registry.members_for(2).size()==1 and battle.actors.is_empty(),"Saída limpa bots sem removerhumano.")
	await test_real_bot_resources()
	await test_real_bot_reload_and_use()
	await test_grenade_and_air_safety()
	await test_navigation_and_capacity()
	await test_roof_exit_and_peaceful_reload()
	print("Battle Royale0.1.5: ",checks-failures,"/",checks," verificações aprovadas.")
	quit(1 if failures else 0)
func test_real_bot_resources() -> void:
	var f:=make_battle(2,1202)
	ground_all(f)
	var bot:=100001
	f.registry.get_state(bot).position=Vector3(0,0.05,0)
	f.registry.get_state(2).position=Vector3(20,0.05,0)
	f.stage.chests={1:{"id":1,"position":Vector3(2,0,0),"opened":false}}
	var opened:=false
	var picked:=false
	var shot:=false
	for index in 150:
		var now:=float(index)*0.1
		var events:=tick(f,now)
		for event in events:
			if event.kind=="stage_event":
				opened=opened or event.data.kind=="chest_opened"
				picked=picked or event.data.kind=="pickup"
			shot=shot or event.kind=="bot_shot"
	check(opened and f.stage.chests[1].opened,"Bot abre baú real pelamesmaautoridade.")
	check(picked,"Bot coleta itens reais seminventá-los.")
	check(shot and f.registry.get_state(2).health<100,"Bot equipado mira e causa dano validado pelo registro.")
	var blocked:=make_battle(1,1203)
	ground_all(blocked)
	blocked.registry.get_state(100001).position=Vector3.ZERO
	blocked.registry.get_state(2).position=Vector3(10,0,0)
	blocked.battle._callbacks.blocked=func(_from,_to):return 0.0
	check(blocked.battle._nearest_hostile(100001,100).is_empty(),"Bot não detecta inimigos através deparedes.")
	f.battle.cleanup();blocked.battle.cleanup()
	await process_frame
func test_real_bot_reload_and_use() -> void:
	var f:=make_battle(2,1204)
	ground_all(f)
	var bot:=100001
	var state:Dictionary=f.registry.get_state(bot)
	state.position=Vector3.ZERO
	state.yaw=-PI/2 # Resource/reload assertions begin with the enemy visibly ahead.
	f.registry.get_state(2).position=Vector3(20,0.05,0)
	var inventory:RefCounted=f.stage.inventories[bot]
	var weapon:Dictionary=Items.make_stack("rifle")
	weapon.magazine=1
	inventory.add_item(weapon)
	inventory.reserves.medium=5
	var reloaded:=false
	for index in 45:
		tick(f,float(index)*0.1)
		reloaded=reloaded or (inventory.reserves.medium==0 and state.ammo>0)
	check(reloaded,"Bot recarrega retirando apenas as cinco balas possuídas.")
	check(inventory.reserves.medium==0,"Reserva do bot permanece finita.")
	var heal:=make_battle(1,1205)
	ground_all(heal)
	var healing:Dictionary=heal.registry.get_state(bot)
	healing.position=Vector3.ZERO
	healing.health=40
	heal.registry.get_state(2).position=Vector3(200,0.05,200)
	var supplies:RefCounted=heal.stage.inventories[bot]
	supplies.add_item(Items.make_stack("medkit",1))
	supplies.add_item(Items.make_stack("big_shield",1))
	var used_medkit:=false
	for index in 150:
		var events:=tick(heal,float(index)*0.1)
		for event in events:
			if event.kind=="stage_event" and event.data.kind=="consume_started":used_medkit=used_medkit or event.data.item=="medkit"
	check(used_medkit and healing.health==100 and supplies.find_item("medkit")<0,"Bot usa kitpossui duração e recuperaHPreal.")
	check(healing.shield==50 and supplies.find_item("big_shield")<0,"Bot usa escudo verdadeiro apósficarseguro.")
	f.battle.cleanup();heal.battle.cleanup()
	await process_frame

func test_grenade_and_air_safety() -> void:
	var f:=make_battle(1,1206)
	ground_all(f)
	f.battle.config.bot_grenade_chance=1.0
	var bot:=100001
	var state:Dictionary=f.registry.get_state(bot)
	state.position=Vector3.ZERO
	state.yaw=-PI/2 # Resource/reload assertions begin with the enemy visibly ahead.
	f.registry.get_state(2).position=Vector3(20,0.05,0)
	var inventory:RefCounted=f.stage.inventories[bot]
	check(not inventory.permanent_tool and not inventory.has_weapon("melee"),"BR não concede ferramenta implícita ao começar vazio.")
	inventory.add_item(Items.make_stack("rifle"))
	inventory.add_item(Items.make_stack("grenade",1))
	var thrown:=false
	var exploded:=false
	for index in 50:
		var now:=float(index)*0.1
		f.registry.tick(now)
		for event in f.stage.step(0.1,now):
			if event.kind=="explosion":exploded=true
		for event in f.battle.step(0.1,now):
			if event.kind=="stage_event" and event.data.kind=="grenade_thrown":thrown=true
	check(thrown and inventory.find_item("grenade")<0,"Bot arremessa granada real e consome a posse.")
	check(exploded and f.stage.grenades.is_empty(),"Granada do bot simula fusível e explode uma única vez.")
	f.battle.cleanup()
	var alone:=make_battle(0,1207)
	ground_all(alone)
	alone.battle.step(0.1,10)
	check(not alone.battle.has_opponents() and alone.battle.phase!="finished","Sala sem oponentes não fabrica vitória nem XP.")
	alone.battle.cleanup()
	await process_frame

func test_navigation_and_capacity() -> void:
	var f:=make_battle(1,1208)
	var wall:=AABB(Vector3(-1,-2,-5),Vector3(2,5,10))
	f.battle._callbacks.blocked=func(from:Vector3,to:Vector3):
		var intersection:Variant=wall.intersects_segment(from,to)
		return from.distance_to(intersection) if intersection is Vector3 else from.distance_to(to)
	f.battle._callbacks.nav_points=[Vector3(-3,.05,-6),Vector3(3,.05,-6)]
	f.battle._build_navigation()
	var path:PackedVector3Array=f.battle._find_navigation_path(Vector3(-4,.05,0),Vector3(4,.05,0))
	var clear:=not path.is_empty()
	var previous:=Vector3(-4,.05,0)
	for point in path:
		clear=clear and f.battle._navigation_segment(previous,point)
		previous=point
	check(path.size()>=3 and clear,"Rota AStar usa múltiplos pontos para contornar parede sem atravessá-la.")
	var inventory:RefCounted=f.stage.inventories[100001]
	for item in ["rifle","smg","shotgun","sniper","heavy","medkit"]:inventory.add_item(Items.make_stack(item))
	check(not f.battle._can_receive(inventory,"grenade"),"Bot não insiste em coletar item que não cabe no inventário.")
	f.battle.cleanup()
	await process_frame

func test_roof_exit_and_peaceful_reload()->void:
	var f:=make_battle(1,1209)
	ground_all(f)
	var bot:=100001
	var state:Dictionary=f.registry.get_state(bot)
	state.position=Vector3(0,5.05,0)
	var roof:=AABB(Vector3(-2,4,-2),Vector3(4,1,4))
	f.battle._callbacks.blocked=func(from:Vector3,to:Vector3):
		var hit:Variant=roof.intersects_segment(from,to)
		return from.distance_to(hit) if hit is Vector3 else from.distance_to(to)
	check(is_equal_approx(f.battle._support_height(0,0,5.05),5.0),"Sonda física reconhece telhado acima do piso interno.")
	for _i in 3:
		if f.battle.actors[bot].flight_state=="ground":f.battle._move_bot(bot,Vector3.ZERO,.25)
	check(f.battle.actors[bot].flight_state=="fall" and state.position.y>4.9,"Bot sai da beirada do telhado por queda física sem atravessar teto.")
	f.battle.cleanup()
	var reload_fixture:=make_battle(1,1210)
	ground_all(reload_fixture)
	var inventory:RefCounted=reload_fixture.stage.inventories[bot]
	var weapon:Dictionary=Items.make_stack("shotgun")
	weapon.magazine=0
	inventory.add_item(weapon)
	inventory.reserves.shells=5
	reload_fixture.registry.get_state(bot).position=Vector3.ZERO
	reload_fixture.registry.get_state(2).position=Vector3(200,.05,200)
	for index in 50:tick(reload_fixture,float(index)*.1)
	check(reload_fixture.registry.get_state(bot).ammo==5 and inventory.reserves.shells==0,"Bot recarrega sem inimigo visível usando somente reserva possuída.")
	reload_fixture.battle.cleanup()
	await process_frame
