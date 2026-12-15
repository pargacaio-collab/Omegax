class_name ItemCatalog011
extends RefCounted
## Regras e pesos de loot originais. Não altera o dano das armas existentes.

const Weapons = preload("res://scripts/weapon_catalog.gd")
const Rarities = preload("res://scripts/rarity_catalog_011.gd")
const WEAPON_AMMO := {"rifle": "medium", "smg": "light", "shotgun": "shells", "sniper": "heavy", "heavy": "belt",
	"dmr": "medium", "tactical_shotgun": "shells", "compact_smg": "light"}
const AMMO_DROPS := ["ammo_light", "ammo_medium", "ammo_shells", "ammo_heavy", "ammo_belt"]
const ZOMBIE_AMMO_DROP_CHANCE := 0.62
## 0.2.0: zumbi corrompido (Floresta Corrompida, Battle Royale).
const CORRUPTED_AMMO_DROP_CHANCE := 0.55
const WEAPON_RARITIES := {"melee": "common", "rifle": "uncommon", "smg": "rare", "shotgun": "epic", "sniper": "legendary", "heavy": "epic",
	"dmr": "epic", "tactical_shotgun": "rare", "compact_smg": "uncommon"}
const ITEMS := {
	"mini_shield": {"name": "Mini Escudo", "kind": "consumable", "rarity": "rare", "stack": 6, "duration": 2.0, "shield": 25, "limit": 50, "drop_count": 3},
	"big_shield": {"name": "Escudo Grande", "kind": "consumable", "rarity": "rare", "stack": 3, "duration": 5.0, "shield": 50, "limit": 100, "drop_count": 1},
	"medkit": {"name": "Kit Médico", "kind": "consumable", "rarity": "rare", "stack": 3, "duration": 8.0, "health": 100, "drop_count": 1},
	"grenade": {"name": "Granada", "kind": "grenade", "rarity": "uncommon", "stack": 6, "drop_count": 2, "fuse": 3.0, "radius": 7.5, "damage": 100},
	# Sem dano: empurra quem estiver no raio para longe do centro (inclusive quem jogou, para saltos).
	"impulse_grenade": {"name": "Granada de Impulso", "kind": "grenade", "rarity": "rare", "stack": 4, "drop_count": 2, "fuse": 1.2, "radius": 6.0, "damage": 0, "impulse": 17.0},
	"ammo_light": {"name": "Munição leve", "kind": "ammo", "rarity": "common", "caliber": "light", "stack": 500, "drop_count": 40},
	"ammo_medium": {"name": "Munição média", "kind": "ammo", "rarity": "common", "caliber": "medium", "stack": 500, "drop_count": 30},
	"ammo_shells": {"name": "Cartuchos", "kind": "ammo", "rarity": "common", "caliber": "shells", "stack": 100, "drop_count": 8},
	"ammo_heavy": {"name": "Munição de precisão", "kind": "ammo", "rarity": "common", "caliber": "heavy", "stack": 100, "drop_count": 5},
	"ammo_belt": {"name": "Munição pesada", "kind": "ammo", "rarity": "common", "caliber": "belt", "stack": 500, "drop_count": 40}
}
# Chest categories are equiprobable, including the collectible match knife.
# The secondary slot keeps its original total weapon weight (25.8).
# 0.1.9: as 3 armas novas entram com o mesmo peso das outras (categorias continuam equiprováveis).
const WEAPON_WEIGHTS := {"rifle": 1.0, "smg": 1.0, "shotgun": 1.0, "sniper": 1.0, "heavy": 1.0, "melee": 1.0,
	"dmr": 1.0, "tactical_shotgun": 1.0, "compact_smg": 1.0}
const CHEST_WEIGHTS := {"rifle": 4.3, "smg": 4.3, "shotgun": 4.3, "sniper": 4.3, "heavy": 4.3, "melee": 4.3,
	"dmr": 4.3, "tactical_shotgun": 4.3, "compact_smg": 4.3,
	"mini_shield": 20.0, "big_shield": 12.0, "medkit": 12.0, "grenade": 15.0, "impulse_grenade": 8.0}
const CONSUMABLE_WEIGHTS := {"mini_shield": 3.0, "big_shield": 2.0, "medkit": 2.0, "grenade": 2.0, "impulse_grenade": 1.5}
const DEFAULT_RESERVES := {"light": 105, "medium": 90, "shells": 18, "heavy": 10, "belt": 120}
const COLORS = Rarities.COLORS


static func is_valid(id: String) -> bool:
	return Weapons.is_valid(id) or ITEMS.has(id)


static func is_weapon(id: String) -> bool:
	return Weapons.is_valid(id)


static func get_item(id: String) -> Dictionary:
	if Weapons.is_valid(id):
		var data := Weapons.get_weapon(id)
		data.merge({"id": id, "kind": "weapon", "rarity": WEAPON_RARITIES[id], "stack": 1, "drop_count": 1})
		data["caliber"] = ammo_for_weapon(id)
		return data
	var data: Dictionary = ITEMS.get(id, {}).duplicate(true)
	if not data.is_empty():
		data.id = id
	return data


static func display_name(id: String) -> String:
	return str(get_item(id).get("name", ""))


static func rarity(id: String) -> String:
	return str(get_item(id).get("rarity", "common"))


static func color(id: String) -> Color:
	return COLORS.get(rarity(id), Color.WHITE)


static func ammo_for_weapon(id: String) -> String:
	return str(WEAPON_AMMO.get(id, ""))


static func make_stack(id: String, count: int = 1) -> Dictionary:
	if not is_valid(id) or count <= 0:
		return {}
	var data := get_item(id)
	var stack := {"id": id, "count": clampi(count, 1, int(data.stack)), "rarity": rarity(id)}
	if is_weapon(id):
		stack.magazine = int(data.capacity)
	return stack


static func can_use(id: String, health: int, shield: int) -> bool:
	if not ITEMS.has(id) or str(ITEMS[id].kind) != "consumable":
		return false
	var item: Dictionary = ITEMS[id]
	return health > 0 and (health < 100 if item.has("health") else shield < int(item.limit))


static func apply_consumable(id: String, health: int, shield: int) -> Dictionary:
	if not can_use(id, health, shield):
		return {"health": health, "shield": shield, "applied": false}
	var item: Dictionary = ITEMS[id]
	return {"health": 100 if item.has("health") else health,
		"shield": mini(int(item.limit), shield + int(item.shield)) if item.has("shield") else shield, "applied": true}


static func chest_weights(mode: String) -> Dictionary:
	var weights := CHEST_WEIGHTS.duplicate()
	if mode == "zombies":
		weights.mini_shield = 15.0
		weights.medkit = 18.0
	return weights
