extends SceneTree
## Cenas e autoridade reais; o caso online abre um anfitrião ENet local.

const Profile = preload("res://scripts/profile_009.gd")
const Settings = preload("res://scripts/user_settings.gd")
const Items = preload("res://scripts/item_catalog_011.gd")
const TimeRules = preload("res://scripts/time_rules_011.gd")
var checks := 0
var failures := 0
var world: Node3D
var session: Node


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func frames(count := 2) -> void:
	for _frame in count:
		await process_frame


func physics(count := 2) -> void:
	for _frame in count:
		await physics_frame
	await process_frame


func spawn_world() -> void:
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	await frames(3)


func dispose_world() -> void:
	paused = false
	if is_instance_valid(world):
		if is_instance_valid(world.get("_pause_menu")):
			world._close_pause()
		world.queue_free()
	world = null
	await frames(2)
	await create_timer(0.3, true).timeout


func run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	set_meta("graphics_quality", "economy")
	set_meta("grass_quality", 0)
	set_meta("view_distance", 120.0)
	set_meta("time_of_day", 9.0)
	set_meta("day_night_enabled", false)
	Settings.set_value("language", "pt")
	Settings.set_value("hit_markers", true)
	Settings.set_value("zombie_detection_radius", 80.0)
	if not Profile.has_nick():
		Profile.create_nick("Integration_011")
	session = root.get_node("Session")
	session.leave_room()
	session.set_local_profile(Profile.data())
	session.set_game_mode("zombies")
	await spawn_world()
	var stage: Node = world.stage_one
	check(is_instance_valid(stage) and stage == world.online_world._stage_one \
			and stage == world.online_world._hud._stage,
			"A cena real conecta autoridade de itens, combate e HUD ao mesmo controlador.")
	await test_shield_and_consumption(stage)
	await test_hostile_target()
	await test_offline_time()
	await dispose_world()
	await test_automatic_time()
	await test_online_overlays()
	await dispose_world()
	session.leave_room()
	await frames(2)
	await create_timer(0.3, true).timeout
	print("Integração 0.1.1: ", checks - failures, "/", checks, " verificações aprovadas (cena real e anfitrião ENet).")
	quit(1 if failures else 0)


func test_shield_and_consumption(stage: Node) -> void:
	var state: Dictionary = stage.authority.states[1]
	state.health = 100
	state.shield = 80
	stage._publish_local()
	world.online_world._solo_protection = 0.0
	world.online_world.apply_enemy_damage(30)
	check(world.online_world.get_health() == 100 and world.online_world.get_shield() == 50,
			"Dano real passa pelo controlador e consome escudo antes da vida.")
	world.online_world.apply_enemy_damage(65)
	check(world.online_world.get_health() == 85 and world.online_world.get_shield() == 0,
			"Ao quebrar o escudo, somente o dano restante alcança a vida.")
	state.health = 100
	state.shield = 0
	stage._publish_local()
	var inventory: RefCounted = stage.authority.inventories[1]
	inventory.add_item(Items.make_stack("mini_shield", 3))
	stage._publish_local()
	var slot := int(inventory.find_item("mini_shield"))
	check(stage.use_slot(slot) and stage.is_busy(), "Usar o item adquirido inicia a ação real de Mini Escudo.")
	stage._process(0.5)
	stage.cancel_action()
	check(not stage.is_busy() and world.online_world.get_shield() == 0 \
			and int(stage.get_slots()[slot].count) == 3,
			"Cancelar antes do término não concede escudo nem gasta a pilha.")
	check(stage.use_slot(slot), "O item pode ser usado novamente após uma interrupção.")
	stage._process(2.1)
	check(world.online_world.get_shield() == 25 and int(stage.get_slots()[slot].count) == 2,
			"O Mini Escudo só aplica os 25 pontos após a conclusão.")
	stage.use_slot(slot)
	stage._process(2.1)
	check(world.online_world.get_shield() == 50 and not stage.use_slot(slot),
			"Mini Escudos respeitam o limite de 50 e rejeitam um uso sem benefício.")
	var hud: Node = world.online_world._hud
	check(hud._shield_target == 50 and hud._shield_label.text.contains("50 / 100") \
			and hud._health_label.text.contains("100 / 100"),
			"Vida e escudo da interface refletem os valores reais da autoridade.")
	world.online_world.confirm_enemy_hit("shield")
	check(hud._hit_time > 0.0 and hud._hit_marker.get_theme_color("font_color").is_equal_approx(Color("A335EE")),
			"Um acerto confirmado em escudo usa o marcador roxo próprio.")
	world.online_world.confirm_enemy_hit("elimination")
	check(hud._hit_marker.text == "✕" and hud._hit_time > 0.2,
			"A confirmação de eliminação tem apresentação diferente do acerto normal.")
	await frames(2)


