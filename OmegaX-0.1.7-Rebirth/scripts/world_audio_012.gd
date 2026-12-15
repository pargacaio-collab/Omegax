extends Node3D
## Sons reais dos eventos da autoridade. Pool fixo; observar muda o ouvinte,
## nunca o estado do personagem nem o barramento de volume do usuário.
signal sound_played(kind: String, actor_id: int, point: Vector3)
const Foley = preload("res://scripts/movement_audio.gd")
const Catalog = preload("res://scripts/audio_catalog_014.gd")
const EventAudio = preload("res://scripts/event_audio_014.gd")
const VOICES := 10
const WIND: AudioStreamWAV = preload("res://audio/omega_014/flight_fall_wind.wav")
const GLIDE_WIND: AudioStreamWAV = preload("res://audio/omega_014/flight_glide_wind.wav")
const DEPLOY: AudioStream = preload("res://audio/omega_014/flight_deploy.wav")
var _world: Node3D
var _combat: Node3D
var _observer: Node3D
var _voices: Array[AudioStreamPlayer3D] = []
var _streams: Dictionary = {}
var _seen: Dictionary = {}
var _cursor := 0
var _last_at := Vector3.INF
var _step_distance := 0.0
var _last_flight := ""
var _last_grounded := true
var _step_variant := 0
var _wind: AudioStreamPlayer
var _ui_clock := 0.0
var _ambient_clock := 9.0
var _remote_clock := 0.0
var _remote_motion: Dictionary = {}
var _wind_state := "fall"
var _observer_slide_clock := 0.0
var _observer_crouched := false
var played: Dictionary = {}

func configure(world: Node3D, combat: Node3D) -> void:
	if not _voices.is_empty(): return
	_world = world
	_combat = combat
	process_priority = 110
	for index in VOICES:
		var voice := AudioStreamPlayer3D.new()
		voice.name = "WorldSound%d" % index
		voice.bus = &"SFX"
		voice.unit_size = 8.0
		voice.max_distance = 140.0
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		voice.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(voice)
		_voices.append(voice)
	_wind = AudioStreamPlayer.new()
	_wind.bus = &"Ambient"
	var loop := WIND.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = roundi(loop.get_length() * loop.mix_rate)
	_wind.stream = loop
	_wind.volume_db = -29.0
	add_child(_wind)
	var rig: Variant = world.get("camera_rig")
	if rig is Object and rig.has_signal("observer_changed"):
		rig.observer_changed.connect(set_observer_target)

func set_observer_target(target: Node3D) -> void:
	_observer = target
	_last_at = Vector3.INF
	_step_distance = 0.0
	_last_flight = ""
	_last_grounded = true
	_observer_slide_clock = 0.0
	_observer_crouched = false
	if is_instance_valid(_wind): _wind.stop()
	if not is_instance_valid(_world): return
	var follow: Node3D = target if is_instance_valid(target) else _world.get("player")
	var movement: Node = _world.get("movement_audio")
	if is_instance_valid(movement): movement.enabled = not is_instance_valid(target) and _combat.is_local_alive()
	var environment: Node = _world.get("world_environment")
	if is_instance_valid(environment) and environment.has_method("set_observer_target"): environment.set_observer_target(follow)
	var settlements: Node = _world.get("settlements")
	if is_instance_valid(settlements) and settlements.has_method("configure_player"): settlements.configure_player(follow)
	var stage: Node = _world.get("stage_one")
	if is_instance_valid(stage) and is_instance_valid(stage.get("presentation")):
		stage.presentation.set_observer_target(target)
	var ui: Node = _world.get("match_ui")
	if is_instance_valid(ui):
		ui.minimap.set_observer_target(follow)
		ui.compass.set_observer_target(follow)
		if not is_instance_valid(target) and get_node("/root/Session").game_mode != "battle_royale": ui.set_spectator_state({"active":false})

