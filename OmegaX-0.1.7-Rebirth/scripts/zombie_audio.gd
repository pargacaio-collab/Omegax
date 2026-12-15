class_name ZombieAudio
extends Node3D
## Pool compartilhado: a voz continua mesmo quando o avatar morto é reutilizado.
## Eventos e snapshots conciliam HP, evitando repetir dor/morte a cada pacote.

signal sound_played(kind: StringName, zombie_id: int)

const IDLE: Array[AudioStream] = [preload("res://audio/zombies/idle_1.wav"), preload("res://audio/zombies/idle_2.wav")]
const HURT: Array[AudioStream] = [preload("res://audio/zombies/hurt_1.wav"), preload("res://audio/zombies/hurt_2.wav")]
const DEATH: Array[AudioStream] = [preload("res://audio/zombies/death_1.wav"), preload("res://audio/zombies/death_2.wav")]
const VOICE_COUNT := 6
const MAX_AMBIENT_VOICES := 2
const UPDATE_INTERVAL := 0.25
const AMBIENT_DISTANCE := 28.0
const REACTION_DISTANCE := 48.0
const EventAudio = preload("res://scripts/event_audio_014.gd")
const IndoorAcoustics = preload("res://scripts/indoor_acoustics_022.gd")

@export var enabled := true:
	set(value):
		enabled = value
		if is_node_ready():
			if not value:
				_stop_voices()
			_update_processing()

var _voices: Array[AudioStreamPlayer3D] = []
var _voice_kinds: Array[StringName] = []
var _voice_times: Array[float] = []
var _records: Dictionary = {}
var _death_ids: Dictionary = {}
var _counts: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _accumulator := 0.0
var _variant := 0
var _next_ambient_at := 0.0
var _event_health: Dictionary = {}
# 0.2.2: dentro de casas/prédios os zumbis de fora não são ouvidos (só na porta).
var _indoor := IndoorAcoustics.new()
var _voice_points: Array[Vector3] = []
var _voice_base_db: Array[float] = []


static func _one_shot(source: AudioStream) -> AudioStream:
	# Voice assets are always one-shots, even if a local import override enables
	# looping. Do not mutate a shared imported stream used by another player.
	var stream := source.duplicate() as AudioStream
	if stream is AudioStreamWAV: stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	elif stream is AudioStreamOggVorbis or stream is AudioStreamMP3: stream.loop = false
	return stream


func _ready() -> void:
	_rng.randomize()
	for index in VOICE_COUNT:
		var voice := AudioStreamPlayer3D.new()
		voice.name = "ZombieVoice%d" % index
		voice.bus = &"SFX"
		voice.unit_size = 9.0
		voice.max_distance = REACTION_DISTANCE
		voice.max_db = -3.0
		voice.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(voice)
		_voices.append(voice)
		_voice_kinds.append(&"")
		_voice_times.append(0.0)
		_voice_points.append(Vector3.INF)
		_voice_base_db.append(0.0)
	set_process(false)


func apply_snapshot(enemies: Array) -> void:
	var present: Dictionary = {}
	for enemy in enemies:
		if not enemy is Dictionary:
			continue
		var id := int(enemy.get("id", 0))
		var point := _point(enemy.get("position", []))
		if id <= 0 or not point.is_finite() or present.has(id):
			continue
		present[id] = true
		var hp := maxi(0, int(enemy.get("hp", enemy.get("health", 0))))
		var alive := hp > 0 and bool(enemy.get("alive", true))
		if _records.has(id):
			var previous: Dictionary = _records[id]
			if not bool(previous.get("hp_known", true)):
				previous.hp = hp
				previous.hp_known = true
			# Eventos confiáveis e snapshots não confiáveis usam canais distintos.
			# Zumbis não curam: um snapshot anterior ao evento não desfaz seu HP.
			hp = mini(hp, int(previous.hp))
			alive = alive and bool(previous.alive) and hp > 0
			if bool(previous.alive) and not alive:
				_death(id, point + Vector3.UP * 1.2)
			elif alive and bool(previous.alive) and hp < int(previous.hp):
				_hurt(id, point + Vector3.UP * 1.2, previous)
			previous.hp = hp
			previous.alive = alive
			previous.position = point
		else:
			# Entrar numa sala não reproduz retroativamente a morte de cadáveres.
			_records[id] = {"hp": hp, "alive": alive, "position": point,
					"next_idle": _clock + _rng.randf_range(1.0, 4.0), "last_hurt": -INF}
	for id in _records.keys():
		if not present.has(id):
			_records.erase(id)
	_update_processing()


