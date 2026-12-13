extends SceneTree
## Actual player scene, generated house collisions, contact foley and spectator.
const Houses = preload("res://scripts/abandoned_settlements.gd")
const WorldAudio = preload("res://scripts/world_audio_012.gd")
class FlatTerrain:
	extends CartoonTerrain
	func get_height(_x: float, _z: float) -> float: return -.2
	func is_water(_x: float, _z: float) -> bool: return false
	func is_rocky_surface(_x: float, _z: float) -> bool: return false
	func is_sandy_surface(_x: float, _z: float) -> bool: return false
class Rig:
	extends Node3D
	signal observer_changed(target: Node3D)
class World:
	extends Node3D
	var player: FlatPlayer
	var terrain: CartoonTerrain
	var settlements: Node3D
	var movement_audio: MovementAudio
	var camera_rig: Node3D
	var flight: Node
	var world_environment: Node
	var stage_one: Node
	var match_ui: Node
class Combat:
	extends Node3D
	var _remotes: Dictionary = {}
	func local_actor_id() -> int: return 1
	func is_local_alive() -> bool: return true
var checks := 0
var failures := 0
var world: World
var foot: MovementAudio
var house_audio: Node

func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; push_error(label)
func step_count() -> int:
	var result := 0
	for kind in foot._sound_counts:
		if str(kind).begins_with("walk_") or str(kind).begins_with("run_"): result += int(foot._sound_counts[kind])
	return result
func travel(speed: float, ticks: int) -> void:
	for tick in ticks:
		await physics_frame
		world.player.velocity = Vector3(0, -.6, speed)
		world.player.move_and_slide()
		foot._physics_process(1.0 / 60.0)
		house_audio._process(1.0 / 60.0)
	await process_frame

func run() -> void:
	world = World.new(); root.add_child(world); current_scene = world
	world.terrain = FlatTerrain.new(); world.add_child(world.terrain)
	var ground := StaticBody3D.new(); world.add_child(ground)
	ground.position.y = -.2
	var shape := CollisionShape3D.new(); shape.shape = WorldBoundaryShape3D.new(); ground.add_child(shape)
	world.settlements = Houses.new(); world.add_child(world.settlements)
	world.settlements._terrain = world.terrain
	world.settlements._prepare_materials()
	var box := BoxMesh.new(); box.size = Vector3.ONE
	world.settlements._box_arrays = box.surface_get_arrays(0)
	world.settlements._build_building({"transform": Transform3D.IDENTITY, "low": -.2}, Vector2(8, 8), 0, 0)
	world.player = load("res://scenes/player.tscn").instantiate(); world.add_child(world.player)
	world.player.set_physics_process(false); world.player.position = Vector3(0, .03, -5)
	foot = MovementAudio.new(); world.add_child(foot); world.movement_audio = foot
	foot.configure(world.player, world.terrain); foot.set_physics_process(false)
	world.settlements.configure_player(world.player)
	house_audio = world.settlements._audio; house_audio.set_process(false)
	world.camera_rig = Rig.new(); world.add_child(world.camera_rig)
	var camera := Camera3D.new(); world.camera_rig.add_child(camera); camera.current = true
	camera.position = Vector3(0, 2, -3)
	await physics_frame; await physics_frame
	await travel(0, 8)
	check(world.player.is_on_floor(), "Actual player stands on physical porch")
	check(foot._floor_surface() == &"wood", "Porch contact resolves to wood before doorway")
	check(house_audio._play_count == 0 and step_count() == 0, "Standing before open portal emits neither steps nor entry creak")
	await travel(2.2, 100)
	check(world.settlements.find_interior(world.player.position) == 0, "Actual player walked through existing open doorway")
	check(foot.get_sound_count(&"walk_wood") >= 3 and foot.get_sound_count(&"walk_grass") == 0, "Porch and interior keep continuous normal wood footsteps")
	check(house_audio._play_count == 0, "Crossing open doorway does not trigger special creak")
	var count := step_count()
	await travel(0, 30)
	check(step_count() == count and house_audio._play_count == 0, "Standing inside adds no footstep or entry reaction")
	check(foot._voices[0].volume_db <= -18 and foot._voices[1].volume_db <= -18 and foot._voices[2].volume_db <= -18, "Wood has no former six dB gain boost")
	await travel(-2.2, 100)
	check(world.settlements.find_interior(world.player.position) == -1 and step_count() > count, "Exit preserves ordinary wood footsteps")
	check(house_audio._play_count == 0, "Leaving the open portal emits no special cue")
	# Retain real room ambience, separate from entry: only after dwelling inside.
	world.player.position = Vector3(0, 0, -2)
	house_audio._process(.25)
	check(house_audio._play_count == 0, "Teleport/observer-style interior change is also silent")
	house_audio._process(14)
	check(house_audio._play_count == 1, "Delayed interior ambience remains active after sustained residence")
	house_audio.stop()
	check(MovementAudio.WOOD_STEPS.size() == 4, "Four actual newly authored wood variants ship")
	for stream in MovementAudio.WOOD_STEPS:
		check(stream.get_length() < 1.72 / 7.8 * .97, "Wood footfall ends before next sprint contact")
	var combat := Combat.new(); world.add_child(combat)
	var audio: Node3D = WorldAudio.new(); world.add_child(audio); audio.configure(world, combat); audio.set_process(false)
	for z in [-5.0, -4.02, -3.98, -3.7, -2.5]:
		check(audio._surface_at(Vector3(0, .01, z)) == &"wood", "Remote/spectator physical wood contact across porch/portal " + str(z))
	var remote: RemotePlayer = load("res://scenes/remote_player.tscn").instantiate()
	world.add_child(remote); remote.set_process(false); remote.peer_id = 2; remote.alive = true; remote._motion = 1
	remote.position = Vector3(0, .01, -5)
	combat._remotes = {1: world.player, 2: remote}
	audio.set_observer_target(remote)
	check(not foot.enabled, "Observed actor disables the separate local movement source")
	audio._process(.04)
	var before: int = int(audio.played.get("step", 0))
	for tick in 25:
		remote.position.z += .1
		audio._process(.04)
	check(int(audio.played.get("step", 0)) - before == 2, "Observed walk uses local .92 m cadence once across doorway")
	check(house_audio._play_count == 1, "Observed doorway crossing has no extra room-entry cue")
	before = int(audio.played.get("step", 0))
	audio._update_remote_foley()
	check(int(audio.played.get("step", 0)) == before, "Observed and local actors are excluded from nearby-remote foley")
	remote._motion = 0
	for tick in 12:
		remote.position.x += .1
		audio._process(.04)
	check(int(audio.played.get("step", 0)) == before, "Idle reconciliation drift cannot create observed footsteps")
	audio.set_observer_target(null); foot.set_physics_process(false)
	remote._motion = 1; remote.position = Vector3(0, .01, -5)
	audio._remote_motion.clear(); audio._update_remote_foley()
	before = int(audio.played.get("step", 0))
	for tick in 25:
		remote.position.z += .1
		audio._update_remote_foley()
	check(int(audio.played.get("step", 0)) - before == 2, "Nearby remote also uses .92 m cadence without duplicating local actor")
	before = int(audio.played.get("step", 0))
	for tick in 8: audio._update_remote_foley()
	check(int(audio.played.get("step", 0)) == before, "Repeated unchanged remote snapshots do not replay steps")
	world.queue_free(); await process_frame; await create_timer(.1).timeout
	print("Wood/open entry 0.1.5 Patch: ", checks - failures, "/", checks)
	call_deferred("quit", 1 if failures else 0)
