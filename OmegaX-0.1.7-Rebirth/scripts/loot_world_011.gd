class_name LootWorld011
extends Node3D
## Apresentação limitada: itens/chests autoritativos + dois lotes MultiMesh.
## Não sorteia loot nem aplica dano no cliente.

const EventAudio = preload("res://scripts/event_audio_014.gd")
const Catalog = preload("res://scripts/item_catalog_011.gd")
const Models = preload("res://scripts/item_models_011.gd")
const WeaponModels = preload("res://scripts/weapon_models_015.gd")
const Placement = preload("res://scripts/loot_placement_015.gd")
const EnergyShader = preload("res://art/loot_energy_011.gdshader")
const MetalShader = preload("res://art/chest_metal_patch3_015.gdshader")
const ChestModel = preload("res://scripts/chest_model_patch3_015.gd")
const ChestEnergy = preload("res://art/chest_energy_015.gdshader")
const SOUNDS := {
	"chest_opened": preload("res://audio/loot_011/chest_open.wav"),
	"pickup": preload("res://audio/loot_011/pickup.wav"),
	"consume_started": preload("res://audio/loot_011/drink.wav"),
	"consume_completed": preload("res://audio/loot_011/shield_recover.wav"),
	"shield_broken": preload("res://audio/loot_011/shield_break.wav"),
	"grenade_thrown": preload("res://audio/loot_011/grenade_throw.wav"),
	"explosion": preload("res://audio/loot_011/grenade_explode.wav")
}
## 0.1.9: Granada de Impulso tem estouro de ar próprio (sem estilhaços).
const IMPULSE_BURST = preload("res://audio/loot_011/impulse_burst.wav")
const HUM = preload("res://audio/loot_011/chest_hum.wav")
const MEDKIT = preload("res://audio/loot_011/medkit.wav")
const MAX_DROPS := 128
const FX_COUNT := 6
const FX_PIECES := 12
const CHEST_FX_COUNT := 6
const CHEST_SPARKS := 12
const CHEST_FX_DURATION := 0.85
var _player: Node3D
var _observer: Node3D
var _chests: Dictionary = {}
var _drops: Dictionary = {}
var _grenades: Dictionary = {}
var _drop_data: Dictionary = {}
var _moving_drops: Dictionary = {}
var _launch_started: Dictionary = {}
var _grenade_targets: Dictionary = {}
var _glows: MultiMeshInstance3D
var _fx: MultiMeshInstance3D
var _fx_times := PackedFloat32Array()
var _fx_positions := PackedVector3Array()
var _fx_cursor := 0
var _chest_rings: MultiMeshInstance3D
var _chest_sparks: MultiMeshInstance3D
var _chest_times := PackedFloat32Array()
var _chest_origins := PackedVector3Array()
var _chest_cursor := 0
var _played_chest_events: Dictionary = {}
var _voices: Array[AudioStreamPlayer3D] = []
var _voice_cursor := 0
var _time := 0.0
var _server_now := 0.0
var _state_seed := -1
var _since_snapshot := 0.0
var _detail_clock := 0.0
static var _base_mesh: ArrayMesh
static var _lid_mesh: ArrayMesh
static var _metal_material: ShaderMaterial
static var _hum_stream: AudioStreamWAV


func configure(_terrain: Node3D, player: Node3D) -> void:
	_player = player


func set_observer_target(target: Node3D) -> void:
	_observer = target


func _audio_position() -> Vector3:
	if is_instance_valid(_observer): return _observer.global_position
	return _player.global_position if is_instance_valid(_player) else Vector3.ZERO


