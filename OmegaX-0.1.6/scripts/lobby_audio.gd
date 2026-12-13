extends Node
## Lobby API over the single scene-independent Music voice.
const EventAudio = preload("res://scripts/event_audio_014.gd")
const Profile = preload("res://scripts/profile_009.gd")
const Music = preload("res://scripts/music_director_015.gd")
const MUSIC_LEVEL_DB := -3.0
var _music: AudioStreamPlayer
var _director: Node

func _ready() -> void:
	_director = Music.get_service(self)
	_music = _director._music
	play_music(Profile.get_selected("music"), false, false)

func play_music(id: String, preview: bool = false, smooth: bool = true) -> void:
	if is_instance_valid(_director):
		_director.play_music(id, get_instance_id(), preview, 0.3, smooth)

func preview_music(id: String) -> void:
	play_music(id, true)

func play_selected_music() -> void:
	play_music(Profile.get_selected("music"))

func get_music_id() -> String:
	return str(_director._music_id) if is_instance_valid(_director) else ""

func is_previewing() -> bool:
	return bool(_director._previewing) if is_instance_valid(_director) else false

func play(kind: String = "select") -> void:
	var event: StringName = {"hover": &"ui_hover", "confirm": &"ui_confirm", "back": &"ui_back", "select": &"ui_select"}.get(kind, &"ui_select")
	EventAudio.play_ui(self, event)

func stop_all() -> void:
	if is_instance_valid(_director): _director.release(get_instance_id(), 0.0)

func _exit_tree() -> void:
	stop_all()