func test_hostile_target() -> void:
	var zombies: Node = world.zombie_world
	zombies.set_process(false)
	zombies._rules.enemies.clear()
	var spawn: Vector3 = world.player.global_position + Vector3(0, 0, -8)
	check(zombies._rules._spawn(spawn, zombies._elapsed, 0), "A autoridade local cria um zumbi válido para o teste de mira.")
	if zombies._rules.enemies.is_empty():
		return
	var enemy: Dictionary = zombies._rules.enemies.values()[0]
	zombies._publish_solo_snapshot()
	var at: Vector3 = enemy.position
	var rig: Node3D = world.camera_rig
	rig.set_process(false)
	rig.set_aiming(false)
	rig.rotation = Vector3.ZERO
	rig.global_position = at + Vector3(0, 1.0, 2.0)
	rig.spring_arm.position = Vector3.ZERO
	rig.spring_arm.spring_length = 0
	rig.camera.position = Vector3.ZERO
	rig.camera.rotation = Vector3.ZERO
	await physics(3)
	world.online_world._physics_process(0.1)
	check(world.controls._hostile_under_aim,
			"Apontar a câmera real para o zumbi torna o retículo vermelho.")
	world.match_ui.minimap._refresh_zombies()
	check(world.match_ui.minimap._zombie_positions.size() == 1,
			"O minimapa detecta o zumbi próximo a partir do estado real da partida.")
	var wall := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(3, 3, 0.2)
	collider.shape = shape
	wall.add_child(collider)
	wall.position = at + Vector3(0, 1.0, 1.0)
	world.add_child(wall)
	await physics(3)
	world.online_world._physics_process(0.1)
	check(not world.controls._hostile_under_aim,
			"Uma parede física entre câmera e zumbi impede a indicação de alvo.")
	wall.queue_free()
	await physics(2)
	enemy.alive = false
	enemy.hp = 0
	zombies._publish_solo_snapshot()
	world.match_ui.minimap._refresh_zombies()
	world.online_world._physics_process(0.1)
	check(world.match_ui.minimap._zombie_positions.is_empty() and not world.controls._hostile_under_aim,
			"Um zumbi eliminado deixa a detecção do mapa e do retículo.")
	rig.configure(world.player, world.terrain)
	rig.set_process(true)


func test_offline_time() -> void:
	check(world.set_manual_time(17.75) and is_equal_approx(world.atmosphere.get_time_of_day(), 17.75),
			"O Modo Zumbi offline permite alterar o horário da iluminação existente.")
	world._open_pause()
	check(paused, "O modo offline conserva a pausa real permitida.")
	# 0.1.6+: o seletor contínuo virou TimeSettings016 (predefinições de horário
	# + ciclo), compartilhado entre lobby e pausa.
	var selector := world._pause_menu.find_child("WorldTimePreset016", true, false) as Control
	check(selector != null, "As configurações da partida Zumbi exibem o seletor funcional.")
	if selector != null:
		var settings: Node = selector.get_parent().get_parent()
		settings._select_hour(settings.HOURS.find(2.0))
	check(is_equal_approx(world.atmosphere.get_time_of_day(), 2.0),
			"O seletor altera de fato o horário, mesmo com a simulação offline pausada.")
	world._close_pause()
	check(not paused and not world.controls.input_blocked, "Fechar o menu restaura a simulação e os controles.")
	var config := ConfigFile.new()
	config.load("user://graphics.cfg")
	check(is_equal_approx(float(config.get_value("world", "zombies_time_of_day", -1)), 2.0),
			"A preferência de horário Zumbi é salva separadamente.")


func test_automatic_time() -> void:
	remove_meta("time_of_day")
	session.set_game_mode("zombies")
	await spawn_world()
	# O ciclo continua rodando durante os quadros de criação do mundo.
	check(absf(world.atmosphere.get_time_of_day() - 2.0) < 0.05,
			"Uma nova partida Zumbi recupera a preferência salva de horário.")
	await dispose_world()
	# Explorar, Zumbi e PVP offline escolhem horário; o competitivo automático
	# hoje é o Battle Royale.
	session.set_game_mode("battle_royale")
	set_meta("time_of_day", 2.25)
	await spawn_world()
	var actual := float(world.atmosphere.get_time_of_day())
	var allowed := false
	for hour in TimeRules.START_HOURS:
		allowed = allowed or absf(wrapf(actual - float(hour), -12, 12)) < 0.1
	check(allowed and absf(actual - 2.25) > 0.1 and not world.set_manual_time(2.25),
			"O modo competitivo inicia automaticamente sem usar ou permitir o horário salvo de Zumbi.")
	check(world.atmosphere.cycle_enabled, "Preferências offline não desativam o ciclo automático competitivo.")
	check(not TimeRules.can_choose_time("battle_royale", false) and not TimeRules.can_pause_simulation("battle_royale", false),
			"A política de Battle Royale está preparada sem criar o modo completo nesta etapa.")
	var choices := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 17681
	for _round in 12:
		choices[TimeRules.random_start(rng)] = true
	check(choices.size() > 1, "Novas partidas podem iniciar em mais de um período do dia.")
	await dispose_world()


