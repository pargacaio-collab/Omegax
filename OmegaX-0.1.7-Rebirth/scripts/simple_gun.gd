class_name SimpleGun
extends Node3D
## Modelos originais leves. A origem de cada arma é a empunhadura, frente em -Z.
## O viewmodel usa profundidade normal: as próprias peças não se sobrepõem errado.

signal weapon_sound(kind: StringName)

const FLASH_DURATION := 0.075
const MODEL_ORIGIN := Vector3(0.045, 1.35, -0.31)
const VIEW_HIP_POSITION := Vector3(0.235, -0.24, -0.42)
## Hotfix 0.2.1 (ajuste 0.2.2: um pouco mais alta/afastada para a palma direita seguir na tela): em 1ª pessoa a arma fica mais perto e baixa, levemente virada para o
## centro, com a coronha saindo pelo canto inferior direito (antes a câmera via só a
## traseira e a soleira da coronha virava um bloco preto "solto" na tela).
const VIEW_HIP_ROTATION := Vector3(0.02, 0.07, 0.05)
const VIEW_AIM_POSITION := Vector3(0.0, -0.19, -0.52)
const MUZZLE_POSITION := MODEL_ORIGIN + Vector3(0, 0.09, -0.62)
const AIM_SPEED := 16.0
const WEAPON_IDS := ["melee", "rifle", "smg", "shotgun", "sniper", "heavy", "dmr", "tactical_shotgun", "compact_smg"]
const Weapons = preload("res://scripts/weapon_catalog.gd")
## Chaves de material da carcaça que recebem a pintura (wrap) cosmética.
const BODY_KEYS := ["body", "smg", "shotgun", "sniper", "heavy", "dmr", "tactical_shotgun", "compact_smg"]
const Cosmetics = preload("res://scripts/cosmetic_catalog.gd")
const KnifeMotion = preload("res://scripts/knife_motion_016.gd")
const AudioCatalog = preload("res://scripts/audio_catalog_014.gd")
const WrapShader = preload("res://art/weapon_wrap_009.gdshader")
# Cores do mesmo palette() utilizado por tools/build_skins_011.py.
# Materiais por instância evitam que trocar a skin recolora outros jogadores.
const HAND_PALETTES := {
	"mr_shadow":{"hand":Color(0.89,0.89,0.91),"arm":Color(0.006,0.006,0.008),"cuff":Color(0.88,0.88,0.90)},
	"tuneco":{"hand":Color(0.86,0.57,0.42),"arm":Color(0.55,0.007,0.024),"cuff":Color(0.008,0.008,0.010)},
	"martin":{"hand":Color(0.89,0.61,0.48),"arm":Color(0.007,0.007,0.009),"cuff":Color(0.012,0.10,1.0)},
	"kuro":{"hand":Color(0.90,0.65,0.56),"arm":Color(0.90,0.65,0.56),"cuff":Color(0.90,0.65,0.56)},
	"maino":{"hand":Color(0.83,0.58,0.47),"arm":Color(0.83,0.58,0.47),"cuff":Color(0.83,0.58,0.47)},
	"void":{"hand":Color(0.008,0.008,0.012),"arm":Color(0.011,0.007,0.022),"cuff":Color(0.38,0.073,1.0)},
	"zero":{"hand":Color(0.027,0.034,0.052),"arm":Color(0.81,0.84,0.89),"cuff":Color(0.026,0.76,1.0)},
	"raven":{"hand":Color(0.81,0.52,0.38),"arm":Color(0.010,0.014,0.033),"cuff":Color(0.27,0.10,1.0)},
	"vex":{"hand":Color(0.67,0.36,0.22),"arm":Color(1.0,0.63,0.023),"cuff":Color(0.007,0.007,0.009)}}

@export_range(-30.0, 0.0, 1.0) var shot_volume_db: float = -10.0
var audio_enabled: bool = true
var weapon_id: String = "rifle"

static var _shared_meshes: Dictionary = {}
static var _shared_materials: Dictionary = {}
static var _shared_view_materials: Dictionary = {}
static var _shared_sounds: Dictionary = {}
static var _equip_times: Dictionary = {}
static var _live_count: int = 0
## 0.2.1: o lobby segura os modelos prontos enquanto está aberto (sem refazer ao clicar).
static var _retained := false

var _enabled: bool = true
var _viewmodel: bool = false
var _aiming: bool = false
var _aim_blend: float = 0.0
var _reload_progress: float = 0.0
var _aim_pitch: float = 0.0
var _recoil: float = 0.0
var _flash_left: float = 0.0
var _melee_left: float = 0.0
var _melee_variant := -1
var _knife_idle_clock := 0.0
var _knife_trail: MeshInstance3D
var _knife_trail_mesh: ImmediateMesh
var _knife_previous_tip := Vector3.ZERO
var _knife_previous_heel := Vector3.ZERO
var _knife_trail_primed := false
var _model: Node3D
var _flash: MeshInstance3D
var _muzzle: Marker3D
var _hands: Node3D
var _voice: AudioStreamPlayer
var _action_voice: AudioStreamPlayer
var _empty_sound_at := -1000
var _body: Node3D
var _mannequin: Node3D
var _animation_tracks: Array = []
var _arms_owned: bool = false
# Pesos pequenos e limitados; a fase é compartilhável entre as duas perspectivas.
var _locomotion_speed: float = 0.0
var _locomotion_sprinting: bool = false
var _locomotion_crouching: bool = false
var _locomotion_grounded: bool = true
var _motion_phase: float = 0.0
var _motion_weight: float = 0.0
var _sprint_blend: float = 0.0
var _motion_offset := Vector3.ZERO
var _motion_rotation := Vector3.ZERO
var _support_grip := Vector3.ZERO
var _clearance_offset: float = 0.0
var _collision_bounds: Array[AABB] = []
var _wrap_id := "classic"
var _melee_skin_id := "classic"
var _character_skin_id := "mr_shadow"
var _hand_materials: Dictionary = {}
var _cosmetic_materials: Dictionary = {}
var _bounds_dirty := true
var _last_reload_geometry := Vector2(-1, -1)
var _weapon_in_body := Transform3D.IDENTITY
var _arm_nodes: Dictionary = {}
var _body_volumes: Array = []
var _reload_nodes: Array[Node3D] = []
const RIGHT_GRIP := Vector3(0.0, -0.055, 0.02)
const ARM_REACH := 0.613



func _enter_tree() -> void:
	_live_count += 1
	# _ready() runs once; a detached preview can later return to the tree.
	if is_node_ready():
		_mannequin = null
		_body = null
		if get_parent() is WhiteMannequin:
			_mannequin = get_parent() as Node3D
			_body = _mannequin.get_node_or_null("Body") as Node3D
			if _body == null:
				call_deferred("_bind_mannequin")
		_cache_rig()
		_build_weapon()
		_update_arm_ownership()
		_update_pose()
		_update_processing()


func _ready() -> void:
	process_priority = 10
	_prepare_resources()
	_model = Node3D.new()
	_model.name = "Model"
	add_child(_model)
	_voice = AudioStreamPlayer.new()
	_voice.name = "ShotAudio"
	_voice.bus = &"SFX"
	_voice.max_polyphony = 3
	add_child(_voice)
	_action_voice = AudioStreamPlayer.new()
	_action_voice.name = "ActionAudio"
	_action_voice.bus = &"SFX"
	_action_voice.max_polyphony = 1
	add_child(_action_voice)
	if get_parent() is WhiteMannequin:
		_mannequin = get_parent() as Node3D
		_body = _mannequin.get_node_or_null("Body") as Node3D
		if _body == null:
			call_deferred("_bind_mannequin")
	_cache_rig()
	_build_weapon()
	visible = _enabled
	_update_arm_ownership()
	_update_pose()
	_update_processing()


func _exit_tree() -> void:
	_restore_arms()
	stop_sounds()
	if is_instance_valid(_voice):
		_voice.stream = null
	if is_instance_valid(_action_voice):
		_action_voice.stream = null
	_live_count = maxi(0, _live_count - 1)
	_release_resources_if_unused()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		# A detached setter can rewarm the cache without another tree exit.
		_release_resources_if_unused()


## Mantém (true) ou libera (false) os modelos prontos mesmo sem arma na tela.
static func retain_shared(enabled: bool) -> void:
	_retained = enabled
	if enabled: _prepare_resources()
	else: _release_resources_if_unused()


static func is_retained() -> bool:
	return _retained


static func _release_resources_if_unused() -> void:
	if _live_count == 0 and not _retained:
		_shared_meshes.clear()
		_shared_materials.clear()
		_shared_view_materials.clear()
		_shared_sounds.clear()


func set_weapon(id: String) -> void:
	if not id in WEAPON_IDS:
		return
	if weapon_id == id and is_instance_valid(_muzzle):
		return
	weapon_id = id
	_empty_sound_at = -1000 # A new weapon must be allowed its own first empty cue.
	if id == "melee":
		_aiming = false
	_flash_left = 0.0
	_recoil = 0.0
	_reload_progress = 0.0
	_melee_left = 0.0
	_hide_knife_trail()
	stop_sounds()
	if is_instance_valid(_model):
		_build_weapon()
		_update_pose()
		_update_processing()
		_play_weapon_sound("equip")
		if is_instance_valid(_mannequin):_mannequin.play_action("equip",0.28)