func _ready() -> void:
	name = "LootWorld011"
	var ring := TorusMesh.new()
	ring.inner_radius = 0.23
	ring.outer_radius = 0.26
	ring.rings = 12
	ring.ring_segments = 3
	_glows = _batch("RarityRings", MAX_DROPS, ring)
	_glows.multimesh.visible_instance_count = 0
	var smoke := SphereMesh.new()
	smoke.radius = 1
	smoke.height = 2
	smoke.radial_segments = 6
	smoke.rings = 3
	_fx = _batch("ExplosionSmokeAndSparks", FX_COUNT * FX_PIECES, smoke)
	_fx.hide()
	_fx_times.resize(FX_COUNT)
	_fx_positions.resize(FX_COUNT)
	var glow_quad := QuadMesh.new()
	glow_quad.size = Vector2.ONE
	_chest_rings = _batch("ChestEnergyRings", CHEST_FX_COUNT, glow_quad)
	_chest_sparks = _batch("ChestEnergySparks", CHEST_FX_COUNT * CHEST_SPARKS, glow_quad)
	for batch in [_chest_rings, _chest_sparks]:
		var energy := ShaderMaterial.new()
		energy.shader = ChestEnergy
		energy.set_shader_parameter("energy_ring", batch == _chest_rings)
		batch.material_override = energy
		batch.hide()
	_chest_times.resize(CHEST_FX_COUNT)
	_chest_origins.resize(CHEST_FX_COUNT)
	for _index in 3:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = &"SFX"
		voice.max_distance = 55.0
		voice.unit_size = 7.0
		voice.max_polyphony = 1
		add_child(voice)
		_voices.append(voice)
	if _hum_stream == null:
		_hum_stream = HUM.duplicate()
		_hum_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		_hum_stream.loop_end = roundi(_hum_stream.get_length() * _hum_stream.mix_rate)


func _batch(label: String, count: int, mesh: Mesh) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-300,-80,-300),Vector3(600,240,600))
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = count
	for index in count:
		batch.set_instance_transform(index,Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO),Vector3.ZERO))
		batch.set_instance_color(index,Color(0,0,0,0))
	node.multimesh = batch
	var material := ShaderMaterial.new()
	material.shader = EnergyShader
	node.material_override = material
	add_child(node)
	return node


func apply_state(state: Dictionary) -> void:
	var next_seed := int(state.get("seed", _state_seed))
	if _state_seed != -1 and next_seed != _state_seed:
		_prune(_drops, {})
		_prune(_chests, {})
		_drop_data.clear()
		_moving_drops.clear()
		_launch_started.clear()
		_played_chest_events.clear()
	_state_seed = next_seed
	_server_now = float(state.get("now", _server_now))
	_since_snapshot = 0.0
	var present: Dictionary = {}
	for value in state.get("chests", []):
		if not value is Dictionary or not value.get("position") is Array: continue
		var id := int(value.get("id", 0))
		present[id] = true
		if not _chests.has(id): _chests[id] = _create_chest(value)
		var node: Node3D = _chests[id]
		node.set_meta("opened", bool(value.get("opened", false)))
		if bool(node.get_meta("fresh", false)):
			(node.get_node("Lid") as Node3D).rotation.x = 1.9 if bool(value.get("opened",false)) else 0.0
			node.set_meta("fresh", false)
	_prune(_chests,present)
	present.clear()
	for value in state.get("drops", []):
		if not value is Dictionary or not value.get("position") is Array: continue
		var id := int(value.get("id", 0))
		var item := str(value.get("item", ""))
		if not Catalog.is_valid(item): continue
		present[id] = true
		if not _drops.has(id):
			var node: Node3D = WeaponModels.create_weapon(item) if Catalog.is_weapon(item) else Models.create_item(item)
			node.set_meta("ground_offset", Placement.ground_transform(item, id).origin.y)
			add_child(node)
			_drops[id] = node
			# A stalled/extrapolated presentation clock must never age a new chest
			# launch past its end. Start once from this snapshot's authoritative age.
			# Existing drops keep their local phase; late joiners receive their age.
			_launch_started[id] = _time - maxf(-0.1, _server_now - float(value.get("born", _server_now)))
		_drop_data[id] = value.duplicate(true)
		_position_drop(id)
	_prune(_drops,present)
	for key in _drop_data.keys():
		if not present.has(key):
			_drop_data.erase(key)
			_moving_drops.erase(key)
			_launch_started.erase(key)
	present.clear()
	for value in state.get("grenades", []):
		if not value is Dictionary or not value.get("position") is Array: continue
		var id := int(value.get("id", 0))
		present[id] = true
		var point := _vector(value.position)
		if not _grenades.has(id):
			var node := Models.create_item("impulse_grenade" if str(value.get("item", "grenade")) == "impulse_grenade" else "grenade")
			node.position = point
			add_child(node)
			_grenades[id] = node
		_grenade_targets[id] = point
	_prune(_grenades,present)
	for key in _grenade_targets.keys():
		if not present.has(key): _grenade_targets.erase(key)
	_refresh_details()


