extends SceneTree
const Storm = preload("res://network/storm_rules_012.gd")
const World = preload("res://scripts/world_rules_012.gd")
const Rooms = preload("res://network/room_registry.gd")
const Direct = preload("res://network/direct_peer.gd")
const Rain = preload("res://scripts/storm_rain_013.gd")
const LocalBridge = preload("res://scripts/battle_local_012.gd")

class StormHolder:
	extends RefCounted
	var storm: RefCounted
class CameraFixture:
	extends Node3D
	var followed: Node3D
	func get_spectator_target() -> Node3D: return followed
class WorldFixture:
	extends Node3D
	var player: Node3D
	var camera_rig: Node

var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	test_authoritative_health()
	test_local_bridge_health()
	test_rain_exposure()
	print("StormFigRain013: ", checks - failures, "/", checks)
	quit(1 if failures else 0)

func test_authoritative_health() -> void:
	check(Storm.DAMAGE == [2,3,5,8,12,18,24,32], "Storm damage escalates at every phase.")
	for index in Storm.DAMAGE.size():
		var rooms := Rooms.new()
		rooms.configure(func(_x, _z): return 2.0)
		rooms.create_room(2, 0)
		var actor: Dictionary = rooms.get_state(2)
		actor.position = Vector3(40,2,0)
		actor.health = 80
		actor.shield = 100
		actor.protected_until = 9999
		var world := World.new()
		world.configure(func(_x, _z): return 2.0, Callable(), Callable(), [{"id":1,"position":[40,2,0]}])
		var storm := Storm.new()
		storm.configure(72)
		storm.start(0)
		storm.state = "PAUSED"
		storm.phase = index + 1
		storm.current_radius = 20
		storm._until = INF
		var holder := StormHolder.new()
		holder.storm = storm
		var host := Direct.new()
		host._rules = rooms
		host._environment = world
		host._battle = holder
		for tick in 4:
			var now := float(tick + 1) * 0.25
			for event in storm.step(.25, now, {2:actor}): rooms.damage_health(2, int(event.damage), now, "storm")
			host._step_environment(.25, now)
		check(actor.health == 80 - Storm.DAMAGE[index] and actor.shield == 100, "LAN actual HP cannot regenerate storm damage under a fig, phase " + str(index + 1))
		storm.center = Vector2(40,0)
		actor.health = 50
		for tick in 4: host._step_environment(.25, 2.0 + float(tick) * .25)
		check(actor.health == 52, "Safe-circle fig healing is 2HP/s, phase " + str(index + 1))
		host._battle = null
		host.free()
		storm.cleanup()
	for mode in ["explore", "zombies", "pvp"]:
		var world := World.new()
		world.configure(Callable(), Callable(), Callable(), [{"id":1,"position":[40,2,0]}])
		var storm := Storm.new()
		storm.configure(72, Callable(), Callable(), mode)
		storm.start(0)
		var actor := {"alive":true,"health":50,"shield":73,"position":Vector3(40,2,0)}
		for tick in 4:
			for event in world.step(.25, {2:actor}, float(tick)*.25, storm.snapshot()):
				if event.kind == "environment_heal": actor.health += int(event.amount)
		check(actor.health == 52 and actor.shield == 73, "Fig healing remains available in " + mode)

func test_local_bridge_health() -> void:
	for phase in [1,4,8]:
		var rooms := Rooms.new()
		rooms.configure(func(_x, _z): return 2.0)
		rooms.create_room(2, 0)
		var actor: Dictionary = rooms.get_state(2)
		actor.position = Vector3(40,2,0)
		actor.health = 80
		actor.shield = 100
		actor.protected_until = 9999
		var world := World.new()
		world.configure(Callable(), Callable(), Callable(), [{"id":1,"position":[40,2,0]}])
		var storm := Storm.new()
		storm.configure(72)
		storm.start(0)
		storm.state = "PAUSED"
		storm.phase = phase
		storm.current_radius = 20
		storm._until = INF
		var holder := StormHolder.new()
		holder.storm = storm
		var bridge := LocalBridge.new()
		bridge.registry = rooms
		bridge.rules = holder
		var main: Node3D = load("res://scripts/main.gd").new()
		main.world_rules = world
		main._world_revision = world.revision
		main.battle = bridge
		main.online_world = load("res://scripts/online_world.gd").new()
		for tick in 4:
			bridge.elapsed = float(tick + 1) * .25
			for event in storm.step(.25, bridge.elapsed, {2:actor}): rooms.damage_health(2, int(event.damage), bridge.elapsed, "storm")
			main._tick_world(.25)
		check(actor.health == 80 - Storm.DAMAGE[phase - 1] and actor.shield == 100, "Solo bridge passes the live storm circle to fig rules, phase " + str(phase))
		main.online_world.free()
		main.free()
		bridge.free()
		storm.cleanup()

func test_rain_exposure() -> void:
	var session: Node = root.get_node("Session")
	var previous_mode := str(session.get("game_mode"))
	session.set("game_mode", "battle_royale")
	var world := WorldFixture.new()
	world.player = Node3D.new()
	world.camera_rig = CameraFixture.new()
	world.add_child(world.player)
	world.add_child(world.camera_rig)
	root.add_child(world)
	var rain := Rain.new()
	world.add_child(rain)
	rain.configure(world)
	var storm := Storm.new()
	storm.configure(72)
	storm.start(0)
	storm.state = "PAUSED"
	storm.phase = 1
	storm.current_radius = 20
	rain.apply_snapshot(storm.snapshot())
	world.player.position = Vector3(40,2,0)
	rain._process(1)
	check(rain.visible and is_equal_approx(rain.exposure, 1.0), "Outside BR circle activates purple rain and tint.")
	world.player.position = Vector3.ZERO
	rain._process(.1)
	check(rain.exposure > 0.0 and rain.exposure < 1.0, "Entering safe area smoothly fades the effect.")
	rain._process(1)
	check(not rain.visible and is_zero_approx(rain.exposure), "Safe circle fully removes rain and tint.")
	var survivor := Node3D.new()
	world.add_child(survivor)
	survivor.position = Vector3(40,2,0)
	world.camera_rig.followed = survivor
	rain._process(1)
	check(rain.exposure == 1.0, "Spectator exposure follows the observed survivor.")
	survivor.position = Vector3.ZERO
	rain._process(1)
	check(rain.exposure == 0.0, "Safe observed survivor has no rain over the eliminated player's position.")
	for mode in ["explore", "zombies", "pvp"]:
		session.set("game_mode", mode)
		survivor.position = Vector3(40,2,0)
		rain.apply_snapshot(storm.snapshot())
		rain._process(1)
		check(not rain.visible and rain.exposure == 0.0, "Rain never appears in " + mode)
	session.set("game_mode", "battle_royale")
	storm.state = "WAITING"
	rain.apply_snapshot(storm.snapshot())
	check(not rain.visible, "Grace time has no storm rain.")
	storm.state = "FINAL_PHASE"
	storm.current_radius = 0
	check(Rain.is_storm_exposed(Vector3.ZERO, storm.snapshot(), "battle_royale"), "Zero-radius endgame has no visual safe point.")
	storm.stop()
	rain.apply_snapshot(storm.snapshot())
	check(not rain.visible, "Finished match clears storm atmosphere.")
	session.set("game_mode", previous_mode)
	world.free()
