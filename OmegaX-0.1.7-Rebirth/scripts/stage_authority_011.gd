class_name StageAuthority011
extends RefCounted
## Domínio autoritativo compartilhado pelo solo e pelo anfitrião ENet.
## Clientes solicitam ações; nunca fornecem vida, dano, loot ou resultados.

const Catalog = preload("res://scripts/item_catalog_011.gd")
const Inventory = preload("res://scripts/inventory_011.gd")
const LootLayout = preload("res://scripts/loot_layout_012.gd")
const Placement = preload("res://scripts/loot_placement_015.gd")
const Impulse = preload("res://scripts/impulse_grenade_019.gd")
const GRENADE_IDS := ["grenade", "impulse_grenade"]
const MAX_DROPS := 128
const MAX_GRENADES := 32
const INTERACT_RANGE := 3.0
const DROP_GROUND_CLEARANCE := 0.025
const FALLBACK_POINTS := [Vector3(5, 0, -42), Vector3(-65, 0, -40), Vector3(-119, 0, -102),
	Vector3(122, 0, -30), Vector3(158, 0, -13), Vector3(-104, 0, 126), Vector3(85, 0, 142),
	Vector3(-150, 0, 23), Vector3(139, 0, -90), Vector3(32, 0, 18), Vector3(-32, 0, 24), Vector3(26, 0, -14)]
var _pack_support_memo: Dictionary = {}
var _pack_clear_memo: Dictionary = {}
var match_seed := 0
var mode := "explore"
var elimination_match_id := ""
var chests: Dictionary = {}
var drops: Dictionary = {}
var grenades: Dictionary = {}
var inventories: Dictionary = {}
var states: Dictionary = {}
var actions: Dictionary = {}
var revision := 0
var _height_at: Callable
var _collision_at: Callable
var _random := RandomNumberGenerator.new()
var _next_drop := 1
var _next_grenade := 1
var _now := 0.0
var _weights: Dictionary = {}
var region_limits: Dictionary = {}
var _candidates: Array = []
var _resource_receipts: Dictionary = {}
var _elimination_receipts: Dictionary = {}
var _drop_surface_valid: Callable


func configure(seed_value: int, game_mode: String, positions: Array = [], height_at: Callable = Callable(), collision_at: Callable = Callable()) -> void:
	match_seed = seed_value
	mode = game_mode
	elimination_match_id = ""
	_height_at = height_at
	_collision_at = collision_at
	_random.seed = match_seed
	_weights = Catalog.chest_weights(mode)
	chests.clear()
	drops.clear()
	grenades.clear()
	actions.clear()
	_next_drop = 1
	_next_grenade = 1
	_candidates.clear()
	_resource_receipts.clear()
	_elimination_receipts.clear()
	var points := positions if not positions.is_empty() else FALLBACK_POINTS
	for index in points.size():
		var spec: Dictionary = points[index] if points[index] is Dictionary else {}
		var point := _vector(spec.get("position", points[index]))
		if not point.is_finite() or absf(point.x) > 280.0 or absf(point.z) > 280.0: continue
		# 0.2.1: baú dentro de prédio (laboratório, bunker, usina) fica no piso real do
		# prédio; antes ele era "colado" no terreno e nascia enterrado embaixo do piso.
		var indoor := bool(spec.get("indoor", false))
		if not indoor: point.y = _height(point.x, point.z, point.y)
		var candidate := {"id": index + 1, "position": point, "region": str(spec.get("region", LootLayout._region(point))), "kind": str(spec.get("kind", "custom" if spec.is_empty() else "clearing")), "house_id": int(spec.get("house_id", 0)), "yaw": float(spec.get("yaw", 0.0)), "approach": _vector(spec.get("approach", point))}
		if indoor: candidate["indoor"] = true
		_candidates.append(candidate)
	_select_chests()
	revision += 1


func _select_chests() -> void:
	for candidate in LootLayout.select_fixed(_candidates):
		var chest: Dictionary = candidate.duplicate(true)
		chest.opened = false
		chests[int(chest.id)] = chest


func _draw_weapon(excluded: Array = []) -> String:
	var eligible: Array = []
	for item in Catalog.WEAPON_WEIGHTS:
		if not item in excluded: eligible.append(item)
	return str(eligible[_random.randi_range(0, eligible.size() - 1)]) if not eligible.is_empty() else ""


func _chest_items() -> Array:
	var weapon := _draw_weapon()
	var secondary := _weighted_pick(_weights)
	if Catalog.is_weapon(secondary): secondary = _draw_weapon([weapon])
	var consumable := _weighted_pick(Catalog.CONSUMABLE_WEIGHTS)
	var caliber := Catalog.ammo_for_weapon(weapon)
	if caliber.is_empty(): caliber = Catalog.ammo_for_weapon(secondary)
	# Uniform firearm categories imply uniform calibers. Knife-only chests
	# choose any caliber equally instead of producing the invalid "ammo_".
	var ammo := "ammo_" + caliber if not caliber.is_empty() else str(Catalog.AMMO_DROPS[_random.randi_range(0, Catalog.AMMO_DROPS.size() - 1)])
	return [weapon, secondary, consumable, ammo]