func set_cosmetics(wrap_id: String, melee_id: String = "classic") -> void:
	var wrap_data: Dictionary = Cosmetics.get_wrap(wrap_id)
	var melee: Dictionary = Cosmetics.get_melee(melee_id)
	var next_wrap := str(wrap_data.id)
	var next_melee := str(melee.id)
	if _wrap_id == next_wrap and _melee_skin_id == next_melee:
		return
	_wrap_id = next_wrap
	_melee_skin_id = next_melee
	_cosmetic_materials.clear()
	if _wrap_id != "classic":
		var material := ShaderMaterial.new()
		material.shader = WrapShader
		material.set_shader_parameter("base_color", wrap_data.color)
		material.set_shader_parameter("accent_color", wrap_data.accent)
		material.set_shader_parameter("pattern", {"ember": 0, "arctic": 1, "nebula": 2}.get(_wrap_id, 0))
		for key in BODY_KEYS:
			_cosmetic_materials[key] = material
	if _melee_skin_id != "classic":
		_cosmetic_materials["blade"] = _material(melee.color, 0.65, 0.32)
		_cosmetic_materials["melee_accent"] = _material(melee.accent, 0.45, 0.32)
		_cosmetic_materials["melee_accent"].emission_enabled = true
		_cosmetic_materials["melee_accent"].emission = melee.accent * 0.20
	if is_instance_valid(_model):
		_build_weapon()
		_update_pose()


func get_cosmetics() -> Dictionary:
	return {"wrap": _wrap_id, "melee": _melee_skin_id, "skin": _character_skin_id}


func set_skin(skin_id: String) -> void:
	var selected := str(Cosmetics.get_skin(skin_id).id)
	if selected == _character_skin_id and not _hand_materials.is_empty(): return
	_character_skin_id = selected
	_hand_materials.clear()
	if is_instance_valid(_model):
		_build_weapon()
		_update_pose()


func _hand_material(part: String) -> Material:
	if not _hand_materials.has(part):
		_hand_materials[part] = _material(HAND_PALETTES[_character_skin_id][part])
	return _hand_materials[part]


func set_enabled(value: bool) -> void:
	if _enabled == value and visible == value:
		return
	_enabled = value
	visible = value
	if not value:
		_flash_left = 0.0
		_recoil = 0.0
		# Camera switching copies the active cut into the other perspective.
		# Keep its phase until then; real death/equipment cancel via stop_sounds.
		_hide_knife_trail()
		if is_instance_valid(_flash):
			_flash.hide()
	_update_arm_ownership()
	if value and is_instance_valid(_model):
		_update_pose()
	_update_processing()
	# Trocar a visão preserva sons já iniciados. Morte chama stop_sounds().


func set_viewmodel(enabled: bool) -> void:
	_viewmodel = enabled
	_update_arm_ownership()
	if is_instance_valid(_model):
		_apply_materials()
		_hands.visible = _viewmodel
		_update_pose()
		_update_processing()


func set_aiming(enabled: bool) -> void:
	var next := enabled and weapon_id != "melee"
	if _aiming == next:
		return
	_aiming = next
	_update_processing()


func set_aim_pitch(pitch: float) -> void:
	var next := clampf(pitch, -1.2, 1.2) if is_finite(pitch) else 0.0
	if is_equal_approx(next, _aim_pitch):
		return
	_aim_pitch = next
	if _enabled and is_instance_valid(_model):
		_update_pose()


func set_reload_progress(progress: float) -> void:
	var next := clampf(progress, 0.0, 1.0) if is_finite(progress) else 0.0
	if is_equal_approx(next, _reload_progress):
		return
	_reload_progress = next
	if _enabled and is_instance_valid(_model):
		_update_pose()


func set_locomotion(speed: float, sprinting: bool = false, crouching: bool = false, grounded: bool = true) -> void:
	_locomotion_speed = clampf(speed, 0.0, 12.0) if is_finite(speed) else 0.0
	_locomotion_sprinting = sprinting and not crouching
	_locomotion_crouching = crouching
	_locomotion_grounded = grounded
	_update_processing()


func reset_locomotion() -> void:
	_locomotion_speed = 0.0
	_locomotion_sprinting = false
	_locomotion_crouching = false
	_locomotion_grounded = true
	_motion_phase = 0.0
	_motion_weight = 0.0
	_sprint_blend = 0.0
	_motion_offset = Vector3.ZERO
	_motion_rotation = Vector3.ZERO
	if is_instance_valid(_model):
		_update_pose()
	_update_processing()


func _tick_locomotion(delta: float) -> void:
	var moving := _locomotion_grounded and _locomotion_speed > 0.08
	var target := 0.0
	if moving:
		target = lerpf(0.45, 1.55, clampf(_locomotion_speed / 5.2, 0.0, 1.0))
		if _locomotion_sprinting:
			target = 2.15
		if _locomotion_crouching:
			target *= 0.55
	var response := 1.0 - exp(-13.0 * delta)
	_motion_weight = lerpf(_motion_weight, target, response)
	_sprint_blend = lerpf(_sprint_blend, 1.0 if moving and _locomotion_sprinting else 0.0, response)
	if absf(_motion_weight - target) < 0.0001:
		_motion_weight = target
	if absf(_sprint_blend - (1.0 if moving and _locomotion_sprinting else 0.0)) < 0.0001:
		_sprint_blend = 1.0 if moving and _locomotion_sprinting else 0.0
	if moving:
		var frequency := lerpf(0.7, 1.9, clampf(_locomotion_speed / 7.8, 0.0, 1.0))
		_motion_phase = fmod(_motion_phase + delta * TAU * frequency, TAU)
	if _motion_weight <= 0.0 and _sprint_blend <= 0.0:
		_motion_offset = Vector3.ZERO
		_motion_rotation = Vector3.ZERO
		return
	# ADS mantém a linha de visão estável; recarga continua sendo a pose dominante.
	var aim_damping := lerpf(1.0, 0.08, _aim_blend)
	var reload_damping := 1.0 - 0.8 * sin(_reload_progress * PI)
	var view_scale := 1.0 if _viewmodel else 0.35
	var amount := _motion_weight * aim_damping * reload_damping * view_scale
	var side := sin(_motion_phase)
	var step := cos(_motion_phase * 2.0)
	_motion_offset = Vector3(side * 0.010, step * 0.008, sin(_motion_phase * 2.0) * 0.006) * amount
	_motion_rotation = Vector3(step * 0.007, side * 0.004, side * 0.010) * amount
	var carry := _sprint_blend * aim_damping * reload_damping * view_scale
	_motion_offset += Vector3(0.018, -0.035, 0.014) * carry
	_motion_rotation += Vector3(-0.055, 0.0, 0.055) * carry


func get_muzzle_global_position() -> Vector3:
	return _muzzle.global_position if is_instance_valid(_muzzle) else global_position


func get_muzzle_global_transform() -> Transform3D:
	return _muzzle.global_transform if is_instance_valid(_muzzle) else global_transform


func flash_shot(play_sound: bool = true) -> void:
	if not _enabled or not is_instance_valid(_flash):
		return
	if weapon_id == "melee":
		play_melee(play_sound)
		return
	if is_instance_valid(_mannequin):_mannequin.play_action("recoil",0.16)
	_flash.show()
	_flash_left = FLASH_DURATION
	_flash.rotation.z = randf_range(-PI, PI)
	var strength := 1.35 if weapon_id in ["shotgun", "sniper", "tactical_shotgun"] else (1.15 if weapon_id == "dmr" else (0.8 if weapon_id == "compact_smg" else 1.0))
	_flash.scale = Vector3.ONE * strength
	_recoil = (0.045 if weapon_id in ["shotgun", "sniper"] else (0.034 if weapon_id in ["dmr", "tactical_shotgun"] else (0.016 if weapon_id == "compact_smg" else 0.022)))
	_update_pose()
	_update_processing()
	if play_sound:
		_play_weapon_sound("shot")


func play_melee(play_sound: bool = true, seek: float = 0.0, variant: int = -1) -> void:
	if not _enabled or weapon_id != "melee":
		return
	_melee_variant = KnifeMotion.normalize(variant) if variant >= 0 else posmod(_melee_variant + 1, KnifeMotion.VARIANTS)
	var total := KnifeMotion.duration(_melee_variant)
	_melee_left = maxf(0.0, total - clampf(seek, 0.0, total))
	_knife_trail_primed = false
	if is_instance_valid(_mannequin):
		if _mannequin.has_method("set_knife_attack"):
			_mannequin.set_knife_attack(_melee_variant, seek)
		else:
			_mannequin.play_action("melee", total)
	_update_pose()
	_update_processing()
	if play_sound and _melee_variant != KnifeMotion.INSPECT:
		_play_weapon_sound("shot")


## 0.2.1: inspeciona a faca (só visual, nunca durante um golpe).
func inspect_knife() -> bool:
	if not _enabled or weapon_id != "melee" or _melee_left > 0.0: return false
	play_melee(false, 0.0, KnifeMotion.INSPECT)
	return true


func is_knife_busy() -> bool:
	return weapon_id == "melee" and _melee_left > 0.0 and _melee_variant != KnifeMotion.INSPECT


func play_reload_sound() -> void:
	_play_weapon_sound("reload")


func play_empty_sound() -> void:
	_play_weapon_sound("empty")


func stop_sounds() -> void:
	_melee_left = 0.0
	_hide_knife_trail()
	if is_instance_valid(_voice):
		_voice.stop()
	if is_instance_valid(_action_voice):
		_action_voice.stop()


func _preload_weapon_sounds() -> void:
	for kind in ["shot", "reload", "empty", "equip"]:
		var key: String = weapon_id + "_" + kind
		if not _shared_sounds.has(key):
			_shared_sounds[key] = AudioCatalog.weapon_stream(weapon_id,kind)


func _play_weapon_sound(kind: String) -> void:
	var voice := _voice if kind == "shot" else _action_voice
	if not _enabled or not audio_enabled or not is_instance_valid(voice):
		return
	if kind == "empty":
		var now := Time.get_ticks_msec()
		if now - _empty_sound_at < 120: return
		_empty_sound_at = now
	if kind == "equip":
		# FP/TP can both be visible during the camera blend; one swap gets one cue.
		var now := Time.get_ticks_msec()
		if now - int(_equip_times.get(weapon_id,-1000)) < 70: return
		_equip_times[weapon_id] = now
	var key := weapon_id + "_" + kind
	if not _shared_sounds.has(key):
		return
	var stream: AudioStream = _shared_sounds[key]
	if stream == null:
		return
	if kind != "shot":
		voice.stop()
	if voice.stream != stream:
		voice.stream = stream
	var punch := 3.5 if kind == "shot" and weapon_id == "shotgun" else (1.5 if kind == "shot" and weapon_id == "sniper" else 0.0)
	voice.volume_db = minf(0.0, shot_volume_db + punch - (8.0 if kind in ["empty","equip"] else (6.0 if kind == "reload" else 0.0)))
	voice.pitch_scale = randf_range(0.97, 1.03) if kind == "shot" else randf_range(.99,1.01)
	voice.play()
	weapon_sound.emit(StringName(kind))