func play_shot(event: Dictionary) -> void:
	var id := int(event.get("shooter",0))
	if id == _combat.local_actor_id(): return # Existing local prediction owns it.
	var key := str(event.get("event_id",""))
	if key.is_empty() and int(event.get("sequence",event.get("seq",0))) > 0:
		key = "%d:%d" % [id,int(event.get("sequence",event.get("seq",0)))]
	if not key.is_empty():
		if _seen.has(key): return
		if _seen.size() > 256: _seen.clear()
		_seen[key] = true
	var at := _point(event.get("origin",null))
	if not at.is_finite(): return
	var weapon := str(event.get("weapon_id","rifle"))
	var gain := -10.0 + (3.5 if weapon in ["shotgun", "tactical_shotgun"] else (1.5 if weapon in ["sniper", "dmr"] else (-1.0 if weapon == "compact_smg" else 0.0)))
	_play("shot",id,at,_weapon_sound(weapon,"shot"),gain,140.0)

func play_stage_event(event: Dictionary) -> void:
	if str(event.get("kind","")) != "reload_started": return
	var id := int(event.get("player",event.get("owner",0)))
	if id == _combat.local_actor_id(): return
	var event_id := str(event.get("event_id",event.get("sequence",event.get("seq",""))))
	var identity := "reload:%d:%s" % [id,event_id]
	var now := Time.get_ticks_msec()
	if not event_id.is_empty() and _seen.has(identity): return
	if event_id.is_empty() and now - int(_seen.get(identity,-10000)) < 150: return
	if _seen.size() > 256: _seen.clear()
	_seen[identity] = now
	var actor := _resolve_actor(id)
	var at := _point(event.get("position",null))
	if not at.is_finite() and is_instance_valid(actor): at = actor.global_position + Vector3.UP
	if not at.is_finite(): return
	var weapon := str(event.get("weapon_id",actor.get("weapon_id") if is_instance_valid(actor) else ""))
	if not WeaponCatalog.is_valid(weapon): return
	_play("reload",id,at,_weapon_sound(weapon,"reload"),-16.0,24.0)

func _resolve_actor(id: int) -> Node3D:
	var flight: Node = _world.get("flight")
	if is_instance_valid(flight) and flight.has_method("get_actor"): return flight.get_actor(id)
	return _combat._remotes.get(id)

func _weapon_sound(weapon: String, kind: String) -> AudioStream:
	var key := weapon + "_" + kind
	if not _streams.has(key):
		_streams[key] = Catalog.weapon_stream(weapon,kind)
	return _streams[key]

func _play(kind: String, id: int, at: Vector3, stream: AudioStream, gain: float, reach: float) -> void:
	if stream == null or _voices.is_empty() or not at.is_finite(): return
	var listener := EventAudio.listener_position(self)
	if not listener.is_finite() or listener.distance_to(at) > reach: return
	var voice := _voices[_cursor]
	_cursor = (_cursor + 1) % VOICES
	voice.stop()
	voice.global_position = at
	voice.stream = stream
	voice.volume_db = gain
	voice.max_distance = reach
	voice.pitch_scale = randf_range(.97,1.03) if kind in ["shot","step","slide"] else 1.0
	voice.play()
	played[kind] = int(played.get(kind,0)) + 1
	sound_played.emit(kind,id,at)