func test_online_overlays() -> void:
	session.set_game_mode("zombies")
	var opened: Error = ERR_CANT_CREATE
	var port := 37000 + posmod(OS.get_process_id(), 1200)
	for offset in 6:
		opened = session.host_direct(port + offset)
		if opened == OK:
			break
	check(opened == OK, "A integração abre um anfitrião ENet real em uma porta local.")
	if opened != OK:
		return
	for _frame in 90:
		await process_frame
		if session.is_in_room():
			break
	check(session.is_in_room() and session.is_direct_host(), "O transporte confirma a entrada real do anfitrião na sala.")
	if not session.is_in_room():
		return
	session.start_match()
	await frames(3)
	await spawn_world()
	# 0.1.7: a partida só começa quando todos confirmam o mapa (barreira de
	# carregamento). Sem tela desenhada, o teste confirma por conta própria.
	session.notify_world_ready()
	for _frame in 120:
		if not session.is_loading_match(): break
		await process_frame
	check(world.stage_one.authority == null and not session.get_stage_state().is_empty(),
			"Online, o cliente usa snapshots da autoridade ENet e não cria uma segunda simulação de loot.")
	var server: Node = session._direct
	var actor := int(server._peer_to_actor[session.peer_id])
	var state: Dictionary = server._rules.get_state(actor)
	var protection := maxf(0.0, float(state.protected_until) - server._now())
	if protection > 0:
		await create_timer(protection + 0.05, true).timeout
	# 0.1.6+: na sala, só o anfitrião muda o horário, e sempre pelo relógio da
	# autoridade (que é replicado a todos); convidados não podem.
	var before_manual := float(world.atmosphere.get_time_of_day())
	var host_changed: bool = world.set_manual_time(2.25)
	await frames(3)
	check(not TimeRules.can_choose_time("zombies", true, false) and host_changed
			and absf(wrapf(float(session.get_match_clock().hours) - 2.25, -12, 12)) < 0.05,
			"Mesmo no modo Zumbi, uma sala online impede alterações locais de horário.")
	var body := RigidBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.15
	collider.shape = shape
	body.add_child(collider)
	body.position = world.player.global_position + Vector3(3, 8, 0)
	body.collision_layer = 0
	body.collision_mask = 1
	world.add_child(body)
	var before_y := body.global_position.y
	var before_clock := float(session.get_match_clock().hours)
	var initial_hour := float(session.get_match_clock().initial_hours)
	world._open_pause()
	check(not paused and world.controls.input_blocked,
			"O menu online bloqueia somente os controles e mantém a árvore sem pausa.")
	check(world._pause_menu.find_child("ZombieTime011", true, false) == null,
			"A configuração online não apresenta um seletor de horário falsamente funcional.")
	await create_timer(0.35, true).timeout
	check(body.global_position.y < before_y - 0.2,
			"A física real continua simulando enquanto as configurações online estão abertas.")
	check(wrapf(float(session.get_match_clock().hours) - before_clock, -12, 12) > 0.002 \
			and is_equal_approx(float(session.get_match_clock().initial_hours), initial_hour),
			"O relógio da autoridade avança sem reiniciar ao abrir as configurações.")
	check(absf(wrapf(float(world.atmosphere.get_time_of_day()) - float(session.get_match_clock().hours), -12, 12)) < 0.05,
			"A atmosfera da partida acompanha o horário atual publicado pelo anfitrião.")
	var before_health := int(state.health)
	server._rules.damage_player(actor, 17, server._now())
	server._broadcast_snapshot(true)
	await frames(3)
	check(int(world.online_world.get_health()) == before_health - 17,
			"O personagem continua recebendo dano autoritativo com o menu online aberto.")
	world._close_pause()
	check(not paused and not world.controls.input_blocked,
			"Fechar as configurações online libera os controles sem alterar a simulação.")
	world.match_ui.minimap.toggle_zoom()
	check(not paused and world.controls.input_blocked, "O mapa ampliado é uma sobreposição online sem pausa.")
	world.match_ui.minimap.toggle_zoom()
	world.online_world._hud._set_inventory_open(true)
	check(not paused and world.controls.input_blocked, "O inventário online mantém a física ativa.")
	world.online_world._hud._set_inventory_open(false)
	world.online_world._hud.open_hud_editor()
	check(not paused and world.controls.input_blocked, "O editor de HUD também respeita a regra de sobreposição online.")
	world.online_world._hud.close_active_overlay()
	world.match_ui._widgets.emote_button.pressed.emit()
	check(not paused and world.controls.input_blocked, "A roda de emotes online bloqueia ações acidentais sem pausar.")
	world.match_ui._widgets.emote_button.pressed.emit()
	await frames(3)
	check(not paused and not world.controls.input_blocked, "Fechar todas as sobreposições restaura os controles.")