func _process(delta: float) -> void:
	var safe_delta := clampf(delta, 0.0, 0.25) if is_finite(delta) else 0.0
	if _flash_left > 0.0:
		_flash_left = maxf(_flash_left - safe_delta, 0.0)
		if _flash_left == 0.0:
			_flash.hide()
	_melee_left = maxf(0.0, _melee_left - safe_delta)
	_knife_idle_clock = fmod(_knife_idle_clock + safe_delta, TAU * 100.0)
	var target := 1.0 if _aiming else 0.0
	_aim_blend = lerpf(_aim_blend, target, 1.0 - exp(-AIM_SPEED * safe_delta))
	if absf(_aim_blend - target) < 0.001:
		_aim_blend = target
	_recoil = move_toward(_recoil, 0.0, safe_delta * 0.30)
	_tick_locomotion(minf(safe_delta, 0.1))
	if _enabled:
		_update_pose()
	_update_knife_trail()
	_update_processing()


func _update_processing() -> void:
	var target := 1.0 if _aiming else 0.0
	var locomotion_active := (_locomotion_grounded and _locomotion_speed > 0.08) \
			or _motion_weight > 0.0 or _sprint_blend > 0.0
	# A perspectiva escondida é sincronizada ao trocar de câmera, sem callback ocioso.
	set_process(_enabled and is_instance_valid(_model) and (locomotion_active or (
			weapon_id == "melee" or _arms_owned or _flash_left > 0.0 or _recoil > 0.0 or _melee_left > 0.0
			or not is_equal_approx(_aim_blend, target))))


func sync_locomotion_from(other: SimpleGun) -> void:
	_melee_left = other._melee_left
	_melee_variant = other._melee_variant
	_knife_idle_clock = other._knife_idle_clock
	if weapon_id == "melee" and _melee_left > 0.0 and is_instance_valid(_mannequin) and _mannequin.has_method("set_knife_attack"):
		_mannequin.set_knife_attack(_melee_variant, KnifeMotion.duration(_melee_variant) - _melee_left)
	_motion_phase = other._motion_phase
	_motion_weight = other._motion_weight
	_sprint_blend = other._sprint_blend
	_tick_locomotion(0.0)


func _update_pose() -> void:
	if is_instance_valid(_mannequin) and _mannequin.has_method("set_weapon_context"):
		_mannequin.set_weapon_context(_aiming,_aim_pitch,weapon_id)
	var reload_drop := sin(_reload_progress * PI)
	if _reload_progress <= 0.0 or _reload_progress >= 1.0:
		reload_drop = 0.0
	var sight_height := 0.225 if weapon_id in ["sniper", "dmr"] else (0.205 if weapon_id == "heavy" else (0.20 if weapon_id == "tactical_shotgun" else 0.19))
	var aim_position := Vector3(0.0, -sight_height, VIEW_AIM_POSITION.z)
	var at := VIEW_HIP_POSITION.lerp(aim_position, _aim_blend) if _viewmodel else MODEL_ORIGIN
	if weapon_id == "melee":
		at = Vector3(.225,-.215,-.46) if _viewmodel else Vector3(.275,1.205,-.295)
	at += (Vector3(0.045, -0.20, 0.04) if _viewmodel else Vector3(0.018, -0.105, 0.01)) * reload_drop
	at.z += _recoil
	at += _motion_offset
	var rotation_pose := (Vector3(-0.30, 0.12, 0.38) if _viewmodel else Vector3(-0.18, 0.07, 0.24)) * reload_drop + _motion_rotation
	if _viewmodel and weapon_id != "melee": rotation_pose += VIEW_HIP_ROTATION * (1.0 - _aim_blend)
	if not _viewmodel:
		rotation_pose.x += _aim_pitch
		if is_instance_valid(_body):
			# O agachamento desloca também os ombros dentro do pivot do corpo.
			at.y += (_body.get_node("RightShoulder") as Node3D).position.y - 1.45
			rotation_pose.x -= _body.rotation.x
	if weapon_id == "melee":
		rotation_pose += Vector3(.48,.70,-.40) if _viewmodel else Vector3(-.08,-.20,-.16)
		var breath := sin(_knife_idle_clock * 1.8)
		at += Vector3(.0015 * breath, .0025 * breath, 0)
		rotation_pose.z += breath * .006
		if _melee_left > 0.0:
			var motion := KnifeMotion.sample(KnifeMotion.duration(_melee_variant) - _melee_left, _melee_variant, _viewmodel)
			rotation_pose += motion.basis.get_euler()
			at += motion.origin
	_update_reload_parts(reload_drop)
	_refresh_collision_bounds()
	var pose := Transform3D(Basis.from_euler(rotation_pose), at)
	_clearance_offset = 0.0
	if is_instance_valid(_body) and not _viewmodel:
		# Só corrige a interseção real da pose atual; a coronha permanece junto ao ombro.
		pose = _clear_body(pose)
		if weapon_id == "melee":
			# Keep the entire knife and wrist together inside the physical arm reach.
			var shoulder: Node3D = _arm_nodes.get("RightShoulder")
			if is_instance_valid(shoulder):
				var delta := pose * _right_grip() - shoulder.position
				if delta.length() > ARM_REACH - .008:
					pose.origin -= delta.normalized() * (delta.length() - ARM_REACH + .008)
	_weapon_in_body = pose
	_model.transform = _body.transform * pose if is_instance_valid(_body) and not _viewmodel else pose
	_support_grip = _nominal_support_grip(weapon_id).lerp(Vector3(-0.12 if weapon_id == "heavy" else -0.04, -0.055, -0.075), reload_drop)
	if _arms_owned:
		_support_grip = _reachable_support(_support_grip)
		_pose_arm("Right", _right_grip())
		if weapon_id != "melee":
			_pose_arm("Left", _support_grip)
		else:
			# A free, bent guard hand balances the forward knife arm.
			var guard := Vector3(-.16, 1.18, -.17)
			guard.y += (_body.get_node("LeftShoulder") as Node3D).position.y - 1.45
			_pose_arm("Left", _weapon_in_body.affine_inverse() * guard)
	if is_instance_valid(_hands):
		var hand := _hands.get_node_or_null("LeftHand") as Node3D
		if hand != null:
			hand.position = _support_grip
		if _viewmodel:
			for side in ["Right", "Left"]:
				_pose_view_forearm(side)


func _right_grip() -> Vector3:
	if weapon_id != "melee": return RIGHT_GRIP
	# FP palm lies against the handle side; TP uses the real rig wrist.
	return Vector3(0, 0, .035) if _viewmodel else Vector3(.055,.025,.042)


func _hide_knife_trail() -> void:
	_knife_trail_primed = false
	if is_instance_valid(_knife_trail): _knife_trail.hide()


func _update_knife_trail() -> void:
	var elapsed := KnifeMotion.duration(_melee_variant) - _melee_left
	if weapon_id != "melee" or not _enabled or _melee_left <= 0.0 or elapsed < (.16 if _melee_variant == KnifeMotion.HEAVY else .075) or elapsed > KnifeMotion.active_end(_melee_variant):
		_hide_knife_trail()
		return
	if not is_instance_valid(_knife_trail):
		_knife_trail_mesh = ImmediateMesh.new()
		_knife_trail = MeshInstance3D.new()
		_knife_trail.name = "KnifeBladeTrail"
		_knife_trail.mesh = _knife_trail_mesh
		var material := StandardMaterial3D.new()
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.vertex_color_use_as_albedo = true
		material.albedo_color = Color(0.73,.66,1,.23)
		material.no_depth_test = false
		_knife_trail.material_override = material
		_knife_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_knife_trail)
	var tip := _model.transform * Vector3(0,0,-.395)
	var heel := _model.transform * Vector3(0,0,-.15)
	_knife_trail_mesh.clear_surfaces()
	if _knife_trail_primed and tip.distance_squared_to(_knife_previous_tip) < .16:
		_knife_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for point in [_knife_previous_heel, _knife_previous_tip, tip, _knife_previous_heel, tip, heel]:
			_knife_trail_mesh.surface_set_color(Color.WHITE)
			_knife_trail_mesh.surface_add_vertex(point)
		_knife_trail_mesh.surface_end()
		_knife_trail.show()
	else:
		_knife_trail.hide()
	_knife_previous_tip = tip
	_knife_previous_heel = heel
	_knife_trail_primed = true


func _pose_view_forearm(side: String) -> void:
	var hand := _hands.get_node(side + "Hand") as Node3D
	var forearm := _hands.get_node(side + "Forearm") as Node3D
	# Attach to the heel of the palm, away from the trigger/receiver.
	var wrist := hand.position + _view_wrist_offset(side)
	var elbow := wrist + (Vector3(0.12, -0.21, 0.23) if side == "Right" else Vector3(-0.18, -0.20, 0.26))
	forearm.position = (wrist + elbow) * 0.5
	# The mesh's -Y end is the narrow wrist; +Y is the fuller elbow.
	forearm.quaternion = Quaternion(Vector3.DOWN, (wrist - elbow).normalized())
	forearm.scale.y = wrist.distance_to(elbow) / 0.34


func _view_wrist_offset(side: String) -> Vector3:
	if side == "Right":
		return Vector3(0.055, -0.047, 0.036) if weapon_id != "melee" else Vector3(0.061, -0.025, 0.046)
	return Vector3(-0.025, -0.048, 0.045)


func get_grip_local_position(side: String) -> Vector3:
	return _right_grip() if side == "Right" else _support_grip


