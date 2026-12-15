class_name WorldRules012
extends RefCounted
## Regras leves e autoritativas; a apresentação não concede vida nem dano.
const ISLAND_HALF := 288.0
const OCEAN_Y := -2.0
const TECHNICAL_HALF := 900.0
const Coast = preload("res://scripts/coastline_012.gd")
const FIG_SITES := [Vector2(-48, 83), Vector2(90, 67), Vector2(-181, -141), Vector2(171, 156), Vector2(32, -160), Vector2(-131, 183)]
const FIG_HP := 200
const HEAL_RADIUS := 8.0
const FIRE_RADIUS := 5.0
const HEAL_PER_SECOND := 2.0
const BURN_SECONDS := 12.0
var figs: Dictionary = {}
var revision := 0
var _height: Callable
var _safe: Callable
var _blocked: Callable
var _amounts: Dictionary = {}


static func is_ocean(at: Vector3) -> bool:
	return Coast.is_ocean(at)


func configure(height_at: Callable, safe_at: Callable = Callable(), blocked: Callable = Callable(), placements: Variant = null) -> void:
	_height = height_at
	_safe = safe_at
	_blocked = blocked
	figs.clear()
	_amounts.clear()
	if placements is Array:
		for item in placements:
			var point: Vector3 = _vector(item.get("position")) if item is Dictionary else _vector(item)
			var id: int = int(item.get("id",figs.size()+1)) if item is Dictionary else figs.size()+1
			if not point.is_finite() or id < 1 or figs.has(id) or is_ocean(point):continue
			figs[id]={"id":id,"position":point,"state":"healthy","health":FIG_HP,"burn_remaining":0.0}
		revision += 1
		return
	for index in FIG_SITES.size():
		var chosen := Vector3.INF
		for attempt in 33:
			var offset := Vector2.ZERO if attempt == 0 else Vector2.from_angle(attempt * 2.399963) * sqrt(float(attempt)) * 3.0
			var point: Vector2 = FIG_SITES[index] + offset
			if _safe.is_valid() and not bool(_safe.call(point.x, point.y)): continue
			var height := float(_height.call(point.x, point.y)) if _height.is_valid() else 0.0
			if is_finite(height):
				chosen = Vector3(point.x, height, point.y)
				break
		if chosen.is_finite():
			figs[index + 1] = {"id": index + 1, "position": chosen, "state": "healthy", "health": FIG_HP, "burn_remaining": 0.0}
	revision += 1


func damage_ray(origin: Vector3, end: Vector3, amount: int, now: float) -> Array:
	if not origin.is_finite() or not end.is_finite() or amount <= 0: return []
	var ray := end - origin
	var length := ray.length()
	if length < 0.001: return []
	var nearest := length + 0.2
	var target := 0
	for id in figs:
		var fig: Dictionary = figs[id]
		if str(fig.state) != "healthy": continue
		var distance := RoomRegistry.ray_capsule(origin, ray / length, fig.position, 1.05, 6.7)
		if distance >= 0.0 and distance < nearest:
			nearest = distance
			target = int(id)
	return _damage(target, amount, now, false) if target > 0 else []


func damage_radius(origin: Vector3, radius: float, amount: int, now: float) -> Array:
	var events: Array = []
	if not origin.is_finite() or not is_finite(radius) or radius <= 0 or amount <= 0: return events
	for id in figs:
		var at: Vector3 = figs[id].position + Vector3.UP
		var distance := origin.distance_to(at)
		if distance <= radius and _clear(origin, at):
			events.append_array(_damage(int(id), maxi(1, roundi(amount * (1.0 - distance / radius))), now, true))
	return events


func _damage(id: int, amount: int, now: float, explosive: bool) -> Array:
	if not figs.has(id) or not is_finite(now) or str(figs[id].state) != "healthy": return []
	var fig: Dictionary = figs[id]
	fig.health = maxi(0, int(fig.health) - amount)
	if int(fig.health) <= 0 or explosive:
		fig.state = "burning"
		fig.burn_remaining = BURN_SECONDS
	revision += 1
	return [{"kind": "fig_ignited" if fig.state == "burning" else "fig_hit", "id": id, "position": _array(fig.position)}]


func step(delta: float, players: Dictionary, _now: float, storm: Dictionary = {}) -> Array:
	var events: Array = []
	if not is_finite(delta) or delta <= 0.0: return events
	delta = minf(delta, 0.25)
	for fig in figs.values():
		if fig.state == "burning":
			fig.burn_remaining = maxf(0.0, float(fig.burn_remaining) - delta)
			if float(fig.burn_remaining) <= 0.0:
				fig.state = "charred"
				revision += 1
				events.append({"kind": "fig_charred", "id": int(fig.id), "position": _array(fig.position)})
	for id in players:
		var state: Dictionary = players[id]
		if not bool(state.get("alive", false)) or bool(state.get("downed", false)): continue
		var at := _vector(state.get("position"))
		if not at.is_finite(): continue
		var heal := false
		var burn := false
		for fig in figs.values():
			var distance := at.distance_to(fig.position)
			if fig.state == "healthy" and distance < HEAL_RADIUS and _clear(at + Vector3.UP, fig.position + Vector3.UP * 1.5): heal = true
			if fig.state == "burning" and distance < FIRE_RADIUS: burn = true
		var key := str(id)
		var amount := float(_amounts.get(key, 0.0))
		if burn:
			amount += delta * 6.0
			if amount >= 1.0: events.append({"kind": "environment_damage", "target": int(id), "damage": floori(amount), "reason": "fire"})
		elif heal and fig_healing_allowed(at, storm) and int(state.get("health", 100)) < 100:
			amount += delta * HEAL_PER_SECOND
			if amount >= 1.0: events.append({"kind": "environment_heal", "target": int(id), "amount": mini(100 - int(state.health), floori(amount))})
		else: amount = 0.0
		_amounts[key] = fmod(amount, 1.0)
	return events


static func fig_healing_allowed(at: Vector3, storm: Dictionary) -> bool:
	# Only the authority's current BR circle can suspend passive regeneration.
	# Grace time and modes without a storm preserve ordinary fig healing.
	if not bool(storm.get("enabled", false)) or not bool(storm.get("active", false)): return true
	if str(storm.get("state", "FINISHED")) in ["WAITING", "FINISHED"]: return true
	var center_value: Variant = storm.get("center", [])
	if not center_value is Array or center_value.size() != 2: return false
	var safe_center := Vector2(float(center_value[0]), float(center_value[1]))
	var radius := float(storm.get("current_radius", storm.get("radius", 0.0)))
	return safe_center.is_finite() and is_finite(radius) and radius > 0.01 and Vector2(at.x, at.z).distance_to(safe_center) <= radius + 0.001


func snapshot() -> Array:
	var result: Array = []
	for fig in figs.values():
		var item: Dictionary = fig.duplicate(true)
		item.position = _array(fig.position)
		result.append(item)
	return result


func _clear(from: Vector3, to: Vector3) -> bool:
	# O tronco da própria figueira pode ser o último obstáculo do raio.
	if not _blocked.is_valid(): return true
	return float(_blocked.call(from, to)) >= from.distance_to(to) - 1.3


static func _vector(value: Variant) -> Vector3:
	if value is Vector3: return value
	if value is Array and value.size() == 3: return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return Vector3.INF


static func _array(at: Vector3) -> Array:
	return [at.x, at.y, at.z]
