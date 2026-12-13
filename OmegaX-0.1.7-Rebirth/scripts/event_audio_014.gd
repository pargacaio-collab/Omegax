class_name OmegaEventAudio
extends Node3D
## Shared bounded event voices; all SFX were replaced by the offline 0.1.5 bank.
## This owns no game state. Call only from a real UI/action/authority event.
signal sound_played(event: StringName, point: Vector3)
const Catalog = preload("res://scripts/audio_catalog_014.gd")
const Settings = preload("res://scripts/user_settings.gd")
const SPATIAL_VOICES := 12
const INTERFACE_VOICES := 6
const CONFIRMATION_VOICES := 3
const ELIMINATION = preload("res://audio/sfx/ui/sfx_elimination_confirm_01.wav")
const ELIMINATION_HEADSHOT = preload("res://audio/sfx/ui/sfx_elimination_headshot_01.wav")
const NODE_NAME := "EventAudio014"
var _spatial: Array[AudioStreamPlayer3D] = []
var _interface: Array[AudioStreamPlayer] = []
var _confirmations: Array[AudioStreamPlayer] = []
var _confirmation_cursor := 0
var _spatial_cursor := 0
var _interface_cursor := 0
var _last: Dictionary = {}
var _seen: Dictionary = {}
var _confirmed_seen: Dictionary = {}
var _scene_id := 0
var played: Dictionary = {}

static func get_service(context: Node) -> Node:
	if not is_instance_valid(context) or not context.is_inside_tree(): return null
	var root := context.get_tree().root
	var service := root.get_node_or_null(NodePath(NODE_NAME))
	if service == null:
		service = OmegaEventAudio.new()
		service.name = NODE_NAME
		root.add_child(service)
	return service

static func play_ui(context: Node, event: StringName, key: String = "") -> bool:
	var service := get_service(context)
	return service._emit_event(event, Vector3.INF, key, false) if service != null else false

static func play_at(context: Node, event: StringName, point: Vector3, key: String = "") -> bool:
	if not point.is_finite(): return false
	var service := get_service(context)
	return service._emit_event(event, point, key, true) if service != null else false

static func play_elimination(context: Node, headshot: bool, sequence: int, key: String) -> AudioStreamPlayer:
	var service := get_service(context)
	return service._emit_elimination(headshot, sequence, key) if service != null else null

static func listener_position(context: Node) -> Vector3:
	if not is_instance_valid(context) or not context.is_inside_tree(): return Vector3.INF
	var camera := context.get_viewport().get_camera_3d()
	if not is_instance_valid(camera): return Vector3.INF
	var ancestor: Node = camera
	while ancestor != null:
		if "_listener" in ancestor:
			var listener: AudioListener3D = ancestor.get("_listener")
			if is_instance_valid(listener) and listener.is_current(): return listener.global_position
		ancestor = ancestor.get_parent()
	return camera.global_position

static func weapon_event(context: Node, weapon: String, kind: String) -> bool:
	var service := get_service(context)
	if service == null: return false
	return service._emit_stream(StringName("weapon_"+kind), Catalog.weapon_stream(weapon,kind), Vector3.INF, false, -18.0, 24.0, &"SFX")

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Settings.apply_audio()
	# UI inherits the existing user's SFX slider. Never adjust Music or Master.
	var ui := AudioServer.get_bus_index(&"UI")
	if ui < 0:
		AudioServer.add_bus()
		ui = AudioServer.bus_count - 1
		AudioServer.set_bus_name(ui,&"UI")
		AudioServer.set_bus_send(ui,&"SFX")
	for index in SPATIAL_VOICES:
		var voice := AudioStreamPlayer3D.new()
		voice.name = "EventSpatial%d" % index
		voice.bus = &"SFX"
		voice.unit_size = 4.0
		voice.max_distance = 42.0
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		voice.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(voice)
		_spatial.append(voice)
	for index in INTERFACE_VOICES:
		var voice := AudioStreamPlayer.new()
		voice.name = "EventInterface%d" % index
		voice.bus = &"UI"
		add_child(voice)
		_interface.append(voice)
	# Confirmed eliminations never contend with UI clicks, nearby impacts or
	# the eliminated actor's lifetime. Three short voices cover rapid streaks.
	for index in CONFIRMATION_VOICES:
		var voice := AudioStreamPlayer.new()
		voice.name = "EliminationConfirmation%d" % index
		voice.bus = &"SFX"
		voice.max_polyphony = 1
		add_child(voice)
		_confirmations.append(voice)
	_scene_id = _current_scene_id()

