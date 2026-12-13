class_name HouseAmbience
extends Node3D
## Duas vozes espaciais locais; sem nós por casa ou som reproduzido a cada passo.

const CREAKS: Array[AudioStream] = [preload("res://audio/houses/creak_1.wav"), preload("res://audio/houses/creak_2.wav")]
const VOICE_COUNT := 2
var _voices: Array[AudioStreamPlayer3D] = []
var _player: Node3D
var _settlements: Node3D
var _last_interior := -1
var _timer := 0.0
var _next_sound := 0.0
var _clock := 0.0
var _cursor := 0
var _play_count := 0
var _variant := 0


func _ready() -> void:
	for index in VOICE_COUNT:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = &"Ambient"
		voice.name = "HouseCreakVoice" + str(index)
		voice.max_distance = 18.0
		voice.unit_size = 3.0
		voice.volume_db = -18.0
		voice.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(voice)
		_voices.append(voice)
	set_process(false)


func configure(player: Node3D, settlements: Node3D) -> void:
	if _player != player:
		stop()
		_last_interior = -1
		_next_sound = INF
	_player = player
	_settlements = settlements
	set_process(is_instance_valid(player) and is_instance_valid(settlements))


func _process(delta: float) -> void:
	if not is_instance_valid(_player) or not is_instance_valid(_settlements):
		set_process(false)
		return
	_clock += maxf(delta, 0.0)
	_timer += maxf(delta, 0.0)
	if _timer < 0.25:
		return
	_timer = fmod(_timer, 0.25)
	var interior: int = _settlements.find_interior(_player.global_position)
	if interior != _last_interior:
		_last_interior = interior
		# A porta já está aberta. Cruzar seu vão não move nenhuma dobradiça.
		# O ambiente continua existindo, mas só após permanência no interior.
		if interior >= 0:
			_next_sound = _clock + 13.0 + float(interior % 4) * 2.0
		else:
			_next_sound = INF
			stop()
	elif interior >= 0 and _clock >= _next_sound:
		_play_at(_player.global_position + Vector3(-1.0, 1.4, 1.5))
		_next_sound = _clock + 15.0 + float(interior % 3) * 3.0


func _play_at(point: Vector3) -> void:
	if _voices.is_empty():
		return
	var voice: AudioStreamPlayer3D = _voices[_cursor]
	_cursor = (_cursor + 1) % VOICE_COUNT
	voice.stop()
	voice.stream = CREAKS[_variant % CREAKS.size()]
	_variant += 1
	voice.pitch_scale = 0.94 + float(_variant % 4) * 0.035
	voice.global_position = point
	voice.play()
	_play_count += 1


func stop() -> void:
	for voice in _voices:
		voice.stop()
		voice.stream = null


func _exit_tree() -> void:
	stop()
