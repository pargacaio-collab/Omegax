extends SceneTree
## 0.2.1: bots do Battle Royale x zumbis corrompidos (regras reais de bot, de zumbi e
## a ponte do ZombieWorld usada no solo).
const BR = preload("res://network/battle_royale_rules_012.gd")
const Rooms = preload("res://network/room_registry.gd")
const Stage = preload("res://scripts/stage_authority_011.gd")
const Catalog = preload("res://scripts/item_catalog_011.gd")
const ZombieRules = preload("res://network/zombie_rules.gd")
const ZombieWorld = preload("res://scripts/zombie_world.gd")
const Layout = preload("res://scripts/world_layout.gd")
var rules: RefCounted
var rooms: RefCounted
var stage: RefCounted
var zombies: RefCounted
var zw: Node3D
var bot := 100001
var checks := 0
var failures := 0

func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func fixture(bot_at: Vector3) -> void:
	if rules != null: rules.cleanup()
	if is_instance_valid(zw): zw.free()
	var flat := func(_x, _z): return 0.0
	var open := func(a, b): return a.distance_to(b)
	rooms = Rooms.new()
	rooms.configure(flat, open)
	var room: Dictionary = rooms.create_room(2, 0.0)
	stage = Stage.new()
	stage.configure(137, "battle_royale", [Vector3(30, 0, 0)], flat)
	zombies = ZombieRules.new()
	zombies.configure(flat, open)
	zombies.set_mode("battle_royale")
	zw = ZombieWorld.new()
	zw._rules = zombies
	zw._configured = true
	rules = BR.new()
	rules.configure(rooms, stage, str(room.code), 137, "normal", {"height": flat, "blocked": open,
		"zombie_targets": zw.corrupted_targets, "zombie_hit": zw.bot_attack})
	rules.start(0.0, [2], 1)
	for id in rules.actors: rules.actors[id].flight_state = "ground"
	rules.phase = "active"
	rooms.get_state(bot).position = bot_at
	rooms.get_state(2).position = Vector3(200, 0.05, 200)
	rooms.get_state(bot).protected_until = 0.0
	stage.chests.clear(); stage.drops.clear()
	stage.inventories[bot].slots[0] = Catalog.make_stack("rifle", 1)
	stage.inventories[bot].slots[0].magazine = 30
	stage.inventories[bot].reserves.medium = 120
	stage.inventories[bot].selected = 0
	rooms.equip(bot, "rifle", 0.0)
	rooms.get_state(bot).ammo = 30
	rules._now = 1.0

func run() -> void:
	var center: Vector2 = Layout.corrupted_center()
	fixture(Vector3(center.x + 4.0, 0.02, center.y))
	# A horda enxerga o bot em terra como alvo e o morde (sem tocar no jogador longe).
	var bot_targets: Dictionary = rules.zombie_target_players()
	check(bot_targets.has(bot) and not bot_targets.has(2), "Só bots em terra entram como alvo extra da horda")
	var now := 1.0
	var bitten := false
	for i in 200:
		now += 0.1
		for attack in zombies.step(0.1, rules.zombie_target_players(), now):
			if int(attack.target) == bot:
				bitten = true
				rules.damage_from_zombie(bot, int(attack.damage), now)
	var state: Dictionary = rooms.get_state(bot)
	check(bitten and int(state.health) + int(state.shield) < 100, "Zumbi corrompido morde e fere o bot (vida %d)" % int(state.health))
	# O bot enfrenta a horda: mira, atira e o tiro acerta o zumbi pela mesma regra do jogador.
	fixture(Vector3(center.x + 30.0, 0.02, center.y))
	now = 1.0
	zombies.step(0.1, {bot: {"position": Vector3(center.x, 0, center.y)}}, now)
	check(zombies.alive_count() > 0, "Horda corrompida nasceu (%d)" % zombies.alive_count())
	var saw_state := false
	for i in 300:
		now += 0.1
		rules._now = now
		rooms.tick(now)
		rules.actors[bot].move_intent = false
		rules._think_bot(bot, 0.1, now)
		if str(rules.actors[bot].ai_state) == "zombie": saw_state = true
		if bool(rules.actors[bot].move_intent): rules._move_bot(bot, rules.actors[bot].move_target, 0.1)
		if zombies.kills > 0: break
	check(saw_state, "O bot entra no modo de combate contra zumbi")
	check(int(rules.bot_zombie_shots) > 0, "O bot atirou nos zumbis (%d tiros)" % int(rules.bot_zombie_shots))
	check(zombies.kills > 0, "O bot derrubou um zumbi corrompido (%d)" % zombies.kills)
	# Fora do alcance ou atrás de parede, o bot ignora o zumbi.
	fixture(Vector3(center.x + 30.0, 0.02, center.y))
	zombies.step(0.1, {bot: {"position": Vector3(center.x, 0, center.y)}}, 1.0)
	var first := -1
	for id in zombies.enemies:
		if first < 0: first = int(id)
		else: zombies.enemies[id].alive = false
	zombies.enemies[first].position = Vector3(center.x + 60.0, 0.0, center.y)
	check(rules._nearest_zombie(bot).is_empty(), "Zumbi a 30 m é ignorado")
	zombies.enemies[first].position = Vector3(center.x + 40.0, 0.0, center.y)
	check(int(rules._nearest_zombie(bot).get("id", 0)) == first, "Zumbi a 10 m e visível vira alvo")
	rules._callbacks.blocked = func(a, b): return a.distance_to(b) * 0.3
	check(rules._nearest_zombie(bot).is_empty(), "Zumbi atrás de parede é ignorado")
	# Com inimigo à vista, o inimigo tem prioridade sobre o zumbi.
	rules._callbacks.blocked = func(a, b): return a.distance_to(b)
	rooms.get_state(2).position = Vector3(center.x + 24.0, 0.02, center.y)
	rules.actors[bot].ai_state = ""
	rooms.get_state(bot).yaw = atan2(6.0, 0.0)
	rules._think_bot(bot, 0.1, 2.0)
	check(str(rules.actors[bot].ai_state) != "zombie", "Inimigo à vista tem prioridade sobre o zumbi (%s)" % str(rules.actors[bot].ai_state))
	# A ponte do solo: ZombieWorld liga os bots como alvo extra e manda o dano de volta.
	var damaged: Array = []
	zw.bind_bot_targets(func(): return {bot: {"position": Vector3.ZERO, "alive": true}}, func(id, amount): damaged.append([id, amount]))
	check(zw._bot_targets.is_valid() and zw._bot_damage.is_valid(), "ZombieWorld aceita bots como alvo e recebe o dano deles")
	var source := FileAccess.get_file_as_string("res://scripts/main.gd")
	check(source.contains("battle.bind_zombies(zombie_world)"), "Partida solo liga a horda aos bots")
	var peer := FileAccess.get_file_as_string("res://network/direct_peer.gd")
	check(peer.contains("\"zombie_hit\": _battle_zombie_hit") and peer.contains("_battle.damage_from_zombie"), "LAN (anfitrião) liga a horda aos bots")
	rules.cleanup()
	zw.free()
	print("BOTS_ZOMBIES_021 %d/%d" % [checks - failures, checks])
	quit(1 if failures else 0)