func _process(delta: float) -> void:
	_remote_clock += delta
	if _remote_clock >= .12:
		_remote_clock = 0.0
		_update_remote_foley()
	_ambient_clock -= delta
	if _ambient_clock <= 0.0:
		_ambient_clock = randf_range(11.0,18.0)
		_play_ambient()
	if not is_instance_valid(_observer): return
	var at := _observer.global_position
	var flight := str(_observer.get("_flight_state")) if "_flight_state" in _observer else "ground"
	var motion := int(_observer.get("_motion"))
	var grounded := flight == "ground" and motion != 3
	var id := int(_observer.get("peer_id"))
	_observer_slide_clock = maxf(0.0,_observer_slide_clock-delta)
	var crouched := motion in [5,6]
	if crouched != _observer_crouched:
		_play("crouch",id,at,Foley.CLOTH,-26.0,12.0)
		_observer_crouched = crouched
	if _last_at.is_finite():
		var distance := Vector2(at.x-_last_at.x,at.z-_last_at.z).length()
		if distance >= 2.0: _step_distance = 0.0
		if grounded and _last_grounded and distance < 2.0:
			_step_distance += distance
			var stride := Foley.stride_for_motion(motion)
			if motion == 7 and distance > .01 and _observer_slide_clock <= 0.0:
				var material := String(_surface_at(at))
				if material == "rock": material = "stone"
				_play("slide",id,at,Catalog.load_stream(Catalog.ROOT+"slide_"+material+".wav"),-24.0,22.0)
				_observer_slide_clock = .31
			elif motion in [1,2,4,5] and _step_distance >= stride:
				_step_distance = fmod(_step_distance,stride)
				var choices := _steps_for(_surface_at(at))
				_play("step",id,at,choices[_step_variant % choices.size()],-26.0 if crouched else (-17.0 if motion in [2,4] else -18.0),22.0)
				_step_variant += 1
			elif motion in [0,6]:
				_step_distance = 0.0
		elif grounded and not _last_grounded:
			var landing_choices := _steps_for(_surface_at(at))
			_play("land",id,at,landing_choices[_step_variant%landing_choices.size()],-19.0,22.0)
		elif not grounded and _last_grounded and flight == "ground":
			_play("jump",id,at,Foley.JUMP,-21.0,22.0)
		if flight == "glide" and _last_flight != "glide": _play("glider",id,at,DEPLOY,-22.0,35.0)
		elif flight == "fall" and _last_flight == "glide": _play("glider_retract",id,at,Catalog.stream(&"flight_retract"),-22.0,35.0)
		if flight in ["fall","glide"]:
			if _wind_state != flight:
				_wind.stop()
				_wind.stream = _loop(GLIDE_WIND if flight == "glide" else WIND)
				_wind_state = flight
			if not _wind.playing: _wind.play()
		else: _wind.stop()
	_last_at = at
	_last_flight = flight
	_last_grounded = grounded
	_ui_clock += delta
	if _ui_clock >= 0.1:
		_ui_clock = 0.0
		_publish_online_spectator()

static func _loop(source: AudioStreamWAV) -> AudioStreamWAV:
	var loop := source.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = roundi(loop.get_length()*loop.mix_rate)
	return loop

