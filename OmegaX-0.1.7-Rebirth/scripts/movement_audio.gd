class_name MovementAudio
extends Node
## Foley local do personagem: cadência por distância, sem áudio 3D ou efeitos pesados.

signal sound_played(kind: StringName)

const GRASS_STEPS: Array[AudioStream] = [
	preload("res://audio/grass_step_1.wav"),
	preload("res://audio/grass_step_2.wav")]
const WATER_STEPS: Array[AudioStream] = [
	preload("res://audio/water_step_1.wav"),
	preload("res://audio/water_step_2.wav"),
	preload("res://audio/water_step_3.wav"),
	preload("res://audio/water_step_4.wav")]
const WOOD_STEPS: Array[AudioStream] = [
	preload("res://audio/wood_step_1.wav"),
	preload("res://audio/wood_step_2.wav"),
	preload("res://audio/wood_step_3.wav"),
	preload("res://audio/wood_step_4.wav")]
const ROCK_STEPS: Array[AudioStream] = [
	preload("res://audio/omega_014/stone_step_1.wav"),
	preload("res://audio/omega_014/stone_step_2.wav"),
	preload("res://audio/omega_014/stone_step_3.wav")]
const DIRT_STEPS: Array[AudioStream] = [
	preload("res://audio/omega_014/dirt_step_1.wav"),
	preload("res://audio/omega_014/dirt_step_2.wav"),
	preload("res://audio/omega_014/dirt_step_3.wav")]
# 0.2.2: areia tem passo próprio (grãos secos e macios), não usa mais o de terra.
const SAND_STEPS: Array[AudioStream] = [
	preload("res://audio/omega_022/sand_step_1.wav"),
	preload("res://audio/omega_022/sand_step_2.wav"),
	preload("res://audio/omega_022/sand_step_3.wav")]
const METAL_STEPS: Array[AudioStream] = [
	preload("res://audio/omega_014/metal_step_1.wav"),
	preload("res://audio/omega_014/metal_step_2.wav"),
	preload("res://audio/omega_014/metal_step_3.wav")]
const CLOTH: AudioStream = preload("res://audio/omega_014/crouch_cloth.wav")
const Catalog = preload("res://scripts/audio_catalog_014.gd")
const JUMP: AudioStream = preload("res://audio/jump.wav")
const LAND: AudioStream = preload("res://audio/land.wav")
const VOICE_COUNT: int = 3

@export var enabled: bool = true:
	set(value):
		enabled = value
		if is_node_ready():
			_apply_enabled()
@export_range(-36.0, 0.0, 0.5) var volume_db: float = -18.0
@export_range(0.5, 1.5, 0.05) var walk_step_distance: float = 0.92
@export_range(1.0, 2.0, 0.05) var run_step_distance: float = 1.48

var _player: FlatPlayer
var _terrain: CartoonTerrain
var _voices: Array[AudioStreamPlayer] = []
var _next_voice: int = 0
var _previous_steps: Dictionary = {}
var _last_position := Vector3.ZERO
var _has_position: bool = false
var _distance_since_step: float = 0.0
var _rng := RandomNumberGenerator.new()
var _sound_counts: Dictionary = {}
var _last_sound: StringName = &""
var _slide_audio_clock := 0.0
var _mineral_dust: CPUParticles3D
var _was_crouching := false


func _ready() -> void:
	# O personagem anda antes do áudio no mesmo passo de física.
	process_priority = 10
	_rng.seed = 85371
	for index in VOICE_COUNT:
		var voice := AudioStreamPlayer.new()
		voice.name = "MovementVoice%d" % index
		voice.bus = &"SFX"
		add_child(voice)
		_voices.append(voice)
	_apply_enabled()


func configure(player: FlatPlayer, terrain: CartoonTerrain) -> void:
	if is_instance_valid(_player):
		if _player.has_signal(&"jumped") and _player.is_connected(&"jumped", _on_jumped):
			_player.disconnect(&"jumped", _on_jumped)
		if _player.has_signal(&"landed") and _player.is_connected(&"landed", _on_landed):
			_player.disconnect(&"landed", _on_landed)
	_player = player
	_terrain = terrain
	if is_instance_valid(_player):
		# has_signal mantém o componente útil em cenas de teste e durante a edição.
		if _player.has_signal(&"jumped"):
			_player.connect(&"jumped", _on_jumped)
		if _player.has_signal(&"landed"):
			_player.connect(&"landed", _on_landed)
	reset_motion()
	if is_node_ready():
		_apply_enabled()