func _prune(nodes: Dictionary, present: Dictionary) -> void:
	for id in nodes.keys():
		if not present.has(id):
			(nodes[id] as Node).queue_free()
			nodes.erase(id)


func _process(delta: float) -> void:
	_time += delta
	_since_snapshot += delta
	for id in _moving_drops.keys(): _position_drop(int(id))
	_detail_clock += delta
	if _detail_clock >= 0.05:
		_detail_clock = 0.0
		_refresh_details()
	for id in _chests:
		var node: Node3D = _chests[id]
		var lid := node.get_node("Lid") as Node3D
		var target := 1.9 if bool(node.get_meta("opened",false)) else 0.0
		if absf(lid.rotation.x-target) > 0.001:
			lid.rotation.x = lerp_angle(lid.rotation.x,target,1.0-exp(-delta*7.0))
	for id in _grenades:
		var node: Node3D = _grenades[id]
		node.position = node.position.lerp(_grenade_targets[id],1.0-exp(-delta*22.0))
		node.rotation += Vector3(2.3,1.2,0.4)*delta
	_update_fx(delta)
	_update_chest_fx(delta)


func _refresh_details() -> void:
	var player_at := _audio_position()
	for id in _chests:
		var node: Node3D = _chests[id]
		var hum := node.get_node("Hum") as AudioStreamPlayer3D
		var audible := not bool(node.get_meta("opened",false)) and node.position.distance_squared_to(player_at) < 14.0*14.0
		if audible and not hum.playing: hum.play()
		elif not audible and hum.playing: hum.stop()
	var index := 0
	for id in _drop_data:
		var data: Dictionary = _drop_data[id]
		var point := _vector(data.position)
		var node: Node3D = _drops[id]
		var near := point.distance_squared_to(player_at) < 75.0*75.0
		node.visible = near
		if index < MAX_DROPS:
			var glow_color: Color = Catalog.COLORS.get(str(data.get("rarity","common")),Color.WHITE)
			glow_color.a = 0.72 if str(data.get("rarity","common")) in ["legendary","mythic"] else 0.42
			_glows.multimesh.set_instance_color(index,glow_color)
			_glows.multimesh.set_instance_transform(index,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE if near else Vector3.ZERO),point-Vector3.UP*0.01))
			index += 1
	_glows.multimesh.visible_instance_count = index


func _position_drop(id: int) -> void:
	var data: Dictionary = _drop_data[id]
	var node: Node3D = _drops[id]
	var point := _vector(data.position)
	var duration := maxf(0.01, float(data.get("duration", 0.65)))
	var age := maxf(0.0, _time - float(_launch_started.get(id, _time)))
	var pose := Placement.ground_transform(str(data.get("item", "")), id)
	if age >= duration:
		node.transform = Transform3D(pose.basis, point + pose.origin)
		_moving_drops.erase(id)
		return
	_moving_drops[id] = true
	var origin := _vector(data.get("origin", data.position))
	var airborne: Vector3
	if data.get("initial_velocity") is Array:
		airborne = origin + _vector(data.initial_velocity) * age + Vector3.DOWN * float(data.get("gravity", 14.0)) * age * age * 0.5
	else:
		var progress := clampf(age / duration, 0, 1)
		airborne = origin.lerp(point, progress) + Vector3.UP * sin(progress * PI) * 0.35
	# Keep the same physical pose and footprint throughout the authoritative arc.
	# Its endpoint is exactly the resting transform, without a last-frame snap.
	node.transform = Transform3D(pose.basis, airborne + pose.origin)