func ensure_player(id: int, state: Dictionary = {}) -> void:
	if id <= 0: return
	if not inventories.has(id):
		inventories[id] = Inventory.new()
		if mode == "battle_royale": inventories[id].reset_empty()
	if not states.has(id) or not state.is_empty():
		if state.is_empty(): state = {"health": 100, "shield": 0, "alive": true, "position": Vector3.ZERO}
		for entry in {"health": 100, "shield": 0, "alive": true, "position": Vector3.ZERO, "damage_revision": 0}:
			if not state.has(entry): state[entry] = {"health": 100, "shield": 0, "alive": true, "position": Vector3.ZERO, "damage_revision": 0}[entry]
		states[id] = state # A referência é a mesma do registro autoritativo da sala.


func remove_player(id: int) -> void:
	inventories.erase(id)
	states.erase(id)
	actions.erase(id)
	_elimination_receipts.erase(id)


func configure_drop_surface(validator: Callable) -> void:
	_drop_surface_valid = validator


func begin_elimination_match(match_id: String) -> void:
	if elimination_match_id != match_id:
		elimination_match_id = match_id
		_elimination_receipts.clear()


func on_player_eliminated(id: int, generation: int, now: float, elimination_id: String = "") -> Array:
	# This transaction belongs to the authoritative final elimination, independent
	# of victim animation, spectator selection, removal and event delivery.
	if mode == "zombies" or not inventories.has(id) or not states.has(id) or not is_finite(now): return []
	var state: Dictionary = states[id]
	if bool(state.get("alive", true)) or bool(state.get("downed", false)) or int(state.get("generation", 0)) != generation: return []
	var receipt := "%d:%d" % [id, generation]
	if int(_elimination_receipts.get(id, -1)) >= generation: return []
	_now = maxf(_now, now)
	var inventory: Inventory011 = inventories[id]
	# Combat owns the active magazine; other slots already carry their own value.
	var selected := int(inventory.selected)
	if selected >= 0 and selected < inventory.slots.size() and str(inventory.slots[selected].get("id", "")) == str(state.get("weapon_id", "")):
		inventory.slots[selected].magazine = int(state.get("ammo", inventory.slots[selected].get("magazine", 0)))
	var manifest := inventory.drop_manifest()
	var anchor := _drop_ground_position(_position(id))
	var event_id := elimination_id if not elimination_id.is_empty() else "%d:%s" % [match_seed, receipt]
	if not elimination_match_id.is_empty(): event_id = "%s:%d" % [elimination_match_id, id]
	var created: Array = []
	# Plan every final surface before changing either inventory or world. Inventory
	# transfers bypass the chest budget: reaching that budget must never eat items.
	var planned: Array = []
	for index in manifest.size():
		var phase := float(index) * 2.399963 + float(id % 19) * 0.31
		var radius := 0.65 + float(index % 3) * 0.35
		var point := anchor + Vector3(cos(phase), 0, sin(phase)) * radius
		var wall := _collision(anchor + Vector3.UP * 0.4, point + Vector3.UP * 0.4)
		if not wall.is_empty(): point = anchor
		point = _drop_ground_position(point)
		if point.distance_squared_to(anchor) > 3.0 * 3.0: point = anchor
		if not _collision(anchor + Vector3.UP * 0.4, point + Vector3.UP * 0.4).is_empty(): point = anchor
		planned.append(point)
	for index in manifest.size():
		var origin := _position(id) + Vector3.UP * 0.5
		if Vector2(origin.x - anchor.x, origin.z - anchor.z).length() > 3.0: origin = anchor + Vector3.UP * 0.9
		origin.y = clampf(origin.y, anchor.y + 0.3, anchor.y + 120.0)
		var drop_id := _spawn_drop(manifest[index], planned[index], now, origin, true, true)
		drops[drop_id].source_player = id
		drops[drop_id].generation = generation
		drops[drop_id].elimination_id = event_id
		created.append(drop_id)
	inventory.commit_drop_manifest()
	actions.erase(id)
	_elimination_receipts[id] = generation
	revision += 1
	return [{"kind": "inventory_dropped", "player": id, "generation": generation, "elimination_id": event_id, "drop_ids": created, "position": _array(anchor)}]


func on_player_respawned(id: int, generation: int, _time: float = 0.0) -> void:
	if mode == "explore" and inventories.has(id) and int(_elimination_receipts.get(id, -2)) == generation - 1:
		inventories[id].reset()
		states[id].weapon_id = "rifle"
		states[id].ammo = int(Catalog.get_item("rifle").capacity)
		revision += 1


func reset_player(id: int, reset_inventory := false) -> void:
	ensure_player(id)
	states[id].generation = int(states[id].get("generation", 0)) + 1
	on_player_respawned(id, int(states[id].generation))
	states[id].health = 100
	states[id].shield = 0
	states[id].alive = true
	states[id].damage_revision = int(states[id].get("damage_revision", 0)) + 1
	actions.erase(id)
	if reset_inventory: inventories[id].reset()
	revision += 1


func set_position(id: int, position: Vector3) -> void:
	if states.has(id) and position.is_finite(): states[id].position = position


func has_weapon(id: int, weapon: String) -> bool:
	return inventories.has(id) and inventories[id].has_weapon(weapon)


