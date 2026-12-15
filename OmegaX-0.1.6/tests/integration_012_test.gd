extends SceneTree
const Profile = preload("res://scripts/profile_009.gd")
const Items = preload("res://scripts/item_catalog_011.gd")
var failures := 0
var checks := 0
var world: Node3D
var session: Node
func _initialize() -> void: call_deferred("run")
func check(ok: bool, text: String) -> void:
	checks += 1
	if not ok: failures += 1; push_error(text)
func frames(count: int=3) -> void:
	for _i in count: await process_frame
func spawn(mode: String) -> void:
	session.set_game_mode(mode)
	world=load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	await frames()
func dispose() -> void:
	paused=false
	world.queue_free()
	await frames()
func run() -> void:
	root.size=Vector2i(1280,720)
	set_meta("graphics_quality","economy")
	set_meta("grass_quality",0)
	set_meta("view_distance",120.0)
	session=root.get_node("Session")
	if not Profile.has_nick(): Profile.create_nick("Integration012")
	await spawn("explore")
	check(is_instance_valid(world.world_environment),"Oceano/figueiras integrados ao mundo real")
	check(world.world_rules.figs.size()>0,"Figueiras válidas no terreno")
	var points: Array=world.stage_one._chest_points()
	var houses:=0
	var forests:=0
	for item in points:
		if item.kind=="house":houses+=1
		if item.kind=="forest":forests+=1
	check(houses>0 and forests>0,"Candidatos reais de casas e florestas")
	print("Candidatos:",points.size()," interiores:",houses," florestas:",forests," baúsativos:",world.stage_one.authority.chests.size())
	var json_points: Array=[]
	for candidate in points:
		var item: Dictionary=candidate.duplicate(true)
		var at: Vector3=item.position
		item.position=[at.x,at.y,at.z]
		json_points.append(item)
	var output:=FileAccess.open("/tmp/omega-patch3-integration-chestpoints.json",FileAccess.WRITE)
	output.store_string(JSON.stringify(json_points,"\t"));output.close()
	world.online_world._solo_protection=0
	world.online_world.apply_enemy_damage(200)
	await frames()
	check(not world.online_world.is_local_alive(),"Morte exploração")
	check(world.match_ui._respawn_button.text=="RENASCER","Texto RENASCER correto")
	world.online_world._solo_respawn_left=0
	world.online_world.request_respawn()
	check(world.online_world.is_local_alive() and not world.camera_rig.is_first_person(),"Renascer restaura terceira pessoa")
	await dispose()
	await spawn("zombies")
	check(world.zombie_world.get_snapshot().get("max_waves",0)==10,"Ondas10 integradas")
	for attempt in 3:
		world.online_world._solo_protection=0
		world.online_world.apply_enemy_damage(200)
		world.online_world._solo_respawn_left=0
		if attempt<2:world.online_world.request_respawn()
	await frames()
	check(not world._result.is_empty() and not bool(world._result.get("won",true)),"Derrota após2renascimentos")
	check(world.match_ui._results.visible,"Resultados de derrota funcionais")
	await dispose()
	await spawn("zombies")
	# Uma onda curta configurada testa a ligação real do encerramento; o teste
	# zombie_resources cobre o orçamento completo das dez ondas padrão.
	world.zombie_world._rules.configure_waves(1,0)
	world.zombie_world._rules._countdown=0
	world.zombie_world.set_process(false)
	world.stage_one.set_process(false)
	var sequence:=0
	var shot_clock:=0.0
	for tick in 900:
		world.zombie_world._process(0.1)
		shot_clock+=0.1
		if not world._result.is_empty():break
		if shot_clock<0.4:continue
		for enemy in world.zombie_world._rules.enemies.values():
			if not bool(enemy.alive):continue
			var origin: Vector3=world.player.global_position+Vector3.UP*1.2
			var direction: Vector3=((enemy.position as Vector3)+Vector3.UP*1.1-origin).normalized()
			sequence+=1
			world.online_world.local_attack.emit("rifle",origin,direction,sequence,100.0,false)
			shot_clock=0
			break
	check(bool(world._result.get("won",false)) and world.match_ui._results.visible,"Vitória Zumbi abre OMEGAX! no mundo real")
	check(int(world._result.get("xp",0))>=1200 and bool(world._result.get("receipt",{}).get("applied",false)),"Vitória entrega XP persistente uma única vez")
	var victory_xp:=Profile.get_xp()
	world.zombie_world.finish_attempt(true)
	check(Profile.get_xp()==victory_xp,"Repetir sinal final não entrega XP de novo")
	await dispose()
	await spawn("battle_royale")
	check(is_instance_valid(world.battle) and world.battle.rules.actors.size()==26,"26participantes reais")
	var inventory: RefCounted=world.stage_one.authority.inventories[2]
	var owned:=0
	for item in inventory.slots: if not item.is_empty():owned+=1
	check(owned==0 and world.online_world.get_health()==100 and world.online_world.get_shield()==0,"Início vazio100HP0escudo")
	check(world.player.flight_state=="ship","Nave integrada")
	var before:=float(world.battle.elapsed)
	world._open_pause()
	check(not paused,"PausaBRsobreposta")
	await create_timer(0.35,true).timeout
	check(float(world.battle.elapsed)>before,"Nave/simulação continuam com menu")
	world._close_pause()
	# Fixture coloca o humano em solo para testar a ponte de loot/arma, sem
	# substituir os testes independentes da sequência aérea completa.
	world.battle.rules.actors[2].flight_state="ground"
	world.battle.rules.phase="active"
	world.player.global_position=world.terrain.get_spawn_position()
	world.battle.registry.get_state(2).position=world.player.global_position
	world.battle.elapsed+=1.0
	world.battle.authority._spawn_drop(Items.make_stack("rifle",1),world.player.global_position,world.battle.elapsed-0.5,world.player.global_position)
	var drop_id:=int(world.battle.authority.drops.keys().back())
	check(world.battle.stage_action({"type":"pickup","id":drop_id}),"Primeira coleta vazia aceita arma")
	check(world.battle.registry.get_state(2).weapon_id=="rifle" and world.online_world._ammo==30,"Primeira arma equipa e sincroniza munição")
	var vacant:=0
	for item in inventory.slots:if item.is_empty():vacant+=1
	check(vacant==5,"Slots vazios não viram pilhas fantasma de magazine")
	var shot: Dictionary=world.battle.attack(Vector3.FORWARD,1,false)
	check(bool(shot.get("ok",false)) and world.online_world._ammo==29,"Tiro real consome munição autoritativa")
	world.battle.eliminate_local("ocean")
	world.battle._process(0.11)
	await frames()
	check(world._result.is_empty() and world.spectator.active and not world._personal_result.get("won",true),"Eliminação BR inicia espectador sem interromper a partida")
	check(not world.online_world.get_match_stats().can_respawn,"BRsemrenascimento")
	var saved_xp:=Profile.get_xp()
	world._show_match_result(world._personal_result)
	check(Profile.get_xp()==saved_xp,"Resultado repetido não duplicaXP")
	var previous_id:=str(world.battle.rules.match_id)
	world._replay_match()
	var deadline:=Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<deadline:
		await process_frame
		if current_scene!=null and current_scene.scene_file_path=="res://scenes/main.tscn" and is_instance_valid(current_scene.get("battle")):break
	world=current_scene
	check(world.scene_file_path=="res://scenes/main.tscn" and world._result.is_empty() and world.battle.get_snapshot().match_id!=previous_id,"Jogar novamente limpa resultado e gera partida nova")
	check(world.battle.rules.actors.size()==26 and world.player.flight_state=="ship","Repetir restaura nave e26participantes")
	world._return_to_lobby()
	deadline=Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<deadline:
		await process_frame
		if current_scene!=null and current_scene.scene_file_path=="res://scenes/launcher.tscn":break
	check(current_scene!=null and current_scene.scene_file_path=="res://scenes/launcher.tscn","Voltar ao lobby encerra partida e restaura launcher")
	check(Profile.get_xp()>=saved_xp,"XP preservado após replay e lobby")
	if current_scene!=null:current_scene.queue_free()
	await frames()
	print("Integração012:",checks-failures,"/",checks)
	quit(1 if failures else 0)
