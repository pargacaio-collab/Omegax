extends SceneTree
## A real 10 FPS client receives a 10 Hz wall-clock flight stream.
## No fixed-fps simulation: authority time must continue while rendering stalls.
const PlayerScene = preload("res://scenes/player.tscn")
const CameraScene = preload("res://scenes/camera_rig.tscn")
const Controls = preload("res://scripts/mobile_controls.gd")
class FlatTerrain extends CartoonTerrain:
	func get_height(_x: float, _z: float) -> float: return 0.0
	func get_normal(_x: float, _z: float) -> Vector3: return Vector3.UP
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var world := Node3D.new(); root.add_child(world)
	var terrain := FlatTerrain.new(); world.add_child(terrain)
	var controls := Controls.new(); root.add_child(controls)
	var player: FlatPlayer = PlayerScene.instantiate(); world.add_child(player)
	var camera: OrbitCamera = CameraScene.instantiate(); world.add_child(camera)
	player.configure(controls,camera,terrain); camera.configure(player,terrain)
	Engine.max_fps=10
	for warmup in 4: await process_frame
	player.set_flight_state("fall",Vector3(0,1000,0),Vector3(0,-18,0),true)
	var started := Time.get_ticks_usec()
	var first_tick := Engine.get_physics_frames()
	var maximum_drift := 0.0
	var maximum_step := 0.0
	var previous := player.global_position
	var elapsed := 0.0
	for frame in 36:
		await process_frame
		elapsed=(Time.get_ticks_usec()-started)/1000000.0
		var server_point := Vector3(0,1000-elapsed*18.0,0)
		maximum_drift=maxf(maximum_drift,player.global_position.distance_to(server_point))
		maximum_step=maxf(maximum_step,player.global_position.distance_to(previous))
		previous=player.global_position
		# A network packet describes current server time, not the client's
		# potentially clamped process delta or capped number of physics steps.
		player.set_flight_state("fall",server_point,Vector3(0,-18,0),true)
	var ticks := Engine.get_physics_frames()-first_tick
	var expected := elapsed*60.0
	var baseline := "--baseline" in OS.get_cmdline_user_args()
	var passed := maximum_drift>5.0 and ticks<expected*.8 if baseline else maximum_drift<1.0 and ticks>expected*.9 and maximum_step<2.3
	print("FLIGHT_TEN_FPS015 ",JSON.stringify({"elapsed":elapsed,"frames":36,"physics_ticks":ticks,"expected_ticks":expected,"max_drift":maximum_drift,"max_render_step":maximum_step,"max_steps":ProjectSettings.get_setting("physics/common/max_physics_steps_per_frame"),"passed":passed}))
	if not passed: push_error("10 FPS flight must keep actual 60 Hz motion aligned to wall-clock authority")
	controls.queue_free(); world.queue_free(); await process_frame
	quit(0 if passed else 1)