func _apply_enabled() -> void:
	set_physics_process(enabled and is_instance_valid(_player))
	if not enabled:
		reset_motion()


func reset_motion() -> void:
	_has_position = false
	_distance_since_step = 0.0
	_was_crouching = false
	for voice in _voices:
		voice.stop()
	if is_instance_valid(_mineral_dust):_mineral_dust.emitting=false


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT \
			or what == NOTIFICATION_APPLICATION_PAUSED:
		reset_motion()


func _physics_process(_delta: float) -> void:
	if not enabled or not is_instance_valid(_player):
		return
	var at: Vector3 = _player.global_position
	var crouching := _player.is_crouching()
	if crouching != _was_crouching:
		_play(&"crouch_cloth", CLOTH, 0.96 if crouching else 1.04, -9.0)
		_was_crouching = crouching
	if not _has_position:
		_last_position = at
		_has_position = true
		return
	var offset: Vector3 = at - _last_position
	_last_position = at
	var distance: float = Vector2(offset.x, offset.z).length()
	# Teleportes e retornos do segundo plano não geram uma sequência de passos.
	if distance > 2.0 or not _player.is_on_floor():
		if is_instance_valid(_mineral_dust):_mineral_dust.emitting=false
		_distance_since_step = 0.0
		return
	var speed: float = Vector2(_player.velocity.x, _player.velocity.z).length()
	if speed < 0.25 or distance < 0.0001:
		if is_instance_valid(_mineral_dust):_mineral_dust.emitting=false
		return
	_slide_audio_clock = maxf(0.0, _slide_audio_clock - _delta)
	var sliding := _player.is_rock_sliding() or _player.is_sliding()
	var surface: StringName = (&"water" if _is_water_contact() else _floor_surface()) if sliding else &"grass"
	var rock_slide := sliding and surface in [&"rock", &"stone"]
	if is_instance_valid(_mineral_dust):
		_mineral_dust.emitting = rock_slide
		_mineral_dust.global_position = at + Vector3.UP * 0.05
	if sliding:
		if _slide_audio_clock <= 0.0:
			_slide_audio_clock = 0.31
			var material := "stone" if surface == &"rock" else ("dirt" if surface == &"sand" else String(surface))
			_play(StringName("slide_"+String(surface)), Catalog.load_stream(Catalog.ROOT+"slide_"+material+".wav"), _rng.randf_range(.94,1.04), -5.0)
			if rock_slide: _ensure_mineral_dust()
		return
	var running: bool = speed > 3.05
	var stride: float = run_step_distance if running else walk_step_distance
	if crouching: stride = 0.72
	elif _player.is_sprinting(): stride = 1.72
	_distance_since_step += distance
	if _distance_since_step < stride:
		return
	_distance_since_step = fmod(_distance_since_step, stride)
	_play_step(running)


func _is_water_contact() -> bool:
	return water_contact_at(_terrain, _player.global_position) if is_instance_valid(_player) else false


static func water_contact_at(terrain: Node, at: Vector3) -> bool:
	if not is_instance_valid(terrain) or not at.is_finite() or not terrain.has_method(&"is_water"):
		return false
	if not bool(terrain.call(&"is_water", at.x, at.z)):
		return false
	if terrain.has_method(&"get_water_depth") \
			and float(terrain.call(&"get_water_depth", at.x, at.z)) <= 0.04:
		return false
	if terrain.has_method(&"get_water_level"):
		var level := float(terrain.call(&"get_water_level", at.x, at.z))
		# The sole must displace meaningful water. A map-water mask alone must
		# never turn an elevated dry deck, a bank or an airborne foot into a splash.
		return is_finite(level) and at.y + .015 <= level - .015
	return true


