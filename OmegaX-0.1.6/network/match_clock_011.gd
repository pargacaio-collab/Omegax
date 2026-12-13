class_name MatchClock011
extends RefCounted
## Relógio da autoridade. Clientes recebem a hora atual, nunca controlam o ciclo.

const Rules = preload("res://scripts/time_rules_011.gd")
const START_HOURS := [0.0, 6.5, 9.0, 13.5, 17.75, 20.5]
var initial_hours := 9.0
var cycle_seconds := 1200.0
var cycle_enabled := true
var started := false
var _started_at := 0.0
var _match_started_at := 0.0
var _configured := false
var revision := 0


static func allows_control(mode: String) -> bool:
	return Rules.can_choose_time(mode, false)


func apply_control(control: Dictionary, now: float, mode: String) -> bool:
	if not allows_control(mode) or not is_finite(now) or control.is_empty():
		return false
	if not control.has("hours") and not control.has("cycle_enabled"):
		return false
	if control.has("hours") and (typeof(control.hours) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(control.hours))):
		return false
	if control.has("cycle_enabled") and typeof(control.cycle_enabled) != TYPE_BOOL:
		return false
	# Re-anchor to the CURRENT phase before either pause or resume. Elapsed match
	# time is separate, so pausing cannot replay old elapsed time on resume.
	initial_hours = float(snapshot(now).hours)
	if control.has("hours"):
		initial_hours = fposmod(float(control.hours), 24.0)
	if control.has("cycle_enabled"):
		cycle_enabled = bool(control.cycle_enabled)
	_started_at = now
	_configured = true
	revision += 1
	return true


func start(now: float, seed_value: int, mode: String = "") -> void:
	if started or not is_finite(now):
		return
	cycle_seconds = Rules.cycle_seconds_for(mode)
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	if not _configured or not allows_control(mode):
		initial_hours = START_HOURS[random.randi_range(0, START_HOURS.size() - 1)]
		cycle_enabled = true
	_started_at = now
	_match_started_at = now
	started = true


func snapshot(now: float) -> Dictionary:
	var elapsed := maxf(0.0, now - _match_started_at) if started else 0.0
	var advance := maxf(0.0, now - _started_at) * 24.0 / maxf(60.0, cycle_seconds) if cycle_enabled and started else 0.0
	return {"hours": fposmod(initial_hours + advance, 24.0), "initial_hours": initial_hours,
		"cycle_seconds": cycle_seconds, "cycle_enabled": cycle_enabled,
		"elapsed": elapsed, "started": started, "revision": revision}
