extends SceneTree
## Exercises real BR registry, inventory and stage actions; no synthetic damage.
const BR = preload("res://network/battle_royale_rules_012.gd")
const Rooms = preload("res://network/room_registry.gd")
const Stage = preload("res://scripts/stage_authority_011.gd")
const Catalog = preload("res://scripts/item_catalog_011.gd")
var rules: RefCounted
var rooms: RefCounted
var stage: RefCounted
var bot := 100001
var checks := 0
var failures := 0

func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1
func fixture() -> void:
	if rules != null: rules.cleanup()
	rooms = Rooms.new()
	rooms.configure(func(_x, _z): return 0.0, func(a, b): return a.distance_to(b))
	var room: Dictionary = rooms.create_room(2, 0.0)
	stage = Stage.new()
	stage.configure(137, "battle_royale", [Vector3(30, 0, 0)], func(_x, _z): return 0.0)
	rules = BR.new()
	rules.configure(rooms, stage, str(room.code), 137, "normal", {"height": func(_x, _z): return 0.0, "blocked": func(a, b): return a.distance_to(b)})
	rules.start(0.0, [2], 1)
	for id in rules.actors: rules.actors[id].flight_state = "ground"
	rooms.get_state(bot).position = Vector3(0, 0.05, 0)
	rooms.get_state(2).position = Vector3(200, 0.05, 200)
	stage.chests.clear(); stage.drops.clear()
	rules._now = 10.0
func put(slot: int, item: String, count := 1, magazine := -1) -> void:
	stage.inventories[bot].slots[slot] = Catalog.make_stack(item, count)
	if magazine >= 0: stage.inventories[bot].slots[slot].magazine = magazine
func drop(item: String, position := Vector3(1, 0.05, 0), count := 1, magazine := -1) -> int:
	var stack: Dictionary = Catalog.make_stack(item, count)
	if magazine >= 0: stack.magazine = magazine
	stage._spawn_drop(stack, position, rules._now - 1.0, position + Vector3.UP)
	return int(stage._next_drop) - 1
func think(now: float) -> void:
	rules._now = now
	rules.actors[bot].move_intent = false
	rules._think_bot(bot, 0.1, now)

