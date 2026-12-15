extends SceneTree
## Exercise real solo/ENet authority contracts with private six-slot inventories.
const BR = preload("res://network/battle_royale_rules_012.gd")
const Rooms = preload("res://network/room_registry.gd")
const Stage = preload("res://scripts/stage_authority_011.gd")
const Direct = preload("res://network/direct_peer.gd")
const Local = preload("res://scripts/battle_local_012.gd")
const Items = preload("res://scripts/item_catalog_011.gd")
var checks := 0
var failures := 0
var feed_events: Array = []

func _initialize() -> void: call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func fixture() -> Dictionary:
	var registry := Rooms.new()
	registry.configure(func(_x, _z): return 0.0, func(from, to): return from.distance_to(to))
	var joined: Dictionary = registry.create_room(2, 0)
	for id in [3, 4]: registry.join_room(id, joined.code, 0)
	for id in [2, 3, 4]: registry.get_state(id).nick = "Human%d" % id
	var stage := Stage.new()
	stage.configure(1522, "battle_royale", [Vector3.ZERO], func(_x, _z): return 0.0)
	var battle := BR.new()
	battle.configure(registry, stage, joined.code, 1522, "normal", {"height": func(_x, _z): return 0.0, "safe": func(_x, _z): return true, "blocked": func(from, to): return from.distance_to(to)})
	battle.start(1, [2, 3, 4], 3)
	battle.phase = "active"
	for id in battle.actors:
		battle.actors[id].flight_state = "ground"
		var state: Dictionary = registry.get_state(id)
		state.position = Vector3(0, 0, -float(int(id) % 100) * 2.0)
		state.protected_until = 0.0
		state.weapon_id = "rifle"
		state.ammo = 17
		var inventory: RefCounted = stage.inventories[id]
		inventory.slots = [Items.make_stack("rifle"), Items.make_stack("shotgun"), Items.make_stack("mini_shield", 5), Items.make_stack("medkit", 2), Items.make_stack("grenade", 4), Items.make_stack("sniper")]
		inventory.slots[0].magazine = 23
		inventory.slots[0].rarity = "epic"
		inventory.slots[5].magazine = 2
		inventory.slots[5].rarity = "legendary"
		inventory.reserves = {"light": 61, "medium": 173, "shells": 18, "heavy": 8, "belt": 43}
		inventory.selected = 0
	return {"registry": registry, "stage": stage, "battle": battle}

func record_feed(data: Dictionary) -> void: feed_events.append(data.duplicate(true))

