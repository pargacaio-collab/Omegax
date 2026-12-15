class_name TimeRules011
extends RefCounted
const SafeConfig = preload("res://scripts/safe_config_023.gd")
## Política comum de tempo/menus dos modos solo, competitivos e online.

const START_HOURS := [6.5, 9.0, 13.5, 17.75, 20.5, 0.0]
const DEFAULT_CYCLE_SECONDS := 1200.0
const BATTLE_CYCLE_SECONDS := 540.0


static func cycle_seconds_for(mode: String) -> float:
	return BATTLE_CYCLE_SECONDS if mode in ["battle_royale", "br"] else DEFAULT_CYCLE_SECONDS


static func can_choose_time(mode: String, in_room: bool, is_host: bool = false) -> bool:
	return mode in ["explore", "zombies", "pvp"] and (not in_room or is_host)


static func saved_time(mode: String, config: ConfigFile) -> float:
	var legacy: Variant = config.get_value("world", "zombie_time_of_day", config.get_value("world", "time_of_day", 9.0))
	var hours := float(config.get_value("world", mode + "_time_of_day", legacy))
	return fposmod(hours, 24.0) if is_finite(hours) else 9.0


static func saved_cycle(mode: String, config: ConfigFile) -> bool:
	var legacy: Variant = config.get_value("world", "zombie_day_night_enabled", config.get_value("world", "day_night_enabled", true))
	return bool(config.get_value("world", mode + "_day_night_enabled", legacy))


static func save_time(mode: String, hours: float) -> void:
	if not can_choose_time(mode, false) or not is_finite(hours):
		return
	var config := ConfigFile.new()
	SafeConfig.read(config, "user://graphics.cfg")
	config.set_value("world", mode + "_time_of_day", fposmod(hours, 24.0))
	SafeConfig.write(config, "user://graphics.cfg")


static func save_cycle(mode: String, enabled: bool) -> void:
	if not can_choose_time(mode, false):
		return
	var config := ConfigFile.new()
	SafeConfig.read(config, "user://graphics.cfg")
	config.set_value("world", mode + "_day_night_enabled", enabled)
	SafeConfig.write(config, "user://graphics.cfg")


static func can_pause_simulation(mode: String, in_room: bool) -> bool:
	return not in_room and mode not in ["battle_royale", "br"]


static func random_start(rng: RandomNumberGenerator = null) -> float:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	return float(START_HOURS[rng.randi_range(0, START_HOURS.size() - 1)])


static func initial_hours(mode: String, in_room: bool, saved_hour: float, clock: Dictionary = {}) -> float:
	if in_room:
		var hours := float(clock.get("hours", 9.0))
		return fposmod(hours, 24.0) if is_finite(hours) else 9.0
	if can_choose_time(mode, in_room) and is_finite(saved_hour):
		return fposmod(saved_hour, 24.0)
	return random_start()
