class_name FlightPresentation012
extends Node3D
## Apresentação e predição do voo; eliminações e recompensas pertencem à autoridade.
signal action_requested(action: Dictionary)
const Models = preload("res://scripts/flight_models_012.gd")
const Bots = preload("res://scripts/battle_presentation_012.gd")
const EventAudio = preload("res://scripts/event_audio_014.gd")
const ENGINE_AUDIO = preload("res://audio/omega_014/flight_ship_engine.wav")
const WIND_AUDIO = preload("res://audio/omega_014/flight_fall_wind.wav")
const GLIDE_WIND_AUDIO = preload("res://audio/omega_014/flight_glide_wind.wav")
var ship: Node3D
var glider: Node3D
var battle_actors: Node3D
var _world: Node3D
var _session: Node
var _combat: Node
var _player: Node3D
var _controls: Node
var _data: Dictionary = {}
var _send_clock := 0.0
var _last_steering := Vector2(INF,INF)
var _local_id := 2
var _was_flight := "ground"
var _camera_far := 220.0
var _ship_target := Vector3.INF
var _ship_yaw := 0.0
var _render_server_time := 0.0
var _native_physics_time := 0.0
var _native_clock_ready := false
var _clock_error := 0.0
var _clock_ready := false
var _last_server_time := -INF
var _route_start := Vector3.ZERO
var _route_end := Vector3.ZERO
var _route_speed := 14.0
var _route_started_time := 0.0
var _route_moving := false
var _route_total_distance := 710.0
var _ship_has_distance := false
var _loading_clock_held := false
var _ship_initialized := false
var _match_id := ""
var _ship_velocity := Vector3.ZERO
var _ship_audio: AudioStreamPlayer3D
var _wind_audio: AudioStreamPlayer
var _glide_wind_audio: AudioStreamPlayer
var _fall_wind_gain := 0.0
var _glide_wind_gain := 0.0
var _glider_deployment := 0.0
var _glider_bank := 0.0

func configure(world: Node3D, session: Node, combat: Node) -> void:
	process_priority=50
	process_physics_priority=-20
	_world=world
	_session=session
	_combat=combat
	_player=world.get("player")
	_controls=world.get("controls")
	_local_id=int(session.get("peer_id")) if session != null and session.is_in_room() else 2
	ship=Models.ship()
	ship.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(ship)
	ship.hide()
	glider=Models.glider(str(_player.get_cosmetics().get("glider_color", "violet")))
	_player.mannequin.add_child(glider)
	glider.position.y=2.3
	glider.hide()
	battle_actors=Bots.new()
	add_child(battle_actors)
	battle_actors.configure(world.get("terrain"),_local_id)
	_player.flight_action_requested.connect(_on_action)
	_ship_audio=AudioStreamPlayer3D.new()
	_ship_audio.bus=&"SFX"
	_ship_audio.stream=_loop(ENGINE_AUDIO)
	_ship_audio.unit_size=30
	_ship_audio.max_distance=220
	_ship_audio.volume_db=-26 # 0.2.1: som da nave mais leve e mais baixo
	ship.add_child(_ship_audio)
	_wind_audio=AudioStreamPlayer.new()
	_wind_audio.bus=&"SFX"
	_wind_audio.stream=_loop(WIND_AUDIO)
	_wind_audio.volume_db=-29
	add_child(_wind_audio)
	_glide_wind_audio=AudioStreamPlayer.new()
	_glide_wind_audio.bus=&"SFX"
	_glide_wind_audio.stream=_loop(GLIDE_WIND_AUDIO)
	_glide_wind_audio.volume_db=-60
	add_child(_glide_wind_audio)
	var camera:=get_viewport().get_camera_3d()
	if camera!=null:_camera_far=camera.far
	if session != null and session.has_signal("battle_state_received"):
		session.battle_state_received.connect(apply_snapshot)
		apply_snapshot(session.get_battle_state())

