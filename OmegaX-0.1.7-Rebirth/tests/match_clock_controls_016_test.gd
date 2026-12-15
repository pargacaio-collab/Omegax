extends SceneTree

const Clock = preload("res://network/match_clock_011.gd")
const Rules = preload("res://scripts/time_rules_011.gd")
const Atmosphere = preload("res://scripts/atmosphere.gd")
const TimeView = preload("res://scripts/time_settings_016.gd")
var checks := 0
var failures := 0

class RoomStub extends Node:
	signal match_clock_updated(clock: Dictionary)
	var game_mode := "explore"
	var peer_id := 2
	var room_owner := 2
	var in_room := true
	var state := {"hours": 13.25, "cycle_enabled": false}
	var requests: Array[Dictionary] = []
	func is_in_room() -> bool: return in_room
	func get_match_clock() -> Dictionary: return state.duplicate(true)
	func request_match_clock(control: Dictionary) -> bool:
		requests.append(control.duplicate(true))
		return true

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, detail: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(detail)

func run() -> void:
	for mode in ["explore", "zombies", "pvp"]:
		check(Rules.can_choose_time(mode, false), mode + " solo permission")
		check(Rules.can_choose_time(mode, true, true), mode + " online host permission")
		check(not Rules.can_choose_time(mode, true, false), mode + " guest cannot control clock")
		var clock := Clock.new()
		check(clock.apply_control({"hours": 13.25, "cycle_enabled": false}, 10.0, mode), "pre-start clock choice accepted")
		clock.start(100.0, 6016, mode)
		check(clock.snapshot(250.0).hours == 13.25, "configured paused phase survives match start")
		check(clock.apply_control({"cycle_enabled": true}, 300.0, mode), "resume clock")
		check(is_equal_approx(clock.snapshot(325.0).hours, 13.75), "resume advances from paused phase")
		check(clock.apply_control({"cycle_enabled": false}, 325.0, mode), "pause preserves exact current phase")
		check(clock.snapshot(1000.0).hours == 13.75, "paused clock does not creep")
		check(clock.snapshot(1000.0).elapsed == 900.0, "elapsed match time stays independent of pause")
		check(clock.apply_control({"hours": 23.9}, 1000.0, mode), "set manual phase while paused")
		check(clock.apply_control({"cycle_enabled": true}, 1100.0, mode), "resume from changed phase")
		check(is_equal_approx(clock.snapshot(1110.0).hours, 0.1), "cycle wraps midnight continuously")
		var before: Dictionary = clock.snapshot(1110.0)
		for invalid in [{}, {"hours": NAN}, {"hours": INF}, {"hours": "3"}, {"cycle_enabled": 1}, {"revision": 20}]:
			check(not clock.apply_control(invalid, 1110.0, mode), "reject malformed clock control")
			check(clock.snapshot(1110.0) == before, "invalid control cannot alter clock")
		clock.start(3000.0, 9, mode)
		check(clock.snapshot(1110.0) == before, "repeated start cannot reset current phase")
	for mode in ["battle_royale", "br", "unknown"]:
		check(not Rules.can_choose_time(mode, false) and not Rules.can_choose_time(mode, true, true), "restricted mode permissions")
		var clock := Clock.new()
		check(not clock.apply_control({"hours": 12.0, "cycle_enabled": false}, 0.0, mode), "restricted mode rejects prestart changes")
		clock.start(10.0, 6016, mode)
		var before: Dictionary = clock.snapshot(20.0)
		check(not clock.apply_control({"hours": 12.0, "cycle_enabled": false}, 20.0, mode), "restricted mode rejects in-match changes")
		check(clock.snapshot(20.0) == before and before.cycle_enabled, "BR random automatic cycle preserved")
	var sky := Atmosphere.new()
	root.add_child(sky)
	sky.apply_network_clock({"hours": 13.25, "cycle_seconds": 1200.0, "cycle_enabled": true, "revision": 0})
	sky.apply_network_clock({"hours": 13.5, "cycle_seconds": 1200.0, "cycle_enabled": false, "revision": 1})
	check(sky.get_time_of_day() == 13.5 and not sky.cycle_enabled, "small authoritative manual correction snaps immediately on pause")
	sky._process(60.0)
	check(sky.get_time_of_day() == 13.5, "paused rendering does not advance time")
	sky.apply_network_clock({"hours": 13.6, "cycle_seconds": 1200.0, "cycle_enabled": true, "revision": 2})
	check(sky.get_time_of_day() == 13.6 and sky.cycle_enabled, "resume revision snaps same phase before animation")
	var session := RoomStub.new()
	root.add_child(session)
	var view := TimeView.new()
	view.configure(session, "explore")
	root.add_child(view)
	check(view._hours.item_count == 7 and view.get_controls().size() == 4, "seven presets and native touch controls")
	check(not view._hours.disabled and not view._cycle.disabled, "host can edit")
	view._select_hour(2)
	check(session.requests.size() == 1 and session.requests[0].hours == 12.0, "midday selection sends authority request")
	session.peer_id = 3
	view.refresh()
	check(view._hours.disabled and view._cycle.disabled, "guest sees read-only time controls")
	view._select_hour(4)
	view._select_cycle(true)
	check(session.requests.size() == 1, "guest programmatic inputs cannot send changes")
	session.state = {"hours": 22.0, "cycle_enabled": true}
	session.match_clock_updated.emit(session.state)
	check(view._hours.selected == 5 and view._cycle.button_pressed, "guest UI updates to real host phase and cycle")
	session.game_mode = "battle_royale"
	session.peer_id = session.room_owner
	view.refresh()
	check(view._hours.disabled and view._cycle.disabled, "BR controls locked even for host")
	session.game_mode = "zombies"
	session.in_room = false
	view.refresh("zombies")
	view._select_hour(1)
	view._select_cycle(false)
	var config := ConfigFile.new()
	config.load("user://graphics.cfg")
	check(Rules.saved_time("zombies", config) == 9.0 and not Rules.saved_cycle("zombies", config), "solo preferences saved per mode")
	view.queue_free()
	session.queue_free()
	sky.queue_free()
	await process_frame
	print("Clock016: ", checks - failures, "/", checks, " checks passed")
	quit(1 if failures else 0)