func _play_step(running: bool) -> void:
	var in_water: bool = _is_water_contact()
	var surface: StringName = &"water" if in_water else _floor_surface()
	var stream: AudioStream = _choose_step(surface)
	var mode := "crouch_" if _player.is_crouching() else ("sprint_" if _player.is_sprinting() else ("run_" if running else "walk_"))
	var kind := StringName(mode + String(surface))
	var pitch: float = (1.08 if running else 0.98) + _rng.randf_range(-0.045, 0.045)
	if in_water:
		pitch *= 0.95
	var gain := 1.0 if running else 0.0
	if _player.is_crouching(): gain -= 8.0
	elif _player.is_sprinting(): gain += 2.0
	_play(kind, stream, pitch, gain)


func _surface_on_collider(collider: Object, shape_index: int = -1) -> StringName:
	var material := floor_material(collider, shape_index)
	return _terrain_surface() if material in [&"", &"grass"] else material


static func floor_material(collider: Object, shape_index: int = -1) -> StringName:
	if not is_instance_valid(collider):
		return &""
	# Permite colisores compostos com material na forma, além de corpos separados.
	if shape_index >= 0 and collider is CollisionObject3D:
		var owner_id: int = collider.shape_find_owner(shape_index)
		var surface_owner: Object = collider.shape_owner_get_owner(owner_id)
		if is_instance_valid(surface_owner):
			var shape_material := StringName(surface_owner.get_meta(&"surface_type", &""))
			if shape_material in [&"grass",&"dirt",&"sand",&"stone",&"rock",&"wood",&"metal",&"water"]:
				return shape_material
	var material := StringName(collider.get_meta(&"surface_type", &""))
	if material in [&"grass",&"dirt",&"sand",&"stone",&"rock",&"wood",&"metal",&"water"]:
		return material
	if collider is Node:
		for surface_name in [&"wood",&"metal",&"stone",&"dirt"]:
			if collider.is_in_group(StringName(String(surface_name)+"_floor")): return surface_name
	return &""


static func stride_for_motion(motion: int) -> float:
	# The same physical travel per footfall as the local walk/run/sprint/crouch.
	return .72 if motion == 5 else (1.72 if motion == 4 else (1.48 if motion == 2 else .92))


func _terrain_surface() -> StringName:
	if is_instance_valid(_terrain) and is_instance_valid(_player) and _terrain.is_rocky_surface(_player.global_position.x,_player.global_position.z):return &"rock"
	if is_instance_valid(_terrain) and is_instance_valid(_player) and _terrain.is_sandy_surface(_player.global_position.x,_player.global_position.z):return &"sand"
	return &"grass"


func _floor_surface() -> StringName:
	if not is_instance_valid(_player) or not _player.is_on_floor():
		return &"grass"
	# Reutiliza os contatos já calculados por move_and_slide; paredes não são piso.
	for index in _player.get_slide_collision_count():
		var contact: KinematicCollision3D = _player.get_slide_collision(index)
		if contact.get_normal().dot(Vector3.UP) >= cos(_player.floor_max_angle):
			return _surface_on_collider(contact.get_collider(), contact.get_collider_shape_index())
	# Floor snap pode apoiar sem deixar uma slide collision. A consulta curta só
	# ocorre ao tocar um som de passo/pouso, nunca em cada frame de movimento.
	var at: Vector3 = _player.global_position
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.12,
			at - Vector3.UP * 0.22, _player.collision_mask, [_player.get_rid()])
	query.collide_with_areas = false
	var hit: Dictionary = _player.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and Vector3(hit.normal).dot(Vector3.UP) >= cos(_player.floor_max_angle):
		return _surface_on_collider(hit.collider, int(hit.shape))
	return &"grass"