func apply_snapshot(data: Dictionary) -> void:
	if data.is_empty():return
	var match_id := str(data.get("match_id", ""))
	if not match_id.is_empty() and match_id != _match_id:
		_match_id = match_id
		_clock_ready = false
		_native_clock_ready = false
		_ship_initialized = false
		_last_server_time = -INF
	var stamp := float(data.get("server_time", _render_server_time))
	if not is_finite(stamp) or stamp < _last_server_time - 0.001: return
	if not _clock_ready:
		_render_server_time = stamp
		_clock_ready = true
	elif stamp > _last_server_time + 0.001:
		_clock_error = clampf(stamp - _render_server_time, -0.5, 0.5)
	if _uses_native_clock() and (not _native_clock_ready or stamp > _last_server_time + 0.001): _native_physics_time = stamp
	_last_server_time = stamp
	_data=data
	if data.get("flight_config") is Dictionary:
		_player.flight_config.merge(data.flight_config,true)
	var route: Dictionary=data.get("route",{})
	var phase := str(data.get("phase", ""))
	ship.visible = bool(route.get("ship_visible",phase in ["intro","transport"])) and phase != "finished"
	if route.has("position"):
		_ship_target = _vector(route.position)
		_route_start = _vector(route.get("start", route.position))
		_route_end = _vector(route.get("end", route.position))
		_route_speed = maxf(0.1, float(route.get("speed", 14.0)))
		var direction := _route_end - _route_start
		_ship_yaw = atan2(-direction.x, -direction.z) if direction.length_squared() > 0.01 else 0.0
		_ship_has_distance = route.has("distance")
		_route_total_distance = direction.length()+maxf(0.0,float(route.get("departure_distance",0.0)))
		_route_moving = phase in ["transport","active"] and ship.visible
		_ship_velocity = direction.normalized() * _route_speed if _route_moving else Vector3.ZERO
		if _route_moving:
			# Route progress and authority time describe one continuous path. Packet
			# arrivals never restart extrapolation or reset the displayed position.
			var progress := clampf(float(route.get("progress", _route_start.distance_to(_ship_target) / maxf(0.01, direction.length()))), 0.0, 1.0)
			_route_started_time = float(route.get("started_at",stamp-progress*direction.length()/_route_speed))
		if not _ship_initialized:
			ship.global_position = _ship_target
			ship.rotation = Vector3(0.0, _ship_yaw, 0.0)
			_ship_initialized = true
	if ship.visible and not _ship_audio.playing:_ship_audio.play()
	elif not ship.visible:_ship_audio.stop()
	battle_actors.apply_snapshot(data)
	for actor in data.get("participants",[]):
		if not actor is Dictionary: continue
		var actor_id := int(actor.get("id", 0))
		if actor_id != _local_id:
			if not bool(actor.get("bot",false)):
				var remote := get_actor(actor_id)
				if is_instance_valid(remote):
					remote.set_flight_state(str(actor.get("flight_state","ground")),not str(actor.get("weapon_id","")).is_empty())
					remote.set_flight_motion(_vector(actor.get("velocity", [])))
					# Position and velocity come from the same monotonic BR packet.
					var remote_velocity := _vector(actor.get("velocity", []))
					var remote_heading := float(actor.get("yaw",0.0))
					if Vector2(remote_velocity.x,remote_velocity.z).length_squared()>0.05:
						remote_heading=atan2(-remote_velocity.x,-remote_velocity.z)
					var remote_state := str(actor.get("flight_state","ground"))
					var remote_motion := int(actor.get("motion",2 if Vector2(remote_velocity.x,remote_velocity.z).length_squared()>0.25 else 0))
					if remote_state in ["fall","glide"]: remote_motion = 3
					if remote_state in ["ship","fall","glide"] or remote.has_flight_snapshot_owner():
						remote.set_snapshot(_vector(actor.get("position", [])),remote_heading,remote_motion,int(actor.get("health",100)),bool(actor.get("alive",true)),remote.generation if remote.generation>=0 else 0)
			continue
		var state:=str(actor.get("flight_state","ground"))
		var point:=_vector(actor.get("position",[]))
		var motion := _vector(actor.get("velocity", []))
		var terrain:Node3D=_world.get("terrain")
		var height:float=point.y-terrain.get_height(point.x,point.z) if is_instance_valid(terrain) else point.y
		var allowed:=bool(route.get("jump_enabled",false)) if state=="ship" else (state=="fall" or height>float(_player.flight_config.min_retract_height))
		if state in ["fall", "glide"]: point += motion * clampf(_render_server_time - stamp, 0.0, 0.12)
		_player.set_flight_state(state,point,_ship_velocity if state=="ship" else motion,allowed)
		# A delayed aerial packet cannot restore a glider over an already landed
		# local body while its collision acknowledgement is being validated.
		state = _player.flight_state
		_player.set_transport_target(ship if state == "ship" else null)
		var rig: Node3D = _player.get("camera_rig")
		if is_instance_valid(rig): rig.set_transport_target(ship, state == "ship")
		var camera:=get_viewport().get_camera_3d()
		if camera!=null:camera.far=maxf(_camera_far,OrbitCamera.WORLD_CLIP_FAR)
		var world_environment: Node = _world.get("world_environment")
		if is_instance_valid(world_environment) and world_environment.has_method("set_aerial_view"):
			world_environment.set_aerial_view(state in ["ship", "fall", "glide"])
		_update_local_flight(0.0)
	var ui:Node=_world.get("match_ui")
	if is_instance_valid(ui) and ui.has_method("set_flight_state"):ui.set_flight_state(data)


