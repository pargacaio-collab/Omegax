class_name ZombiePresentation
extends Node3D
## Somente apresentação: o anfitrião/solo fornece posições e acertos autoritativos.

const Avatar = preload("res://scripts/zombie_avatar.gd")
const Blood = preload("res://scripts/blood_effects.gd")
const Audio = preload("res://scripts/zombie_audio.gd")
const Feedback = preload("res://scripts/combat_feedback_009.gd")
const MAX_ZOMBIES := 18

var _pool: Array[Node3D] = []
var _avatars: Dictionary = {}
var _blood: Node3D
var _audio: Node3D
var _terrain: Node3D
var _last_sequence := -1
var _feedback: Node3D


func _ready() -> void:
	for index in MAX_ZOMBIES:
		var avatar: Node3D = Avatar.new()
		avatar.name = "ZombiePool" + str(index)
		add_child(avatar)
		_pool.append(avatar)
	_blood = Blood.new()
	_blood.name = "ZombieBlood"
	add_child(_blood)
	_audio = Audio.new()
	_audio.name = "ZombieAudio"
	add_child(_audio)
	_feedback = Feedback.new()
	_feedback.name = "ZombieCombatFeedback"
	add_child(_feedback)
	if is_instance_valid(_terrain) and _terrain.has_method("get_height"):
		_blood.configure_height(_terrain.get_height)
	set_process(false)


func configure(terrain: Node3D) -> void:
	_terrain = terrain
	if is_node_ready() and is_instance_valid(terrain) and terrain.has_method("get_height"):
		_blood.configure_height(terrain.get_height)


func apply_snapshot(data: Dictionary) -> void:
	if not is_node_ready() or not data.get("enemies") is Array:
		return
	var enemies: Array = data.enemies
	if enemies.size() > MAX_ZOMBIES:
		return
	var sequence: int = int(data.get("sequence", -1))
	if sequence >= 0:
		if sequence <= _last_sequence:
			return
		_last_sequence = sequence
	_audio.apply_snapshot(enemies)
	var present: Dictionary = {}
	var spawned_any := false
	var spawn_sound_at := Vector3.INF
	var nearest_spawn := INF
	var camera := get_viewport().get_camera_3d()
	for item in enemies:
		if not item is Dictionary:
			continue
		var id: int = int(item.get("id", 0))
		if id <= 0 or present.has(id):
			continue
		var point: Vector3 = Avatar._vector(item.get("position", []))
		if not point.is_finite():
			continue
		present[id] = true
		if not _avatars.has(id):
			var avatar: Node3D = _acquire()
			if avatar == null:
				continue
			_avatars[id] = avatar
			if bool(item.get("alive", true)):
				_feedback.emit_lifecycle(point, "spawn")
				spawned_any = true
				var distance := camera.global_position.distance_squared_to(point) if camera != null else 0.0
				if distance < nearest_spawn:
					nearest_spawn = distance
					spawn_sound_at = point
		_avatars[id].set_snapshot(item)
	for id in _avatars.keys():
		if not present.has(id):
			_avatars[id].retire()
			_avatars.erase(id)
	if spawned_any:
		_feedback.play_cue("spawn", spawn_sound_at)


func _acquire() -> Node3D:
	for avatar in _pool:
		if not avatar.is_active():
			_forget_avatar(avatar)
			return avatar
	# Corpos em retirada podem ser reutilizados quando outra onda começa cedo.
	for avatar in _pool:
		if avatar.is_reusable():
			_forget_avatar(avatar)
			avatar.clear()
			return avatar
	return null


func _forget_avatar(avatar: Node3D) -> void:
	# Um corpo já expirado ainda pode estar no último snapshot recebido.
	# Remover o ID antigo antes de reutilizar evita que a limpeza o retire de novo.
	for id in _avatars.keys():
		if _avatars[id] == avatar:
			_avatars.erase(id)


func play_event(event: Dictionary) -> void:
	if not is_node_ready() or int(event.get("damage", 0)) <= 0:
		return
	var point: Vector3 = Avatar._vector(event.get("position", event.get("at", [])))
	if not point.is_finite():
		return
	var normal: Vector3 = Avatar._vector(event.get("normal", [0.0, 1.0, 0.0]))
	_blood.emit_hit(point, normal, bool(event.get("killed", false)))
	_audio.play_event(event)
	var id: int = int(event.get("id", event.get("zombie_id", 0)))
	if bool(event.get("display_damage", true)):
		var above_head: Vector3 = _avatars[id].global_position + Vector3.UP * Avatar.HEIGHT if _avatars.has(id) else point + Vector3.UP * 0.5
		_feedback.emit_damage(above_head, int(event.damage), bool(event.get("headshot", false)))
	if bool(event.get("killed", false)) and _avatars.has(id):
		_feedback.emit_lifecycle(_avatars[id].global_position, "death")
		_feedback.play_cue("death", point)
		_avatars[id].retire()


func set_blood_enabled(value: bool) -> void:
	if is_instance_valid(_blood):
		_blood.enabled = value
		if not value:
			_blood.clear()


func clear() -> void:
	for avatar in _pool:
		avatar.clear()
	_avatars.clear()
	_last_sequence = -1
	if is_instance_valid(_blood):
		_blood.clear()
	if is_instance_valid(_audio):
		_audio.clear()
	if is_instance_valid(_feedback):
		_feedback.clear()


func get_zombie_count() -> int:
	return _avatars.size()


func get_alive_count() -> int:
	var total := 0
	for avatar in _avatars.values():
		if avatar.alive:
			total += 1
	return total


func get_pool_size() -> int:
	return _pool.size()
