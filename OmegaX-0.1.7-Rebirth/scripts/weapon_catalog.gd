class_name WeaponCatalog
extends RefCounted
## Catálogo único: cliente e servidor compartilham limites e tempos, nunca dano enviado pelo cliente.

const IDS := ["melee", "rifle", "smg", "shotgun", "sniper", "heavy", "dmr", "tactical_shotgun", "compact_smg"]
## 0.1.9: armas novas reaproveitam o esqueleto de animação/pose de uma arma base,
## mas têm modelo, cor, som, números e curva de dano próprios.
const ARCHETYPES := {"dmr": "rifle", "tactical_shotgun": "shotgun", "compact_smg": "smg"}
const WEAPONS := {
	"melee": {"name": "Faca", "capacity": 0, "damage": 40, "interval": 0.42, "reload_time": 0.0,
		"range": 2.25, "pellets": 1, "spread": 0.0, "aim_fov_fp": 74.0, "aim_fov_tp": 64.0, "automatic": false, "color": Color(0.60, 0.75, 0.90)},
	"rifle": {"name": "Rifle de assalto", "capacity": 30, "damage": 25, "interval": 0.35, "reload_time": 1.6,
		"range": 100.0, "pellets": 1, "spread": 0.0, "aim_fov_fp": 45.0, "aim_fov_tp": 50.0, "automatic": true, "color": Color(0.40, 0.75, 0.95)},
	"smg": {"name": "Submetralhadora", "capacity": 35, "damage": 14, "interval": 0.12, "reload_time": 2.0,
		"range": 55.0, "pellets": 1, "spread": 0.014, "aim_fov_fp": 52.0, "aim_fov_tp": 53.0, "automatic": true, "color": Color(0.35, 0.85, 0.60)},
	"shotgun": {"name": "Escopeta", "capacity": 6, "damage": 14, "interval": 0.95, "reload_time": 3.2,
		"range": 48.0, "pellets": 10, "spread": 0.085, "headshot_multiplier": 2.2, "hit_radius_bonus": 0.09,
		"aim_fov_fp": 57.0, "aim_fov_tp": 57.0, "automatic": false, "color": Color(0.97, 0.60, 0.30)},
	"sniper": {"name": "Sniper", "capacity": 5, "damage": 110, "interval": 1.55, "reload_time": 3.4,
		"range": 280.0, "pellets": 1, "spread": 0.0, "headshot_multiplier": 2.5,
		"aim_fov_fp": 18.0, "aim_fov_tp": 28.0, "automatic": false, "color": Color(0.75, 0.45, 0.98)},
	"heavy": {"name": "Metralhadora pesada", "capacity": 60, "damage": 23, "interval": 0.16, "reload_time": 4.4,
		"range": 120.0, "pellets": 1, "spread": 0.022, "aim_fov_fp": 43.0, "aim_fov_tp": 48.0, "automatic": true, "color": Color(0.98, 0.78, 0.24)},
	# Semiautomático de média/longa distância: mais rápido que a sniper, menos dano por tiro.
	"dmr": {"name": "Rifle de Precisão Omega", "capacity": 10, "damage": 44, "interval": 0.48, "reload_time": 2.5,
		"range": 200.0, "pellets": 1, "spread": 0.0, "headshot_multiplier": 2.0,
		"aim_fov_fp": 30.0, "aim_fov_tp": 38.0, "automatic": false, "color": Color(0.36, 0.86, 0.98)},
	# Escopeta semiautomática: dispara mais rápido e carrega mais, com menos chumbos que a de bomba.
	"tactical_shotgun": {"name": "Escopeta Tática", "capacity": 8, "damage": 9, "interval": 0.52, "reload_time": 3.6,
		"range": 40.0, "pellets": 9, "spread": 0.075, "headshot_multiplier": 2.0, "hit_radius_bonus": 0.07,
		"aim_fov_fp": 58.0, "aim_fov_tp": 58.0, "automatic": false, "color": Color(0.95, 0.40, 0.42)},
	# Submetralhadora compacta: cadência altíssima e recarga rápida, alcance curto.
	"compact_smg": {"name": "Submetralhadora Compacta", "capacity": 28, "damage": 11, "interval": 0.085, "reload_time": 1.7,
		"range": 42.0, "pellets": 1, "spread": 0.020, "aim_fov_fp": 55.0, "aim_fov_tp": 55.0, "automatic": true, "color": Color(0.62, 0.92, 0.35)}
}


static func get_weapon(id: String) -> Dictionary:
	var result: Dictionary = WEAPONS.get(id, WEAPONS["rifle"]).duplicate(true)
	if not result.has("headshot_multiplier"):
		result.headshot_multiplier = 1.75 if id != "melee" else 1.0
	if not result.has("hit_radius_bonus"):
		result.hit_radius_bonus = 0.0
	return result


static func archetype(id: String) -> String:
	return str(ARCHETYPES.get(id, id))


static func all_ids() -> Array:
	return IDS.duplicate()


static func is_valid(id: String) -> bool:
	return WEAPONS.has(id)


static func default_magazines() -> Dictionary:
	var magazines: Dictionary = {}
	for id in IDS:
		magazines[id] = int(WEAPONS[id].capacity)
	return magazines


static func serializable() -> Dictionary:
	var data: Dictionary = {}
	for id in IDS:
		data[id] = get_weapon(id)
		data[id].erase("color")
	return data


## Mesma curva por projétil em todos os alvos e em todas as autoridades.
static func falloff_factor(id: String, distance: float) -> float:
	if not is_valid(id) or not is_finite(distance) or distance < 0.0:
		return 0.0
	var weapon: Dictionary = WEAPONS[id]
	if distance > float(weapon.range):
		return 0.0
	var curve: Vector3 = {
		"melee": Vector3(2.25, 2.25, 1.0),
		"rifle": Vector3(26.0, 100.0, 0.46),
		"smg": Vector3(10.0, 55.0, 0.24),
		"shotgun": Vector3(7.0, 34.0, 0.16),
		"sniper": Vector3(90.0, 280.0, 0.68),
		"heavy": Vector3(18.0, 120.0, 0.30),
		"dmr": Vector3(45.0, 200.0, 0.55),
		"tactical_shotgun": Vector3(6.0, 30.0, 0.14),
		"compact_smg": Vector3(8.0, 42.0, 0.22)}[id]
	if distance <= curve.x: return 1.0
	return lerpf(1.0, curve.z, clampf((distance - curve.x) / maxf(0.01, curve.y - curve.x), 0.0, 1.0))


static func damage_at_distance(id: String, distance: float) -> int:
	var factor := falloff_factor(id, distance)
	return maxi(1, roundi(float(WEAPONS[id].damage) * factor)) if factor > 0.0 else 0