func get_actor(actor_id: int) -> Node3D:
	if actor_id == _local_id: return _player if is_instance_valid(_player) else null
	if is_instance_valid(battle_actors) and battle_actors.actors.has(actor_id):
		return battle_actors.actors[actor_id]
	if is_instance_valid(_combat):
		var remotes: Variant = _combat.get("_remotes")
		if remotes is Dictionary:
			var actor: Node3D = remotes.get(actor_id)
			if is_instance_valid(actor): return actor
	return null


func _on_action(action: Dictionary) -> void:
	if _session != null and _session.is_in_room() and _session.has_method("send_battle_action"):
		_session.send_battle_action(action)
	else:action_requested.emit(action)

func _process(delta:float) -> void:
	delta = clampf(delta, 0.0, 0.1)
	_update_local_flight(delta)
	var offline_loading: bool = bool(_world.get_meta("loading_visuals",false)) and (_session==null or not _session.is_in_room())
	if offline_loading:
		# The local authority is held at time zero while preparing the scene.
		# Rendering used to run this clock for the whole loading screen anyway.
		_render_server_time = maxf(0.0,_last_server_time)
		_native_physics_time = _render_server_time
		_clock_error = 0.0
		_loading_clock_held = true
	elif _loading_clock_held:
		_render_server_time = maxf(0.0,_last_server_time)
		_native_physics_time = _render_server_time
		_clock_error = 0.0
		_loading_clock_held = false
	if _clock_ready and not offline_loading and _uses_native_clock() and _native_clock_ready:
		# Native authority and bodies share fixed simulation time. A slow render
		# must not run the ship ahead while the engine limits physics catch-up.
		var step := 1.0/float(Engine.physics_ticks_per_second)
		_render_server_time = maxf(0.0,_native_physics_time-step+Engine.get_physics_interpolation_fraction()*step)
		_clock_error = 0.0
	elif _clock_ready and not offline_loading:
		var adjustment := clampf(_clock_error, -delta * 0.12, delta * 0.12)
		_render_server_time += delta + adjustment
		_clock_error -= adjustment
	if not is_instance_valid(ship) or not ship.visible or not _ship_target.is_finite():return
	var target := _ship_target
	if _route_moving:
		var length := _route_start.distance_to(_route_end)
		var distance := maxf(0.0,(_render_server_time-_route_started_time)*_route_speed)
		if not _ship_has_distance: distance=minf(distance,length)
		else: distance=minf(distance,_route_total_distance)
		target = _route_start+(_route_end-_route_start).normalized()*distance
		if _ship_has_distance and distance>=_route_total_distance:
			ship.hide()
			_ship_audio.stop()
	# The render trajectory owns only the ship. The passenger CharacterBody is
	# moved exclusively by its physics step; the transport camera follows the ship.
	ship.global_position = target
	ship.rotation = Vector3(0.0, _ship_yaw, 0.0)
	if is_instance_valid(_player) and _player.flight_state == "ship":
		_player.mannequin.hide()
		_player.contact_shadow.hide()
	# Do not animate any hull/engine transform: local sockets stay attached.
	# Shader TIME and the native local-space particles own internal energy flow.