func _mesh_bottom(node: Node3D, transform: Transform3D) -> float:
	var result := INF
	var local := transform * node.transform
	if node is MeshInstance3D and node.mesh != null:
		var bounds: AABB = local * node.mesh.get_aabb()
		result = bounds.position.y
	for child in node.get_children():
		if child is Node3D: result = minf(result, _mesh_bottom(child, local))
	return result if is_finite(result) else 0.0


func _create_chest(data: Dictionary) -> Node3D:
	_build_chest_meshes()
	var chest := StaticBody3D.new()
	chest.name = "MysticChest%d" % int(data.id)
	chest.position = _vector(data.position)
	chest.rotation.y = float(data.get("yaw", 0.0))
	chest.collision_layer = 1
	chest.collision_mask = 0
	chest.set_meta("opened", bool(data.get("opened",false)))
	chest.set_meta("fresh", true)
	chest.set_meta("loot_chest_id", int(data.id))
	var base := MeshInstance3D.new()
	base.mesh = _base_mesh
	base.material_override = _metal_material
	base.visibility_range_end = 100
	base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chest.add_child(base)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0,0.65,0.72)
	shape.shape = box
	shape.position.y = 0.325
	chest.add_child(shape)
	var lid := Node3D.new()
	lid.name = "Lid"
	lid.position = Vector3(0,0.58,0.31)
	chest.add_child(lid)
	var top := MeshInstance3D.new()
	top.mesh = _lid_mesh
	top.material_override = _metal_material
	top.visibility_range_end = 100
	top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lid.add_child(top)
	var hum := AudioStreamPlayer3D.new()
	hum.name = "Hum"
	hum.bus = &"SFX"
	hum.stream = _hum_stream
	hum.volume_db = -30
	hum.unit_size = 3
	hum.max_distance = 14
	chest.add_child(hum)
	add_child(chest)
	return chest


static func _build_chest_meshes() -> void:
	if _base_mesh != null: return
	_base_mesh = ChestModel.base_mesh()
	_lid_mesh = ChestModel.lid_mesh()
	_metal_material = ShaderMaterial.new()
	_metal_material.shader = MetalShader


func play_event(event: Dictionary, local_position: Vector3 = Vector3.ZERO) -> void:
	var kind := str(event.get("kind",""))
	var point := _vector(event.get("position",[local_position.x,local_position.y,local_position.z]))
	if kind == "chest_opened":
		var receipt := str(event.get("event_id", "%d:chest:%d" % [_state_seed, int(event.get("id", 0))]))
		if _played_chest_events.has(receipt): return
		_played_chest_events[receipt] = true
		if _played_chest_events.size() > 256: _played_chest_events.erase(_played_chest_events.keys()[0])
		if _audio_position().distance_squared_to(point) <= 65.0 * 65.0:
			_chest_origins[_chest_cursor] = point + Vector3.UP * 0.7
			_chest_times[_chest_cursor] = CHEST_FX_DURATION
			_chest_cursor = (_chest_cursor + 1) % CHEST_FX_COUNT
			_chest_rings.show()
			_chest_sparks.show()
	if kind == "explosion":
		_fx.show()
		_fx_positions[_fx_cursor] = point
		_fx_times[_fx_cursor] = 1.0
		_fx_cursor = (_fx_cursor+1)%FX_COUNT
	var cue: StringName = &""
	match kind:
		"chest_opened": cue = &"chest_open"
		"pickup": cue = &"item_pickup"
		"drop": cue = &"item_drop"
		"consume_started": cue = &"heal_start" if str(event.get("item","")) == "medkit" else &"shield_start"
		"consume_completed": cue = &"heal_complete" if str(event.get("item","")) == "medkit" else &"shield_complete"
	if cue != &"":
		if _audio_position().distance_squared_to(point) <= 55.0*55.0:
			var key := str(event.get("event_id",""))
			EventAudio.play_at(self,cue,point,key)
		return
	if not SOUNDS.has(kind): return
	if _audio_position().distance_squared_to(point) > 55.0*55.0: return
	var voice := _voices[_voice_cursor]
	_voice_cursor = (_voice_cursor+1)%_voices.size()
	voice.position = point
	voice.stream = MEDKIT if kind == "consume_started" and str(event.get("item","")) == "medkit" else (IMPULSE_BURST if kind == "explosion" and float(event.get("impulse",0.0)) > 0.0 else SOUNDS[kind])
	voice.volume_db = -13.0 if kind == "explosion" else -20.0
	voice.play()