func get_weapon_local_bounds() -> Array[AABB]:
	# Bounds por peça, sem o flash nem os braços. Recursos/triângulos continuam compartilhados.
	_refresh_collision_bounds()
	return _collision_bounds.duplicate()


func _refresh_collision_bounds() -> void:
	if not _bounds_dirty:
		return
	_bounds_dirty = false
	_collision_bounds.clear()
	for part in _model.get_children():
		if not part is MeshInstance3D or part == _flash:
			continue
		if part.has_meta("collision_boxes"):
			for box in part.get_meta("collision_boxes"):
				_collision_bounds.append(box)
		else:
			_collision_bounds.append(part.transform * part.mesh.get_aabb())


func get_body_clearance_offset() -> float:
	return _clearance_offset


func _clear_body(pose: Transform3D) -> Transform3D:
	for volume in _body_volumes:
		var node: Node3D = volume[0]
		var body_box: AABB = node.transform * volume[1] if node != _body else volume[1]
		body_box = body_box.grow(0.007)
		for local_box in _collision_bounds:
			var weapon_box: AABB = pose * local_box
			if weapon_box.intersects(body_box):
				var correction := maxf(0.0, weapon_box.end.z - body_box.position.z + 0.003)
				pose.origin.z -= correction
				_clearance_offset += correction
	return pose


static func _nominal_support_grip(id: String) -> Vector3:
	# O apoio fica no guarda-mão, separado da empunhadura do gatilho.
	if id == "compact_smg": return Vector3(-0.02, -0.075, -0.25)
	id = Weapons.archetype(id)
	var forward := -0.19 if id == "smg" else (-0.27 if id == "shotgun" else -0.24)
	return Vector3(-0.075 if id == "heavy" else -0.045, -0.015, forward)


func _reachable_support(grip: Vector3) -> Vector3:
	var shoulder: Node3D = _arm_nodes.get("LeftShoulder")
	if not is_instance_valid(shoulder):
		return grip
	# A mão desliza sobre o guarda-mão nas inclinações extremas, sem esticar o braço.
	var near_grip := Vector3(minf(grip.x, -0.075), maxf(grip.y, -0.015), -0.025)
	var start := _weapon_in_body * grip - shoulder.position
	var radius_squared := ARM_REACH * ARM_REACH
	if start.length_squared() <= radius_squared:
		return grip
	var offset := _weapon_in_body.basis * (near_grip - grip)
	var a := offset.length_squared()
	var b := 2.0 * start.dot(offset)
	var discriminant := b * b - 4.0 * a * (start.length_squared() - radius_squared)
	if a > 0.000001 and discriminant >= 0.0:
		var fraction := (-b - sqrt(discriminant)) / (2.0 * a)
		if fraction >= 0.0 and fraction <= 1.0:
			return grip.lerp(near_grip, minf(1.0, fraction + 0.001))
	return near_grip


func _update_reload_parts(amount: float) -> void:
	var state := Vector2(amount, _reload_progress)
	if _last_reload_geometry.is_equal_approx(state):
		return
	_last_reload_geometry = state
	_bounds_dirty = true
	for part in _reload_nodes:
		var node_name := str(part.name)
		part.transform = part.get_meta("rest_transform")
		if node_name == "Magazine":
			part.position += Vector3(0.008, -0.075, 0.018) * amount
			part.rotation.z += amount * 0.14
		elif node_name == "Handguard" and weapon_id == "shotgun":
			part.position.z += sin(_reload_progress * PI * 2.0) * 0.025
		elif node_name == "Bolt":
			part.position.z += amount * 0.035
		elif node_name == "FeedCover":
			part.rotation.x -= amount * 0.36


func _bind_mannequin() -> void:
	if is_instance_valid(_mannequin):
		_body = _mannequin.get_node_or_null("Body") as Node3D
		_cache_rig()
		_update_arm_ownership()
		_update_pose()
		_update_processing()


func _update_arm_ownership() -> void:
	if not is_instance_valid(_body) and is_instance_valid(_mannequin):
		_body = _mannequin.get_node_or_null("Body") as Node3D
		_cache_rig()
	var own := _enabled and not _viewmodel and is_instance_valid(_body)
	if own == _arms_owned:
		return
	if not own:
		_restore_arms()
		return
	_arms_owned = true
	if is_instance_valid(_mannequin) and _mannequin.has_method("set_weapon_held"):
		_mannequin.set_weapon_held(true)
	# AnimationPlayer evaluates at priority0, weapon IK at10, and the
	# avatar compositor at20. Ownership belongs to this actor's final pose;
	# shared immutable clips must never have their track flags changed.


func _restore_arms() -> void:
	if not _arms_owned:
		return
	_arms_owned = false
	if is_instance_valid(_mannequin) and _mannequin.has_method("set_weapon_held"):
		_mannequin.set_weapon_held(false)
	_animation_tracks.clear()
	if is_instance_valid(_mannequin):
		var animation_player := _mannequin.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if animation_player != null and animation_player.is_inside_tree():
			animation_player.advance(0.0)


func _pose_arm(side: String, grip: Vector3) -> void:
	var shoulder: Node3D = _arm_nodes.get(side + "Shoulder")
	if not is_instance_valid(shoulder):
		return
	var elbow: Node3D = _arm_nodes.get(side + "Elbow")
	if not is_instance_valid(elbow):
		return
	var target: Vector3 = _weapon_in_body * grip
	var offset: Vector3 = target - shoulder.position
	var distance := clampf(offset.length(), 0.04, ARM_REACH)
	var direction := offset.normalized()
	var along := (0.31 * 0.31 - 0.305 * 0.305 + distance * distance) / (2.0 * distance)
	var height := sqrt(maxf(0.31 * 0.31 - along * along, 0.0))
	var bend := Vector3(0.45 if side == "Right" else -0.45, -1.0, 0.45)
	bend = (bend - direction * bend.dot(direction)).normalized()
	var elbow_target: Vector3 = shoulder.position + direction * along + bend * height
	shoulder.quaternion = Quaternion(Vector3.DOWN, (elbow_target - shoulder.position).normalized())
	var lower_direction: Vector3 = shoulder.basis.inverse() * (target - elbow_target).normalized()
	elbow.quaternion = Quaternion(Vector3.DOWN, lower_direction)
	var wrist := elbow.get_node_or_null("Hand") as Node3D
	if wrist != null and not wrist is MeshInstance3D:
		# Gire a palma para a empunhadura/guarda-mão, sem torcer o cotovelo.
		# 0.1.9: a mão de apoio fica sob o guarda-mão com os dedos fechando
		# em volta dele (antes ela pendurava aberta, com os dedos para fora).
		var palm := Basis(Vector3.UP, PI * 0.5) if side == "Right" else Basis.from_euler(Vector3(0.0, -PI * 0.5, -PI * 0.5))
		wrist.basis = (shoulder.basis * elbow.basis).inverse() * _weapon_in_body.basis * palm


func _cache_rig() -> void:
	_arm_nodes.clear()
	_body_volumes.clear()
	if not is_instance_valid(_body):
		return
	for side in ["Left", "Right"]:
		_arm_nodes[side + "Shoulder"] = _body.get_node_or_null(side + "Shoulder")
		_arm_nodes[side + "Elbow"] = _body.get_node_or_null(side + "Shoulder/Elbow")
	for body_name in ["Torso", "Pelvis", "Neck", "Head"]:
		var node := _body.get_node_or_null(body_name) as Node3D
		if node is MeshInstance3D:
			_body_volumes.append([node, node.mesh.get_aabb()])
		elif node != null:
			# As skins têm pivôs com malhas agrupadas. Use seu volume anatômico,
			# sem incluir capuzes/cabelo que não pertencem ao torso ou à cabeça.
			var bounds: AABB = {"Torso": AABB(Vector3(-0.19, -0.23, -0.12), Vector3(0.38, 0.46, 0.24)),
				"Neck": AABB(Vector3(-0.055, -0.06, -0.05), Vector3(0.11, 0.12, 0.10)),
				"Head": AABB(Vector3(-0.095, -0.12, -0.09), Vector3(0.19, 0.24, 0.18))}.get(body_name, AABB())
			_body_volumes.append([node, bounds])
	if not _body.has_node("Pelvis"):
		_body_volumes.append([_body, AABB(Vector3(-0.15, 0.87, -0.10), Vector3(0.30, 0.18, 0.20))])


