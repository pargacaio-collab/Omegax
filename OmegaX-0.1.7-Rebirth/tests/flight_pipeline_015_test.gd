extends SceneTree
## Real CharacterBody contacts at 60 Hz, with independent render cadence.
const PlayerScene = preload("res://scenes/player.tscn")
const RemoteScene = preload("res://scenes/remote_player.tscn")
const CameraScene = preload("res://scenes/camera_rig.tscn")
const Controls = preload("res://scripts/mobile_controls.gd")
const Presentation = preload("res://scripts/flight_presentation_012.gd")
class FlatTerrain extends CartoonTerrain:
	func get_height(_x: float, _z: float) -> float: return 0.0
	func get_normal(_x: float, _z: float) -> Vector3: return Vector3.UP
var checks := 0
var failures := 0
var steer_packets := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; push_error(label)
func run() -> void:
	var world := Node3D.new(); root.add_child(world)
	world.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var terrain := FlatTerrain.new(); world.add_child(terrain)
	var floor := StaticBody3D.new(); world.add_child(floor)
	var shape := BoxShape3D.new(); shape.size=Vector3(100,1,100)
	var collision := CollisionShape3D.new(); collision.shape=shape; collision.position.y=-.5; floor.add_child(collision)
	var controls := Controls.new(); root.add_child(controls)
	var player: FlatPlayer = PlayerScene.instantiate(); world.add_child(player)
	var camera: OrbitCamera = CameraScene.instantiate(); world.add_child(camera)
	player.configure(controls,camera,terrain); camera.configure(player,terrain)
	for frame in 12: await physics_frame
	check(player.is_on_floor(),"Real character settles on the collision floor")
	var arcs: Array = []
	for mode in 3:
		camera.set_first_person(mode==1); camera.set_aiming(mode==2)
		var start_y := player.global_position.y
		var maximum := 0.0
		var airborne_ticks := 0
		var took_off := false
		player.request_jump()
		for frame in 80:
			await physics_frame
			maximum=maxf(maximum,player.global_position.y-start_y)
			if not player.is_on_floor():
				took_off=true
				airborne_ticks+=1
			elif took_off: break
		check(took_off and player.is_on_floor(),"Ground jump %d returns through actual collision"%mode)
		check(maximum>1.39 and maximum<1.49,"Ground jump %d reaches the intended 1.44 m apex: %s"%[mode,maximum])
		check(airborne_ticks>=46 and airborne_ticks<=50,"Ground jump %d keeps 0.80 s airtime: %s"%[mode,airborne_ticks/60.0])
		check(camera.is_first_person()==(mode==1) and camera.is_aiming()==(mode==2),"Jump preserves selected first/third/aim camera mode")
		arcs.append({"apex":maximum,"airtime":airborne_ticks/60.0})
		for frame in 15: await physics_frame
	# Rendered poses advance between real 60 Hz CharacterBody moves.
	camera.set_first_person(false); camera.set_aiming(false)
	player.set_flight_state("fall",Vector3(0,90,0),Vector3(0,-18,0),true)
	for frame in 12: await physics_frame
	var raw_still := 0
	var render_still := 0
	var prior_raw := player.global_position
	var prior_render := player.get_global_transform_interpolated().origin
	var raw_distance := 0.0
	var rendered_distance := 0.0
	for frame in 144:
		await process_frame
		var raw := player.global_position
		var rendered := player.get_global_transform_interpolated().origin
		if raw.distance_to(prior_raw)<.00001: raw_still+=1
		if rendered.distance_to(prior_render)<.00001: render_still+=1
		raw_distance+=raw.distance_to(prior_raw)
		rendered_distance+=rendered.distance_to(prior_render)
		prior_raw=raw; prior_render=rendered
	check(rendered_distance>5.0 and absf(raw_distance-rendered_distance)<.4,"Rendered interpolation preserves physical travel distance")
	if raw_still>20:
		check(render_still<raw_still/4,"Aerial rendering advances between physics ticks: raw pauses %d, rendered pauses %d"%[raw_still,render_still])
	var remote: RemotePlayer = RemoteScene.instantiate(); world.add_child(remote)
	remote.set_flight_state("glide",false)
	remote.set_snapshot(Vector3(0,60,0),0,3,100,true,0)
	remote.set_presentation_visible(false)
	for packet in 12:
		remote.set_flight_state("glide",false)
		remote.set_snapshot(Vector3(0,60-packet*.3,0),0,3,100,true,0)
		remote._process(1.0/60.0)
		check(not remote.visible and remote.mannequin.process_mode==Node.PROCESS_MODE_DISABLED,"Hidden flight rig remains disabled after snapshot %d"%packet)
	remote.set_presentation_visible(true); remote._process(1.0/60.0)
	check(remote.visible and remote.mannequin.process_mode!=Node.PROCESS_MODE_DISABLED and remote._flight_glider.visible,"Visible flight replica restores body and glider presentation")
	# Count emitted commands across a real two-second 60 Hz input stream.
	var presentation := Presentation.new(); world.add_child(presentation)
	presentation.set_process(false); presentation.set_physics_process(false)
	presentation._player=player
	presentation.action_requested.connect(func(action: Dictionary):
		if str(action.get("type",""))=="steer": steer_packets+=1)
	player.set_physics_process(false)
	player.flight_state="fall"
	for frame in 120: presentation._physics_process(1.0/60.0)
	check(steer_packets==20,"Flight steering emits exactly 20 commands in two seconds: %s"%steer_packets)
	player.flight_state="ground"
	presentation._world=world; presentation._clock_ready=true
	presentation._native_physics_time=10.0; presentation._last_server_time=10.0
	for frame in 12: presentation._physics_process(1.0/60.0)
	presentation._process(.1)
	var physical_clock := presentation._render_server_time
	for frame in 20: presentation._process(.1)
	check(is_equal_approx(presentation._render_server_time,physical_clock),"Slow native rendering cannot outrun the fixed authority clock")
	check(player.physics_interpolation_mode==Node.PHYSICS_INTERPOLATION_MODE_ON and camera.physics_interpolation_mode==Node.PHYSICS_INTERPOLATION_MODE_OFF,"Physics player and render camera have separate interpolation ownership")
	print("FLIGHT_PIPELINE015 ",JSON.stringify({"arcs":arcs,"steer_packets":steer_packets,"physics_hz":Engine.physics_ticks_per_second,"raw_render_pauses":raw_still,"interpolated_render_pauses":render_still}))
	print("FlightPipeline015: ",checks-failures,"/",checks)
	controls.queue_free(); world.queue_free(); await process_frame
	quit(1 if failures else 0)