func _current_scene_id() -> int:
	var scene := get_tree().current_scene
	return scene.get_instance_id() if is_instance_valid(scene) else 0

func _process(_delta: float) -> void:
	var scene_id := _current_scene_id()
	if scene_id != _scene_id:
		clear(true)
		_scene_id = scene_id

func _emit_elimination(headshot: bool, sequence: int, key: String) -> AudioStreamPlayer:
	if not is_inside_tree() or not _bus_audible(&"SFX") or _confirmations.is_empty(): return null
	var scene_id := _current_scene_id()
	if scene_id != _scene_id:
		clear(true)
		_scene_id = scene_id
	var identity := "confirmed_elimination:" + key
	if not key.is_empty() and _confirmed_seen.has(identity): return null
	var voice := _confirmations[_confirmation_cursor]
	_confirmation_cursor = (_confirmation_cursor + 1) % CONFIRMATION_VOICES
	voice.stop()
	voice.stream = ELIMINATION_HEADSHOT if headshot else ELIMINATION
	voice.volume_db = -5.5 if headshot else -6.0
	voice.pitch_scale = 1.0 + minf(maxi(1,sequence)-1,3) * 0.018
	voice.play()
	if not key.is_empty():
		if _confirmed_seen.size() >= 256: _confirmed_seen.erase(_confirmed_seen.keys()[0])
		_confirmed_seen[identity] = true
	played[&"elimination"] = int(played.get(&"elimination",0))+1
	sound_played.emit(&"elimination",Vector3.INF)
	return voice

func _emit_event(event: StringName, point: Vector3, key: String, spatial: bool) -> bool:
	var stream := Catalog.stream(event)
	if stream == null: return false
	var now := Time.get_ticks_msec()
	var identity := String(event)+":"+key
	if not key.is_empty() and _seen.has(identity): return false
	# Independent nearby impact locations may overlap; duplicate keys never do.
	var rate_key := String(event)+("@%d:%d" % [roundi(point.x*2),roundi(point.z*2)] if spatial else "")
	if now - int(_last.get(rate_key,-100000)) < Catalog.cooldown_ms(event): return false
	if not _emit_stream(event,stream,point,spatial,Catalog.gain(event),Catalog.reach(event),Catalog.bus(event)): return false
	_last[rate_key] = now
	if _last.size() > 512: _last.clear()
	if not key.is_empty():
		if _seen.size() >= 256: _seen.erase(_seen.keys()[0])
		_seen[identity] = true
	return true

func _emit_stream(event: StringName, stream: AudioStream, point: Vector3, spatial: bool, gain: float, reach: float, bus: StringName) -> bool:
	if not is_inside_tree() or stream == null or not _bus_audible(bus): return false
	if get_tree().paused and bus != &"UI": return false
	if spatial:
		if _spatial.is_empty(): return false
		var listener := listener_position(self)
		if not listener.is_finite(): return false
		if listener.distance_squared_to(point) > reach*reach: return false
		var voice := _spatial[_spatial_cursor]
		_spatial_cursor = (_spatial_cursor+1) % SPATIAL_VOICES
		voice.stop()
		voice.stream = stream
		voice.bus = bus
		voice.global_position = point
		voice.max_distance = reach
		voice.volume_db = gain
		voice.pitch_scale = randf_range(.96,1.04) if String(event).begins_with("impact_") else 1.0
		voice.play()
	else:
		if _interface.is_empty(): return false
		var voice := _interface[_interface_cursor]
		_interface_cursor = (_interface_cursor+1) % INTERFACE_VOICES
		voice.stop()
		voice.stream = stream
		voice.bus = bus
		voice.volume_db = gain
		voice.pitch_scale = 1.0
		voice.play()
	played[event] = int(played.get(event,0))+1
	sound_played.emit(event,point)
	return true

static func _bus_audible(bus: StringName) -> bool:
	var index := AudioServer.get_bus_index(bus)
	for depth in 8:
		if index < 0: return false
		if AudioServer.is_bus_mute(index) or AudioServer.get_bus_volume_db(index) <= -75.0: return false
		if index == 0: return true
		index = AudioServer.get_bus_index(AudioServer.get_bus_send(index))
	return false

func clear(keep_confirmations: bool = false) -> void:
	for voice in _spatial:
		if is_instance_valid(voice): voice.stop()
	for voice in _interface:
		if is_instance_valid(voice): voice.stop()
	if not keep_confirmations:
		for voice in _confirmations:
			if is_instance_valid(voice): voice.stop()
		_confirmed_seen.clear()
	_last.clear()
	_seen.clear()

func _exit_tree() -> void:
	clear()
