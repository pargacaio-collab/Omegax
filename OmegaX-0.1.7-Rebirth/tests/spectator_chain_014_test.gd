extends SceneTree
const Spectator = preload("res://scripts/battle_spectator_012.gd")
class Controls extends Control:
	var input_blocked := false
	func reset_input() -> void: pass
	func set_input_blocked(value: bool) -> void: input_blocked = value
class Combat extends Node:
	var _hud: Control
	var _remotes: Dictionary = {}
	var _spectating_peer := 0
	func stop_emote() -> void: pass
	func local_actor_id() -> int: return 1
class Mode extends Node:
	var game_mode := "battle_royale"
	func is_in_room() -> bool: return false
class Camera extends Node:
	var target: Node3D
	var held := false
	func set_first_person(_value: bool) -> void: pass
	func set_transport_target(_target: Node3D,_enabled: bool) -> void: pass
	func set_spectator_target(value: Node3D) -> void: target = value
	func get_spectator_target() -> Node3D: return target if is_instance_valid(target) else null
	func clear_spectator(value: bool) -> void: target = null; held = value
class Observer extends Node:
	var target: Node3D
	func set_observer_target(value: Node3D) -> void: target = value
class UI extends Node:
	var minimap := Observer.new()
	var compass := Observer.new()
	var state: Dictionary = {}
	func _init() -> void: add_child(minimap); add_child(compass)
	func set_spectator_state(value: Dictionary) -> void: state = value
class Flight extends Node:
	var actors: Dictionary = {}
	func get_actor(id: int) -> Node3D: return actors.get(id)
class World extends Node3D:
	var controls := Controls.new()
	var camera_rig := Camera.new()
	var match_ui := UI.new()
	var storm_presentation := Observer.new()
	var flight := Flight.new()
	func _init() -> void:
		for child in [controls,camera_rig,match_ui,storm_presentation,flight]: add_child(child)
var checks := 0
var failures := 0
var world: World
var combat: Combat
var mode: Mode
var spectator: Node
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; push_error(label)
func setup() -> void:
	if is_instance_valid(world): world.free()
	world = World.new(); root.add_child(world)
	combat = Combat.new(); world.add_child(combat)
	combat._hud = Control.new(); world.add_child(combat._hud)
	mode = Mode.new(); world.add_child(mode)
	spectator = Spectator.new(); world.add_child(spectator)
	spectator.configure(world,mode,combat); spectator.set_process(false)
	for id in [5,10,20,30]:
		var actor := Node3D.new(); world.add_child(actor); world.flight.actors[id] = actor
func actor(id: int, alive: bool = true, killer: int = 0) -> Dictionary:
	return {"id":id,"alive":alive,"killer_id":killer,"nick":"Authority%d"%id,"health":83 if alive else 0,"shield":47 if alive else 0,"weapon_id":"smg","kills":7}
func snapshot(actors: Array, stamp: float = 1.0, phase: String = "active") -> void:
	spectator.apply_snapshot({"match_id":"chain014","participants":actors,"alive":actors.filter(func(a): return a.alive).size(),"server_time":stamp,"phase":phase})
func begin(killer: int) -> void: spectator.begin({"killer_id":killer,"placement":15,"match_id":"chain014"})
func run() -> void:
	setup(); snapshot([actor(5),actor(10),actor(20),actor(30)])
	begin(10); spectator._process(1.1)
	check(spectator.target_id == 10,"Initial death follows the confirmed killer")
	check(world.controls.input_blocked and not world.controls.visible,"Observation blocks and hides all combat controls")
	snapshot([actor(5),actor(10,false,20),actor(20,false,30),actor(30)],2.0)
	spectator._process(.1)
	check(spectator.target_id == 10,"Observed death retains its animation interval")
	spectator._process(.9)
	check(spectator.target_id == 30,"Already dead killer resolves recursively to their living killer")
	check(spectator.history == [10,30],"Chain history contains only real living camera transfers")
	check(world.match_ui.state.nick == "Authority30" and world.match_ui.state.health == 83 and world.match_ui.state.shield == 47 and world.match_ui.state.kills == 7 and world.match_ui.state.weapon_id == "smg","Observed nick HP shield kills and weapon all come from authority")
	snapshot([actor(5),actor(10),actor(20),actor(30)],1.0)
	check(not spectator._actors[10].alive,"Late snapshot never resurrects a chain victim")
	snapshot([actor(5),actor(10,false,20),actor(20,false,30),actor(30)],3.0,"finished")
	spectator._process(2.0)
	check(not spectator.active and spectator._pending_id == 0 and world.camera_rig.held and world.camera_rig.target == null,"Final result cancels retarget and releases listener/camera ownership")
	begin(5); check(not spectator.active,"Late personal result cannot reopen spectator after final result")
	setup(); snapshot([actor(5),actor(10)])
	begin(0); spectator.result.killer_id = 10; spectator._process(1.1)
	check(spectator.target_id == 10,"Authoritative result arriving during death delay supplies the actual killer")
	setup(); snapshot([actor(5),actor(10,false,20),actor(20,false,30),actor(30)])
	begin(10); spectator._process(1.1)
	check(spectator.target_id == 30,"Initial killer already dead resolves before arbitrary fallback")
	setup(); snapshot([actor(5),actor(10,false,20),actor(20,false,10)])
	begin(10); spectator._process(1.1)
	check(spectator.target_id == 5,"Cycle in killer metadata terminates at deterministic living fallback")
	setup(); snapshot([actor(5),actor(10,false,10)])
	begin(10); spectator._process(1.1)
	check(spectator.target_id == 5,"Self kill cannot create an observation loop")
	setup(); snapshot([actor(5),actor(10,false)])
	begin(0); spectator._process(1.1)
	check(spectator.target_id == 5,"Environment elimination selects a living participant")
	snapshot([actor(5,false),actor(10,false)],2.0); spectator._process(.1); spectator._process(.9)
	check(spectator.target_id == 5 and spectator.history == [5],"No survivors never creates an actor or repeats a transfer")
	setup(); snapshot([actor(5),actor(10),actor(20),actor(30)])
	var delayed: Node3D = world.flight.actors[10]; world.flight.actors.erase(10)
	begin(10); spectator._process(1.1)
	check(spectator.target_id == 0,"Missing preferred replica waits instead of observing unrelated player")
	world.flight.actors[10] = delayed; spectator._process(.1)
	check(spectator.target_id == 10,"Replication catch up activates intended killer once")
	world.flight.actors.erase(20)
	snapshot([actor(5),actor(10,false,20),actor(20),actor(30)],2.0)
	spectator._process(.1); spectator._process(.9)
	check(spectator.target_id == 10,"Pending chain waits for living killer replica")
	snapshot([actor(5),actor(10,false,20),actor(20,false,30),actor(30)],3.0)
	spectator._process(.1)
	check(spectator.target_id == 30,"Killer dying during replica wait retargets to new authoritative killer")
	setup(); snapshot([actor(5),actor(10)]); begin(10)
	snapshot([actor(5),actor(10)],2.0,"finished"); spectator._process(2.0)
	check(not spectator.active and spectator.history.is_empty(),"Final result during local death delay never selects a late target")
	world.free()
	print("Spectator chain0.1.5: ",checks-failures,"/",checks)
	quit(1 if failures else 0)