func take_ammo(id: int, weapon: String, needed: int) -> int:
	if not inventories.has(id): return 0
	var amount: int = inventories[id].take_ammo(weapon, needed)
	if amount > 0: revision += 1
	return amount


func apply_damage(id: int, amount: int) -> Dictionary:
	if not states.has(id) or not bool(states[id].get("alive", false)) or amount <= 0:
		return {"damage": 0, "shield_damage": 0, "health_damage": 0, "shield_broken": false}
	var state: Dictionary = states[id]
	var shield_damage := mini(clampi(amount, 0, 10000), int(state.get("shield", 0)))
	state.shield = maxi(0, int(state.get("shield", 0)) - shield_damage)
	var health_damage := mini(int(state.get("health", 100)), amount - shield_damage)
	state.health = maxi(0, int(state.get("health", 100)) - health_damage)
	state.alive = int(state.health) > 0
	state.damage_revision = int(state.get("damage_revision", 0)) + 1
	actions.erase(id)
	if not bool(state.alive): on_player_eliminated(id, int(state.get("generation", 0)), _now)
	revision += 1
	return {"damage": shield_damage + health_damage, "shield_damage": shield_damage, "health_damage": health_damage,
		"health": state.health, "shield": state.shield, "shield_broken": shield_damage > 0 and int(state.shield) == 0}


func action(id: int, request: Dictionary, now: float) -> Dictionary:
	if not states.has(id) or not is_finite(now): return _error("Jogador indisponível.")
	_now = now
	var kind := str(request.get("type", request.get("action", "")))
	if kind == "cancel_use":
		var had_action := actions.has(id)
		actions.erase(id)
		if had_action: revision += 1
		return _success([{"kind": "action_cancelled", "player": id}] if had_action else [])
	if not bool(states[id].get("alive", false)) or bool(states[id].get("downed", false)):
		return _error("Ação indisponível neste estado.")
	match kind:
		"open_chest": return _open_chest(id, _integer(request.get("id")), now)
		"pickup": return _pickup(id, _integer(request.get("id")), _integer(request.get("slot", -1)), now)
		"move":
			if actions.has(id): return _error("Interrompa o uso antes de organizar.")
			return _success() if inventories[id].move(_integer(request.get("from")), _integer(request.get("to"))) else _error("Slots inválidos.")
		"drop": return _drop_slot(id, _integer(request.get("slot")), now)
		"select":
			var slot := _integer(request.get("slot"))
			if slot < 0 or slot >= Inventory.SLOT_COUNT or inventories[id].slots[slot].is_empty(): return _error("Slot vazio.")
			actions.erase(id)
			inventories[id].selected = slot
			revision += 1
			return _success()
		"use": return _start_use(id, _integer(request.get("slot")), now)
		"throw_grenade": return _throw_grenade(id, _vector(request.get("direction")), now, str(request.get("item", "")))
	return _error("Ação desconhecida.")


func _open_chest(id: int, chest_id: int, now: float) -> Dictionary:
	if not chests.has(chest_id) or bool(chests[chest_id].opened): return _error("Baú indisponível.")
	var chest: Dictionary = chests[chest_id]
	if not _in_range(id, chest.position, chest_id): return _error("Aproxime-se do baú sem obstáculos.")
	if drops.size() + 4 > MAX_DROPS: return _error("Libere espaço para os quatro itens do baú.")
	var event_id := "%d:chest:%d:%d" % [match_seed, chest_id, revision + 1]
	var emitted: Array = []
	var events: Array = [{"kind": "chest_opened", "id": chest_id, "player": id, "position": _array(chest.position), "event_id": event_id, "drop_ids": emitted, "time": now}]
	var random_state := _random.state
	var chosen := _chest_items()
	var planned := _chest_drop_positions(chest, chosen)
	if planned.size() != chosen.size():
		_random.state = random_state
		return _error("Libere espaço no chão ao redor do baú.")
	chest.opened = true
	for index in chosen.size():
		var item := str(chosen[index])
		var point: Vector3 = planned[index]
		var origin: Vector3 = chest.position + Vector3.UP * 0.72
		var drop_id := _spawn_drop(Catalog.make_stack(item, int(Catalog.get_item(item).get("drop_count", 1))), point, now + 0.10, origin, false, true)
		if drop_id == 0: continue
		var data: Dictionary = drops[drop_id]
		data.duration = 0.92
		data.gravity = 10.0
		data.initial_velocity = ((data.position as Vector3) - origin) / 0.92 + Vector3.UP * 4.6
		data.source_chest = chest_id
		data.source_event = event_id
		emitted.append(drop_id)
	revision += 1
	return _success(events)