func play_event(event: Dictionary) -> void:
	if int(event.get("damage", 0)) <= 0:
		return
	var id := int(event.get("id", event.get("zombie_id", 0)))
	var point := _point(event.get("position", event.get("at", [])))
	if id <= 0 or not point.is_finite():
		return
	var killed := bool(event.get("killed", false))
	if killed:
		_death(id, point)
		if _records.has(id):
			_records[id].hp = 0
			_records[id].alive = false
		_update_processing()
		return
	if _death_ids.has(id):
		return
	if event.get("hp") is int or event.get("hp") is float:
		var confirmed_hp := maxi(0, int(event.hp))
		if _event_health.has(id) and confirmed_hp >= int(_event_health[id]): return
		_event_health[id] = confirmed_hp
		if _event_health.size() > 128: _event_health.erase(_event_health.keys()[0])
	if _records.has(id):
		var record: Dictionary = _records[id]
		var hp := maxi(0, int(event.get("hp", int(record.hp) - int(event.damage))))
		# Um snapshot pode chegar antes do evento confiável que descreve o mesmo HP.
		if hp >= int(record.hp) or not bool(record.alive):
			return
		_hurt(id, point, record)
		record.hp = hp
	else:
		# A reliable hit can arrive before the first unreliable position packet.
		# Record its HP now so repeated packets cannot retrigger an orphan voice.
		var known := event.get("hp") is int or event.get("hp") is float
		var record := {"hp":maxi(0,int(event.hp)) if known else 2147483647,
			"hp_known":known,"alive":true,"position":point,"last_hurt":-INF,
			"next_idle":_clock + _rng.randf_range(4.5,8.0)}
		_records[id] = record
		_hurt(id, point, record)
		_update_processing()


func _hurt(id: int, point: Vector3, record: Dictionary) -> void:
	# Uma rajada automática não acumula gritos sobrepostos do mesmo zumbi.
	if _clock - float(record.last_hurt) < 0.20:
		return
	record.last_hurt = _clock
	_next_ambient_at = maxf(_next_ambient_at, _clock + 3.0)
	_play(&"hurt", id, point)


func _update_processing() -> void:
	var has_living := false
	for record in _records.values():
		if bool(record.alive):
			has_living = true
			break
	set_process(enabled and has_living)


func _death(id: int, point: Vector3) -> void:
	if _death_ids.has(id):
		return
	_death_ids[id] = true
	# Histórico limitado, além dos dezoito registros da onda atual.
	if _death_ids.size() > 64:
		_death_ids.erase(_death_ids.keys()[0])
	_play(&"death", id, point)


func _process(delta: float) -> void:
	if not enabled or not is_finite(delta) or delta <= 0.0:
		return
	_clock += minf(delta, 0.5)
	_accumulator += minf(delta, 0.5)
	if _accumulator < UPDATE_INTERVAL:
		return
	_accumulator = fmod(_accumulator, UPDATE_INTERVAL)
	var listener := EventAudio.listener_position(self)
	if not listener.is_finite(): return
	_update_occlusion(listener)
	if _clock < _next_ambient_at: return
	var selected := 0
	var nearest := AMBIENT_DISTANCE * AMBIENT_DISTANCE
	for id in _records:
		var record: Dictionary = _records[id]
		if not bool(record.alive) or _clock < float(record.next_idle):
			continue
		var distance := listener.distance_squared_to(record.position + Vector3.UP * 1.2)
		if distance <= nearest:
			nearest = distance
			selected = int(id)
	if selected > 0:
		var record: Dictionary = _records[selected]
		record.next_idle = _clock + _rng.randf_range(12.0, 18.0)
		var count := get_sound_count(&"idle")
		_play(&"idle", selected, record.position + Vector3.UP * 1.2)
		if get_sound_count(&"idle") > count:
			# One shared quiet interval, not eighteen independent repeating timers.
			_next_ambient_at = _clock + _rng.randf_range(8.0, 12.0)