func _build_weapon() -> void:
	if not is_instance_valid(_model):
		return
	# The last gun exiting releases the cache even if that node is retained.
	_prepare_resources()
	_preload_weapon_sounds()
	var definitions: Array = melee_parts(_melee_skin_id) if weapon_id == "melee" else _shared_meshes[weapon_id]
	for child in _model.get_children():
		child.free()
	_collision_bounds.clear()
	_bounds_dirty = true
	_last_reload_geometry = Vector2(-1, -1)
	_reload_nodes.clear()
	for definition in definitions:
		var part := _part(definition[0], definition[1], definition[2], definition[3], definition[4])
		part.set_meta("rest_transform", part.transform)
		if definition.size() > 5:
			part.set_meta("collision_boxes", definition[5])
		if str(part.name) in ["Magazine", "Handguard", "Bolt", "FeedCover"]:
			_reload_nodes.append(part)
	_muzzle = Marker3D.new()
	_muzzle.name = "Muzzle"
	_muzzle.position = _muzzle_offset(weapon_id)
	_model.add_child(_muzzle)
	_flash = _part("MuzzleFlash", _shared_meshes["flash"], "flash", _muzzle.position, Vector3.ZERO)
	_flash.hide()
	_hands = Node3D.new()
	_hands.name = "FirstPersonHands"
	_model.add_child(_hands)
	for side in ["Right", "Left"]:
		var hand := MeshInstance3D.new()
		hand.name = side + "Hand"
		hand.mesh = _shared_meshes["palm_" + ("right" if side == "Right" else "left") + ("_melee" if weapon_id == "melee" and side == "Right" else "")]
		hand.material_override = _hand_material("hand")
		hand.position = _right_grip() if side == "Right" else _nominal_support_grip(weapon_id)
		hand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hand.visible = side == "Right" or weapon_id != "melee"
		_hands.add_child(hand)
		_build_view_fingers(hand, side)
		if _character_skin_id in ["martin","tuneco"]:
			var glove := MeshInstance3D.new()
			glove.name = "FingerlessGlove"
			glove.mesh = hand.mesh
			glove.scale = Vector3(1.035, 1.035, 1.035)
			glove.material_override = _hand_material("cuff")
			glove.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			hand.add_child(glove)
		var forearm := MeshInstance3D.new()
		forearm.name = side + "Forearm"
		forearm.mesh = _shared_meshes["forearm"]
		forearm.material_override = _hand_material("arm")
		forearm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		forearm.visible = hand.visible
		_hands.add_child(forearm)
		var wrist := MeshInstance3D.new()
		wrist.name = "Wrist"
		wrist.mesh = _shared_meshes["wrist"]
		wrist.position = _view_wrist_offset(side)
		wrist.material_override = _hand_material("hand")
		wrist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hand.add_child(wrist)
		if _character_skin_id in ["mr_shadow","martin","tuneco"]:
			var cuff := MeshInstance3D.new()
			cuff.name = "SleeveCuff"
			cuff.mesh = _shared_meshes["cuff"]
			cuff.position.y = -0.145
			cuff.material_override = _hand_material("cuff")
			cuff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			forearm.add_child(cuff)
		_pose_view_forearm(side)
	_hands.visible = _viewmodel
	_apply_materials()


func _build_view_fingers(hand: MeshInstance3D, side: String) -> void:
	# Every finger has a bent proximal/distal segment. Keep the trigger index
	# separate from the three curled fingers, and the support fingers under the rail.
	if side == "Right" and weapon_id != "melee":
		for i in 4:
			var y := 0.027 - i * 0.021
			var start := Vector3(0.046, y, -0.018)
			var knuckle := Vector3(0.020, y + 0.003, -0.051)
			var tip := Vector3(-0.024, y + 0.001, -0.040)
			if i == 0:
				knuckle = Vector3(0.028, 0.042, -0.060)
				tip = Vector3(0.001, 0.038, -0.071)
			_finger_segment(hand, "Finger%dA" % i, start, knuckle)
			_finger_segment(hand, "Finger%dB" % i, knuckle, tip)
		_finger_segment(hand, "ThumbA", Vector3(0.046, 0.034, 0.035), Vector3(0.015, 0.049, 0.040), 0.014)
		_finger_segment(hand, "ThumbB", Vector3(0.015, 0.049, 0.040), Vector3(-0.023, 0.034, 0.023), 0.013)
	elif side == "Right":
		for i in 4:
			var z := -0.018 + i * 0.022
			_finger_segment(hand, "Finger%dA" % i, Vector3(0.058, 0.012, z), Vector3(0.045, -0.034, z))
			_finger_segment(hand, "Finger%dB" % i, Vector3(0.045, -0.034, z), Vector3(-0.032, -0.044, z))
		_finger_segment(hand, "ThumbA", Vector3(0.051, 0.035, 0.038), Vector3(0.015, 0.046, 0.013), 0.014)
		_finger_segment(hand, "ThumbB", Vector3(0.015, 0.046, 0.013), Vector3(-0.018, 0.036, -0.008), 0.013)
	else:
		for i in 4:
			var z := -0.032 + i * 0.022
			_finger_segment(hand, "Finger%dA" % i, Vector3(0.011, -0.038, z), Vector3(0.069, -0.025, z))
			_finger_segment(hand, "Finger%dB" % i, Vector3(0.069, -0.025, z), Vector3(0.085, 0.019, z))
		_finger_segment(hand, "ThumbA", Vector3(-0.028, -0.015, 0.025), Vector3(-0.027, 0.025, 0.007), 0.014)
		_finger_segment(hand, "ThumbB", Vector3(-0.027, 0.025, 0.007), Vector3(0.0, 0.040, -0.014), 0.013)


func _finger_segment(parent: Node3D, label: String, from: Vector3, to: Vector3, radius: float = 0.011) -> void:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = _shared_meshes["finger"]
	part.position = (from + to) * 0.5
	part.quaternion = Quaternion(Vector3.UP, (to - from).normalized())
	part.scale = Vector3(radius / 0.012, from.distance_to(to), radius / 0.012)
	part.material_override = _hand_material("hand")
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)


static func _offset_mesh(mesh: Mesh, offset: Vector3) -> ArrayMesh:
	var result := ArrayMesh.new()
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in vertices.size(): vertices[i] += offset
	arrays[Mesh.ARRAY_VERTEX] = vertices
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result


