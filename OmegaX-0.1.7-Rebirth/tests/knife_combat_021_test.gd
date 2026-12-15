extends SceneTree
## 0.2.1: combate de faca refeito — golpe rápido/combo, golpe forte, pelas costas,
## animações, inspeção, velocidade com faca e botões na partida solo.
const Knife = preload("res://scripts/knife_combat_021.gd")
const Motion = preload("res://scripts/knife_motion_016.gd")
const Profile = preload("res://scripts/profile_009.gd")
const Catalog = preload("res://scripts/item_catalog_011.gd")
var passed := 0
var failed := 0

func _initialize() -> void: call_deferred("run")

func check(ok: bool, label: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		print("FALHA: ", label)

func frames(n: int) -> void:
	for i in n: await process_frame

func registry() -> RoomRegistry:
	var rules := RoomRegistry.new()
	rules.configure(func(_x, _z): return 0.0)
	rules.create_room(2, 0); rules.join_room(3, rules.get_room_code(2), 0)
	rules.equip(2, "melee", 0.5)
	rules.get_state(2).position = Vector3.ZERO
	var victim := rules.get_state(3)
	victim.position = Vector3(0, 0, -1.6); victim.yaw = PI; victim.protected_until = 0.0
	return rules

func run() -> void:
	# Regras puras.
	check(Knife.damage(false, false, false) == 40 and Knife.damage(false, false, true) == 25 and Knife.damage(false, true, false) == 90, "danos do golpe rápido")
	check(Knife.damage(true, false, false) == 65 and Knife.damage(true, true, false) == 180, "danos do golpe forte")
	check(Knife.is_backstab(Vector3.ZERO, Vector3(0, 0, -1), 0.0) and not Knife.is_backstab(Vector3.ZERO, Vector3(0, 0, -1), PI), "detecção de costas")
	check(not Knife.is_backstab(Vector3.ZERO, Vector3(0, 0, -1), PI * 0.5), "de lado não é pelas costas")
	# Registro (solo e LAN usam o mesmo).
	var rules := registry()
	var victim := rules.get_state(3)
	var hit := rules.melee(2, Vector3.FORWARD, 1, 2.0)
	check(hit.ok and hit.damage == 40 and not hit.heavy and not hit.backstab, "golpe rápido de frente: 40")
	check(not rules.melee(2, Vector3.FORWARD, 2, 2.2).ok, "cadência do rápido bloqueia spam")
	hit = rules.melee(2, Vector3.FORWARD, 3, 2.5)
	check(hit.ok and hit.damage == 25 and victim.health == 35, "combo: segundo golpe seguido dá 25")
	victim.health = 100
	hit = rules.melee(2, Vector3.FORWARD, 4, 4.0)
	check(hit.damage == 40, "fora da janela o combo zera")
	victim.health = 100
	hit = rules.melee(2, Vector3.FORWARD, 5, 5.0, true)
	check(hit.ok and hit.heavy and hit.damage == 65, "golpe forte de frente: 65")
	check(not rules.melee(2, Vector3.FORWARD, 6, 5.6).ok, "golpe forte tem recuperação longa")
	victim.health = 100
	victim.position = Vector3(0, 0, -2.15)
	hit = rules.melee(2, Vector3.FORWARD, 7, 7.0, true)
	check(hit.ok and hit.target == 0, "golpe forte tem alcance menor")
	hit = rules.melee(2, Vector3.FORWARD, 8, 8.5)
	check(hit.ok and hit.target == 3, "golpe rápido alcança 2,15 m")
	victim.health = 100; victim.shield = 0
	victim.position = Vector3(0, 0, -1.6); victim.yaw = 0.0
	hit = rules.melee(2, Vector3.FORWARD, 9, 10.0)
	check(hit.backstab and hit.damage == 90 and victim.health == 10, "pelas costas (rápido): 90")
	victim.health = 100; victim.shield = 100
	hit = rules.melee(2, Vector3.FORWARD, 10, 12.0, true)
	check(hit.backstab and hit.damage == 180, "pelas costas (forte): 180")
	# Animações.
	check(is_equal_approx(Motion.duration(Motion.HEAVY), Motion.HEAVY_DURATION) and is_equal_approx(Motion.impact(Motion.HEAVY), Motion.HEAVY_IMPACT), "tempo do golpe forte")
	var stab := Motion.sample(Motion.HEAVY_IMPACT + 0.03, Motion.HEAVY, true)
	check(stab.origin.z < -0.2, "estocada vai para a frente no contato")
	check(Motion.sample(Motion.HEAVY_DURATION, Motion.HEAVY, true).origin.length() < 0.001, "estocada volta à guarda")
	var inspect := Motion.sample(1.0, Motion.INSPECT, true)
	check(absf(inspect.basis.get_euler().y) > 1.0, "inspeção gira a lâmina")
	check(Motion.sample(Motion.INSPECT_DURATION, Motion.INSPECT, true).origin.length() < 0.001, "inspeção volta à guarda")
	check(Motion.normalize(7) == 1 and Motion.normalize(Motion.HEAVY) == Motion.HEAVY, "variantes válidas")
	# Partida solo: botões reais.
	set_meta("graphics_quality", "economy"); set_meta("grass_quality", 0)
	if not Profile.has_nick(): Profile.create_nick("Faca021")
	root.get_node("Session").set_game_mode("battle_royale")
	var world = load("res://scenes/main.tscn").instantiate(); root.add_child(world); current_scene = world
	await frames(60)
	var battle = world.battle
	battle.rules.phase = "active"
	battle.registry.get_state(2).protected_until = 1.0e9
	for id in battle.rules.actors: battle.rules.actors[id].flight_state = "ground"
	# 0.2.1: o jogador começa sobre a rota da nave; põe em terra firme para o oceano não eliminá-lo.
	var land_at: Vector3 = battle.rules._landing_point(2)
	battle.registry.get_state(2).position = land_at
	for settle in 3:
		await process_frame
		battle.registry.get_state(2).position = land_at
		world.player.global_position = land_at + Vector3.UP * 0.2
		world.player.velocity = Vector3.ZERO
	await frames(1)
	var inv = battle.authority.inventories[2]
	inv.slots[0] = Catalog.make_stack("melee", 1)
	inv.slots[1] = Catalog.make_stack("rifle", 1); inv.slots[1].magazine = 30
	battle.authority.revision += 1; world.stage_one.publish_external_state()
	await frames(5)
	var ow = world.online_world
	world.stage_one.select_slot(0)
	await frames(3)
	check(ow._weapon_id == "melee", "faca na mão")
	check(ow._player.knife_speed, "faca na mão deixa correr mais rápido")
	world.stage_one.select_slot(1)
	await frames(3)
	check(ow._weapon_id == "rifle" and not ow._player.knife_speed, "com rifle volta à velocidade normal")
	world.stage_one.select_slot(0)
	await frames(3)
	var gun = ow._active_gun()
	ow.request_reload()
	await frames(1)
	check(gun._melee_variant == Motion.INSPECT and gun._melee_left > 1.0, "recarregar com faca inspeciona")
	for i in 150: await process_frame
	var seq_before: int = ow._sequence
	ow._controls.aim_held = true
	await frames(2)
	check(gun._melee_variant == Motion.HEAVY, "botão de mira com faca faz a estocada")
	var waited := 0
	while ow._sequence == seq_before and waited < 90:
		await process_frame; waited += 1
	ow._controls.aim_held = false
	check(ow._sequence == seq_before + 1 and ow.last_knife_heavy, "estocada enviada como golpe forte")
	print("RESULT knife_combat_021 %d/%d" % [passed, passed + failed])
	quit(0 if failed == 0 else 1)