func _update_local_flight(delta: float) -> void:
	if not is_instance_valid(_player) or not is_instance_valid(glider): return
	var state: String = _player.flight_state
	preload("res://scripts/glider_palette_015.gd").apply(glider, str(_player.get_cosmetics().get("glider_color", "violet")))
	var deployed := state == "glide"
	_glider_deployment = move_toward(_glider_deployment, 1.0 if deployed else 0.0, delta / (0.45 if deployed else 0.22))
	var steering: Vector2 = _player.get_flight_steering() if state in ["fall", "glide"] else Vector2.ZERO
	var local_steering: Vector3 = _player.mannequin.global_basis.inverse() * Vector3(steering.x, 0.0, steering.y)
	_glider_bank = lerpf(_glider_bank, clampf(-local_steering.x, -1.0, 1.0), 1.0 - exp(-delta * 6.0))
	glider.visible = deployed or _glider_deployment > 0.001
	if glider.visible: Models.animate_glider(glider, _glider_deployment, _glider_bank, delta)
	# Predicted deployment is visible and audible on the same frame as the body
	# pose; a 10 Hz packet arrival never restarts its unfolding animation.
	var rig: Node = _player.get("camera_rig")
	var local_audio: bool = not is_instance_valid(rig) or not rig.is_spectating()
	if local_audio:
		if state == "glide" and _was_flight != "glide": EventAudio.play_ui(self, &"flight_deploy")
		elif state == "fall" and _was_flight == "glide": EventAudio.play_ui(self, &"flight_retract")
		elif state == "ground" and _was_flight in ["fall", "glide"]: EventAudio.play_ui(self, &"flight_land")
	var wind_blend := 1.0 - exp(-delta * 8.0)
	_fall_wind_gain = lerpf(_fall_wind_gain, 1.0 if local_audio and state == "fall" else 0.0, wind_blend)
	_glide_wind_gain = lerpf(_glide_wind_gain, 1.0 if local_audio and state == "glide" else 0.0, wind_blend)
	_set_wind_loop(_wind_audio, _fall_wind_gain, -29.0)
	_set_wind_loop(_glide_wind_audio, _glide_wind_gain, -31.0)
	_was_flight = state


func _set_wind_loop(voice: AudioStreamPlayer, gain: float, base_db: float) -> void:
	if not is_instance_valid(voice): return
	voice.volume_db = base_db + linear_to_db(maxf(gain, 0.001))
	if gain > 0.001:
		if not voice.playing: voice.play()
	else: voice.stop()

func _uses_native_clock() -> bool:
	return _session == null or not _session.is_in_room()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player):return
	if _clock_ready and _uses_native_clock() and (not is_instance_valid(_world) or not bool(_world.get_meta("loading_visuals",false))):
		_native_clock_ready = true
		_native_physics_time += delta
	_send_clock+=delta
	if _send_clock+0.000001<0.1:return
	_send_clock=fmod(_send_clock,0.1) if _send_clock>=0.1 else 0.0
	if _player.flight_state in ["fall","glide"]:
		var steering:Vector2=_player.get_flight_steering()
		_on_action({"type":"steer","direction":[steering.x,steering.y]})

func _exit_tree() -> void:
	if is_instance_valid(glider):glider.queue_free()
	if is_instance_valid(_wind_audio):_wind_audio.stop()
	if is_instance_valid(_glide_wind_audio):_glide_wind_audio.stop()
	if is_instance_valid(_ship_audio):_ship_audio.stop()

static func _vector(raw: Variant) -> Vector3:
	if raw is Vector3:return raw
	if raw is Array and raw.size()>=3:return Vector3(float(raw[0]),float(raw[1]),float(raw[2]))
	return Vector3.ZERO


static func _loop(source: AudioStreamWAV) -> AudioStreamWAV:
	var stream:=source.duplicate() as AudioStreamWAV
	stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
	stream.loop_end=roundi(stream.get_length()*stream.mix_rate)
	return stream
