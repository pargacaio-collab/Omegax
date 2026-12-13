class_name CosmeticCatalog
extends RefCounted
## Cosméticos originais da Project X. Todos são visuais, sem vantagem de combate.

const Rarities = preload("res://scripts/rarity_catalog_011.gd")

const SKINS := [
	{"id": "mr_shadow", "name": "Mr. Shadow", "rarity": "legendary", "portrait": "res://art/models/mr_shadow_portrait.png", "model": "res://art/models/mr_shadow.glb"},
	{"id": "tuneco", "name": "Tuneco", "rarity": "legendary", "portrait": "res://art/models/tuneco_portrait.png", "model": "res://art/models/tuneco.glb"},
	{"id": "martin", "name": "Martin", "rarity": "legendary", "portrait": "res://art/models/martin_portrait.png", "model": "res://art/models/martin.glb"},
	{"id": "kuro", "name": "Kuro", "rarity": "legendary", "portrait": "res://art/models/kuro_portrait.png", "model": "res://art/models/kuro.glb"},
	{"id": "maino", "name": "Maino", "rarity": "legendary", "portrait": "res://art/models/maino_portrait.png", "model": "res://art/models/maino.glb"},
	{"id": "void", "name": "Void", "rarity": "legendary", "portrait": "res://art/models/void_portrait.png", "model": "res://art/models/void.glb"},
	{"id": "zero", "name": "Zero", "rarity": "epic", "portrait": "res://art/models/zero_portrait.png", "model": "res://art/models/zero.glb"},
	{"id": "raven", "name": "Raven", "rarity": "epic", "portrait": "res://art/models/raven_portrait.png", "model": "res://art/models/raven.glb"},
	{"id": "vex", "name": "Vex", "rarity": "rare", "portrait": "res://art/models/vex_portrait.png", "model": "res://art/models/vex.glb"},
]
const WRAPS := [
	{"id": "classic", "name": "Original", "rarity": "common", "color": Color(0.26, 0.30, 0.36), "accent": Color(0.12, 0.15, 0.18)},
	{"id": "ember", "name": "Brasa", "rarity": "uncommon", "color": Color(0.67, 0.055, 0.03), "accent": Color(1.0, 0.48, 0.06)},
	{"id": "arctic", "name": "Polar", "rarity": "rare", "color": Color(0.70, 0.90, 0.98), "accent": Color(0.035, 0.40, 0.85)},
	{"id": "nebula", "name": "Nebulosa X", "rarity": "epic", "color": Color(0.30, 0.055, 0.57), "accent": Color(0.82, 0.24, 1.0)},
]
const MELEE_SKINS := [
	{"id": "classic", "name": "Lâmina de campo", "rarity": "common", "color": Color(0.68, 0.73, 0.78), "accent": Color(0.16, 0.18, 0.23)},
	{"id": "circuit", "name": "Circuito", "rarity": "rare", "color": Color(0.10, 0.32, 0.46), "accent": Color(0.11, 0.89, 1.0)},
	{"id": "solstice", "name": "Solstício", "rarity": "epic", "color": Color(0.32, 0.10, 0.49), "accent": Color(1.0, 0.62, 0.10)},
]
const MELEE := MELEE_SKINS
const EMOTES := [
	{"id": "shuffle_011", "name": "Shuffle X", "rarity": "rare"},
	{"id": "robot_011", "name": "Pulso robótico", "rarity": "uncommon"},
	{"id": "moonwalk_011", "name": "Passo lunar", "rarity": "epic"},
	{"id": "disco_011", "name": "Disco X", "rarity": "rare"},
	{"id": "sync_011", "name": "Braços em sintonia", "rarity": "uncommon"},
	{"id": "hiphop_011", "name": "Hip-hop X", "rarity": "epic"},
	{"id": "festival_011", "name": "Festa X", "rarity": "rare"},
	{"id": "fusion_011", "name": "Fusão orbital", "rarity": "legendary"},
]
const GLIDER_COLORS := [
	{"id": "violet", "name": "Violeta Omega", "rarity": "epic"},
	{"id": "cyan", "name": "Ciano elétrico", "rarity": "rare"},
	{"id": "ember", "name": "Brasa solar", "rarity": "rare"},
	{"id": "gold", "name": "Ouro gravitacional", "rarity": "legendary"},
	{"id": "jade", "name": "Jade orbital", "rarity": "rare"},
	{"id": "rose", "name": "Rosa estelar", "rarity": "epic"},
	{"id": "ice", "name": "Gelo lunar", "rarity": "rare"},
	{"id": "prism", "name": "Prisma de energia", "rarity": "legendary"},
]
const MUSIC := [
	{"id": "original", "name": "Omega X Original — Clássica", "rarity": "common", "path": "res://audio/menu/project_x_night.ogg", "default": true},
	{"id": "remix", "name": "Omega X Remix", "rarity": "rare", "path": "res://audio/menu/omega_x_remix.mp3", "default": false},
]

static func _find(entries: Array, id: String) -> Dictionary:
	for entry in entries:
		if str(entry.id) == id:
			return entry.duplicate(true)
	return entries[0].duplicate(true)

static func get_skin(id: String) -> Dictionary:
	return _find(SKINS, id)

static func get_wrap(id: String) -> Dictionary:
	return _find(WRAPS, id)

static func get_melee(id: String) -> Dictionary:
	return _find(MELEE_SKINS, id)

static func get_emote(id: String) -> Dictionary:
	return _find(EMOTES, id)

static func get_music(id: String) -> Dictionary:
	return _find(MUSIC, id)

static func rarity_color(rarity: String) -> Color:
	return Rarities.color(rarity)

static func rarity_name(rarity: String, language: String = "pt") -> String:
	return Rarities.name_for(rarity, language)

static func get_glider_color(id: String) -> Dictionary:
	return _find(GLIDER_COLORS, id)