func _choose_step(surface: StringName) -> AudioStream:
	var choices: Array[AudioStream] = GRASS_STEPS
	if surface == &"water":
		choices = WATER_STEPS
	elif surface == &"wood":
		choices = WOOD_STEPS
	elif surface in [&"rock",&"stone"]:
		choices = ROCK_STEPS
	elif surface == &"dirt":
		choices = DIRT_STEPS
	elif surface == &"sand":
		choices = SAND_STEPS
	elif surface == &"metal":
		choices = METAL_STEPS
	# Escolha aleatória sem repetição imediata; mantém cada material independente.
	var previous: int = int(_previous_steps.get(surface, -1))
	var index: int = _rng.randi_range(0, choices.size() - 2) if previous >= 0 else _rng.randi_range(0, choices.size() - 1)
	if previous >= 0 and index >= previous:
		index += 1
	_previous_steps[surface] = index
	return choices[index]


func _on_jumped() -> void:
	_distance_since_step = 0.0
	if not enabled:
		return
	_play(&"jump", JUMP, _rng.randf_range(0.96, 1.04), -3.0)
	if _is_water_contact():
		_play(&"jump_water", _choose_step(&"water"), 0.96, -4.0)


func _on_landed(impact_speed: float) -> void:
	_distance_since_step = 0.0
	if not enabled or impact_speed < 1.3:
		return
	var strength: float = clampf((impact_speed - 2.0) / 7.0, 0.0, 1.0)
	if _is_water_contact():
		_play(&"land_water", _choose_step(&"water"), 0.92, lerpf(-3.0, 2.0, strength))
	elif _floor_surface() in [&"rock",&"stone"]:
		_play(&"land_rock", _choose_step(&"rock"), 0.82, lerpf(-1.0, 4.0, strength))
		_ensure_mineral_dust()
		_mineral_dust.global_position = _player.global_position
		_mineral_dust.restart()
		_mineral_dust.emitting = true
	elif _floor_surface() == &"wood":
		_play(&"land_wood", _choose_step(&"wood"), 0.94, lerpf(-2.0, 2.0, strength))
	elif _floor_surface() in [&"dirt",&"metal"]:
		var surface := _floor_surface()
		_play(StringName("land_"+String(surface)), _choose_step(surface), .86, lerpf(-2.0,3.0,strength))
	else:
		_play(&"land", LAND, _rng.randf_range(0.94, 1.03), lerpf(-4.0, 1.0, strength))


func _play(kind: StringName, stream: AudioStream, pitch: float, gain_db: float) -> void:
	if not enabled or _voices.is_empty() or stream == null:
		return
	var voice: AudioStreamPlayer = _voices[_next_voice]
	_next_voice = (_next_voice + 1) % VOICE_COUNT
	voice.stop()
	voice.stream = stream
	voice.pitch_scale = clampf(pitch, 0.75, 1.25)
	voice.volume_db = clampf(volume_db + gain_db, -60.0, 0.0)
	voice.play()
	_last_sound = kind
	_sound_counts[kind] = int(_sound_counts.get(kind, 0)) + 1
	sound_played.emit(kind)


func get_last_sound() -> StringName:
	return _last_sound


func get_sound_count(kind: StringName) -> int:
	return int(_sound_counts.get(kind, 0))


func get_voice_count() -> int:
	return _voices.size()


func _ensure_mineral_dust() -> void:
	if is_instance_valid(_mineral_dust):return
	_mineral_dust=CPUParticles3D.new()
	_mineral_dust.name="MineralDust012"
	_mineral_dust.amount=12
	_mineral_dust.lifetime=.35
	_mineral_dust.emitting=false
	_mineral_dust.local_coords=false
	_mineral_dust.direction=Vector3.UP
	_mineral_dust.spread=65
	_mineral_dust.initial_velocity_min=.35
	_mineral_dust.initial_velocity_max=1.1
	_mineral_dust.gravity=Vector3(0,-1.5,0)
	_mineral_dust.scale_amount_min=.04
	_mineral_dust.scale_amount_max=.11
	var primitive:=SphereMesh.new()
	primitive.radius=.5
	primitive.height=1
	primitive.radial_segments=4
	primitive.rings=2
	var material:=StandardMaterial3D.new()
	material.albedo_color=Color("AC9E87")
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	primitive.material=material
	_mineral_dust.mesh=primitive
	_mineral_dust.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_player.get_parent().add_child(_mineral_dust)


func _exit_tree() -> void:
	if is_instance_valid(_mineral_dust):_mineral_dust.queue_free()
