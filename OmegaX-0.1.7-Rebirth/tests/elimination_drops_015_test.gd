extends SceneTree
const Authority = preload("res://scripts/stage_authority_011.gd")
const Catalog = preload("res://scripts/item_catalog_011.gd")
const Rooms = preload("res://network/room_registry.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, caption: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(caption)

func make_stage(mode: String = "battle_royale") -> RefCounted:
	var stage := Authority.new()
	stage.configure(15015, mode, [Vector3.ZERO], func(_x, _z): return 0.0)
	return stage

func totals(stacks: Array) -> Dictionary:
	var result := {}
	for stack in stacks:
		var key := str(stack.get("item", stack.get("id", "")))
		result[key] = int(result.get(key, 0)) + int(stack.get("count", 0))
		if stack.has("magazine"):
			key += ":loaded"
			result[key] = int(result.get(key, 0)) + int(stack.magazine)
	return result

func run() -> void:
	var stage := make_stage()
	var state := {"alive":true,"health":100,"position":Vector3(0,80,0),"generation":4,"weapon_id":"rifle","ammo":7}
	stage.ensure_player(2, state)
	var inventory: RefCounted = stage.inventories[2]
	var items := ["rifle", "smg", "shotgun", "sniper", "medkit", "grenade"]
	for index in items.size():
		inventory.slots[index] = Catalog.make_stack(items[index], 3 if index > 3 else 1)
		inventory.slots[index].rarity = "mythic"
		inventory.slots[index].instance_id = "owned_%d" % index
		if index < 4: inventory.slots[index].magazine = 7 if index == 0 else index
	inventory.selected = 0
	inventory.reserves = {"light":49,"medium":191,"shells":23,"heavy":17,"belt":413}
	var before := totals(inventory.drop_manifest())
	check(stage.on_player_eliminated(2,4,3.0,"early").is_empty(), "Living actor cannot transfer inventory")
	state.alive = false
	var events: Array = stage.on_player_eliminated(2,4,3.0,"kill_a")
	check(events.size() == 1 and stage.drops.size() == 11, "Final elimination transfers every occupied slot and every reserve caliber")
	check(totals(stage.drops.values()) == before, "All loaded magazines, stacks and exact reserve totals are conserved")
	check(inventory.drop_manifest().is_empty(), "Transferred inventory is empty after commit")
	check(stage.on_player_eliminated(2,4,3.1,"different_event").is_empty() and stage.drops.size() == 11, "Generation receipt rejects duplicate events and repeated death callbacks")
	var weapon: Dictionary = stage.drops.values()[0]
	check(weapon.rarity == "mythic" and weapon.magazine == 7 and weapon.stack.instance_id == "owned_0", "Weapon identity, rarity and magazine survive the transfer")
	check(is_equal_approx(weapon.position.y, 0.025) and weapon.duration > 2 and weapon.origin.y > 70, "Airborne elimination resolves a real ground point and a finite gravity arc")
	var landing: Vector3 = weapon.origin + weapon.initial_velocity * weapon.duration + Vector3.DOWN * weapon.gravity * weapon.duration * weapon.duration * 0.5
	check(landing.distance_to(weapon.position) < 0.001, "Authoritative ballistic contract terminates at the shared final position")
	var snapshot: Dictionary = stage.snapshot(2)
	check(snapshot.drops.size() == 11 and snapshot.drops[0].position is Array and snapshot.drops[0].initial_velocity is Array, "Snapshot alone reconstructs authoritative drops for a late join")
	var survivor := {"alive":true,"position":weapon.position,"health":100}
	stage.ensure_player(3,survivor)
	check(stage.action(3,{"type":"pickup","id":weapon.id},10.0).ok, "Living survivor picks up the authoritative weapon")
	check(stage.inventories[3].slots[0].magazine == 7 and stage.inventories[3].slots[0].rarity == "mythic", "Pickup keeps magazine and rarity rather than restoring catalog defaults")
	check(not stage.action(3,{"type":"pickup","id":weapon.id},10.0).ok, "Competing or repeated pickup cannot duplicate a removed drop")
	var ammo: Dictionary = {}
	for drop in stage.drops.values():
		if drop.item == "ammo_medium": ammo = drop
	survivor.position = ammo.position
	stage.inventories[3].reserves.medium = 495
	check(stage.action(3,{"type":"pickup","id":ammo.id},11.0).ok and stage.drops[ammo.id].count == 186 and stage.inventories[3].reserves.medium == 500, "Partial ammo pickup leaves exact excess under the same drop ID")
	check(not stage.action(3,{"type":"pickup","id":ammo.id},11.0).ok and stage.drops[ammo.id].count == 186, "Full ammo race leaves the remaining world stack unchanged")
	var stacks := make_stage()
	stacks.ensure_player(16,{"alive":true,"position":Vector3.ZERO})
	for index in 6: stacks.inventories[16].slots[index] = Catalog.make_stack("rifle")
	stacks.inventories[16].slots[0] = Catalog.make_stack("grenade",5)
	var pile: int = stacks._spawn_drop(Catalog.make_stack("grenade",6),Vector3.ZERO,0,Vector3.UP)
	check(stacks.action(16,{"type":"pickup","id":pile},2).ok and stacks.inventories[16].slots[0].count == 6 and stacks.drops[pile].count == 5, "Partial consumable or grenade stacking leaves every excess unit in the world")
	var wall_stage := Authority.new()
	wall_stage.configure(15016,"battle_royale",[Vector3.ZERO],func(_x,_z): return 0.0, func(from: Vector3,to: Vector3):
		if from.x <= 0.4 and to.x > 0.4 or from.x >= 0.4 and to.x < 0.4:
			var position := from.lerp(to,(0.4-from.x)/(to.x-from.x))
			if position.y > 0 and position.y < 4: return {"position":position,"normal":Vector3.LEFT}
		return {})
	wall_stage.ensure_player(19,{"alive":false,"position":Vector3.ZERO})
	for index in 6: wall_stage.inventories[19].slots[index] = Catalog.make_stack("rifle")
	wall_stage.on_player_eliminated(19,0,2)
	var clear := true
	for drop in wall_stage.drops.values():
		if drop.position.x > 0.22: clear = false
	check(clear, "Radial launch stays on the victim's accessible side of a nearby wall")
	var capped := make_stage()
	var dead := {"alive":false,"position":Vector3.ZERO,"health":0}
	capped.ensure_player(7,dead)
	capped.inventories[7].slots[0] = {"id":"sniper","count":1,"rarity":"legendary","magazine":2}
	for index in Authority.MAX_DROPS:
		capped._spawn_drop(Catalog.make_stack("medkit"),Vector3.ZERO,0,Vector3.UP)
	capped.on_player_eliminated(7,0,2,"capped")
	check(capped.drops.size() == Authority.MAX_DROPS + 1 and capped.inventories[7].drop_manifest().is_empty(), "Chest drop cap never destroys transferred elimination items")
	var picked: Dictionary = capped.drops.values()[-1]
	capped.ensure_player(8,{"alive":true,"position":picked.position})
	for index in 6: capped.inventories[8].slots[index] = {"id":"rifle","count":1,"rarity":"epic","magazine":index + 1}
	check(capped.action(8,{"type":"pickup","id":picked.id,"slot":2},5).ok, "Full inventory explicit swap works while the world is at its budget")
	check(capped.drops.size() == Authority.MAX_DROPS + 1 and capped.inventories[8].slots[2].magazine == 2, "Swap exchanges one exact loaded weapon for another without drop loss")
	var swapped: Dictionary = capped.drops.values()[-1]
	check(swapped.item == "rifle" and swapped.magazine == 3 and swapped.rarity == "epic", "Swapped ground weapon retains original loaded magazine and rarity")
	var zombies := make_stage("zombies")
	zombies.ensure_player(9,{"alive":false,"position":Vector3.ZERO})
	var zombie_inventory: Array = zombies.inventories[9].snapshot()
	var zombie_reserves: Dictionary = zombies.inventories[9].reserves.duplicate()
	check(zombies.on_player_eliminated(9,0,2).is_empty() and zombies.drops.is_empty() and zombies.inventories[9].snapshot() == zombie_inventory and zombies.inventories[9].reserves == zombie_reserves, "Zombie human death preserves inventory and existing resource rules")
	var rooms := Rooms.new()
	rooms.configure(func(_x,_z): return 0.0)
	rooms.create_room(12,0)
	var pvp := make_stage("pvp")
	pvp.ensure_player(12,rooms.get_state(12))
	rooms.inventory_eliminated = pvp.on_player_eliminated
	check(rooms.eliminate_player(12,4,0,"ocean") and not pvp.drops.is_empty(), "Registry final elimination commits drops immediately before the kill event is delivered")
	check(pvp.inventories[12].slots[0].id == "melee" and pvp.inventories[12].reserves.medium == 0, "Permanent cosmetic tool stays owned while match reserves leave inventory")
	var explore := make_stage("explore")
	var knocked := {"alive":false,"downed":true,"position":Vector3.ZERO,"generation":0}
	explore.ensure_player(21,knocked)
	check(explore.on_player_eliminated(21,0,4).is_empty() and explore.drops.is_empty(), "A downed actor keeps all inventory until a final elimination")
	knocked.downed = false
	explore.on_player_eliminated(21,0,5)
	explore.reset_player(21)
	check(knocked.generation == 1 and knocked.alive and explore.inventories[21].has_weapon("rifle") and explore.inventories[21].reserves.medium == 90, "Compatible explore respawn gets the normal starter inventory for its new generation")
	knocked.alive = false
	check(not explore.on_player_eliminated(21,1,10).is_empty() and explore.on_player_eliminated(21,0,10).is_empty(), "A new life can transfer once while stale generation callbacks are rejected")
	var ocean := make_stage()
	ocean.configure_drop_surface(func(x,z): return absf(x) < 20 and absf(z) < 20)
	ocean.ensure_player(14,{"alive":false,"position":Vector3(750,-30,0)})
	ocean.inventories[14].slots[0] = Catalog.make_stack("grenade",5)
	ocean.on_player_eliminated(14,0,4)
	var recovered: Dictionary = ocean.drops.values()[0]
	check(recovered.position.is_finite() and absf(recovered.position.x) < 20 and is_equal_approx(recovered.position.y, 0.025), "Ocean and out-of-map death recovers inventory onto an accessible authoritative surface")
	print("Elimination drops 0.1.5: %d/%d passed" % [checks-failures,checks])
	quit(0 if failures == 0 else 1)
