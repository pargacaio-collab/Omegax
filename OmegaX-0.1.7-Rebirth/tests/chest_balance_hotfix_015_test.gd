extends SceneTree
const Authority = preload("res://scripts/stage_authority_011.gd")
const Items = preload("res://scripts/item_catalog_011.gd")
# 0.1.9: as três armas novas entram com o mesmo peso (9 categorias equiprováveis).
const TYPES := ["rifle", "smg", "shotgun", "sniper", "heavy", "melee", "dmr", "tactical_shotgun", "compact_smg"]
var checks := 0
var failures := 0

class BlockedStage extends StageAuthority011:
	func _chest_drop_positions(_chest: Dictionary, _chosen: Array) -> Array:
		return []

func _initialize() -> void: call_deferred("run")

func check(ok: bool, caption: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(caption)

func make_stage(mode: String, value: int = 1505015) -> StageAuthority011:
	var stage := Authority.new()
	stage.configure(value, mode, [Vector3.ZERO], func(_x, _z): return 0.0)
	stage.ensure_player(2, {"id": 2, "alive": true, "health": 100, "shield": 0, "position": Vector3.ZERO})
	return stage

func run() -> void:
	for mode in ["battle_royale", "explore", "zombies"]:
		var stage := make_stage(mode)
		var primary := {}; var secondary := {}; var ammo := {}
		for type in TYPES: primary[type] = 0; secondary[type] = 0
		for type in Items.AMMO_DROPS: ammo[type] = 0
		var valid := true
		var unique := true
		var compatible := true
		for sample in 60000:
			var chosen := stage._chest_items()
			valid = valid and chosen.size() == 4
			var seen := {}
			for item in chosen:
				valid = valid and Items.is_valid(item)
				if Items.is_weapon(item):
					unique = unique and not seen.has(item)
					seen[item] = true
			primary[chosen[0]] += 1
			if Items.is_weapon(chosen[1]): secondary[chosen[1]] += 1
			ammo[chosen[3]] += 1
			var caliber := Items.ammo_for_weapon(chosen[0])
			if caliber.is_empty(): caliber = Items.ammo_for_weapon(chosen[1])
			if not caliber.is_empty(): compatible = compatible and chosen[3] == "ammo_" + caliber
		check(valid and unique and compatible, mode + ": 60,000 selections have four valid items, no repeated weapon and useful ammunition")
		for type in TYPES:
			check(absi(int(primary[type]) - 60000 / TYPES.size()) < 400, mode + ": equal primary category " + type)
		var secondary_total := 0
		for amount in secondary.values(): secondary_total += int(amount)
		for type in TYPES:
			check(absf(float(secondary[type]) - secondary_total / float(TYPES.size())) < 240, mode + ": equal secondary category " + type)
		# 0.1.9: a munição segue o calibre das armas sorteadas. Com 8 armas de fogo, leve,
		# média e cartuchos servem duas armas cada (2/8 das amostras) e pesada/cinta uma (1/8).
		var users := {}
		for type in TYPES:
			var caliber := Items.ammo_for_weapon(type)
			if not caliber.is_empty(): users["ammo_" + caliber] = int(users.get("ammo_" + caliber, 0)) + 1
		for type in Items.AMMO_DROPS:
			check(absf(float(ammo[type]) - 60000.0 * int(users.get(type, 0)) / 8.0) < 600.0, mode + ": ammunition follows weapon calibers " + type)
		print("CHEST_BALANCE_SAMPLE ", mode, " primary=", JSON.stringify(primary), " secondary=", JSON.stringify(secondary), " ammo=", JSON.stringify(ammo))
	var stage := make_stage("battle_royale")
	var opened_ok := true
	var knife_collected := false
	for index in 1200:
		stage.chests[1].opened = false
		stage.drops.clear()
		stage.states[2].position = Vector3.ZERO
		var response: Dictionary = stage.action(2, {"type": "open_chest", "id": 1}, index * 2.0)
		opened_ok = opened_ok and bool(response.ok) and stage.drops.size() == 4
		if not response.ok: continue
		var guns := {}
		for drop in stage.drops.values():
			opened_ok = opened_ok and int(drop.count) == int(Items.get_item(str(drop.item)).drop_count)
			opened_ok = opened_ok and str(drop.rarity) == Items.rarity(str(drop.item))
			opened_ok = opened_ok and (drop.position as Vector3).is_finite()
			if Items.is_weapon(str(drop.item)):
				opened_ok = opened_ok and not guns.has(drop.item)
				guns[drop.item] = true
		opened_ok = opened_ok and not stage.action(2, {"type": "open_chest", "id": 1}, index * 2.0).ok
		if not knife_collected:
			for drop_id in stage.drops.keys():
				var drop: Dictionary = stage.drops[drop_id]
				if str(drop.item) != "melee": continue
				stage.states[2].position = drop.position
				var pickup: Dictionary = stage.action(2, {"type": "pickup", "id": drop_id}, index * 2.0 + 1.5)
				knife_collected = bool(pickup.ok) and stage.inventories[2].find_item("melee") >= 0
				break
	check(opened_ok, "1,200 real chest opens retain four real resting/launching drops, counts, rarities and one opening receipt")
	check(knife_collected, "Actual match knife enters the real Battle Royale inventory through authoritative pickup")
	var limited := make_stage("battle_royale", 37)
	for id in 127: limited.drops[id] = {}
	var state_before: int = limited._random.state
	check(not limited.action(2, {"type": "open_chest", "id": 1}, 0).ok and not limited.chests[1].opened and limited.drops.size() == 127 and limited._random.state == state_before, "Full loot budget leaves the unopened chest, inventory and RNG untouched")
	var blocked := BlockedStage.new()
	blocked.configure(37, "battle_royale", [Vector3.ZERO], func(_x, _z): return 0.0)
	blocked.ensure_player(2, {"alive": true, "health": 100, "position": Vector3.ZERO})
	state_before = blocked._random.state
	check(not blocked.action(2, {"type": "open_chest", "id": 1}, 0).ok and not blocked.chests[1].opened and blocked.drops.is_empty() and blocked._random.state == state_before, "Blocked physical landing plan rolls back random choices without opening or partial drops")
	print("CHEST_BALANCE_HOTFIX ", checks - failures, "/", checks)
	quit(1 if failures else 0)
