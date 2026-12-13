extends SceneTree
## Render fixtures through the actual main scene, authority, camera and match UI.
const Profile = preload("res://scripts/profile_009.gd")
const OUTPUT: String = "res://docs/validacao-patch-012/ui"
var world: Node3D
var bridge: Node

func _initialize() -> void:
	call_deferred("run")

func frames(count: int = 12) -> void:
	for _i in count:
		await process_frame
		await RenderingServer.frame_post_draw

func capture(filename: String) -> void:
	await frames(14)
	var saved: int = root.get_texture().get_image().save_png(OUTPUT + "/" + filename + ".png")
	print("MAIN_PATCH_GL_CAPTURE ",filename," result=",saved," local_alive=",world.online_world.is_local_alive()," spectator=",world.spectator.active," target=",world.spectator.target_id)
	assert(saved == OK)

func spawn_match() -> void:
	root.get_node("Session").set_game_mode("battle_royale")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	await frames(3)
	DisplayServer.window_set_size(Vector2i(1280,720))
	root.size = Vector2i(1280,720)
	root.content_scale_size = root.size
	bridge = world.battle
	bridge.set_process(false)
	bridge.rules.phase = "active"
	bridge.elapsed = 49.0
	for id in bridge.rules.actors:
		var actor: Dictionary = bridge.rules.actors[id]
		var state: Dictionary = bridge.registry.get_state(int(id))
		actor.flight_state = "ground"
		state.protected_until = 0.0
		var point: Vector3 = actor.get("landing",world.terrain.get_spawn_position())
		point.y = world.settlements.get_walkable_height(point.x,point.z) + 0.05
		state.position = point
	var local: Dictionary = bridge.registry.get_state(2)
	local.position = world.terrain.get_spawn_position()
	world.player.global_position = local.position
	world.player.set_flight_state("ground",local.position)
	world.player.set_physics_process(false)
	var killer: Dictionary = bridge.registry.get_state(100001)
	var killer_point: Vector3 = local.position + Vector3(12,0,-12)
	killer_point.y = world.settlements.get_walkable_height(killer_point.x,killer_point.z) + 0.05
	killer.position = killer_point
	bridge._publish()
	world.camera_rig.configure(world.player,world.terrain)
	world.atmosphere.set_time_of_day(12.0)
	world.atmosphere.set_process(false)
	for _i in 512:
		if world.match_ui.minimap.is_map_ready():break
		world.match_ui.minimap._build_rows(8)
	await frames(8)

func run() -> void:
	root.size = Vector2i(1280,720)
	root.content_scale_size = root.size
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	set_meta("graphics_quality","economy")
	set_meta("grass_quality",0)
	set_meta("view_distance",220.0)
	if not Profile.has_nick():Profile.create_nick("PatchRender")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	await spawn_match()
	bridge.rules.storm.configure(12012,world.terrain.get_height,Callable(),"battle_royale",{"grace_seconds":0.0,"initial_radius":145.0,"radii":[90.0],"warnings":[1.0],"shrinks":[60.0]})
	bridge.rules.storm.start(45.0)
	bridge.rules.storm.step(0.1,49.0)
	bridge._publish()
	await capture("main-storm-ground-1280")
	bridge.registry.damage_player(2,100,bridge.elapsed,100001)
	bridge._process(0.11)
	world.spectator._process(1.1)
	assert(world.spectator.active and world.spectator.target_id == 100001)
	await capture("main-spectator-1280")
	world.queue_free()
	await frames(2)
	await spawn_match()
	for id in bridge.rules.actors:
		if int(id) != 2:bridge.eliminate(int(id),"render_fixture",2)
	bridge._process(0.11)
	assert(bool(world._result.get("won",false)))
	await capture("main-victory-authority-1280")
	print("MAIN_PATCH_GL_RENDERER ",RenderingServer.get_video_adapter_name()," driver=",RenderingServer.get_current_rendering_driver_name())
	world.queue_free()
	await frames(2)
	quit()
