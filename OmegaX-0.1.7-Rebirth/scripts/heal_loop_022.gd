extends RefCounted
## 0.2.2: som contínuo enquanto o jogador usa escudo ou kit médico (síntese própria,
## tools/rebirth/audio022). O começo e o fim continuam com os sons de início e
## conclusão; este laço preenche o tempo de uso e some assim que o uso termina.

const SHIELD := preload("res://audio/omega_022/shield_use_loop.wav")
const MEDKIT := preload("res://audio/omega_022/medkit_use_loop.wav")
const NODE_NAME := "HealLoop022"
const ITEMS := ["mini_shield", "big_shield", "large_shield", "medkit"]
static var _loops: Dictionary = {}


static func stream_for(item: String) -> AudioStream:
	if not item in ITEMS: return null
	var key := "medkit" if item == "medkit" else "shield"
	if not _loops.has(key):
		var loop := (MEDKIT if key == "medkit" else SHIELD).duplicate() as AudioStreamWAV
		loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
		loop.loop_begin = 0
		loop.loop_end = roundi(loop.get_length() * loop.mix_rate)
		_loops[key] = loop
	return _loops[key]


## Jogador local: som sem posição (é ele quem ouve), preso ao item na mão.
static func attach_local(holder: Node, item: String) -> AudioStreamPlayer:
	var stream := stream_for(item)
	if stream == null or not is_instance_valid(holder): return null
	var voice := AudioStreamPlayer.new()
	voice.name = NODE_NAME
	voice.bus = &"SFX"
	voice.stream = stream
	voice.volume_db = -15.0
	holder.add_child(voice)
	if voice.is_inside_tree(): voice.play()
	return voice


## Outros jogadores e bots: som no espaço, ouvido só de perto.
static func attach_remote(holder: Node3D, item: String) -> AudioStreamPlayer3D:
	var stream := stream_for(item)
	if stream == null or not is_instance_valid(holder): return null
	var voice := AudioStreamPlayer3D.new()
	voice.name = NODE_NAME
	voice.bus = &"SFX"
	voice.stream = stream
	voice.unit_size = 5.0
	voice.max_distance = 28.0
	voice.volume_db = -12.0
	voice.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	holder.add_child(voice)
	if voice.is_inside_tree(): voice.play()
	return voice


static func stop(holder: Node) -> void:
	if not is_instance_valid(holder): return
	var voice := holder.get_node_or_null(NODE_NAME)
	if voice != null and voice.has_method("stop"): voice.stop()
