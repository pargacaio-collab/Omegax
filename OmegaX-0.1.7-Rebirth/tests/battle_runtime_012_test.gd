extends SceneTree
## Partida real acelerada: nenhum inimigo é eliminado por instrução do teste.
const Profile = preload("res://scripts/profile_009.gd")
var world: Node3D
var checks:=0
var failures:=0
var shots:=0
var pickups:=0
var opened:=0
var damage:=0
var kills:=0
var landed:Dictionary={}
var inside_chests:=0
var summary:Dictionary={}
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;push_error(label)
func _on_stage(event:Dictionary)->void:
	if event.get("kind")=="pickup":pickups+=1
	if event.get("kind")=="chest_opened":opened+=1
func _on_shot(event:Dictionary)->void:
	shots+=1
	for hit in event.get("hits",[]):
		damage+=int(hit.get("damage",0))
		if hit.get("killed",false):kills+=1
func run()->void:
	root.size=Vector2i(1280,720)
	set_meta("graphics_quality","economy")
	set_meta("grass_quality",0)
	set_meta("view_distance",120.0)
	set_meta("battle_difficulty","normal")
	if not Profile.has_nick():Profile.create_nick("Runtime012")
	root.get_node("Session").set_game_mode("battle_royale")
	world=load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	for _i in 5:await process_frame
	Engine.max_fps=0
	var battle:Node=world.battle
	battle.set_process(false)
	battle.set_physics_process(false)
	battle.shot_received.connect(_on_shot)
	battle.stage_event.connect(_on_stage)
	check(battle.rules.actors.size()==26,"Mundo real iniciou humano e25 bots.")
	var initial_chests:=int(battle.authority.chests.size())
	for step in 15000:
		# Only legal human inputs; jump and steer toward the island center.
		if battle.rules.route.jump_enabled and str(battle.rules.actors[2].flight_state)=="ship":battle.send_battle_action({"type":"jump"})
		if battle.rules.is_airborne(2):
			var position:Vector3=battle.registry.get_state(2).position
			var direction:=Vector2(-position.x,-position.z).limit_length()
			battle.send_battle_action({"type":"steer","direction":[direction.x,direction.y]})
		if battle._result_sent:
			# The player has legitimately lost and production stops local play.
			# Continue the same authority for bounded AI endgame verification only.
			battle.elapsed += .1
			battle.registry.tick(battle.elapsed)
			for event in battle.authority.step(.1,battle.elapsed):battle._stage_event(event)
			for event in battle.rules.step(.1,battle.elapsed):
				if event.kind=="bot_shot":_on_shot(event)
				elif event.kind=="stage_event":battle._stage_event(event.data)
		else:battle._process(0.1)
		for id in battle.rules.actors:
			if battle.rules.actors[id].flight_state=="ground":landed[id]=true
		if step%500==0:print("BR runtime: t=",snappedf(battle.elapsed,0.1)," alive=",battle.rules.alive_count()," landed=",landed.size()," opened=",opened," pickups=",pickups," shots=",shots," damage=",damage," kills=",kills)
		if step%2500==0:
			var pending:Array=[]
			for id in battle.rules.actors:
				var state:Dictionary=battle.registry.get_state(id)
				if state.alive:pending.append({"id":id,"position":str(state.position),"weapon":state.weapon_id,"goal":battle.rules.actors[id].goal,"kind":battle.rules.actors[id].goal_kind,"goal_id":battle.rules.actors[id].goal_id,"nav_path_size":battle.rules.actors[id].nav_path.size(),"nav_next":str(battle.rules.actors[id].nav_path[0]) if not battle.rules.actors[id].nav_path.is_empty() else "","height":world.terrain.get_height(state.position.x,state.position.z),"normal":str(world.terrain.get_normal(state.position.x,state.position.z)),"water":world.terrain.is_water(state.position.x,state.position.z),"rejected":battle.rules.actors[id].rejected_goals})
			print("BR_RUNTIME_PENDING ",JSON.stringify(pending))
		if battle.rules.phase=="finished":break
		if step%25==0:await physics_frame
	for chest in battle.authority.chests.values():
		if chest.opened:
			for building in world.settlements.get("_buildings"):
				var local: Vector3 = building.transform.affine_inverse() * chest.position
				if absf(local.x) < float(building.size.x)*0.5 and absf(local.z)<float(building.size.y)*0.5:inside_chests+=1;break
	check(landed.size()>=20,"Pouso físico real da maioria dos26 participantes.")
	check(opened>=8 and pickups>=15,"Bots abriram baús e coletaram recursos verdadeiros.")
	check(shots>=20 and damage>100,"Combate real usa munição finita e causa dano validado.")
	check(battle.rules.alive_count()<20,"Combate produziu eliminações reais, sem autokills.")
	check(battle.rules.phase=="finished" and battle.rules.alive_count()==1,"Uma partida real chega ao último sobrevivente sem autokills.")
	summary={"elapsed":battle.elapsed,"initial_chests":initial_chests,"opened":opened,"indoor_opened":inside_chests,"pickups":pickups,"shots":shots,"damage":damage,"kills":kills,"landed":landed.size(),"alive":battle.rules.alive_count(),"finished":battle.rules.phase=="finished","result":battle.get_result()}
	var actors:Array=[]
	for id in battle.rules.actors:
		var state:Dictionary=battle.registry.get_state(id)
		if not state.alive:continue
		actors.append({"id":id,"position":str(state.position),"weapon":state.weapon_id,"ammo":state.ammo,"health":state.health,"goal_kind":battle.rules.actors[id].goal_kind,"goal_id":battle.rules.actors[id].goal_id,"stuck":battle.rules.actors[id].stuck,"flight":battle.rules.actors[id].flight_state})
	summary.survivors=actors
	print("BR_RUNTIME_SUMMARY ",JSON.stringify(summary))
	var output:=FileAccess.open("/tmp/omega012-runtime-summary.json",FileAccess.WRITE)
	output.store_string(JSON.stringify(summary,"\t"));output.close()
	world.queue_free()
	for _i in 3:await process_frame
	print("Battle runtime012: ",checks-failures,"/",checks)
	quit(1 if failures else 0)
