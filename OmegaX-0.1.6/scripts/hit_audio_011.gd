class_name HitAudio011
extends AudioStreamPlayer
## Só a confirmação autoritativa toca estes sinais; colisão prevista não conta.
const BANK := {
	"normal": preload("res://audio/combat_011/normal.wav"),
	"shield": preload("res://audio/combat_011/shield.wav"),
	"elimination": preload("res://audio/combat_011/elimination.wav")
}
var _last_hit := -100.0


func _ready() -> void:
	bus = &"SFX"
	max_polyphony = 1
	volume_db = -22.0


func confirm(kind: String) -> void:
	var now := Time.get_ticks_msec() * 0.001
	if now - _last_hit < 0.06 and kind != "elimination":
		return
	_last_hit = now
	stop()
	stream = BANK.get(kind, BANK.normal)
	volume_db = -20.0 if kind == "elimination" else -22.0
	play()