func _update_chest_fx(delta: float) -> void:
	var active := false
	for index in CHEST_FX_COUNT:
		if _chest_times[index] <= 0.0: continue
		_chest_times[index] = maxf(0.0, _chest_times[index] - delta)
		active = active or _chest_times[index] > 0.0
		var progress := 1.0 - _chest_times[index] / CHEST_FX_DURATION
		var opacity := (1.0 - progress) * (1.0 - progress)
		var radius := 0.35 + progress * 2.6
		_chest_rings.multimesh.set_instance_transform(index, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * radius), _chest_origins[index]))
		_chest_rings.multimesh.set_instance_color(index, Color(0.65, 0.23, 1.0, opacity * 0.8))
		for piece in CHEST_SPARKS:
			var angle := float(piece) * 2.399963 + float(index) * 0.3
			var velocity := Vector3(cos(angle) * 1.25, 0.8 + float(piece % 4) * 0.3, sin(angle) * 1.25)
			var at := _chest_origins[index] + velocity * progress + Vector3.DOWN * progress * progress * 0.6
			var size := (0.11 + float(piece % 3) * 0.025) * (1.0 - progress * 0.4)
			_chest_sparks.multimesh.set_instance_transform(index * CHEST_SPARKS + piece, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), at))
			_chest_sparks.multimesh.set_instance_color(index * CHEST_SPARKS + piece, Color(0.76, 0.46, 1.0, opacity))
	if not active:
		_chest_rings.hide()
		_chest_sparks.hide()


func _update_fx(delta: float) -> void:
	var active := false
	for index in FX_COUNT:
		if _fx_times[index] <= 0: continue
		_fx_times[index] = maxf(0,_fx_times[index]-delta)
		active = active or _fx_times[index] > 0
		var progress := 1.0-_fx_times[index]
		for piece in FX_PIECES:
			var phase := float(piece)*2.39996
			var smoke := piece < 5
			var offset := Vector3(cos(phase),0.8+sin(phase*2.0)*0.4,sin(phase))
			offset *= progress*(2.1 if smoke else 4.5)
			var size := (0.2+progress*0.9) if smoke else (0.09*(1.0-progress))
			var color := Color(0.24,0.25,0.29,(1.0-progress)*0.55) if smoke else Color(1.0,0.65,0.18,(1.0-progress)*0.9)
			if _fx_times[index] <= 0: size = 0
			_fx.multimesh.set_instance_transform(index*FX_PIECES+piece,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*size),_fx_positions[index]+offset))
			_fx.multimesh.set_instance_color(index*FX_PIECES+piece,color)
	if not active: _fx.hide()


static func _vector(value: Variant) -> Vector3:
	if value is Vector3: return value
	if value is Array and value.size() >= 3: return Vector3(float(value[0]),float(value[1]),float(value[2]))
	return Vector3.ZERO
