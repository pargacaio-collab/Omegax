extends SceneTree
const Stage = preload("res://scripts/stage_one_011.gd")
const Models = preload("res://scripts/item_models_011.gd")
const Catalog = preload("res://scripts/item_catalog_011.gd")
var _checks := 0
var _failures := 0

class LocalSession:
	extends Node
	var game_mode := "zombies"
	var peer_id := 1
	func is_in_room() -> bool: return false

class FlatTerrain:
	extends Node3D
	func get_height(_x: float,_z: float) -> float: return 0.0
	func is_water(_x: float,_z: float) -> bool: return false

class ExistingCombat:
	extends Node
	var _weapon_id := "rifle"
	var _ammo := 30
	var health := 100
	var shield := 0
	func get_health() -> int: return health
	func get_shield() -> int: return shield
	func apply_stage_vitals(hp: int, armor: int) -> void:
		health = hp
		shield = armor
	func select_weapon(id: String) -> void: _weapon_id = id
	func stop_emote() -> void: pass
	func is_local_alive() -> bool: return health > 0
	func apply_enemy_damage(amount: int) -> void: health = maxi(0,health-amount)

class ExistingWorld:
	extends Node3D
	var player: Node3D
	var controls: Node
	var terrain: Node3D
	var settlements: Node
	var zombie_world: Node
	var camera_rig: Node


func _initialize() -> void:
	call_deferred("_run")


func check(value: bool, caption: String) -> void:
	_checks += 1
	if not value:
		_failures += 1
		push_error(caption)


func _run() -> void:
	if AudioServer.get_bus_index("SFX") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count-1,"SFX")
	var world := ExistingWorld.new()
	world.player = Node3D.new()
	world.terrain = FlatTerrain.new()
	world.add_child(world.player)
	world.add_child(world.terrain)
	root.add_child(world)
	var session := LocalSession.new()
	root.add_child(session)
	var online := ExistingCombat.new()
	world.add_child(online)
	var stage := Stage.new()
	world.add_child(stage)
	stage.configure(world,session,online)
	check(stage.get_slots().size() == 6 and stage.get_selected_slot() == 1,"Controlador usa inventário real da partida.")
	check(stage.get_ammo_reserve("rifle") == 90 and stage.take_reload_ammo("rifle",5) == 5,"Integração retira reserva real na recarga.")
	check(stage.get_ammo_reserve("rifle") == 85,"Reserva atualizada é apresentada ao HUD.")
	stage.authority.inventories[1].add_item(Catalog.make_stack("mini_shield",3))
	stage._publish_local()
	var mini: int = stage.authority.inventories[1].find_item("mini_shield")
	stage.select_slot(mini)
	check(not stage.is_busy(),"Selecionar um consumível não inicia uso acidental.")
	stage.use_slot(mini)
	check(stage.is_busy() and is_instance_valid(stage._held_item),"Usar inicia a animação e um modelo original de garrafa.")
	stage.cancel_action()
	check(not stage.is_busy() and stage._held_item == null and stage.get_slots()[mini].count == 3,"Interromper remove a pose/objeto e preserva a pilha.")
	stage.use_slot(mini)
	stage._process(2.05)
	check(online.shield == 25 and stage.get_slots()[mini].count == 2,"Aplicação após o tempo alimenta vida/escudo reais do combate.")
	stage.authority.states[1].shield = 80
	stage._publish_local()
	check(stage.absorb_damage(100) and online.health == 80 and online.shield == 0,"Controlador processa o dano uma única vez, escudo primeiro.")
	stage.record_magazine("rifle",7)
	stage.authority.inventories[1].add_item(Catalog.make_stack("rifle"))
	stage._publish_local()
	stage._state.selected = 1
	stage.authority.inventories[1].selected = 1
	online._ammo = 7
	stage.select_slot(3)
	check(stage.get_weapon_magazine("rifle") == 30 and stage.authority.inventories[1].slots[1].magazine == 7,"Duas armas iguais conservam carregadores por slot.")
	stage.record_magazine("rifle",12)
	check(stage.authority.inventories[1].slots[1].magazine == 7 and stage.authority.inventories[1].slots[3].magazine == 12,"Disparo atualiza somente a instância selecionada.")
	for id in Catalog.ITEMS:
		var mesh := Models.mesh_for(id)
		check(mesh != null and mesh.get_surface_count() == 1,"Modelo de loot compartilha uma superfície: "+str(id))
	var cached := Models.mesh_for("mini_shield")
	check(cached == Models.mesh_for("mini_shield"),"Instâncias de itens compartilham a mesma geometria.")
	check(stage.presentation._glows.multimesh.instance_count == 128 and stage.presentation._fx.multimesh.instance_count == 72,"Brilhos/partículas usam pools de tamanho limitado.")
	stage.presentation.apply_state({"now":0.0,"chests":[{"id":999,"position":[-3,0,0],"opened":true}],"drops":[],"grenades":[]})
	var opened: Node3D = stage.presentation._chests[999]
	var lid: Node3D = opened.get_node("Lid")
	check((lid.global_transform*Vector3(0,0.06,-0.71)).y > 1.0,"Tampa aberta sobe atrás da dobradiça, sem atravessar o fundo.")
	var wall := StaticBody3D.new()
	wall.position = Vector3(1.0,1.0,0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.15,2.0,4.0)
	shape.shape = box
	wall.add_child(shape)
	world.add_child(wall)
	await physics_frame
	await physics_frame
	stage.authority.inventories[1].add_item(Catalog.make_stack("grenade",2))
	stage.authority.action(1,{"type":"throw_grenade","direction":[1,0,0]},stage._elapsed)
	stage.authority.step(0.1,stage._elapsed+0.1)
	var grenade: Dictionary = stage.authority.grenades.values()[0]
	check(grenade.velocity.x < 0 and grenade.position.x < 1.0,"Arremesso colide e rebate em uma parede física real da Godot.")
	world.queue_free()
	session.queue_free()
	await process_frame
	await create_timer(0.35,true).timeout
	print("Loot runtime 0.1.1: ",_checks-_failures,"/",_checks," verificações aprovadas.")
	quit(1 if _failures else 0)
