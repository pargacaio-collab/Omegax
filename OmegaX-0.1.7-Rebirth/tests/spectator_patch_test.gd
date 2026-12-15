extends SceneTree
const Profile = preload("res://scripts/profile_009.gd")
const Rewards = preload("res://scripts/match_rewards_012.gd")
var checks:=0
var failures:=0
var world:Node3D
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;push_error(label)
func frames(n:int=3)->void:
	for _i in n:await process_frame
func run()->void:
	root.size=Vector2i(1280,720)
	set_meta("graphics_quality","economy");set_meta("grass_quality",0);set_meta("view_distance",120)
	if not Profile.has_nick():Profile.create_nick("PatchSpectator")
	var session:Node=root.get_node("Session");session.set_game_mode("battle_royale")
	world=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
	await frames()
	var bridge:Node=world.battle;bridge.set_process(false)
	var a:=100001;var b:=100002;var c:=100003
	bridge.rules.phase="active"
	for id in bridge.rules.actors:
		bridge.rules.actors[id].flight_state="ground"
		bridge.registry.get_state(id).protected_until=0
	bridge.elapsed=49.0
	var own:Dictionary=bridge.registry.get_state(2)
	own.position=world.terrain.get_spawn_position()
	world.player.global_position=own.position
	world.player.set_flight_state("ground",own.position)
	# Actual validated authority damage identifies the eliminator.
	bridge.registry.damage_player(2,100,bridge.elapsed,a)
	bridge._process(.11)
	await frames()
	check(not world.online_world.is_local_alive(),"Dano autoritativo elimina humano")
	check(world._result.is_empty() and world.spectator.active,"Morte não abre resultado global nem encerra simulação")
	check(world.spectator.target_id==0,"A animação de morte precede a mudança de câmera")
	world.spectator._process(1.1)
	check(world.spectator.target_id==a,"Câmera segue o eliminador verdadeiro")
	# Desde a 0.1.5 p2 o HUD continua visível mostrando o jogador observado (vida, escudo,
	# munição e espaços dele); só os controles do eliminado somem.
	check(not world.controls.visible and int(world.online_world._hud._observed_actor)==a,"Espectador oculta controles e HUD passa a mostrar o observado")
	check(world.match_ui.minimap._player==world.flight.get_actor(a),"Minimapa acompanha a entidade observada")
	check(world.camera_rig.is_spectating(),"Câmera observa a réplica real")
	check(world.controls.input_blocked and not world.player.is_physics_processing(),"Espectador não controla a entidade observada")
	var before:float=bridge.elapsed
	bridge._process(.2)
	check(bridge.elapsed>before,"Bots e tempestade continuam depois da morte local")
	bridge.registry.damage_player(a,100,bridge.elapsed,b)
	bridge._process(.11)
	world.spectator._process(.1)
	check(world.spectator.target_id==a,"Animação da vítima observada não é cortada imediatamente")
	world.spectator._process(.9)
	check(world.spectator.target_id==b,"Cadeia segue o segundo eliminador")
	bridge.registry.damage_player(b,100,bridge.elapsed,c)
	bridge._process(.11);world.spectator._process(.1);world.spectator._process(.9)
	check(world.spectator.target_id==c,"Múltiplas transferências usam metadados autoritativos")
	var feedback:Node=world.online_world._feedback
	var next_life:int=feedback._next_life
	var point:Vector3=world.player.global_position+Vector3(25,0,0)
	var event:Dictionary={"kind":"kill","victim_id":100020,"killer_id":100021,"event_id":"unique_remote_test","position":[point.x,point.y,point.z]}
	world.online_world._on_feed_event(event)
	check(feedback._life_nodes[next_life].global_position.distance_to(point)<.01,"Efeito roxo nasce na vítima distante, não no jogador")
	var after:int=feedback._next_life;world.online_world._on_feed_event(event)
	check(feedback._next_life==after,"Evento duplicado não repete efeito")
	world.online_world._on_feed_event({"kind":"kill","victim_id":9999,"event_id":"missing_position"})
	check(feedback._next_life==after,"Evento sem entidade/posição válida não usa o jogador como substituto")
	var xp_before:int=Profile.get_xp()
	# Fixture encerra a população restante pela mesma API de eliminação.
	# A simulação natural completa é verificada em battle_runtime_012_test.
	for id in bridge.rules.actors:
		if int(id)!=c and bool(bridge.registry.get_state(int(id)).alive):bridge.eliminate(int(id),"ocean")
	bridge._process(.11)
	await frames()
	check(not world._result.is_empty(),"Último sobrevivente gera resultado final")
	check(not bool(world._result.get("won",true)),"Espectador do vencedor não recebe vitória")
	check(not world.spectator.active,"Resultado encerra somente a interface de espectação")
	check(Profile.get_xp()==xp_before,"Fim global não credita XP da eliminação novamente")
	check(Rewards.calculate("battle_royale",{"duration":49,"placement":22},false).xp>0,"Derrota legítima de49s oferece XP proporcional")
	check(Rewards.calculate("battle_royale",{"duration":3,"placement":26},false).xp==0,"Abandono imediato não gera recompensa explorável")
	world.queue_free();await frames()
	print("Patch espectador/efeitos/XP: ",checks-failures,"/",checks)
	quit(1 if failures else 0)
