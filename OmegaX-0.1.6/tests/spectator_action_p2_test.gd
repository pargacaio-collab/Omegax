extends "res://tests/spectator_inventory_p2_test.gd"
## Only the newly added observed-consumable contract; earlier 29 checks stay approved.
func run() -> void:
	var f := fixture()
	var battle: RefCounted = f.battle
	battle.eliminate(2, "rifle", 10, 3)
	var action := {"item":"big_shield", "slot":2, "started":10.0, "duration":5.0, "position":Vector3(1,0,2), "damage_revision":8}
	f.stage.actions[3] = action
	var observed: Dictionary = battle.snapshot(11.25, 2).spectator_inventory
	check(observed.actor_id == 3 and observed.action.item == "big_shield" and is_equal_approx(observed.action.remaining, 3.75), "Observed action uses the approved actor and authority time")
	check(not observed.action.has("position") and not observed.action.has("damage_revision"), "Private implementation fields stay out of presentation")
	observed.action.item = "modified"
	check(action.item == "big_shield" and action.position == Vector3(1,0,2), "Observation cannot mutate the live consumable action")
	check(battle.snapshot(11.25, 3).spectator_inventory.is_empty() and battle.snapshot(11.25, 4).spectator_inventory.is_empty(), "Living participants cannot inspect another player's consumption")
	var direct := Direct.new()
	direct._battle = battle
	direct._peer_to_actor = {222:2,333:3,444:4}
	direct._actor_to_peer = {2:222,3:333,4:444}
	var wire: Dictionary = direct._battle_snapshot(222)
	check(wire.spectator_inventory.actor_id == 333 and wire.spectator_inventory.action.item == "big_shield", "ENet preserves action data while remapping the approved actor")
	direct._battle = null
	direct.free()
	f.stage.actions.erase(3)
	check(battle.snapshot(12, 2).spectator_inventory.action.is_empty(), "Cancellation clears the next observed action immediately")
	battle.eliminate(3, "rifle", 13, 4)
	f.stage.actions[4] = {"item":"medkit", "slot":3, "started":12.0, "duration":8.0}
	var next: Dictionary = battle.snapshot(14, 2).spectator_inventory
	check(next.actor_id == 4 and next.action.item == "medkit" and is_equal_approx(next.action.remaining, 6.0), "Killer-chain transfer replaces the old consumable data")
	battle.cleanup()
	print("SpectatorActionP2: ", checks-failures, "/", checks)
	quit(1 if failures else 0)
