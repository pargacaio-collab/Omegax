extends "res://tests/wood_entry_015_patch_test.gd"
## Actual player floor contacts cross a shallow-water boundary; observed actor
## uses the same depth/sole predicate. Reuses the house test's scene fixtures.
class WetTerrain:
	extends CartoonTerrain
	var depth := .22
	func get_height(_x: float, _z: float) -> float: return 0
	func is_water(_x: float, z: float) -> bool: return z >= 0
	func get_water_level(_x: float, z: float) -> float: return depth if z >= 0 else -INF
	func get_water_depth(_x: float, z: float) -> float: return depth if z >= 0 else 0
	func is_rocky_surface(_x: float, _z: float) -> bool: return false
	func is_sandy_surface(_x: float, _z: float) -> bool: return false

func run() -> void:
	world = World.new(); root.add_child(world); current_scene = world
	world.terrain = WetTerrain.new(); world.add_child(world.terrain)
	var ground := StaticBody3D.new(); world.add_child(ground); ground.set_meta(&"surface_type", &"grass")
	var shape := CollisionShape3D.new(); shape.shape = WorldBoundaryShape3D.new(); ground.add_child(shape)
	world.settlements = Houses.new(); world.add_child(world.settlements)
	world.player = load("res://scenes/player.tscn").instantiate(); world.add_child(world.player)
	world.player.set_physics_process(false); world.player.position = Vector3(0, .03, -2)
	foot = MovementAudio.new(); world.add_child(foot); world.movement_audio = foot
	foot.configure(world.player, world.terrain); foot.set_physics_process(false)
	world.settlements.configure_player(world.player); house_audio = world.settlements._audio; house_audio.set_process(false)
	world.camera_rig = Rig.new(); world.add_child(world.camera_rig)
	var camera := Camera3D.new(); world.camera_rig.add_child(camera); camera.current = true
	camera.position = Vector3(0, 2, 0)
	await physics_frame; await physics_frame
	await travel(0, 8)
	check(world.player.is_on_floor() and not foot._is_water_contact(), "Player stands dry before water boundary")
	await travel(2.2, 105)
	check(world.player.position.z > 1.5 and foot._is_water_contact(), "Actual grounded player enters shallow water")
	check(foot.get_sound_count(&"walk_grass") > 0 and foot.get_sound_count(&"walk_water") > 0, "Shore crossing changes actual footfall resource from dry to wet")
	check(step_count() >= 3 and step_count() <= 5, "Entry uses ordinary travel cadence without a special entry splash")
	check(house_audio._play_count == 0, "No doorway/room cue is introduced by water crossing")
	var before := step_count()
	await travel(0, 30)
	check(step_count() == before, "Standing in shallow water creates no repeated splashes")
	await travel(-2.2, 105)
	check(not foot._is_water_contact() and foot.get_last_sound() == &"walk_grass", "Leaving water returns immediately to normal dry footfalls")
	var combat := Combat.new(); world.add_child(combat)
	var audio: Node3D = WorldAudio.new(); world.add_child(audio); audio.configure(world, combat); audio.set_process(false)
	check(audio._surface_at(Vector3(0, 0, 1)) == &"water", "Observed sole in meaningful water uses wet footsteps")
	world.terrain.depth = .039
	world.player.position = Vector3(0, 0, 1)
	check(not foot._is_water_contact() and audio._surface_at(world.player.position) != &"water", "Thin film below four cm stays dry in local and observed routing")
	world.terrain.depth = .22
	check(not MovementAudio.water_contact_at(world.terrain, Vector3(0, 1, 1)), "Airborne foot above the surface has no water contact")
	var deck := StaticBody3D.new(); deck.set_meta(&"surface_type", &"wood"); world.add_child(deck)
	var deck_shape := CollisionShape3D.new(); var deck_box := BoxShape3D.new(); deck_box.size = Vector3(1.8, .1, 1.8)
	deck_shape.shape = deck_box; deck.add_child(deck_shape); deck.position = Vector3(3, .3, 1)
	await physics_frame
	world.player.position = Vector3(3, .39, 1); foot.reset_motion()
	await travel(0, 12)
	check(world.player.is_on_floor() and foot._floor_surface() == &"wood" and not foot._is_water_contact(), "Actual dry deck over water keeps wood contact")
	check(audio._surface_at(world.player.position) == &"wood", "Remote/spectator deck contact agrees with local physics")
	var remote: RemotePlayer = load("res://scenes/remote_player.tscn").instantiate()
	world.add_child(remote); remote.set_process(false); remote.peer_id = 2; remote.alive = true; remote._motion = 1
	remote.position = Vector3(0, .01, -1.5)
	combat._remotes = {1: world.player, 2: remote}
	var observed := {"wet": 0, "dry": 0}
	audio.sound_played.connect(func(kind: String, _id: int, _at: Vector3) -> void:
		if kind != "step": return
		var voice: AudioStreamPlayer3D = audio._voices[posmod(audio._cursor - 1, audio.VOICES)]
		if voice.stream in MovementAudio.WATER_STEPS: observed.wet += 1
		else: observed.dry += 1)
	audio.set_observer_target(remote); audio._process(.04)
	for tick in 30:
		remote.position.z += .1
		audio._process(.04)
	check(observed.dry >= 1 and observed.wet >= 1, "Observed shore crossing selects real dry and new water resources")
	check(observed.dry + observed.wet == 3, "Observed crossing has one source at .92 metre cadence")
	before = int(observed.wet + observed.dry)
	for tick in 12: audio._process(.04)
	check(observed.wet + observed.dry == before, "Stationary observed actor produces no splash loop")
	remote.position = Vector3(3, .35, 1); audio._process(.04)
	check(observed.wet + observed.dry == before and audio._surface_at(remote.position) == &"wood", "Observed teleport to dry deck generates no wet footfall")
	world.queue_free(); await process_frame; await create_timer(.1).timeout
	print("Water contact/steps 0.1.5 Patch: ", checks - failures, "/", checks)
	call_deferred("quit", 1 if failures else 0)
