class_name RarityCatalog011
extends RefCounted
## Cores de raridade: independentes da energia roxa do escudo e do marcador azul.

const COLORS := {
	"common": Color("FFFFFF"), "uncommon": Color("4ADE45"), "rare": Color("2997FF"),
	"epic": Color("A335EE"), "legendary": Color("FFAA22"), "mythic": Color("FFD700")
}
const ALIASES := {"comum": "common", "incomum": "uncommon", "rara": "rare", "épica": "epic", "epica": "epic",
	"lendária": "legendary", "lendaria": "legendary", "mítica": "mythic", "mitica": "mythic"}

static func canonical(rarity: String) -> String:
	var id := rarity.strip_edges().to_lower()
	id = str(ALIASES.get(id, id))
	return id if COLORS.has(id) else "common"

static func is_valid(rarity: String) -> bool:
	var id := rarity.strip_edges().to_lower()
	return COLORS.has(id) or ALIASES.has(id)

static func color(rarity: String) -> Color:
	return COLORS[canonical(rarity)]

static func name_for(rarity: String, language: String = "pt") -> String:
	var id := canonical(rarity)
	if language.begins_with("en"):
		return id.capitalize()
	return {"common": "Comum", "uncommon": "Incomum", "rare": "Rara", "epic": "Épica", "legendary": "Lendária", "mythic": "Mítica"}[id]