func run() -> void:
	fixture()
	put(0, "rifle")
	drop("ammo_medium", Vector3(1, 0.05, 0), 30)
	think(10.0)
	check(int(stage.inventories[bot].reserves.medium) == 30 and stage.drops.is_empty(), "Armed bot actually picks compatible reserve ammunition")
	drop("big_shield")
	think(10.5); think(10.8)
	check(stage.actions.has(bot) and stage.actions[bot].item == "big_shield", "Armed bot collects and starts a real shield")
	stage.step(5.1, 16.0)
	check(int(rooms.get_state(bot).shield) == 50 and stage.inventories[bot].find_item("big_shield") < 0, "Shield duration completes and consumes inventory")
	fixture()
	put(0, "rifle"); put(1, "mini_shield", 2); put(2, "big_shield")
	think(10.0)
	check(stage.actions[bot].item == "mini_shield", "Mini shield is used before the large shield")
	stage.step(2.1, 12.1); think(12.2); stage.step(2.1, 14.3); think(14.4)
	check(int(rooms.get_state(bot).shield) == 50 and stage.actions[bot].item == "big_shield", "Mini shield respects 50 cap before large shield")
	stage.step(5.1, 19.5)
	check(int(rooms.get_state(bot).shield) == 100, "Large shield raises the actual remaining shield to 100")
	rooms.get_state(bot).health = 40
	put(1, "medkit"); think(20.0); stage.step(8.1, 28.1)
	check(int(rooms.get_state(bot).health) == 100 and stage.inventories[bot].find_item("medkit") < 0, "Medkit actually heals after its duration and is consumed")
	fixture()
	put(0, "rifle", 1, 0)
	stage.inventories[bot].reserves.medium = 7
	think(10.0)
	var reload_end: float = rooms.get_state(bot).reload_until
	check(reload_end > 10.0 and int(rooms.get_state(bot).ammo) == 0, "Empty weapon requests normal timed reload")
	rooms.tick(reload_end + 0.1); think(reload_end + 0.1)
	check(int(rooms.get_state(bot).ammo) == 7 and int(stage.inventories[bot].reserves.medium) == 0, "Reload consumes only seven real reserve rounds")
	fixture()
	put(0, "rifle"); put(1, "smg", 1, 0); put(2, "medkit", 3); put(3, "mini_shield", 6); put(4, "big_shield", 3); put(5, "grenade", 6)
	rooms.get_state(bot).shield = 100
	drop("sniper")
	think(10.0)
	check(stage.inventories[bot].find_item("sniper") == 1 and stage.inventories[bot].find_item("smg") < 0, "Full backpack swaps its depleted weaker gun for a legendary weapon")
	var returned_old := false
	for value in stage.drops.values(): returned_old = returned_old or str(value.item) == "smg"
	check(returned_old, "The inventory authority leaves the replaced gun as a genuine ground drop")
	fixture()
	put(0, "rifle"); put(1, "smg", 1, 0)
	rooms.get_state(bot).shield = 100
	drop("sniper")
	think(10.0)
	var carried_guns := 0
	for stack in stage.inventories[bot].slots:
		if Catalog.is_weapon(str(stack.get("id", ""))) and str(stack.get("id", "")) != "melee": carried_guns += 1
	var dropped_weak_gun := false
	for value in stage.drops.values(): dropped_weak_gun = dropped_weak_gun or value.item == "smg"
	check(carried_guns == 2 and dropped_weak_gun and stage.inventories[bot].find_item("sniper") >= 0, "A real upgrade with spare slots drops the weaker gun and keeps two firearms")
	fixture()
	put(0, "rifle", 1, 0); put(1, "melee"); put(2, "medkit", 3); put(3, "mini_shield", 6); put(4, "big_shield", 3); put(5, "grenade", 6)
	rooms.get_state(bot).weapon_id = "rifle"
	rooms.get_state(bot).ammo = 0
	rooms.get_state(bot).shield = 100
	stage.inventories[bot].selected = 0
	drop("rifle", Vector3(1, 0.05, 0), 1, 30)
	think(10.0); think(10.5)
	check(int(rooms.get_state(bot).ammo) == 30 and int(stage.inventories[bot].slots[0].magazine) == 30, "Selected depleted-gun replacement keeps its real magazine after the next decision")
	fixture()
	drop("rifle", Vector3(4, 0.05, 0)); var rarer := drop("sniper", Vector3(-4, 0.05, 0))
	check(int(rules._resource_goal(bot).id) == rarer, "Equal-distance weapon choices rank actual catalog rarity")
	fixture()
	put(0, "rifle"); put(1, "grenade", 2)
	rooms.get_state(2).position = Vector3(0, 0.05, -15)
	rules.config.bot_grenade_chance = 1.0
	think(10.0)
	check(int(rooms.get_state(bot).ammo) == 30, "A newly seen opponent receives the configured reaction delay")
	think(10.8)
	check(int(rooms.get_state(bot).ammo) == 29 and int(rooms.get_state(2).health) < 100, "Bot combat fires a real registry shot, spends ammunition and damages its visible opponent")
	check(stage.grenades.size() == 1 and int(stage.inventories[bot].slots[1].count) == 1, "Grenade combat throws a real stage projectile and consumes one carried grenade")
	fixture()
	put(0, "rifle")
	rooms.get_state(2).position = Vector3(16, 0.05, 12)
	rooms.get_state(2).last_shot = 10.0
	think(10.0)
	var heard: Vector3 = rules.actors[bot].heard_position
	check(rules.actors[bot].ai_state == "investigate" and int(rules.actors[bot].target) == 0 and not (rules.actors[bot].last_seen as Vector3).is_finite(), "A gunshot behind the bot starts investigation without an unseen combat target")
	rooms.get_state(2).position = Vector3(28, 0.05, 20)
	think(10.3)
	check((rules.actors[bot].heard_position as Vector3).is_equal_approx(heard), "A single heard shot does not track a hidden moving enemy")
	rooms.get_state(bot).yaw = 0.0
	rooms.get_state(2).position = Vector3(0, 0.05, 12)
	check(rules._nearest_hostile(bot, 75.0).is_empty(), "FOV excludes a silent opponent behind the bot")
	rooms.get_state(2).position = Vector3(0, 0.05, -12)
	check(not rules._nearest_hostile(bot, 75.0).is_empty(), "FOV sees an unobstructed opponent ahead")
	rules._callbacks.blocked = func(_a, _b): return 0.1
	check(rules._nearest_hostile(bot, 75.0).is_empty(), "Solid cover blocks visual acquisition")
	fixture()
	put(0, "rifle")
	rooms.get_state(bot).health = 20
	rooms.get_state(2).position = Vector3(0, 0.05, -15)
	rules.actors[bot].personality = "defensive"
	rules._callbacks.blocked = func(a, b): return 0.1 if absf(a.x) > 1.0 and b.z < -10.0 else a.distance_to(b)
	think(10.0)
	var cover: Vector3 = rules.actors[bot].cover_goal
	rooms.get_state(bot).position = cover * 0.1
	think(10.3)
	check(cover.is_finite() and (rules.actors[bot].move_target as Vector3).is_equal_approx(cover) and (rules.actors[bot].cover_goal as Vector3).is_equal_approx(cover), "Low health holds one reachable cover destination between decisions")
	rooms.get_state(bot).position = cover
	think(10.6)
	check(rules.actors[bot].ai_state == "cover" and not bool(rules.actors[bot].move_intent), "Bot stays at reached cover after the opponent leaves sight")
	fixture()
	put(0, "medkit"); rooms.get_state(bot).health = 40
	think(10.0)
	check(stage.actions.has(bot), "Safe bot starts its owned medical consumable")
	rules.storm.state = "SHRINKING"; rules.storm.current_radius = 30.0; rules.storm.center = Vector2.ZERO
	rules.storm.next_radius = 20.0; rules.storm.next_center = Vector2.ZERO
	# A zona só existe depois de formada (fase>0, iniciada): sem isso o raio é só o relógio inicial.
	rules.storm.started = true; rules.storm.phase = 1
	rooms.get_state(bot).position = Vector3(60, 0.05, 0)
	var before: Vector3 = rooms.get_state(bot).position
	think(10.3)
	check(not stage.actions.has(bot) and rules.actors[bot].ai_state == "storm" and rules.actors[bot].move_intent and (rooms.get_state(bot).position as Vector3).is_equal_approx(before), "Storm cancels healing and sets a walking escape without relocation")
	rules.start(30.0, [2], 4)
	var profiles := {}
	for id in rules.actors:
		if rules.actors[id].bot: profiles[str(rules.actors[id].personality)] = true
	check(profiles.has("aggressive") and profiles.has("defensive") and profiles.has("explorer") and profiles.has("long_range"), "The actual match creates all four deterministic personality profiles")
	fixture()
	put(0, "rifle")
	stage.configure(137, "battle_royale", [Vector3(60, 0, 0)], func(_x, _z): return 0.0)
	rules.actors[bot].personality = "aggressive"
	var aggressive_resource: Dictionary = rules._resource_goal(bot)
	rules.actors[bot].personality = "explorer"
	var explorer_resource: Dictionary = rules._resource_goal(bot)
	check(aggressive_resource.is_empty() and not explorer_resource.is_empty() and explorer_resource.kind == "chest", "Explorer seeks a farther real chest while an armed aggressive bot keeps its smaller loot radius")
	rules.cleanup()
	print("Bot AI 0.1.5: ", checks - failures, "/", checks)
	quit(1 if failures else 0)