func _surface_at(at: Vector3) -> StringName:
	var terrain: Node = _world.get("terrain")
	if Foley.water_contact_at(terrain, at): return &"water"
	var query := PhysicsRayQueryParameters3D.create(at+Vector3.UP*.22,at-Vector3.UP*.4,1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var material := Foley.floor_material(hit.collider, int(hit.shape))
		if material in [&"wood",&"metal",&"dirt",&"sand",&"stone",&"rock"]: return material
	if is_instance_valid(terrain):
		if terrain.is_rocky_surface(at.x,at.z): return &"stone"
		if terrain.is_sandy_surface(at.x,at.z): return &"sand"
	return &"grass"

func _steps_for(surface: StringName) -> Array[AudioStream]:
	if surface == &"wood": return Foley.WOOD_STEPS
	if surface == &"water": return Foley.WATER_STEPS
	if surface in [&"rock",&"stone"]: return Foley.ROCK_STEPS
	if surface == &"dirt": return Foley.DIRT_STEPS
	if surface == &"sand": return Foley.SAND_STEPS
	if surface == &"metal": return Foley.METAL_STEPS
	return Foley.GRASS_STEPS

func _update_remote_foley() -> void:
	if not is_instance_valid(_world) or not is_instance_valid(_combat): return
	var listener := EventAudio.listener_position(self)
	if not listener.is_finite(): return
	var actors: Dictionary = _combat._remotes.duplicate()
	var flight: Node = _world.get("flight")
	if is_instance_valid(flight) and is_instance_valid(flight.battle_actors): actors.merge(flight.battle_actors.actors)
	var nearby: Array = []
	for actor_id in actors:
		var actor: Node3D = actors[actor_id]
		if not is_instance_valid(actor) or actor == _observer or actor == _world.get("player") or int(actor_id) == _combat.local_actor_id() or not actor.alive: continue
		var distance := listener.distance_squared_to(actor.global_position)
		if distance <= 22.0*22.0: nearby.append([distance,actor_id,actor])
	nearby.sort_custom(func(a: Array,b: Array) -> bool: return a[0]<b[0])
	var next: Dictionary = {}
	# Only eight nearest live remotes can generate foley in a sample window.
	for index in mini(8,nearby.size()):
		var id: int = int(nearby[index][1])
		var actor: Node3D = nearby[index][2]
		var at := actor.global_position
		var mode := int(actor._motion)
		var ground := str(actor._flight_state) == "ground" and mode != 3
		var state: Dictionary = _remote_motion.get(id,{"at":at,"distance":0.0,"ground":ground,"slide":0})
		var distance := Vector2(at.x-state.at.x,at.z-state.at.z).length()
		if distance > 3.0: state.distance = 0.0
		elif ground and bool(state.ground):
			state.distance = float(state.distance)+distance
			var stride := Foley.stride_for_motion(mode)
			if mode == 7 and distance > .05 and Time.get_ticks_msec()-int(state.slide) >= 310:
				var surface := _surface_at(at)
				var material := "stone" if surface == &"rock" else String(surface)
				_play("slide",id,at,Catalog.load_stream(Catalog.ROOT+"slide_"+material+".wav"),-24.0,22.0)
				state.slide = Time.get_ticks_msec()
			elif mode in [1,2,4,5] and float(state.distance) >= stride:
				state.distance = fmod(float(state.distance),stride)
				var choices := _steps_for(_surface_at(at))
				_play("step",id,at,choices[_step_variant % choices.size()],-26.0 if mode == 5 else -18.0,22.0)
				_step_variant += 1
			elif mode in [0,6]:
				state.distance = 0.0
		elif ground and not bool(state.ground): _play("land",id,at,_steps_for(_surface_at(at))[0],-20.0,22.0)
		elif not ground and bool(state.ground) and str(actor._flight_state) == "ground": _play("jump",id,at,Foley.JUMP,-22.0,22.0)
		state.at = at
		state.ground = ground
		next[id] = state
	_remote_motion = next

func _play_ambient() -> void:
	var follow: Node3D = _observer if is_instance_valid(_observer) else _world.get("player")
	if not is_instance_valid(follow): return
	var at := follow.global_position
	var settlements: Node = _world.get("settlements")
	if is_instance_valid(settlements) and settlements.find_interior(at) >= 0: return
	if "flight_state" in follow and str(follow.get("flight_state")) != "ground": return
	if "_flight_state" in follow and str(follow.get("_flight_state")) != "ground": return
	var theta := randf()*TAU
	var point := at+Vector3(cos(theta)*12.0,3.0,sin(theta)*12.0)
	EventAudio.play_at(self,&"ambient_birds" if randf()>.35 else &"ambient_insects",point)

func _publish_online_spectator() -> void:
	var session := get_node("/root/Session")
	if session.game_mode == "battle_royale" or not is_instance_valid(_world.get("match_ui")): return
	var id := int(_observer.get("peer_id"))
	var state: Dictionary = session.last_states.get(id,{})
	var alive := 0
	for participant in session.last_states.values():
		if bool(participant.get("alive",false)): alive += 1
	_world.match_ui.set_spectator_state({"active":true,"phase":"spectating","peer_id":id,"nick":str(session.player_profiles.get(id,{}).get("nick","")),"health":int(state.get("health",_observer.get("health"))),"shield":int(state.get("shield",0)),"weapon_id":str(state.get("weapon_id",_observer.get("weapon_id"))),"alive":alive,"can_replay":false})

static func _point(raw: Variant) -> Vector3:
	if raw is Vector3: return raw
	if raw is Array and raw.size() >= 3: return Vector3(float(raw[0]),float(raw[1]),float(raw[2]))
	return Vector3.INF

func _exit_tree() -> void:
	if is_instance_valid(_wind): _wind.stop()
	for voice in _voices:
		if is_instance_valid(voice): voice.stop()