func _play(kind: StringName, id: int, point: Vector3) -> void:
	if not enabled or not is_inside_tree() or _voices.is_empty():
		return
	var listener := EventAudio.listener_position(self)
	var distance := AMBIENT_DISTANCE if kind == &"idle" else REACTION_DISTANCE
	if not listener.is_finite() or listener.distance_squared_to(point) > distance * distance:
		return
	var occlusion := indoor_gain_db(listener, point)
	if occlusion == IndoorAcoustics.MUTED:
		return
	var ambient_count := 0
	var free := -1
	var oldest := -1
	for index in _voices.size():
		if not _voices[index].playing:
			if free < 0:
				free = index
		elif _voice_kinds[index] == &"idle":
			ambient_count += 1
			if oldest < 0 or _voice_times[index] < _voice_times[oldest]:
				oldest = index
	if kind == &"idle" and (ambient_count >= MAX_AMBIENT_VOICES or free < 0):
		return
	# Reações têm prioridade sobre ambiente; nunca substituem outra morte.
	if free < 0 and kind != &"idle":
		free = oldest
	if free < 0 and kind == &"death":
		for index in _voices.size():
			if _voice_kinds[index] == &"hurt" and (free < 0 or _voice_times[index] < _voice_times[free]):
				free = index
	if free < 0:
		return
	var voice: AudioStreamPlayer3D = _voices[free]
	voice.stop()
	var streams: Array[AudioStream] = IDLE if kind == &"idle" else (HURT if kind == &"hurt" else DEATH)
	voice.stream = _one_shot(streams[_variant % streams.size()])
	_variant += 1
	voice.pitch_scale = _rng.randf_range(0.90, 1.08)
	var base_db := -6.5 if kind == &"idle" else (-2.5 if kind == &"hurt" else -1.5)
	voice.volume_db = base_db + occlusion
	_voice_points[free] = point
	_voice_base_db[free] = base_db
	voice.max_distance = distance
	voice.global_position = point
	voice.play()
	_voice_kinds[free] = kind
	_voice_times[free] = _clock
	_counts[kind] = int(_counts.get(kind, 0)) + 1
	sound_played.emit(kind, id)


## Ganho de interior para uma fonte (0 dB ao ar livre; MUTED = parede no meio).
func indoor_gain_db(listener: Vector3, point: Vector3) -> float:
	var world := _world_node()
	if not is_instance_valid(world): return 0.0
	if not _indoor.is_ready_for(world): _indoor.refresh(world)
	return _indoor.gain_db(listener, point)


func _world_node() -> Node:
	var node: Node = get_parent()
	while is_instance_valid(node):
		if "settlements" in node: return node
		node = node.get_parent()
	return null


func _update_occlusion(listener: Vector3) -> void:
	# Entrou numa casa com um gemido tocando lá fora: ele para; perto da porta abafa.
	for index in _voices.size():
		var voice: AudioStreamPlayer3D = _voices[index]
		if not voice.playing or not _voice_points[index].is_finite(): continue
		var gain := indoor_gain_db(listener, _voice_points[index])
		if gain == IndoorAcoustics.MUTED: voice.stop()
		else: voice.volume_db = _voice_base_db[index] + gain


func clear() -> void:
	_stop_voices()
	_records.clear()
	_death_ids.clear()
	_event_health.clear()
	_next_ambient_at = 0.0
	_clock = 0.0
	_accumulator = 0.0
	set_process(false)


func _stop_voices() -> void:
	for voice in _voices:
		voice.stop()


func get_sound_count(kind: StringName) -> int:
	return int(_counts.get(kind, 0))


func get_voice_count() -> int:
	return _voices.size()


static func _point(value: Variant) -> Vector3:
	if value is Vector3:
		return value
	if value is Array and value.size() == 3:
		for element in value:
			if not element is float and not element is int:
				return Vector3.INF
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return Vector3.INF
