extends SceneTree
## Evidência GL real do Patch2. Posições de câmera são fixtures, não partidas vencidas.
const OUTPUT := "res://docs/validacao-patch2-012/visual"
const Profile = preload("res://scripts/profile_009.gd")
var world: Node3D
var validation_camera: Camera3D

func _initialize() -> void:
	call_deferred("run")

func frames(count: int = 12) -> void:
	for _i in count:
		await process_frame
	await RenderingServer.frame_post_draw

func hide_ui(node: Node) -> void:
	if node is CanvasLayer: node.visible = false
	for child in node.get_children(): hide_ui(child)

func capture(name: String) -> void:
	await frames(18)
	var saved := root.get_texture().get_image().save_png(OUTPUT + "/" + name + ".png")
	print("PATCH2_REAL_GL ", name, " result=", saved)
	assert(saved == OK)

func camera_at(at: Vector3, target: Vector3) -> void:
	validation_camera.global_position = at
	validation_camera.look_at(target)

func spectator_drag(offset: Vector2) -> void:
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.pressed = true
	down.position = Vector2(620,350)
	Input.parse_input_event(down)
	await frames(1)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = Vector2(920,350)
	drag.relative = offset
	Input.parse_input_event(drag)
	await frames(1)
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.pressed = false
	up.position = drag.position
	Input.parse_input_event(up)

func create_world(mode: String) -> void:
	root.get_node("Session").set_game_mode(mode)
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	await frames(4)
	DisplayServer.window_set_size(Vector2i(1280,720))
	root.size = Vector2i(1280,720)
	root.content_scale_size = root.size
	world.atmosphere.set_time_of_day(12.0)
	world.atmosphere.set_process(false)
	world.atmosphere.cycle_enabled = false
	if is_instance_valid(world.battle): world.battle.set_process(false)
	world.player.set_physics_process(false)

func use_validation_camera() -> void:
	hide_ui(world)
	world.camera_rig.set_process(false)
	world.camera_rig.set_physics_process(false)
	validation_camera = Camera3D.new()
	validation_camera.far = 1800
	validation_camera.fov = 64
	world.add_child(validation_camera)
	validation_camera.make_current()

func world_captures() -> void:
	await create_world("explore")
	use_validation_camera()
	world.player.hide()
	world.world_environment.set_aerial_view(true)
	camera_at(Vector3(440,300,460), Vector3(0,10,0))
	await capture("01-ilha-sem-faixas-altitude")
	world.world_environment.set_aerial_view(false)
	var route: PackedVector3Array = world.terrain.get_mountain_routes()[0]
	var middle: Vector3 = route[route.size() / 2]
	camera_at(middle + Vector3(26,22,29), middle)
	await capture("02-montanha-sem-faixas")
	var index := 0
	for fig in world.world_rules.figs.values():
		index += 1
		var at: Vector3 = fig.position
		camera_at(at + Vector3(24,19,28), at + Vector3.UP * 3)
		await capture("03-floresta-figueira-%02d" % index)
	print("PATCH2_FIGS ", world.world_rules.figs)
	world.queue_free()
	await frames(3)

func flight_captures() -> void:
	await create_world("battle_royale")
	var bridge: Node = world.battle
	bridge.rules.phase = "active"
	for id in bridge.rules.actors:
		bridge.rules.actors[id].flight_state = "ground"
		bridge.registry.get_state(id).protected_until = 0
	bridge._publish()
	world.flight.ship.hide()
	world.flight.battle_actors.hide()
	# Pose evidence isolates the actual local avatar, not coincident replicas
	# left on the transport by this manually stopped-authority fixture.
	for actor in world.flight.battle_actors.actors.values(): actor.hide()
	for remote in world.online_world._remotes.values(): remote.hide()
	world.player.set_flight_state("fall", Vector3(70,100,40), Vector3(3,-20,-3), true)
	world.player.set_physics_process(false)
	world.player.mannequin.set_skin("kuro")
	world.player.mannequin.rotation.y = 0.4
	world.player.mannequin.set_air_pose("fall")
	use_validation_camera()
	world.world_environment.set_aerial_view(true)
	var at: Vector3 = world.player.global_position
	camera_at(at + Vector3(7,2.4,-2), at + Vector3.UP * 0.95)
	# VSync is disabled in this fixture. A frame count is not elapsed blend time.
	await create_timer(0.65).timeout
	await frames(35)
	await capture("04-queda-livre-kuro")
	world.player.set_flight_state("glide", at, Vector3(3,-6,-3), true)
	world.player.set_physics_process(false)
	world.player.mannequin.set_air_pose("glide")
	world.flight.glider.show()
	camera_at(at + Vector3(7,3.6,8), at + Vector3.UP * 1.2)
	await create_timer(0.65).timeout
	await frames(35)
	await capture("05-planador-kuro")
	world.queue_free()
	await frames(3)

func spectator_captures() -> void:
	await create_world("battle_royale")
	var bridge: Node = world.battle
	bridge.rules.phase = "active"
	bridge.elapsed = 49
	for id in bridge.rules.actors:
		bridge.rules.actors[id].flight_state = "ground"
		var actor_state: Dictionary = bridge.registry.get_state(id)
		actor_state.protected_until = 0
		actor_state.position = bridge.rules.actors[id].landing
	var own: Dictionary = bridge.registry.get_state(2)
	own.position = world.terrain.get_spawn_position()
	world.player.global_position = own.position
	world.player.set_flight_state("ground", own.position)
	world.player.set_physics_process(false)
	var killer: Dictionary = bridge.registry.get_state(100001)
	killer.position = own.position + Vector3(12,0,-12)
	killer.position.y = world.settlements.get_walkable_height(killer.position.x,killer.position.z) + 0.05
	bridge._publish()
	bridge.registry.damage_player(2,100,bridge.elapsed,100001)
	bridge._process(0.11)
	bridge.set_process(false)
	world.spectator._process(1.1)
	await frames(20)
	assert(world.spectator.active and world.spectator.target_id == 100001)
	await capture("06-espectador-orbita-inicial")
	await spectator_drag(Vector2(650,100))
	await frames(80)
	await capture("07-espectador-orbita-lateral")
	await spectator_drag(Vector2(650,-50))
	await frames(80)
	await capture("08-espectador-orbita-oposta")
	print("PATCH2_SPECTATOR_YAW ", world.camera_rig._yaw)
	world.queue_free()
	await frames(3)

func run() -> void:
	root.size = Vector2i(1280,720)
	root.content_scale_size = root.size
	DisplayServer.window_set_size(root.size)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	set_meta("graphics_quality","economy")
	set_meta("grass_quality",0)
	set_meta("view_distance",220.0)
	if not Profile.has_nick(): Profile.create_nick("Patch2Visual")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	var modes := OS.get_cmdline_user_args()
	if modes.is_empty() or "world" in modes: await world_captures()
	if modes.is_empty() or "flight" in modes: await flight_captures()
	if modes.is_empty() or "spectator" in modes: await spectator_captures()
	print("PATCH2_RENDERER ", RenderingServer.get_video_adapter_name(), " driver=", RenderingServer.get_current_rendering_driver_name())
	quit()
