class_name Inventory011
extends RefCounted
## Inventário da partida; nunca grava o perfil ou apaga cosméticos permanentes.

const Catalog = preload("res://scripts/item_catalog_011.gd")
const SLOT_COUNT := 6
var slots: Array = []
var reserves: Dictionary = {}
var selected := 1
var revision := 0
var permanent_tool := true


func _init() -> void:
	reset()


func reset() -> void:
	permanent_tool = true
	slots.clear()
	for _index in SLOT_COUNT:
		slots.append({})
	slots[0] = Catalog.make_stack("melee")
	slots[0].permanent_tool = true
	slots[1] = Catalog.make_stack("rifle")
	reserves = Catalog.DEFAULT_RESERVES.duplicate()
	selected = 1
	revision += 1


func reset_empty() -> void:
	permanent_tool = false
	slots.clear()
	for _index in SLOT_COUNT: slots.append({})
	reserves = {"light": 0, "medium": 0, "shells": 0, "heavy": 0, "belt": 0}
	selected = 0
	revision += 1


func snapshot() -> Array:
	return slots.duplicate(true)


func has_weapon(id: String) -> bool:
	if id == "melee" and permanent_tool:
		return true # A ferramenta cosmética nunca é perdida por uma troca de loot.
	for stack in slots:
		if str(stack.get("id", "")) == id:
			return true
	return false


func find_item(id: String) -> int:
	for index in slots.size():
		if str(slots[index].get("id", "")) == id:
			return index
	return -1


func is_permanent_slot(slot: int) -> bool:
	return slot >= 0 and slot < SLOT_COUNT and bool(slots[slot].get("permanent_tool", false))


func add_item(stack: Dictionary, preferred: int = -1, allow_swap := false) -> Dictionary:
	var id := str(stack.get("id", ""))
	var remaining := int(stack.get("count", 0))
	if not Catalog.is_valid(id) or remaining <= 0:
		return {"ok": false, "accepted": 0, "remaining": maxi(0, remaining), "dropped": {}}
	var item := Catalog.get_item(id)
	if str(item.kind) == "ammo":
		var caliber := str(item.caliber)
		var amount := mini(remaining, maxi(0, int(item.stack) - int(reserves.get(caliber, 0))))
		reserves[caliber] = int(reserves.get(caliber, 0)) + amount
		if amount > 0: revision += 1
		return {"ok": amount > 0, "accepted": amount, "remaining": remaining - amount, "dropped": {}}
	var original := remaining
	var limit := int(item.stack)
	if limit > 1:
		for index in slots.size():
			if str(slots[index].get("id", "")) != id: continue
			var added := mini(remaining, maxi(0, limit - int(slots[index].count)))
			slots[index].count += added
			remaining -= added
			if remaining == 0: break
	for index in slots.size():
		if remaining == 0: break
		if not slots[index].is_empty(): continue
		var added := mini(remaining, limit)
		slots[index] = _copy_stack(stack, added)
		remaining -= added
	var dropped: Dictionary = {}
	# Trocar com inventário cheio exige destino explícito. Sem isso, deixa o
	# restante no chão: arrastar/errar um toque nunca descarta outro item.
	if remaining > 0 and allow_swap and preferred >= 0 and preferred < SLOT_COUNT and not is_permanent_slot(preferred):
		dropped = slots[preferred].duplicate(true)
		slots[preferred] = _copy_stack(stack, mini(remaining, limit))
		remaining -= mini(remaining, limit)
	if original > remaining: revision += 1
	return {"ok": original > remaining, "accepted": original - remaining, "remaining": remaining, "dropped": dropped}


func _copy_stack(stack: Dictionary, count: int) -> Dictionary:
	# Preserve the match item rather than rebuilding a full magazine from the catalog.
	var result := stack.duplicate(true)
	var item := Catalog.get_item(str(stack.id))
	result.count = count
	result.rarity = str(stack.get("rarity", item.get("rarity", "common")))
	if Catalog.is_weapon(str(stack.id)):
		result.magazine = clampi(int(stack.get("magazine", item.get("capacity", 0))), 0, int(item.get("capacity", 0)))
	return result


func drop_manifest() -> Array:
	var result: Array = []
	for stack in slots:
		if stack.is_empty() or not Catalog.is_valid(str(stack.get("id", ""))): continue
		if bool(stack.get("permanent_tool", false)): continue
		if int(stack.get("count", 0)) > 0: result.append(stack.duplicate(true))
	for caliber in reserves:
		var amount := maxi(0, int(reserves[caliber]))
		if amount > 0 and Catalog.is_valid("ammo_" + str(caliber)):
			result.append({"id": "ammo_" + str(caliber), "count": amount, "rarity": "common"})
	return result


func commit_drop_manifest() -> void:
	for index in slots.size():
		if is_permanent_slot(index): continue
		slots[index] = {}
	for caliber in reserves: reserves[caliber] = 0
	selected = find_item("melee")
	if selected < 0: selected = 0
	revision += 1


func move(from: int, to: int) -> bool:
	if from < 0 or from >= SLOT_COUNT or to < 0 or to >= SLOT_COUNT or from == to:
		return false
	var temporary: Dictionary = slots[from]
	slots[from] = slots[to]
	slots[to] = temporary
	if selected == from: selected = to
	elif selected == to: selected = from
	revision += 1
	return true


func remove(slot: int, amount := 1) -> Dictionary:
	if slot < 0 or slot >= SLOT_COUNT or slots[slot].is_empty() or amount <= 0:
		return {}
	var result: Dictionary = slots[slot].duplicate(true)
	result.count = mini(amount, int(result.count))
	slots[slot].count -= int(result.count)
	if int(slots[slot].count) <= 0: slots[slot] = {}
	revision += 1
	return result


func take_ammo(weapon: String, needed: int) -> int:
	var caliber := Catalog.ammo_for_weapon(weapon)
	if caliber.is_empty() or needed <= 0: return 0
	var amount := mini(needed, int(reserves.get(caliber, 0)))
	reserves[caliber] = int(reserves.get(caliber, 0)) - amount
	if amount > 0: revision += 1
	return amount