func _chest_drop_positions(chest: Dictionary, chosen: Array) -> Array:
	var occupied: Array = []
	for drop in drops.values():
		if (_vector(drop.position) - chest.position).length_squared() < 36.0:
			occupied.append(Placement.footprint(str(drop.item), int(drop.id), _vector(drop.position)))
	for other in chests.values():
		if (other.position as Vector3).distance_squared_to(chest.position) > 36.0: continue
		var turn := Basis(Vector3.UP, float(other.get("yaw", 0.0)))
		occupied.append({"position": other.position, "right": turn.x, "back": turn.z, "half": Vector2(0.57, 0.43), "height": 0.8})
	var order: Array = range(chosen.size())
	order.sort_custom(func(a, b):
		var size_a: Array = Placement.dimensions(str(chosen[a])).size
		var size_b: Array = Placement.dimensions(str(chosen[b])).size
		return float(size_a[0]) * float(size_a[2]) > float(size_b[0]) * float(size_b[2]))
	var planned: Array = []
	planned.resize(chosen.size())
	var budget := [1600]
	# 0.2.7: a busca volta atrás e testa de novo as mesmas posições, cada uma com
	# dezenas de raios de colisão (num baú apertado chegava a ~76 ms no PC, meio
	# segundo travado no celular). O mundo não muda durante a busca: cada posição
	# e cada folga de item são calculadas uma vez só. O resultado é o mesmo.
	_pack_support_memo.clear()
	_pack_clear_memo.clear()
	var packed := _pack_chest_drops(chest, chosen, order, 0, planned, occupied, [], budget)
	_pack_support_memo.clear()
	_pack_clear_memo.clear()
	return planned if packed else []


func _pack_chest_drops(chest: Dictionary, chosen: Array, order: Array, depth: int, planned: Array, occupied: Array, directions: Array, budget: Array) -> bool:
	if depth >= order.size(): return true
	var index: int = order[depth]
	var indoor := str(chest.get("kind", "")) == "house"
	var desired := lerpf(-1.0, 1.0, float(index) / maxf(1.0, chosen.size() - 1.0)) if indoor else float(index) * TAU / float(chosen.size())
	# Search the available floor around the chest. Never collapse failed rays to
	# one approach point or send loot through a wall to a distant free surface.
	for radius: float in [1.3, 1.58, 1.05, 1.85, 2.1, 2.4, 2.7]:
		for step in 48:
			var offset := 0 if step == 0 else ceili(float(step) * 0.5) * (1 if step % 2 == 1 else -1)
			var phase := desired + float(offset) * TAU / 48.0
			var direction := Vector3(0, 0, -1).rotated(Vector3.UP, float(chest.get("yaw", 0.0)) + phase) if indoor else Vector3(cos(phase), 0, sin(phase))
			var distinct := true
			for previous: Vector3 in directions:
				if direction.dot(previous) > cos(0.22): distinct = false; break
			if not distinct: continue
			var at: Vector3 = chest.position + direction * radius
			var support_key := at
			if _pack_support_memo.has(support_key): at = _pack_support_memo[support_key]
			else:
				at = _supported_drop_position(at)
				_pack_support_memo[support_key] = at
			var shape := Placement.footprint(str(chosen[index]), _next_drop + index, at)
			var free := true
			for other: Dictionary in occupied:
				if Placement.overlaps(shape, other): free = false; break
			if not free: continue
			budget[0] -= 1
			if int(budget[0]) <= 0: return false
			var clear_key := [str(chosen[index]), _next_drop + index, support_key]
			var clear: bool
			if _pack_clear_memo.has(clear_key): clear = bool(_pack_clear_memo[clear_key])
			else:
				clear = _chest_landing_clear(chest, shape)
				_pack_clear_memo[clear_key] = clear
			if not clear: continue
			planned[index] = at
			occupied.append(shape)
			directions.append(direction)
			if _pack_chest_drops(chest, chosen, order, depth + 1, planned, occupied, directions, budget): return true
			directions.pop_back()
			occupied.pop_back()
	return false


func _chest_landing_clear(chest: Dictionary, shape: Dictionary) -> bool:
	var at: Vector3 = shape.position
	if not at.is_finite() or absf(at.x) > 266.0 or absf(at.z) > 266.0 or absf(at.y - (chest.position as Vector3).y) > 0.75: return false
	if _drop_surface_valid.is_valid() and not bool(_drop_surface_valid.call(at.x, at.z)): return false
	var right: Vector3 = shape.right
	var back: Vector3 = shape.back
	var half: Vector2 = shape.half
	# Probe the whole rendered volume, including the long weapon barrel and the
	# shield/medkit body. A clear centre ray alone does not establish clearance.
	for x in [-half.x, 0.0, half.x]:
		for z in [-half.y, 0.0, half.y]:
			var sample: Vector3 = at + right * x + back * z
			if absf(sample.x) > 266.0 or absf(sample.z) > 266.0: return false
			if _drop_surface_valid.is_valid() and not bool(_drop_surface_valid.call(sample.x, sample.z)): return false
			if absf(_height(sample.x, sample.z, at.y) + DROP_GROUND_CLEARANCE - at.y) > 0.16: return false
	for y: float in [0.025, float(shape.height) * 0.5, float(shape.height) + 0.025]:
		var center := at + Vector3.UP * y
		var steps := maxi(2, ceili(half.y * 2.0 / 0.12))
		for n in range(steps + 1):
			var line := center + back * lerpf(-half.y, half.y, float(n) / float(steps))
			if _loot_ray_blocked(line - right * half.x, line + right * half.x, int(chest.id)): return false
		steps = maxi(2, ceili(half.x * 2.0 / 0.12))
		for n in range(steps + 1):
			var line := center + right * lerpf(-half.x, half.x, float(n) / float(steps))
			if _loot_ray_blocked(line - back * half.y, line + back * half.y, int(chest.id)): return false
	var origin: Vector3 = chest.position + Vector3.UP * 0.72
	# The same ballistic curve is checked and then sent to every presentation.
	for x in [-half.x, half.x]:
		for z in [-half.y, half.y]:
			var corner: Vector3 = right * x + back * z + Vector3.UP * (float(shape.height) * 0.5)
			var before: Vector3 = origin + corner
			for n in range(1, 13):
				var t := float(n) / 12.0
				var after: Vector3 = origin.lerp(at, t) + Vector3.UP * (0.5 * 10.0 * 0.92 * 0.92 * t * (1.0 - t)) + corner
				if _loot_ray_blocked(before, after, int(chest.id)): return false
				before = after
	return true


