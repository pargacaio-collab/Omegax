extends Node
## One Music voice survives scene changes, so a result can fade or hand off to the lobby.
const Settings = preload("res://scripts/user_settings.gd")
const Catalog = preload("res://scripts/cosmetic_catalog.gd")
const NODE_NAME := "OmegaMusic015"
const MUSIC_LEVEL_DB := -3.0
var _music: AudioStreamPlayer
var _transition: Tween
var _music_id := ""
var _owner_id := 0
var _previewing := false

static func get_service(context: Node) -> Node:
	if not is_instance_valid(context) or not context.is_inside_tree(): return null
	var root := context.get_tree().root
	var service := root.get_node_or_null(NodePath(NODE_NAME))
	if service == null:
		service = load("res://scripts/music_director_015.gd").new()
		service.name = NODE_NAME
		root.add_child(service)
	return service

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Settings.apply_audio()
	_music = AudioStreamPlayer.new()
	_music.name = "Music"
	_music.bus = &"Music"
	_music.max_polyphony = 1
	add_child(_music)

func play_music(id: String, owner: int, preview: bool = false, fade_in: float = 0.3, smooth: bool = true) -> void:
	var entry := Catalog.get_music(id)
	var canonical := str(entry.id)
	_owner_id = owner
	_previewing = preview
	if canonical == _music_id and _music.playing:
		# Keep the Remix's playhead when the lobby has the same track equipped.
		if _transition != null and _transition.is_valid(): _transition.kill()
		if _music.volume_db < MUSIC_LEVEL_DB - 0.01:
			_transition = create_tween()
			_transition.tween_property(_music, "volume_db", MUSIC_LEVEL_DB, fade_in)
		return
	if _transition != null and _transition.is_valid(): _transition.kill()
	_music_id = canonical
	if _music.playing:
		# Switch serially on the same voice; never crossfade two music players.
		_transition = create_tween()
		_transition.tween_property(_music, "volume_db", -60.0, 0.2)
		_transition.tween_callback(func(): _start_track(str(entry.path), -60.0))
		_transition.tween_property(_music, "volume_db", MUSIC_LEVEL_DB, fade_in)
	else:
		_start_track(str(entry.path), -60.0 if smooth else MUSIC_LEVEL_DB)
		if smooth:
			_transition = create_tween()
			_transition.tween_property(_music, "volume_db", MUSIC_LEVEL_DB, fade_in).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _start_track(path: String, volume: float) -> void:
	_music.stop()
	_music.stream = load(path) as AudioStream
	if _music.stream is AudioStreamOggVorbis or _music.stream is AudioStreamMP3:
		_music.stream.loop = true
	_music.volume_db = volume
	if _music.stream != null: _music.play()

func release(owner: int, fade_out: float = 0.25) -> void:
	if _owner_id != owner: return
	_owner_id = 0
	_previewing = false
	if _transition != null and _transition.is_valid(): _transition.kill()
	if fade_out <= 0.0:
		_stop()
	else:
		_transition = create_tween()
		_transition.tween_property(_music, "volume_db", -60.0, fade_out)
		_transition.tween_callback(_stop)

func _stop() -> void:
	_music.stop()
	_music.stream = null
	_music_id = ""

func _exit_tree() -> void:
	if _transition != null and _transition.is_valid(): _transition.kill()
	if is_instance_valid(_music):
		_music.stop()
		_music.stream = null
