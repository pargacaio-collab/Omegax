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
## 0.2.1: envelopes e facas novos (os códigos internos ficam iguais para não perder o que já foi equipado).
const WRAPS := [
	{"id": "classic", "name": "Original", "rarity": "common", "color": Color(0.26, 0.30, 0.36), "accent": Color(0.12, 0.15, 0.18)},
	{"id": "ember", "name": "Magma Fendido", "rarity": "uncommon", "color": Color(0.11, 0.075, 0.07), "accent": Color(1.0, 0.42, 0.05)},
	{"id": "arctic", "name": "Glacial Digital", "rarity": "rare", "color": Color(0.84, 0.92, 0.97), "accent": Color(0.16, 0.40, 0.66)},
	{"id": "nebula", "name": "Galáxia X", "rarity": "epic", "color": Color(0.07, 0.03, 0.20), "accent": Color(0.78, 0.36, 1.0)},
]
const MELEE_SKINS := [
	{"id": "classic", "name": "Corte Omega", "rarity": "common", "color": Color(0.78, 0.82, 0.86), "accent": Color(0.95, 0.42, 0.10)},
	{"id": "circuit", "name": "Garra Neon", "rarity": "rare", "color": Color(0.08, 0.30, 0.45), "accent": Color(0.10, 0.95, 1.0)},
	{"id": "solstice", "name": "Aurora", "rarity": "epic", "color": Color(0.30, 0.08, 0.55), "accent": Color(1.0, 0.74, 0.18)},
]
const MELEE := MELEE_SKINS
const EMOTES := [
	{"id": "shuffle_011", "name": "Passinho Turbo", "rarity": "rare"},
	{"id": "robot_011", "name": "Mímica Parede", "rarity": "uncommon"},
	{"id": "moonwalk_011", "name": "Laço de Vaqueiro", "rarity": "epic"},
	{"id": "disco_011", "name": "Guitarra Aérea", "rarity": "rare"},
	{"id": "sync_011", "name": "Polichinelo", "rarity": "uncommon"},
	{"id": "hiphop_011", "name": "Onda Elétrica", "rarity": "epic"},
	{"id": "festival_011", "name": "Torcida", "rarity": "rare"},
	{"id": "fusion_011", "name": "Meditação Flutuante", "rarity": "legendary"},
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