func _loot_ray_blocked(from: Vector3, to: Vector3, chest_id: int) -> bool:
	var delta := to - from
	var length := delta.length()
	if length < 0.0001: return false
	var direction := delta / length
	var cursor := from
	for _step in 24:
		var hit := _collision(cursor, to)
		if hit.is_empty(): return false
		if int(hit.get("chest_id", 0)) != chest_id: return true
		# The launch legitimately begins inside its own chest. Advance only past
		# that collider, retaining the remaining ray to catch the wall behind it.
		cursor = _vector(hit.get("position", cursor)) + direction * 0.05
		if (cursor - from).dot(direction) >= length: return false
	return true


func on_zombie_killed(event: Dictionary, _weapon: String = "rifle", actor_id: int = 1) -> Array:
	# 0.2.0: o zumbi corrompido (Floresta Corrompida) larga munição em qualquer modo.
	var corrupted := bool(event.get("corrupted", false))
	if mode != "zombies" and not corrupted: return []
	var receipt := "%s:enemy:%d" % [str(event.get("match_id", "")), int(event.get("id", event.get("zombie_id", 0)))]
	if _resource_receipts.has(receipt): return []
	_resource_receipts[receipt] = true
	if _random.randf() > (Catalog.CORRUPTED_AMMO_DROP_CHANCE if corrupted else Catalog.ZOMBIE_AMMO_DROP_CHANCE): return []
	var at := _vector(event.get("position", []))
	if not at.is_finite(): return []
	# A arma do atacante não participa do sorteio: cada calibre tem exatamente
	# uma entrada e a mesma probabilidade, sem favorecer o equipamento atual.
	var item: String = Catalog.AMMO_DROPS[_random.randi_range(0, Catalog.AMMO_DROPS.size()-1)]
	var count := int(Catalog.get_item(item).get("drop_count", 20))
	var stack := Catalog.make_stack(item, count)
	var grounded := _drop_ground_position(at)
	_spawn_drop(stack, grounded, _now, at + Vector3.UP * 0.25)
	revision += 1
	return [{"kind": "resource_drop", "player": actor_id, "item": item, "position": _array(grounded)}]


func on_wave_completed(event: Dictionary, now: float) -> Array:
	if mode != "zombies" or not is_finite(now): return []
	var wave := int(event.get("wave", 0))
	var receipt := "%s:wave:%d" % [str(event.get("match_id", "")), wave]
	if wave <= 0 or _resource_receipts.has(receipt): return []
	_resource_receipts[receipt] = true
	var events: Array = []
	if bool(event.get("final_wave", false)): return events
	var supplied := {}
	for id in states:
		if not bool(states[id].get("alive", false)): continue
		var at := _position(int(id))
		var resources: Dictionary = event.get("resources", {"ammo_medium":90,"ammo_light":120,"ammo_shells":20,"ammo_heavy":10,"ammo_belt":100})
		var index := 0
		var received := {}
		for item in resources:
			var info: Dictionary = Catalog.get_item(str(item))
			if str(info.get("kind", "")) != "ammo": continue
			var count := clampi(int(resources[item]), 0, int(info.get("stack", 0)))
			if count <= 0: continue
			# A recompensa finita entra na reserva por calibre. O limite do lote de
			# drops não pode eliminar a munição necessária às ondas seguintes.
			var awarded: Dictionary = inventories[id].add_item(Catalog.make_stack(str(item), count))
			received[str(item)] = int(awarded.get("accepted", 0))
			var overflow := int(awarded.get("remaining", 0))
			if overflow <= 0: continue
			var direction := Vector3(cos(index * 1.2566), 0, sin(index * 1.2566))
			var point := at + direction * 1.8
			point.y = _height(point.x, point.z, at.y) + 0.15
			_spawn_drop(Catalog.make_stack(str(item), overflow), point, now, at + Vector3.UP)
			index += 1
		supplied[int(id)] = received
	if wave in [3, 6, 9]:
		var remaining := 5
		for chest in chests.values():
			if remaining <= 0: break
			if not bool(chest.opened): continue
			var far := true
			for state in states.values():
				if bool(state.get("alive", false)) and (state.position as Vector3).distance_to(chest.position) < 24: far = false; break
			if far:
				chest.opened = false
				remaining -= 1
		events.append({"kind": "chests_restocked", "wave": wave, "count": 5 - remaining})
	revision += 1
	events.append({"kind": "wave_resources", "wave": wave, "resources": supplied})
	return events


