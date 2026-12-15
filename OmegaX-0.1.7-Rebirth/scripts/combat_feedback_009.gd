class_name CombatFeedback009
extends Node3D
## Efeitos originais reutilizados: números de dano, materialização e eliminação.
## Pools fixos evitam instanciar partículas ou fontes a cada acerto no celular.

const LABEL_COUNT := 16
const LIFE_COUNT := 6
const LABEL_DURATION := 0.90
const LIFE_DURATION := 0.85
const SHARD_COUNT := 12
const SHARD_SHADER: Shader = preload("res://art/lifecycle_shards.gdshader")
const CUE_BANK := {
	"spawn": preload("res://audio/lifecycle/spawn.wav"),
	"death": preload("res://audio/lifecycle/death.wav"),
	"downed": preload("res://audio/lifecycle/downed.wav"),
	"revive": preload("res://audio/lifecycle/revive.wav"),
	"marker": preload("res://audio/lifecycle/marker.wav")
}
var _labels: Array[Label3D] = []
var _label_times := PackedFloat32Array()
var _label_origins := PackedVector3Array()
var _label_amounts := PackedInt32Array()
var _label_headshots := PackedByteArray()
var _label_shields := PackedByteArray()
var _life_nodes: Array[Node3D] = []
var _life_times := PackedFloat32Array()
var _life_kinds: Array[String] = []
var _life_materials: Array[ShaderMaterial] = []
var _next_label := 0
var _next_life := 0
var _voice: AudioStreamPlayer
static var _sounds: Dictionary = {}
static var _live_count := 0
var _last_cue_at := -100.0
var _last_cue_priority := 0
var _last_cue_kind := ""
var _cue_count := 0


func _ready() -> void:
	_live_count += 1
	_label_times.resize(LABEL_COUNT)
	_label_origins.resize(LABEL_COUNT)
	_label_amounts.resize(LABEL_COUNT)
	_label_headshots.resize(LABEL_COUNT)
	_label_shields.resize(LABEL_COUNT)
	for index in LABEL_COUNT:
		var label := Label3D.new()
		label.name = "DamageNumber%d" % index
		label.font_size = 48
		label.outline_size = 10
		label.outline_modulate = Color(0.025, 0.035, 0.08)
		label.pixel_size = 0.009
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = false
		label.double_sided = true
		label.shaded = false
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		label.hide()
		add_child(label)
		_labels.append(label)
	_life_times.resize(LIFE_COUNT)
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.70
	ring_mesh.outer_radius = 0.76
	ring_mesh.rings = 12
	ring_mesh.ring_segments = 4
	var shard_mesh := BoxMesh.new()
	shard_mesh.size = Vector3(0.09, 0.09, 0.09)
	for index in LIFE_COUNT:
		var holder := Node3D.new()
		holder.name = "LifeEffect%d" % index
		holder.set_meta("omega_no_shadow", true)
		add_child(holder)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = Color(0.45, 0.85, 1.0, 0.9)
		var ring := MeshInstance3D.new()
		ring.mesh = ring_mesh
		ring.material_override = material
		ring.position.y = 0.04
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(ring)
		var shards := MultiMeshInstance3D.new()
		shards.name = "LifeShards"
		shards.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shards.custom_aabb = AABB(Vector3(-1.0, -0.1, -1.0), Vector3(2.0, 2.6, 2.0))
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_custom_data = true
		batch.mesh = shard_mesh
		batch.instance_count = SHARD_COUNT
		for piece in SHARD_COUNT:
			batch.set_instance_transform(piece, Transform3D.IDENTITY)
			batch.set_instance_custom_data(piece, Color(float(piece) / float(SHARD_COUNT - 1), 0, 0, 1))
		shards.multimesh = batch
		var shard_material := ShaderMaterial.new()
		shard_material.shader = SHARD_SHADER
		shards.material_override = shard_material
		holder.add_child(shards)
		_life_materials.append(shard_material)
		holder.hide()
		_life_nodes.append(holder)
		_life_kinds.append("")
	_voice = AudioStreamPlayer.new()
	_voice.name = "LifecycleAudio"
	_voice.bus = &"SFX"
	_voice.max_polyphony = 1
	_voice.volume_db = -23.0
	add_child(_voice)
	set_process(false)


func _exit_tree() -> void:
	if is_instance_valid(_voice):
		_voice.stop()
		_voice.stream = null
	_live_count = maxi(0, _live_count - 1)
	if _live_count == 0:
		_sounds.clear()


func emit_damage(at: Vector3, amount: int, headshot: bool = false, kind: String = "normal") -> void:
	if not is_node_ready() or not at.is_finite() or amount <= 0:
		return
	# Vários projéteis no mesmo frame viram um número legível por alvo.
	var index := _next_label
	var merge := false
	for candidate in LABEL_COUNT:
		if _label_times[candidate] > LABEL_DURATION - 0.12 \
				and _label_origins[candidate].distance_squared_to(at) < 0.64:
			index = candidate
			merge = true
			break
	if not merge:
		_next_label = (_next_label + 1) % LABEL_COUNT
		_label_amounts[index] = 0
		_label_headshots[index] = 0
		_label_shields[index] = 0
		_label_origins[index] = at
	_label_amounts[index] += amount
	_label_headshots[index] = 1 if headshot or _label_headshots[index] == 1 else 0
	_label_shields[index] = 1 if kind == "shield" or _label_shields[index] == 1 else 0
	_label_times[index] = LABEL_DURATION
	_labels[index].text = str(_label_amounts[index])
	_labels[index].modulate = Color("bb77ff") if _label_shields[index] == 1 else (Color(1.0, 0.82, 0.23) if _label_headshots[index] == 1 else Color.WHITE)
	_labels[index].global_position = at + Vector3.UP * 0.38
	_labels[index].show()
	set_process(true)


