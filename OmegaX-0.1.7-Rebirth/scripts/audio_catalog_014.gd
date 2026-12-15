extends RefCounted
## Actual 0.1.5 PCM resources. Every earlier SFX path contains newly authored audio.
## Complete format/hash proof of the 0.1.8 bank: audio/SFX_018.json (tools/rebirth/audio018).
const ROOT := "res://audio/omega_014/"
const NEW_ROOT := "res://audio/omega_015/"
const WEAPONS := ["melee", "rifle", "smg", "shotgun", "sniper", "heavy", "dmr", "tactical_shotgun", "compact_smg"]
const EVENTS := {
	"knife_hit":"res://audio/sfx/weapons/sfx_knife_impact_016.wav",
	"ui_hover":"res://audio/menu/hover.wav", "ui_confirm":"res://audio/menu/confirm.wav",
	"ui_select":"res://audio/menu/select.wav", "ui_back":"res://audio/menu/back.wav",
	"ui_error":ROOT+"ui_error.wav", "inventory_open":ROOT+"inventory_open.wav",
	"inventory_close":ROOT+"inventory_close.wav", "item_pickup":"res://audio/loot_011/pickup.wav",
	"item_drop":ROOT+"item_drop.wav", "weapon_equip":ROOT+"equip_rifle.wav",
	"chest_open":"res://audio/loot_011/chest_open.wav",
	"consumable_start":NEW_ROOT+"consumable_start.wav",
	"consumable_complete":NEW_ROOT+"consumable_complete.wav", "heal_start":ROOT+"heal_start.wav",
	"heal_complete":ROOT+"heal_complete.wav", "shield_start":ROOT+"shield_start.wav",
	"shield_complete":ROOT+"shield_complete.wav", "shield_break":"res://audio/loot_011/shield_break.wav",
	"storm_warning":ROOT+"storm_warning.wav", "match_start":ROOT+"match_start.wav",
	"victory":"res://audio/match_012/victory.wav", "defeat":ROOT+"defeat.wav",
	"xp_gain":ROOT+"xp_gain.wav", "level_up":ROOT+"level_up.wav",
	"flight_deploy":ROOT+"flight_deploy.wav", "flight_retract":ROOT+"flight_retract.wav",
	"flight_land":ROOT+"flight_land.wav", "crouch_cloth":ROOT+"crouch_cloth.wav",
	"impact_stone":ROOT+"impact_stone.wav", "impact_wood":ROOT+"impact_wood.wav",
	"impact_metal":ROOT+"impact_metal.wav", "impact_dirt":ROOT+"impact_dirt.wav",
	"impact_water":ROOT+"impact_water.wav", "bullet_whiz":ROOT+"bullet_whiz.wav",
	"ambient_birds":ROOT+"ambient_birds.wav", "ambient_insects":ROOT+"ambient_insects.wav",
	"ambient_water":"res://audio/world_012/ocean_waves.wav", "ambient_wind":"res://audio/world_012/air_wind.wav",
	"fig_hit":NEW_ROOT+"fig_hit.wav", "fig_ignited":NEW_ROOT+"fig_ignited.wav",
	"fig_charred":NEW_ROOT+"fig_charred.wav", "environment_heal":NEW_ROOT+"environment_heal.wav",
	"emote_start":NEW_ROOT+"emote_start.wav", "emote_stop":NEW_ROOT+"emote_stop.wav",
	"storm_hit":NEW_ROOT+"storm_hit.wav", "spectator_switch":NEW_ROOT+"spectator_switch.wav",
	# 0.2.2: alertas da tempestade e cura em andamento (tools/rebirth/audio022).
	"storm_shrink":"res://audio/omega_022/storm_shrink.wav", "storm_tick":"res://audio/omega_022/storm_tick.wav",
	"shield_use_loop":"res://audio/omega_022/shield_use_loop.wav", "medkit_use_loop":"res://audio/omega_022/medkit_use_loop.wav"
}
static var _cache: Dictionary = {}

static func stream(event: StringName) -> AudioStream:
	return load_stream(str(EVENTS.get(String(event), "")))

static func load_stream(path: String) -> AudioStream:
	if path.is_empty(): return null
	if not _cache.has(path):
		_cache[path] = load(path) as AudioStream if ResourceLoader.exists(path) else null
	return _cache[path] as AudioStream

static func weapon_stream(weapon: String, kind: String) -> AudioStream:
	if not weapon in WEAPONS or not kind in ["shot","reload","empty","equip"]: return null
	return load_stream(ROOT+"equip_"+weapon+".wav" if kind == "equip" else "res://audio/weapons/"+weapon+"_"+kind+".wav")

static func bus(event: StringName) -> StringName:
	var key := String(event)
	if key.begins_with("ambient_"): return &"Ambient"
	return &"UI" if key.begins_with("ui_") or key.begins_with("inventory_") or key in ["xp_gain","level_up","spectator_switch"] else &"SFX"

static func gain(event: StringName) -> float:
	var key := String(event)
	if key.begins_with("ambient_"): return -31.0
	if key.begins_with("impact_"): return -21.0
	if key == "bullet_whiz": return -24.0
	if key == "ui_hover": return -21.0
	if key.begins_with("ui_") or key.begins_with("inventory_"): return -13.0
	if key in ["victory","defeat","match_start","level_up"]: return -15.0
	if key in ["storm_warning","storm_shrink"]: return -13.0
	if key == "storm_tick": return -16.0
	return -18.0

static func reach(event: StringName) -> float:
	var key := String(event)
	if key.begins_with("ambient_"): return 42.0
	if key.begins_with("flight_"): return 42.0
	if key.begins_with("impact_") or key == "bullet_whiz": return 34.0
	return 24.0

static func cooldown_ms(event: StringName) -> int:
	var key := String(event)
	if key.begins_with("ambient_"): return 3000
	if key in ["victory","defeat","match_start","level_up"]: return 900
	if key == "ui_hover": return 65
	if key == "storm_hit": return 180
	if key == "storm_tick": return 600
	if key in ["storm_warning","storm_shrink"]: return 1500
	if key.begins_with("emote_"): return 140
	return 35