func _pickup(id: int, drop_id: int, slot: int, now: float) -> Dictionary:
	if not drops.has(drop_id): return _error("Item indisponível.")
	var drop: Dictionary = drops[drop_id]
	if now - float(drop.born) < 0.35 or not _in_range(id, drop.position): return _error("Aproxime-se do item.")
	var stack: Dictionary = drop.get("stack", {"id": drop.item, "count": drop.count, "rarity": drop.rarity}).duplicate(true)
	stack.count = int(drop.count)
	if drop.has("magazine"): stack.magazine = drop.magazine
	var result: Dictionary = inventories[id].add_item(stack, slot, slot >= 0)
	if not bool(result.ok): return _error("Inventário cheio. Selecione o slot que deseja trocar.")
	if int(result.remaining) == 0: drops.erase(drop_id)
	else:
		drop.count = int(result.remaining)
		if drop.has("stack"): drop.stack.count = int(result.remaining)
	if not (result.dropped as Dictionary).is_empty():
		var point: Vector3 = _position(id) + Vector3(0.6, 0.1, 0.4)
		point.y = _height(point.x, point.z, point.y) + 0.16
		_spawn_drop(result.dropped, point, now, _position(id) + Vector3.UP, true)
	revision += 1
	return _success([{"kind": "pickup", "player": id, "item": str(stack.id), "count": int(result.accepted)}])


func _drop_slot(id: int, slot: int, now: float) -> Dictionary:
	if slot < 0 or slot >= Inventory.SLOT_COUNT or inventories[id].slots[slot].is_empty(): return _error("Slot vazio.")
	if inventories[id].is_permanent_slot(slot): return _error("A ferramenta permanece com o personagem.")
	if drops.size() >= MAX_DROPS: return _error("Há muitos itens próximos. Colete antes de descartar.")
	actions.erase(id)
	var stack: Dictionary = inventories[id].remove(slot, int(inventories[id].slots[slot].count))
	var point := _position(id) + Vector3(0.65, 0.0, 0.55)
	point.y = _height(point.x, point.z, point.y) + 0.16
	_spawn_drop(stack, point, now, _position(id) + Vector3.UP)
	revision += 1
	return _success([{"kind": "drop", "player": id, "item": str(stack.id)}])


func _start_use(id: int, slot: int, now: float) -> Dictionary:
	if actions.has(id): return _error("Já está usando um item.")
	if slot < 0 or slot >= Inventory.SLOT_COUNT or inventories[id].slots[slot].is_empty(): return _error("Slot vazio.")
	var item_id := str(inventories[id].slots[slot].id)
	if not Catalog.can_use(item_id, int(states[id].health), int(states[id].get("shield", 0))): return _error("Este item não pode ser usado agora.")
	var duration := float(Catalog.get_item(item_id).duration)
	actions[id] = {"kind": "consume", "item": item_id, "slot": slot, "started": now, "duration": duration,
		"damage_revision": int(states[id].get("damage_revision", 0)), "position": _position(id)}
	revision += 1
	return _success([{"kind": "consume_started", "player": id, "item": item_id, "duration": duration}])


## Qual granada lançar: a pedida (se válida), a selecionada, ou a primeira comum/de impulso.
func grenade_slot(id: int, wanted: String = "") -> int:
	if not inventories.has(id): return -1
	var inventory = inventories[id]
	if wanted in GRENADE_IDS:
		var exact: int = inventory.find_item(wanted)
		if exact >= 0: return exact
	var selected := int(inventory.selected)
	if selected >= 0 and selected < inventory.slots.size() and str(inventory.slots[selected].get("id", "")) in GRENADE_IDS: return selected
	for item in GRENADE_IDS:
		var slot: int = inventory.find_item(item)
		if slot >= 0: return slot
	return -1


func _throw_grenade(id: int, direction: Vector3, now: float, wanted: String = "") -> Dictionary:
	if not direction.is_finite() or direction.length_squared() < 0.5 or direction.length_squared() > 2.0: return _error("Direção inválida.")
	if grenades.size() >= MAX_GRENADES: return _error("Limite de granadas em movimento.")
	var slot: int = grenade_slot(id, wanted)
	if slot < 0: return _error("Sem granadas.")
	var item := str(inventories[id].slots[slot].get("id", "grenade"))
	direction = direction.normalized()
	var origin := _position(id) + Vector3.UP * 1.35
	var target := origin + direction * 0.6
	var hit := _collision(origin, target)
	if not hit.is_empty(): target = _vector(hit.get("position", origin)) - direction * 0.12
	inventories[id].remove(slot)
	actions.erase(id)
	var grenade_id := _next_grenade
	_next_grenade += 1
	var data: Dictionary = Catalog.get_item(item)
	grenades[grenade_id] = {"id": grenade_id, "owner": id, "item": item, "position": target, "velocity": direction * 13.0 + Vector3.UP * 4.5, "explode_at": now + float(data.get("fuse", 3.0))}
	revision += 1
	return _success([{"kind": "grenade_thrown", "id": grenade_id, "owner": id, "item": item, "position": _array(target)}])