func emit_lifecycle(at: Vector3, kind: String) -> void:
	if not is_node_ready() or not at.is_finite():
		return
	var index := _next_life
	_next_life = (_next_life + 1) % LIFE_COUNT
	_life_times[index] = LIFE_DURATION
	_life_kinds[index] = kind
	var holder := _life_nodes[index]
	holder.global_position = at
	holder.show()
	var ring: MeshInstance3D = holder.get_child(0)
	var material := ring.material_override as StandardMaterial3D
	var effect_color := Color(0.72, 0.43, 1.0, 0.9) if kind == "death" else Color(0.38, 0.88, 1.0, 0.9)
	if kind in ["shield_break", "shield_restore"]:
		effect_color = Color(0.68, 0.28, 1.0, 0.85)
	material.albedo_color = effect_color
	_life_materials[index].set_shader_parameter("effect_color", effect_color)
	_life_materials[index].set_shader_parameter("death_effect", kind == "death")
	_life_materials[index].set_shader_parameter("progress", 0.0)
	for child in holder.get_children():
		child.visible = true
	set_process(true)


func play_cue(kind: String, at: Vector3 = Vector3.INF) -> void:
	if not is_node_ready():
		return
	var now := Time.get_ticks_msec() * 0.001
	var priority := 3 if kind == "marker" else (2 if kind in ["death", "downed"] else 1)
	var interval := 0.12 if kind == "marker" else (0.28 if priority == 2 else 0.42)
	# Muitas materializações no mesmo snapshot mantêm todos os visuais, mas um
	# único acento sonoro. Reações vocais dos zumbis continuam em primeiro plano.
	if now - _last_cue_at < interval and (kind == _last_cue_kind or priority <= _last_cue_priority):
		return
	var attenuation := 0.0
	if at.is_finite():
		var camera := get_viewport().get_camera_3d()
		if camera != null:
			var distance := camera.global_position.distance_to(at)
			if distance > 45.0:
				return
			attenuation = -linear_to_db(maxf(1.0, distance / 8.0))
	_last_cue_at = now
	_last_cue_kind = kind
	_last_cue_priority = priority
	if not _sounds.has(kind):
		_sounds[kind] = _make_cue(kind)
	_voice.volume_db = (-15.0 if kind == "marker" else (-23.0 if priority == 2 else -26.0)) + attenuation
	_voice.stream = _sounds[kind]
	_voice.play()
	_cue_count += 1


static func _make_cue(kind: String) -> AudioStreamWAV:
	# A mesma forma de onda é preparada offline. O primeiro efeito não executa
	# 12 mil amostras e dezenas de milhares de sin() no quadro da partida.
	return CUE_BANK.get(kind, CUE_BANK["spawn"]) as AudioStreamWAV


func _process(delta: float) -> void:
	delta = clampf(delta, 0.0, 0.1)
	var active := false
	for index in LABEL_COUNT:
		if _label_times[index] <= 0.0:
			continue
		_label_times[index] = maxf(0.0, _label_times[index] - delta)
		var progress := 1.0 - _label_times[index] / LABEL_DURATION
		var label := _labels[index]
		label.global_position = _label_origins[index] + Vector3(sin(float(index) * 2.4) * progress * 0.15, 0.38 + progress * 0.80, 0)
		label.scale = Vector3.ONE * (1.0 + 0.30 * exp(-progress * 15.0))
		label.modulate.a = minf(1.0, _label_times[index] / 0.25)
		label.visible = _label_times[index] > 0.0
		active = active or label.visible
	for index in LIFE_COUNT:
		if _life_times[index] <= 0.0:
			continue
		_life_times[index] = maxf(0.0, _life_times[index] - delta)
		var progress := 1.0 - _life_times[index] / LIFE_DURATION
		var holder := _life_nodes[index]
		var ring: MeshInstance3D = holder.get_child(0)
		ring.scale = Vector3.ONE * (0.4 + progress * 1.5)
		var material := ring.material_override as StandardMaterial3D
		material.albedo_color.a = 1.0 - progress
		_life_materials[index].set_shader_parameter("progress", progress)
		holder.visible = _life_times[index] > 0.0
		active = active or holder.visible
	set_process(active)


func clear() -> void:
	for index in LABEL_COUNT:
		_label_times[index] = 0.0
		_labels[index].hide()
	for index in LIFE_COUNT:
		_life_times[index] = 0.0
		_life_nodes[index].hide()
	if is_instance_valid(_voice):
		_voice.stop()
	_last_cue_at = -100.0
	_last_cue_kind = ""
	set_process(false)