static func _profile_mesh(rings: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(rings.size() - 1):
		for j in 12:
			var points: Array[Vector3] = []
			for corner in [[i,j],[i,j+1],[i+1,j],[i+1,j+1]]:
				var ring: Vector3 = rings[corner[0]]
				var angle: float = corner[1] * TAU / 12.0
				points.append(Vector3(cos(angle) * ring.y, ring.x, sin(angle) * ring.z))
			for index in [0,1,2,1,3,2]: st.add_vertex(points[index])
	st.generate_normals()
	return st.commit()


func _part(node_name: String, mesh: Mesh, material_key: String, at: Vector3, angles: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.set_meta("material_key", material_key)
	instance.position = at
	instance.rotation = angles
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_model.add_child(instance)
	return instance


func _apply_materials() -> void:
	if not is_instance_valid(_model):
		return
	_prepare_resources()
	var materials := _shared_view_materials if _viewmodel else _shared_materials
	for child in _model.get_children():
		if child is MeshInstance3D:
			var key: String = str(child.get_meta("material_key"))
			child.material_override = _cosmetic_materials.get(key, materials.get(key, materials["steel"]))
			var quality := str(get_tree().get_meta("graphics_quality", "medium")) if is_inside_tree() else "medium"
			child.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if not _viewmodel and child != _flash and quality in ["high", "ultra"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _muzzle_offset(id: String) -> Vector3:
	var lengths := {"rifle": -0.62, "smg": -0.40, "shotgun": -0.76, "sniper": -0.94, "heavy": -0.73, "melee": -0.40,
		"dmr": -0.80, "tactical_shotgun": -0.76, "compact_smg": -0.40}
	return Vector3(0.0, 0.09, float(lengths[id]))


static func _prepare_resources() -> void:
	if not _shared_meshes.is_empty():
		return
	_shared_materials["body"] = _material(Color(0.25, 0.39, 0.55), 0.48, 0.42)
	_shared_materials["smg"] = _material(Color(0.16, 0.49, 0.52), 0.40, 0.40)
	_shared_materials["shotgun"] = _material(Color(0.65, 0.26, 0.11), 0.18, 0.53)
	_shared_materials["sniper"] = _material(Color(0.37, 0.29, 0.57), 0.42, 0.40)
	_shared_materials["heavy"] = _material(Color(0.36, 0.43, 0.19), 0.40, 0.48)
	_shared_materials["dmr"] = _material(Color(0.13, 0.42, 0.52), 0.55, 0.36)
	_shared_materials["tactical_shotgun"] = _material(Color(0.20, 0.21, 0.24), 0.50, 0.44)
	_shared_materials["compact_smg"] = _material(Color(0.42, 0.55, 0.18), 0.35, 0.45)
	_shared_materials["accent_red"] = _material(Color(0.78, 0.16, 0.14), 0.30, 0.40)
	_shared_materials["lens"] = _material(Color(0.25, 0.75, 0.95), 0.10, 0.10)
	_shared_materials["lens"].emission_enabled = true
	_shared_materials["lens"].emission = Color(0.10, 0.35, 0.45)
	_shared_materials["grip"] = _material(Color(0.59, 0.41, 0.23), 0.0, 0.83)
	_shared_materials["metal"] = _material(Color(0.12, 0.16, 0.20), 0.80, 0.32)
	_shared_materials["steel"] = _material(Color(0.54, 0.65, 0.70), 0.85, 0.28)
	_shared_materials["rubber"] = _material(Color(0.055, 0.067, 0.077), 0.0, 0.92)
	_shared_materials["brass"] = _material(Color(0.69, 0.49, 0.17), 0.72, 0.35)
	_shared_materials["blade"] = _material(Color(0.75, 0.85, 0.88), 0.82, 0.25)
	_shared_materials["blade"].cull_mode = BaseMaterial3D.CULL_BACK
	_shared_materials["white"] = _material(Color(0.95, 0.96, 0.97))
	_shared_materials["glow"] = _material(Color(0.20, 0.85, 1.0), 0.10, 0.30)
	_shared_materials["glow"].emission_enabled = true
	_shared_materials["glow"].emission = Color(0.10, 0.62, 0.85)
	_shared_materials["melee_accent"] = _material(Color(0.95, 0.42, 0.10), 0.45, 0.32)
	_shared_materials["melee_accent"].emission_enabled = true
	_shared_materials["melee_accent"].emission = Color(0.30, 0.10, 0.02)
	var flash_material := _material(Color.WHITE)
	flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_material.vertex_color_use_as_albedo = true
	flash_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shared_materials["flash"] = flash_material
	for key in _shared_materials:
		# Profundidade permanece ativa inclusive no viewmodel, para peças corretas.
		_shared_view_materials[key] = _shared_materials[key]
	_shared_meshes["flash"] = _flash_mesh()
	# Shared geometry, instance-owned skin materials. Elliptical rings give a
	# rounded elbow, forearm muscle and tapered wrist instead of a stretched rod.
	_shared_meshes["forearm"] = _profile_mesh([
		Vector3(-0.17, 0.032, 0.030), Vector3(-0.125, 0.037, 0.034),
		Vector3(-0.04, 0.052, 0.044), Vector3(0.075, 0.064, 0.054),
		Vector3(0.145, 0.060, 0.051), Vector3(0.17, 0.050, 0.045)])
	_shared_meshes["cuff"] = _profile_mesh([Vector3(-0.016, 0.036, 0.034), Vector3(0.016, 0.041, 0.037)])
	_shared_meshes["wrist"] = _profile_mesh([Vector3(-0.03, 0.030, 0.028), Vector3(0.03, 0.033, 0.029)])
	_shared_meshes["palm_right"] = _offset_mesh(_beveled_box(Vector3(0.042, 0.082, 0.068)), Vector3(0.054, -0.005, 0.012))
	_shared_meshes["palm_right_melee"] = _offset_mesh(_beveled_box(Vector3(0.050, 0.068, 0.088)), Vector3(0.056, 0.016, 0.013))
	_shared_meshes["palm_left"] = _offset_mesh(_beveled_box(Vector3(0.070, 0.050, 0.095)), Vector3(-0.016, -0.032, 0.002))
	_shared_meshes["finger"] = _cylinder(0.012, 1.0)
	for id in WEAPON_IDS:
		_shared_meshes[id] = _weapon_parts(id)


## 0.2.1: armas antigas e facas refeitas do zero no Blender (tools/rebirth/build_weapons_021.py).
## As 4 armas da 0.1.9 continuam com o modelo próprio (procedural, abaixo).
const MODELS_021 := {"melee": "knife_classic", "rifle": "rifle", "smg": "smg", "shotgun": "shotgun",
	"sniper": "sniper", "heavy": "heavy"}
const MODEL_DIR_021 := "res://art/weapons_021/"


static func _model_parts(file: String) -> Array:
	var parts: Array = []
	var scene: PackedScene = load(MODEL_DIR_021 + file + ".glb")
	if scene == null:
		push_error("Modelo de arma ausente: " + file)
		return parts
	var root := scene.instantiate()
	var nodes := root.find_children("*", "MeshInstance3D", true, false)
	nodes.sort_custom(func(a, b): return str(a.name) < str(b.name))
	for node in nodes:
		var label := str(node.name)
		var split := label.find("__")
		if split <= 0: continue
		parts.append([label.substr(0, split), node.mesh, label.substr(split + 2), node.position, node.rotation])
	root.free()
	return parts


## Peças da faca equipada: cada visual de faca é um modelo inteiro.
static func melee_parts(skin: String) -> Array:
	_prepare_resources()
	skin = str(Cosmetics.get_melee(skin).id)
	if skin == "classic": return _shared_meshes["melee"]
	var key := "melee:" + skin
	if not _shared_meshes.has(key): _shared_meshes[key] = _merge_details(_model_parts("knife_" + skin))
	return _shared_meshes[key]


static func _weapon_parts(id: String) -> Array:
	if MODELS_021.has(id):
		return _merge_details(_model_parts(str(MODELS_021[id])))
	return _merge_details(_gun_raw_parts(id))


## Peças de uma arma de fogo antes de juntar os detalhes por material.
static func _gun_raw_parts(id: String) -> Array:
	var base := Weapons.archetype(id)
	if base != id: return _variant_parts(id, _gun_raw_parts(base))
	var parts: Array = []
	var body_key := "body" if id == "rifle" else id
	var wide := 0.19 if id == "heavy" else (0.12 if id == "smg" else 0.14)
	var receiver_length := 0.23 if id == "smg" else (0.34 if id == "heavy" else 0.30)
	parts.append(["Receiver", _sculpted_shell(Vector3(wide, 0.20 if id == "heavy" else 0.15, receiver_length), id), body_key, Vector3(0, 0.075, -0.085), Vector3.ZERO])
	parts.append(["Grip", _sculpted_shell(Vector3(0.073, 0.145, 0.075), "pistol_grip"), "grip", Vector3(0, -0.065, 0.0), Vector3(-0.18, 0, 0)])
	var stock_length := 0.095 if id == "smg" else (0.17 if id == "sniper" else 0.14)
	parts.append(["Stock", _sculpted_shell(Vector3(0.092, 0.095, stock_length), "stock"), body_key, Vector3(0, 0.055, 0.085), Vector3.ZERO])
	parts.append(["StockPad", _beveled_box(Vector3(0.108, 0.14, 0.025)), "rubber", Vector3(0, 0.04, 0.09 + stock_length * 0.5), Vector3.ZERO])
	parts.append(["DetailStockTube", _cylinder(0.025, 0.11), "metal", Vector3(0, 0.10, 0.042), Vector3(PI * 0.5, 0, 0)])
	var muzzle := _muzzle_offset(id)
	var guard_length := 0.17 if id == "smg" else (0.25 if id == "shotgun" else (0.35 if id == "sniper" else 0.30))
	var guard_z := -0.21 if id == "smg" else (-0.325 if id == "sniper" else -0.30)
	parts.append(["Handguard", _sculpted_shell(Vector3(wide * 0.88, 0.11 if id == "sniper" else 0.105, guard_length), "pump" if id=="shotgun" else "guard"), "grip" if id == "shotgun" else ("rubber" if id == "sniper" else body_key), Vector3(0, 0.035, guard_z), Vector3.ZERO])
	# The barrel previously started beyond the receiver's nose. A fore-end
	# touching its underside did not connect the actual breech to the action.
	# Build one continuous axial barrel from INSIDE the receiver to the muzzle,
	# seated in a concentric, tapered chamber with real overlapping solid walls.
	var receiver_front := -0.085 - receiver_length * 0.5
	var barrel_start := receiver_front + 0.095
	var bore := 0.025 if id == "shotgun" else 0.016
	var barrel_radius := 0.032 if id == "shotgun" else (0.029 if id == "sniper" else (0.027 if id == "heavy" else 0.023))
	parts.append(["Barrel", _tube(barrel_radius, bore, barrel_start - muzzle.z - 0.025), "metal", Vector3(0, 0.09, (barrel_start + muzzle.z + 0.025) * 0.5), Vector3(PI * 0.5, 0, 0)])
	parts.append(["BarrelSocket", _chamber_mesh(0.055 if id == "heavy" else 0.049, bore, 0.18), "metal", Vector3(0, 0.09, receiver_front - 0.01), Vector3(PI * 0.5, 0, 0)])
	parts.append(["MuzzleBrake", _tube(0.041 if id != "sniper" else 0.037, 0.025 if id == "shotgun" else 0.016, 0.045), "steel", muzzle + Vector3(0, 0, 0.0225), Vector3(PI * 0.5, 0, 0)])
	if id == "shotgun":
		parts.append(["ShellTube", _cylinder(0.025, 0.47), "metal", Vector3(0, 0.018, -0.43), Vector3(PI * 0.5, 0, 0)])
		for z in [-0.11, -0.15, -0.19]:
			parts.append(["DetailShell" + str(z), _cylinder(0.012, 0.063), "brass", Vector3(-0.082, 0.065, z), Vector3.ZERO])
	else:
		var mag_size := Vector3(0.075, 0.195, 0.10)
		if id == "smg":
			mag_size = Vector3(0.05, 0.22, 0.065)
		elif id == "sniper":
			mag_size = Vector3(0.075, 0.115, 0.12)
		elif id == "heavy":
			mag_size = Vector3(0.18, 0.18, 0.22)
		parts.append(["Magazine", _sculpted_shell(mag_size, "box_mag" if id=="heavy" else "curved_mag"), "heavy" if id == "heavy" else "metal", Vector3(0, -0.095, -0.125), Vector3(0.12 if id != "heavy" else 0.0, 0, 0)])
	# Pequenas peças são reunidas por material: detalhes sem dezenas de draw calls.
	for side in [-1.0, 1.0]:
		parts.append(["DetailGuardSide" + str(side), _box(Vector3(0.012, 0.018, 0.105)), "metal", Vector3(side * 0.043, -0.092, -0.067), Vector3.ZERO])
		parts.append(["DetailGuardFront" + str(side), _box(Vector3(0.012, 0.065, 0.018)), "metal", Vector3(side * 0.043, -0.065, -0.115), Vector3.ZERO])
		for z in [-0.08, -0.18]:
			parts.append(["DetailPin" + str(side) + str(z), _cylinder(0.009, 0.008), "steel", Vector3(side * wide * 0.44, 0.065, z), Vector3(0, 0, PI * 0.5)])
		for index in range(3):
			parts.append(["DetailVent" + str(side) + str(index), _box(Vector3(0.008, 0.023, 0.025)), "rubber", Vector3(side * wide * 0.45, 0.055, guard_z - 0.065 + index * 0.052), Vector3.ZERO])
	parts.append(["DetailTrigger", _box(Vector3(0.018, 0.043, 0.019)), "steel", Vector3(0, -0.055, -0.068), Vector3(0.20, 0, 0)])
	parts.append(["DetailPort", _beveled_box(Vector3(0.008, 0.042, 0.09)), "rubber", Vector3(wide * 0.44, 0.095, -0.11), Vector3.ZERO])
	parts.append(["Bolt", _beveled_box(Vector3(0.04, 0.018, 0.035)), "steel", Vector3(wide * 0.44 + 0.018, 0.10, -0.07), Vector3.ZERO])
	parts.append(["DetailBoltStem", _cylinder(0.010, 0.042), "metal", Vector3(wide * 0.40, 0.10, -0.07), Vector3(0, 0, PI * 0.5)])
	if id == "rifle":
		parts.append(["DetailGasBlock", _beveled_box(Vector3(0.060, 0.060, 0.045)), "metal", Vector3(0, 0.105, -0.47), Vector3.ZERO])
		parts.append(["DetailGasTube", _cylinder(0.010, 0.28), "steel", Vector3(0, 0.12, -0.34), Vector3(PI * 0.5, 0, 0)])
	if id == "sniper":
		parts.append(["ScopeTube", _tube(.047, .039, .265, 16), "metal", Vector3(0,.225,-.168), Vector3(PI*.5,0,0)])
		parts.append(["ScopeRail", _beveled_box(Vector3(0.06, 0.07, 0.23)), "metal", Vector3(0, 0.155, -0.12), Vector3.ZERO])
		for z in [-0.30, -0.035]:
			var ring := TorusMesh.new()
			ring.inner_radius = 0.043
			ring.outer_radius = 0.061
			ring.rings = 12
			ring.ring_segments = 6
			parts.append(["ScopeRing" + str(z), ring, "metal", Vector3(0, 0.225, z), Vector3(PI * 0.5, 0, 0)])
		for side in [-1.0, 1.0]:
			parts.append(["DetailScopeSide" + str(side), _beveled_box(Vector3(0.018, 0.025, 0.245)), body_key, Vector3(side * 0.053, 0.225, -0.168), Vector3.ZERO])
		parts.append(["DetailScopeDial", _cylinder(0.025, 0.035), "steel", Vector3(0, 0.267, -0.17), Vector3.ZERO])
	else:
		var sight_y := 0.205 if id == "heavy" else 0.19
		for side in [-1.0, 1.0]:
			parts.append(["RearSight" + str(side), _box(Vector3(0.015, 0.028, 0.022)), "metal", Vector3(side * 0.032, sight_y, -0.005), Vector3.ZERO])
		parts.append(["FrontSight", _box(Vector3(0.013, 0.05, 0.025)), "metal", Vector3(0, sight_y - 0.012, muzzle.z + 0.09), Vector3.ZERO])
		parts.append(["DetailRearRail", _beveled_box(Vector3(0.095, 0.028 if id != "heavy" else 0.025, 0.055)), "metal", Vector3(0, sight_y - 0.027, -0.005), Vector3.ZERO])
		parts.append(["DetailSightBlock", _beveled_box(Vector3(0.032, sight_y - 0.12, 0.034)), "metal", Vector3(0, (sight_y - 0.12) * 0.5 + 0.09, muzzle.z + 0.09), Vector3.ZERO])
	if id == "heavy":
		parts.append(["TopHandle", _beveled_box(Vector3(0.14, 0.025, 0.15)), "rubber", Vector3(0, 0.25, -0.10), Vector3.ZERO])
		# Suportes laterais deixam o canal da mira aberto na primeira pessoa.
		for side in [-1.0, 1.0]:
			for z in [-0.16, -0.04]:
				parts.append(["DetailHandleLeg" + str(side) + str(z), _beveled_box(Vector3(0.018, 0.045, 0.017)), "metal", Vector3(side * 0.052, 0.218, z), Vector3.ZERO])
		parts.append(["HeatShield", _beveled_box(Vector3(0.16, 0.11, 0.20)), body_key, Vector3(0, 0.08, -0.44), Vector3.ZERO])
		parts.append(["FeedCover", _beveled_box(Vector3(0.17, 0.028, 0.27)), body_key, Vector3(0, 0.185, -0.085), Vector3.ZERO])
		for index in range(5):
			parts.append(["DetailAmmo" + str(index), _cylinder(0.012, 0.085), "brass", Vector3(-0.11, 0.035 - index * 0.025, -0.12), Vector3(PI * 0.5, 0, 0)])
	# Refined receiver hardware stays below the sight line and shares the
	# existing detail batches, so every presentation uses the same geometry.
	for side in [-1.0,1.0]:
		parts.append(["DetailReceiverInset"+str(side),_beveled_box(Vector3(.006,.035,.11)),"steel",Vector3(side*wide*.44,.045,-.085),Vector3.ZERO])
		for n in 3:
			parts.append(["DetailGripRib"+str(side)+str(n),_beveled_box(Vector3(.008,.009,.055)),"rubber",Vector3(side*.038,-.075+float(n)*.022,.005),Vector3(-.18,0,0)])
		if id in ["rifle","sniper","heavy"]:
			parts.append(["DetailStockCheek"+str(side),_beveled_box(Vector3(.012,.025,stock_length*.72)),"rubber",Vector3(side*.048,.102,.085),Vector3.ZERO])
	if id=="sniper":
		for side in [-1.0,1.0]:
			parts.append(["DetailFoldedBipod"+str(side),_cylinder(.009,.24),"steel",Vector3(side*.052,.025,-.42),Vector3(PI*.5,0,side*.06)])
	if id in ["rifle","smg"]:
		for n in 4:
			parts.append(["DetailMagazineFlute"+str(n),_beveled_box(Vector3(.006,.13,.008)),"steel",Vector3((.04 if id=="rifle" else .028),-.1,-.16+n*.022),Vector3(.12,0,0)])
	return parts


## 0.1.9: armas novas partem da carcaça da arma base (mesma empunhadura e
## animações), com cor própria e peças que mudam a silhueta.
static func _variant_parts(id: String, base_parts: Array) -> Array:
	var base := Weapons.archetype(id)
	var base_key := "body" if base == "rifle" else base
	var removed: Array = []
	match id:
		"dmr": removed = ["RearSight-1.0", "RearSight1.0", "FrontSight", "DetailRearRail", "DetailSightBlock", "MuzzleBrake", "DetailGasTube", "DetailGasBlock"]
		"tactical_shotgun": removed = ["ShellTube", "DetailShell-0.11", "DetailShell-0.15", "DetailShell-0.19"]
		"compact_smg": removed = ["Stock", "StockPad", "DetailStockTube"]
	var parts: Array = []
	for part in base_parts:
		if str(part[0]) in removed: continue
		var copy: Array = part.duplicate()
		if str(copy[2]) == base_key: copy[2] = id
		if id == "tactical_shotgun" and str(copy[0]) == "Handguard":
			copy[1] = _sculpted_shell(Vector3(0.14 * 0.88, 0.105, 0.25), "guard")
			copy[2] = "rubber"
		parts.append(copy)
	var muzzle := _muzzle_offset(id)
	match id:
		"dmr":
			# Cano longo com freio, luneta curta e carregador reto de 10 tiros.
			var extension_start := _muzzle_offset("rifle").z + 0.02
			parts.append(["BarrelExtension", _tube(0.025, 0.016, extension_start - muzzle.z), "metal", Vector3(0, 0.09, (extension_start + muzzle.z) * 0.5), Vector3(PI * 0.5, 0, 0)])
			parts.append(["MuzzleBrake", _tube(0.036, 0.016, 0.07), "steel", muzzle + Vector3(0, 0, 0.035), Vector3(PI * 0.5, 0, 0)])
			parts.append(["ScopeTube", _tube(.040, .033, .20, 16), "metal", Vector3(0, .225, -.15), Vector3(PI * .5, 0, 0)])
			parts.append(["ScopeRail", _beveled_box(Vector3(0.05, 0.07, 0.20)), "metal", Vector3(0, 0.155, -0.11), Vector3.ZERO])
			# Anel de lente: o centro fica aberto para a mira (ADS) enxergar através da luneta.
			parts.append(["DetailScopeLens", _tube(0.031, 0.025, 0.006, 16), "lens", Vector3(0, 0.225, -0.252), Vector3(PI * 0.5, 0, 0)])
			parts.append(["DetailScopeCap", _tube(0.046, 0.034, 0.03, 16), id, Vector3(0, 0.225, -0.245), Vector3(PI * 0.5, 0, 0)])
			parts.append(["DetailHandguardStripe", _beveled_box(Vector3(0.128, 0.02, 0.24)), "lens", Vector3(0, 0.008, -0.30), Vector3.ZERO])
		"tactical_shotgun":
			# Semiautomática: carregador destacável, mira de ponto vermelho e cano com proteção ventilada.
			parts.append(["Magazine", _sculpted_shell(Vector3(0.07, 0.16, 0.11), "box_mag"), "metal", Vector3(0, -0.09, -0.13), Vector3(0.05, 0, 0)])
			parts.append(["DetailRedDotBase", _beveled_box(Vector3(0.05, 0.03, 0.07)), "metal", Vector3(0, 0.168, -0.07), Vector3.ZERO])
			parts.append(["DetailRedDotHood", _tube(0.03, 0.022, 0.05, 12), id, Vector3(0, 0.205, -0.07), Vector3(PI * 0.5, 0, 0)])
			parts.append(["DetailRedDotLens", _tube(0.022, 0.016, 0.004, 12), "accent_red", Vector3(0, 0.205, -0.096), Vector3(PI * 0.5, 0, 0)])
			for index in range(5):
				parts.append(["DetailBarrelShroud" + str(index), _beveled_box(Vector3(0.075, 0.018, 0.045)), "accent_red" if index % 2 == 0 else "metal", Vector3(0, 0.128, -0.48 - index * 0.06), Vector3.ZERO])
		"compact_smg":
			# Sem coronha, com punho frontal vertical e supressor curto.
			parts.append(["ForeGrip", _sculpted_shell(Vector3(0.05, 0.12, 0.05), "pistol_grip"), "rubber", Vector3(0, -0.035, -0.25), Vector3.ZERO])
			parts.append(["DetailRearCap", _beveled_box(Vector3(0.10, 0.10, 0.03)), "rubber", Vector3(0, 0.075, 0.04), Vector3.ZERO])
			parts.append(["Suppressor", _tube(0.034, 0.016, 0.12, 12), id, muzzle + Vector3(0, 0, -0.04), Vector3(PI * 0.5, 0, 0)])
			parts.append(["DetailSling", _cylinder(0.006, 0.09), "steel", Vector3(0.05, 0.04, 0.02), Vector3(0, 0, PI * 0.5)])
	return parts


static func _merge_details(parts: Array) -> Array:
	var result: Array = []
	var groups: Dictionary = {}
	for part in parts:
		if not str(part[0]).begins_with("Detail"):
			result.append(part)
			continue
		var key: String = part[2]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(part)
	for key in groups:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var bounds: Array[AABB] = []
		var source_triangles := 0
		for part in groups[key]:
			var part_transform := Transform3D(Basis.from_euler(part[4]), part[3])
			tool.append_from(part[1], 0, part_transform)
			var arrays: Array = part[1].surface_get_arrays(0)
			var vertex_count: int = arrays[Mesh.ARRAY_INDEX].size() if arrays[Mesh.ARRAY_INDEX] != null and not arrays[Mesh.ARRAY_INDEX].is_empty() else arrays[Mesh.ARRAY_VERTEX].size()
			source_triangles += floori(float(vertex_count) / 3.0)
			bounds.append(part_transform * part[1].get_aabb())
		var merged := tool.commit()
		merged.set_meta("source_triangles", source_triangles)
		result.append(["Details_" + key, merged, key, Vector3.ZERO, Vector3.ZERO, bounds])
	return result


# Closed section lofts keep every cap and bevel connected. Deforming a mesh's
# already triangulated end caps can fold their fans across an entire receiver.
static func _sculpted_shell(size: Vector3, kind: String) -> ArrayMesh:
	var rings: Array = []
	var sections := [0.0, 0.18, 0.70, 1.0]
	if kind == "pump": sections = [0.0,0.08,0.14,0.22,0.28,0.36,0.42,0.50,0.56,0.64,0.70,0.78,0.84,0.92,1.0]
	for t in sections:
		var z: float = (t - 0.5) * size.z
		var width := size.x * 0.5
		var height := size.y * 0.5
		var rise := 0.0
		match kind:
			"stock":
				width *= lerpf(0.58, 1.0, t)
				height *= lerpf(0.64, 1.0, t)
				rise = size.y * 0.16 * (1.0 - t)
			"guard":
				width *= 0.82 + 0.18 * sin(t * PI)
				height *= 0.82 + 0.18 * sin(t * PI)
			"pump":
				var rib := 0.88 if fmod(t * 12.5, 1.0) < 0.6 else 1.0
				width *= rib
				height *= rib
			"smg":
				width *= lerpf(0.90, 1.0, t)
				height *= lerpf(0.86, 1.0, t)
			"sniper":
				width *= 0.74 + 0.16 * sin(t * PI)
				height *= 0.78 + 0.16 * sin(t * PI)
				rise = size.y * 0.05
			"rifle":
				width *= 0.86 + 0.14 * sin(t * PI)
				height *= 0.78 + 0.22 * sin(t * PI)
				rise = size.y * 0.08 * (1.0-t)
			"shotgun":
				width *= 0.85 + 0.15 * sin(t * PI)
				height *= lerpf(0.78,1.0,t)
				rise = size.y * 0.08 * (1.0-t)
			"heavy":
				width *= 0.92 + 0.08 * sin(t * PI)
				height *= 0.92 + 0.08 * sin(t * PI)
		var cut := minf(width, height) * 0.25
		var ring: Array = []
		for point: Vector2 in [Vector2(-width+cut,-height),Vector2(width-cut,-height),
				Vector2(width,-height+cut),Vector2(width,height-cut),
				Vector2(width-cut,height),Vector2(-width+cut,height),
				Vector2(-width,height-cut),Vector2(-width,-height+cut)]:
			var vertex := Vector3(point.x, point.y + rise, z)
			var y := clampf(point.y / size.y + 0.5, 0.0, 1.0)
			if kind == "curved_mag":
				vertex.z += size.z * 0.28 * pow(1.0-y, 2.0)
				vertex.x *= lerpf(0.84, 1.0, y)
			elif kind == "pistol_grip":
				vertex.x *= lerpf(0.78, 1.0, y)
				vertex.z += size.z * 0.18 * (1.0-y)
			ring.append(vertex)
		rings.append(ring)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in range(rings.size()-1):
		for edge in 8:
			var next := (edge+1)%8
			var a: Vector3 = rings[n][edge]
			var b: Vector3 = rings[n][next]
			var c: Vector3 = rings[n+1][next]
			var d: Vector3 = rings[n+1][edge]
			# The outline is counterclockwise viewed from +Z; Godot fronts are clockwise.
			_surface_triangle(tool, a, d, c)
			_surface_triangle(tool, a, c, b)
	for cap in [0, rings.size()-1]:
		var ring: Array = rings[cap]
		var center := Vector3.ZERO
		for point: Vector3 in ring: center += point
		center /= float(ring.size())
		for edge in 8:
			var next := (edge+1)%8
			if cap == 0: _surface_triangle(tool, center, ring[edge], ring[next])
			else: _surface_triangle(tool, center, ring[next], ring[edge])
	tool.index()
	return tool.commit()


static func _surface_triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	tool.set_normal((c-a).cross(b-a).normalized())
	for vertex in [a,b,c]:
		tool.set_uv(Vector2(vertex.z * 3.0, vertex.y * 4.0))
		tool.add_vertex(vertex)


# A stepped chamber seated in the receiver, tapering toward the fore-end.
# It is a closed annular solid, not an opaque cap hiding a missing connection.
static func _chamber_mesh(radius: float, bore: float, length: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := [Vector2(-length * 0.5, radius * 0.72), Vector2(-length * 0.28, radius * 0.82), Vector2(length * 0.12, radius), Vector2(length * 0.5, radius)]
	for n in 12:
		var a := TAU * float(n) / 12.0
		var b := TAU * float(n + 1) / 12.0
		var r := Vector3(cos(a), 0, sin(a))
		var q := Vector3(cos(b), 0, sin(b))
		for index in range(rings.size() - 1):
			var lower: Vector2 = rings[index]
			var upper: Vector2 = rings[index + 1]
			var p := [r * lower.y + Vector3.UP * lower.x, q * lower.y + Vector3.UP * lower.x, q * upper.y + Vector3.UP * upper.x, r * upper.y + Vector3.UP * upper.x]
			_surface_triangle(tool, p[0], p[1], p[2])
			_surface_triangle(tool, p[0], p[2], p[3])
		var top := Vector3.UP * length * 0.5
		var bottom := -top
		for face in [[r*bore+top,q*bore+top,q*bore+bottom,r*bore+bottom],
				[r*radius+top,q*radius+top,q*bore+top,r*bore+top],
				[r*bore+bottom,q*bore+bottom,q*radius*0.72+bottom,r*radius*0.72+bottom]]:
			_surface_triangle(tool, face[0], face[1], face[2])
			_surface_triangle(tool, face[0], face[2], face[3])
	tool.index()
	return tool.commit()


# A closed annular solid: open optical/muzzle axis, real inner walls and end lips.
static func _tube(radius: float, bore: float, height: float, segments: int = 12) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in segments:
		var a := TAU * float(n) / float(segments)
		var b := TAU * float(n+1) / float(segments)
		var r := Vector3(cos(a), 0, sin(a))
		var q := Vector3(cos(b), 0, sin(b))
		var top := Vector3.UP * height * 0.5
		var bottom := -top
		for face in [[r*radius+bottom,q*radius+bottom,q*radius+top,r*radius+top],
				[r*bore+top,q*bore+top,q*bore+bottom,r*bore+bottom],
				[r*radius+top,q*radius+top,q*bore+top,r*bore+top],
				[r*bore+bottom,q*bore+bottom,q*radius+bottom,r*radius+bottom]]:
			_surface_triangle(tool, face[0], face[1], face[2])
			_surface_triangle(tool, face[0], face[2], face[3])
	tool.index()
	return tool.commit()


static func _beveled_box(size: Vector3) -> ArrayMesh:
	var x := size.x * 0.5
	var y := size.y * 0.5
	var cut := minf(x, y) * 0.28
	var outline := [Vector2(-x + cut, -y), Vector2(x - cut, -y), Vector2(x, -y + cut), Vector2(x, y - cut), Vector2(x - cut, y), Vector2(-x + cut, y), Vector2(-x, y - cut), Vector2(-x, -y + cut)]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(8):
		var a: Vector2 = outline[index]
		var b: Vector2 = outline[(index + 1) % 8]
		for side in [-1.0, 1.0]:
			var z: float = size.z * 0.5 * side
			tool.set_normal(Vector3(0, 0, side))
			for vertex in ([Vector3(0, 0, z), Vector3(a.x, a.y, z), Vector3(b.x, b.y, z)] if side < 0 else [Vector3(0, 0, z), Vector3(b.x, b.y, z), Vector3(a.x, a.y, z)]):
				tool.set_uv(Vector2(vertex.x / size.x + 0.5, vertex.y / size.y + 0.5))
				tool.add_vertex(vertex)
		var normal := Vector3(b.y - a.y, a.x - b.x, 0).normalized()
		tool.set_normal(normal)
		var z := size.z * 0.5
		for vertex in [Vector3(a.x, a.y, -z), Vector3(a.x, a.y, z), Vector3(b.x, b.y, z), Vector3(a.x, a.y, -z), Vector3(b.x, b.y, z), Vector3(b.x, b.y, -z)]:
			tool.set_uv(Vector2(vertex.z / size.z + 0.5, vertex.y / size.y + 0.5))
			tool.add_vertex(vertex)
	# Índices também nas peças chanfradas: append_from mistura-as com primitivas indexadas.
	tool.index()
	return tool.commit()


static func _flash_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	for plane in range(3):
		var plane_basis := Basis(Vector3.UP, PI * 0.5) if plane == 1 else (Basis(Vector3.RIGHT, PI * 0.5) if plane == 2 else Basis.IDENTITY)
		for point in range(12):
			var angle := float(point) * TAU / 12.0
			var next_angle := float(point + 1) * TAU / 12.0
			var radius := 0.12 if point % 2 == 0 else 0.035
			var next_radius := 0.12 if (point + 1) % 2 == 0 else 0.035
			vertices.append(Vector3.ZERO)
			vertices.append(plane_basis * Vector3(cos(angle) * radius, sin(angle) * radius, -0.02))
			vertices.append(plane_basis * Vector3(cos(next_angle) * next_radius, sin(next_angle) * next_radius, -0.02))
			colors.append(Color(1.0, 0.99, 0.78))
			colors.append(Color(1.0, 0.59, 0.08))
			colors.append(Color(1.0, 0.78, 0.19))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func _cylinder(radius: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 1
	return mesh


static func _material(color: Color, metallic: float = 0.0, roughness: float = 0.85) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	material.metallic_specular = 0.5
	material.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	return material