func step(delta: float, now: float) -> Array:
	var events: Array = []
	if not is_finite(now) or not is_finite(delta) or delta < 0.0: return events
	_now = now
	if mode != "zombies":
		for id in states:
			if not bool(states[id].get("alive", true)) and not bool(states[id].get("downed", false)):
				events.append_array(on_player_eliminated(int(id), int(states[id].get("generation", 0)), now))
	for id in actions.keys():
		var use: Dictionary = actions[id]
		var slot := int(use.slot)
		if not states.has(id) or not bool(states[id].get("alive", false)) or bool(states[id].get("downed", false)) \
				or int(states[id].get("damage_revision", 0)) != int(use.damage_revision) \
				or _position(id).distance_squared_to(use.position) > 0.65 * 0.65 \
				or str(inventories[id].slots[slot].get("id", "")) != str(use.item):
			actions.erase(id)
			events.append({"kind": "action_cancelled", "player": id})
			revision += 1
			continue
		if now < float(use.started) + float(use.duration): continue
		var result := Catalog.apply_consumable(str(use.item), int(states[id].health), int(states[id].get("shield", 0)))
		if bool(result.applied):
			inventories[id].remove(slot)
			states[id].health = int(result.health)
			states[id].shield = int(result.shield)
			events.append({"kind": "consume_completed", "player": id, "item": str(use.item), "health": result.health, "shield": result.shield})
		actions.erase(id)
		revision += 1
	var elapsed := minf(delta, 0.25)
	var substeps := maxi(1, ceili(elapsed / 0.025))
	var dt := elapsed / float(substeps)
	for grenade_id in grenades.keys():
		var grenade: Dictionary = grenades[grenade_id]
		for _step in substeps: _move_grenade(grenade, dt)
		if now >= float(grenade.explode_at):
			events.append(explosion_event(grenade_id, grenade))
			grenades.erase(grenade_id)
			revision += 1
	return events


static func explosion_event(grenade_id: int, grenade: Dictionary) -> Dictionary:
	var event := {"kind": "explosion", "id": grenade_id, "owner": int(grenade.owner), "position": _array(grenade.position), "radius": 7.5, "damage": 100}
	if str(grenade.get("item", "grenade")) == "impulse_grenade":
		event.merge({"item": "impulse_grenade", "radius": Impulse.RADIUS, "damage": 0, "impulse": Impulse.IMPULSE}, true)
	return event


func _move_grenade(grenade: Dictionary, delta: float) -> void:
	grenade.velocity += Vector3.DOWN * 14.0 * delta
	var before: Vector3 = grenade.position
	var after: Vector3 = before + (grenade.velocity as Vector3) * delta
	var hit := _collision(before, after)
	if not hit.is_empty():
		var normal := _vector(hit.get("normal", Vector3.UP)).normalized()
		grenade.position = _vector(hit.get("position", before)) + normal * 0.10
		grenade.velocity = (grenade.velocity as Vector3).bounce(normal) * 0.48
		return
	var floor_height := _height(after.x, after.z, -1000.0) + 0.10
	if after.y <= floor_height:
		after.y = floor_height
		grenade.velocity.y = absf(float(grenade.velocity.y)) * 0.42
		grenade.velocity.x *= 0.80
		grenade.velocity.z *= 0.80
		if absf(float(grenade.velocity.y)) < 0.35: grenade.velocity.y = 0.0
	grenade.position = after


func snapshot(id: int, now: float = -1.0) -> Dictionary:
	if is_finite(now) and now >= 0.0: _now = maxf(_now, now)
	var inventory: Inventory011 = inventories.get(id)
	var state: Dictionary = states.get(id, {})
	var current_action: Dictionary = actions.get(id, {}).duplicate(true)
	if not current_action.is_empty():
		current_action.remaining = maxf(0.0, float(current_action.started) + float(current_action.duration) - _now)
		current_action.erase("position")
		current_action.erase("damage_revision")
	return {"revision": revision, "seed": match_seed, "now": _now,
		"inventory": inventory.snapshot() if inventory != null else [], "selected": inventory.selected if inventory != null else 0,
		"reserves": inventory.reserves.duplicate() if inventory != null else {},
		"health": int(state.get("health", 100)), "shield": int(state.get("shield", 0)), "alive": bool(state.get("alive", true)),
		"action": current_action, "chests": _serialize(chests), "drops": _serialize(drops), "grenades": _serialize(grenades)}


func _serialize(entries: Dictionary) -> Array:
	var result: Array = []
	for value in entries.values():
		var item: Dictionary = value.duplicate(true)
		for key in item:
			if item[key] is Vector3: item[key] = _array(item[key])
		if item.has("explode_at"): item.fuse = maxf(0.0, float(item.explode_at) - _now)
		result.append(item)
	return result


func _spawn_drop(stack: Dictionary, at: Vector3, now: float, origin: Vector3, inventory_transfer := false, surface_resolved := false) -> int:
	if stack.is_empty() or not at.is_finite() or (not inventory_transfer and drops.size() >= MAX_DROPS): return 0
	if not surface_resolved: at = _drop_ground_position(at)
	var drop_id := _next_drop
	_next_drop += 1
	var duration := clampf((4.0 + sqrt(16.0 + 36.0 * maxf(0, origin.y - at.y))) / 18.0, 0.55, 5.0)
	var velocity := (at - origin) / duration + Vector3.UP * (9.0 * duration)
	drops[drop_id] = {"id": drop_id, "item": str(stack.id), "count": int(stack.count), "rarity": str(stack.rarity),
		"position": at, "origin": origin, "born": now, "duration": duration, "initial_velocity": velocity, "gravity": 18.0,
		"stack": stack.duplicate(true)}
	if stack.has("magazine"): drops[drop_id].magazine = int(stack.magazine)
	return drop_id