func run() -> void:
	var f := fixture()
	var battle: RefCounted = f.battle
	for viewer in [0, -1, 999999, 2, 3, 4]:
		var private: Dictionary = battle.snapshot(10, viewer)
		check(private.spectator_target == 0 and private.spectator_inventory.is_empty(), "Alive/unknown viewer cannot receive private opponent inventory: %d" % viewer)
	check(battle.eliminate(2, "rifle", 10, 3), "Real elimination establishes the viewer's killer")
	f.registry.get_state(3).reload_until = 14.5
	var first: Dictionary = battle.snapshot(10, 2)
	check(first.spectator_target == 3 and first.spectator_inventory.actor_id == 3, "Dead human automatically observes the authoritative human killer")
	var observed: Dictionary = first.spectator_inventory
	check(observed.inventory.slots.size() == 6 and observed.inventory.selected == 0 and observed.inventory.slots[0].rarity == "epic" and observed.inventory.slots[5].rarity == "legendary", "Six slots, actual selection and both weapon rarities are preserved")
	check(observed.ammo == 17 and observed.inventory.slots[0].magazine == 17 and observed.inventory.slots[2].count == 5 and observed.inventory.slots[4].count == 4 and observed.inventory.reserves.medium == 173, "Current magazine, quantities and reserve ammunition come from the observed actor")
	check(observed.reloading and is_equal_approx(observed.reload_remaining, 4.5), "Reload progress is evaluated at the authoritative snapshot time")
	check(first.participants.all(func(item): return not item.has("inventory") and not item.has("reserves") and not item.has("slots")), "Public participants never contain private inventory payloads")
	observed.inventory.slots[0].magazine = 999
	observed.inventory.slots[2].count = 999
	observed.inventory.reserves.medium = 0
	check(f.stage.inventories[3].slots[0].magazine == 23 and f.stage.inventories[3].slots[2].count == 5 and f.stage.inventories[3].reserves.medium == 173, "Mutating an observation cannot mutate the world inventory or its nested stacks")
	f.stage.inventories[3].selected = 5
	f.stage.inventories[3].slots[2].count = 4
	f.stage.inventories[3].reserves.heavy = 7
	f.registry.get_state(3).weapon_id = "sniper"
	f.registry.get_state(3).ammo = 1
	f.registry.get_state(3).reload_until = 0.0
	var updated: Dictionary = battle.snapshot(11, 2).spectator_inventory
	check(updated.inventory.selected == 5 and updated.inventory.slots[5].magazine == 1 and updated.inventory.slots[2].count == 4 and updated.inventory.reserves.heavy == 7 and not updated.reloading, "Next observation updates selection, magazine, consumption, reserves and reload completion")
	check(battle.snapshot(11, 3).spectator_inventory.is_empty(), "The living target does not inherit the viewer's privileged observation")
	check(battle.eliminate(3, "sniper", 12, 4), "The observed human is eliminated by another human")
	check(battle.snapshot(12, 2).spectator_target == 4 and battle.snapshot(12, 3).spectator_target == 4, "Both eliminated humans independently follow the next killer")
	var direct := Direct.new()
	direct._battle = battle
	direct._peer_to_actor = {222: 2, 333: 3, 444: 4}
	direct._actor_to_peer = {2: 222, 3: 333, 4: 444}
	var wire: Dictionary = direct._battle_snapshot(222)
	check(wire.spectator_target == 444 and wire.spectator_inventory.actor_id == 444 and wire.local_actor_id == 2, "ENet remaps the target and inventory actor to wire peer IDs consistently")
	check(wire.participants.any(func(item): return item.id == 444 and item.actor_id == 4), "ENet participant public ID matches the observed inventory's wire ID")
	check(direct._battle_snapshot(999).spectator_inventory.is_empty(), "Unknown ENet peer cannot request a private inventory")
	direct._battle = null
	direct.free()
	check(battle.eliminate(4, "rifle", 14, 100001) and battle.snapshot(14, 2).spectator_target == 100001, "Human-to-bot killer transfer observes the bot's real six-slot inventory")
	check(battle.snapshot(14, 2).spectator_inventory.inventory.slots[0].id == "rifle", "Observed bot inventory uses the same authoritative stack structure")
	check(battle.eliminate(100001, "storm", 16, 0) and battle.snapshot(16, 2).spectator_target == 100002, "Environmental death resolves to another living participant")
	battle._spectator_targets.erase(2)
	battle.actors[2].killer_id = 3
	battle.actors[3].killer_id = 4
	battle.actors[4].killer_id = 3
	check(battle.snapshot(17, 2).spectator_target == 100002, "A cycle among dead killer IDs terminates at a deterministic living fallback")
	battle.phase = "finished"
	var terminal: Dictionary = battle.snapshot(18, 2)
	check(terminal.spectator_target == 0 and terminal.spectator_inventory.is_empty(), "Finished match ends private spectator observation")
	battle.cleanup()
	# A real sniper trace tags only the final confirmed elimination event.
	var registry := Rooms.new()
	registry.configure(func(_x, _z): return 0.0, func(from, to): return from.distance_to(to))
	var room: Dictionary = registry.create_room(12, 0)
	registry.join_room(13, room.code, 0)
	registry.game_mode = "pvp"
	registry.permanent_elimination = true
	registry.get_state(12).position = Vector3.ZERO
	registry.get_state(13).position = Vector3(0, 0, -10)
	registry.get_state(13).protected_until = 0.0
	registry.equip(12, "sniper", 10)
	var shot: Dictionary = registry.shoot(12, Vector3(0, 0.27, -10).normalized(), 1, 10)
	check(shot.ok and shot.hits.size() == 1 and shot.hits[0].headshot and shot.hits[0].killed, "Real authority trace confirms a final sniper headshot")
	check(registry.life_events.size() == 1 and registry.life_events[0].headshot and registry.get_state(12).kills == 1, "Confirmed headshot produces one life event and one kill increment")
	var adapter := Local.new()
	adapter.registry = registry
	adapter.rules = BR.new()
	adapter.rules.registry = registry
	adapter.rules.match_id = "feed_p2"
	adapter.feed_event.connect(record_feed)
	adapter._drain_life_events()
	adapter._drain_life_events()
	check(feed_events.size() == 1 and feed_events[0].confirmed and feed_events[0].headshot and feed_events[0].total_kills == 1 and feed_events[0].killer_id == 12 and feed_events[0].victim_id == 13, "Solo feed preserves authoritative IDs, headshot, count and one-time delivery")
	adapter.rules = null
	adapter.free()
	var coop := Rooms.new()
	coop.configure(func(_x, _z): return 0.0)
	var coop_room: Dictionary = coop.create_room(22, 0)
	coop.join_room(23, coop_room.code, 0)
	coop.join_room(24, coop_room.code, 0)
	coop.manual_respawn = true
	coop.get_state(23).squad_id = 90
	coop.get_state(24).squad_id = 90
	coop.get_state(23).protected_until = 0.0
	var downed: Dictionary = coop.damage_player(23, 100, 10, 22)
	check(downed.downed and not downed.killed and coop.life_events[0].kind == "downed" and coop.get_state(22).kills == 0, "A knockdown does not create a confirmed elimination or award a kill")
	print("SpectatorInventoryP2: ", checks - failures, "/", checks)
	quit(1 if failures else 0)