func _drop_ground_position(at: Vector3) -> Vector3:
	if not at.is_finite(): at = Vector3.ZERO
	# Clamp edge-ocean deaths to the island, then find the nearest valid support.
	at.x = clampf(at.x, -266.0, 266.0)
	at.z = clampf(at.z, -266.0, 266.0)
	var candidate := _supported_drop_position(at)
	if _valid_drop_surface(candidate): return candidate
	var source := candidate
	var require_path := not _drop_surface_valid.is_valid() or bool(_drop_surface_valid.call(source.x, source.z))
	for radius in [1.0, 2.0, 4.0, 8.0, 16.0, 32.0, 64.0]:
		for index in 12:
			var phase := float(index) * TAU / 12.0
			candidate = _supported_drop_position(at + Vector3(cos(phase), 0, sin(phase)) * radius)
			if _valid_drop_surface(candidate) and (not require_path or _collision(source + Vector3.UP * 0.4, candidate + Vector3.UP * 0.4).is_empty()): return candidate
	# A bounded path toward the map center also resolves far-ocean eliminations.
	for index in range(1, 65):
		candidate = _supported_drop_position(at.lerp(Vector3.ZERO, float(index) / 64.0))
		if _valid_drop_surface(candidate) and (not require_path or _collision(source + Vector3.UP * 0.4, candidate + Vector3.UP * 0.4).is_empty()): return candidate
	return _supported_drop_position(Vector3.ZERO)


func _supported_drop_position(at: Vector3) -> Vector3:
	# Os eventos de morte usam o centro/cabeça do alvo para os efeitos. Esse Y
	# não é um ponto de repouso do item. Procurar suporte sólido abaixo dele.
	var floor_y := _height(at.x, at.z, at.y)
	var from := Vector3(at.x, maxf(at.y+0.25,floor_y+0.3), at.z)
	var hit := _collision(from,Vector3(at.x,floor_y-0.4,at.z))
	if hit.get("position") is Vector3:
		var position: Vector3 = hit.position
		var normal: Vector3 = hit.get("normal",Vector3.UP)
		if position.is_finite() and normal.y >= 0.55 and position.y >= floor_y-0.1:
			floor_y = position.y
	return Vector3(at.x,floor_y+DROP_GROUND_CLEARANCE,at.z)


func _valid_drop_surface(at: Vector3) -> bool:
	if not at.is_finite() or absf(at.x) > 267.0 or absf(at.z) > 267.0: return false
	if _drop_surface_valid.is_valid() and not bool(_drop_surface_valid.call(at.x, at.z)): return false
	# Reject a point embedded in a wall/prop, while allowing a solid support floor.
	for direction in [Vector3.RIGHT, Vector3.FORWARD]:
		if not _collision(at + Vector3.UP * 0.25 - direction * 0.75, at + Vector3.UP * 0.25 + direction * 0.75).is_empty(): return false
	return true


func _weighted_pick(weights: Dictionary) -> String:
	var total := 0.0
	for value in weights.values(): total += maxf(0.0, float(value))
	var choice := _random.randf() * total
	for key in weights:
		choice -= maxf(0.0, float(weights[key]))
		if choice <= 0.0: return str(key)
	return str(weights.keys()[0])


func _in_range(id: int, at: Vector3, chest_id := 0) -> bool:
	if _position(id).distance_squared_to(at) > INTERACT_RANGE * INTERACT_RANGE: return false
	var hit := _collision(_position(id)+Vector3.UP*0.9, at+Vector3.UP*0.35)
	return hit.is_empty() or (chest_id > 0 and int(hit.get("chest_id",0)) == chest_id)


func _position(id: int) -> Vector3:
	return _vector(states.get(id, {}).get("position", Vector3.ZERO))


func _height(x: float, z: float, fallback: float) -> float:
	var value := float(_height_at.call(x, z)) if _height_at.is_valid() else fallback
	return value if is_finite(value) else fallback


func _collision(from: Vector3, to: Vector3) -> Dictionary:
	if not _collision_at.is_valid(): return {}
	var hit: Variant = _collision_at.call(from, to)
	return hit if hit is Dictionary else {}


static func _vector(value: Variant) -> Vector3:
	if value is Vector3: return value
	if value is Array and value.size() >= 3:
		for axis in 3:
			if not (value[axis] is int or value[axis] is float): return Vector3.INF
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return Vector3.INF


static func _array(value: Vector3) -> Array:
	return [value.x, value.y, value.z]


static func _integer(value: Variant) -> int:
	if value is float and not is_finite(value): return -999
	return int(value) if value is int or value is float else -999


func _success(events: Array = []) -> Dictionary:
	revision += 1
	return {"ok": true, "events": events}


func _error(message: String) -> Dictionary:
	return {"ok": false, "error": message, "events": []}
