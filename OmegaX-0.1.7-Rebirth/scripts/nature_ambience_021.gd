class_name NatureAmbience021
extends Node3D
## 0.2.1: ambientação da natureza perto do jogador.
##   * Floresta Corrompida: som místico baixinho (zumbido, grilos, brilhos de vaga-lume),
##     faíscas roxas flutuando no ar em volta do jogador e neblina levemente roxa;
##   * florestas normais: som de folhas e passarinhos bem baixo;
##   * árvore de cura: som místico de cura vindo da árvore quando chegamos perto.
## Tudo depende só da posição do jogador (nada é enviado pela rede).

const Layout = preload("res://scripts/world_layout.gd")
const NIGHT_AUDIO: AudioStreamWAV = preload("res://audio/world_021/corrupted_forest_night.wav")
const DAY_AUDIO: AudioStreamWAV = preload("res://audio/world_021/forest_day.wav")
const HEAL_AUDIO: AudioStreamWAV = preload("res://audio/world_021/heal_tree_hum.wav")
const Aura021 = preload("res://scripts/healing_tree_aura_021.gd")
const UPDATE_INTERVAL := 0.2
const CORRUPTED_FADE := 28.0        # metros fora da borda em que o clima místico some
const CORRUPTED_DB := -15.0         # "bem baixo"
const FOREST_DB := -20.0            # "bem baixo"
const HEAL_DB := -6.0
const HEAL_REACH := 30.0
const FOREST_CELL := 16.0
const FOREST_FULL := 10             # árvores em volta (raio ~24 m) para o som ficar no máximo
const MOTES := [28, 48, 72, 96]

var corrupted_weight := 0.0
var forest_weight := 0.0
var heal_distance := INF
var _world: Node3D
var _environment: Node
var _player: Node3D
var _terrain: Node3D
var _atmosphere: Node
var _night: AudioStreamPlayer
var _day: AudioStreamPlayer
var _heal: AudioStreamPlayer3D
var _motes: CPUParticles3D
var _clock := 0.0
var _tree_cells: Dictionary = {}
var _quality := 1


func configure(world: Node3D, environment: Node) -> void:
	_world = world
	_environment = environment
	_player = world.get("player")
	_terrain = world.get("terrain")
	_atmosphere = world.get("atmosphere")
	var level: Variant = world.get("graphics_level")
	_quality = clampi(int(level) if level != null else 1, 0, 3)
	_night = _loop_player("CorruptedForestNight", NIGHT_AUDIO)
	_day = _loop_player("ForestDay", DAY_AUDIO)
	_heal = AudioStreamPlayer3D.new()
	_heal.name = "HealingTreeHum"
	_heal.bus = &"Ambient"
	_heal.stream = _loop(HEAL_AUDIO)
	_heal.volume_db = HEAL_DB
	_heal.unit_size = 6.0
	_heal.max_distance = HEAL_REACH + 4.0
	_heal.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_heal.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	add_child(_heal)
	_motes = _make_motes()
	add_child(_motes)
	_index_trees(world.get("forest"))


func _loop_player(label: String, source: AudioStreamWAV) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = label
	player.bus = &"Ambient"
	player.stream = _loop(source)
	player.volume_db = -80.0
	add_child(player)
	return player


static func _loop(source: AudioStreamWAV) -> AudioStreamWAV:
	var stream := source.duplicate() as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
	return stream


## Grade de contagem de árvores (uma vez): consulta barata da densidade da floresta.
func _index_trees(forest: Variant) -> void:
	_tree_cells.clear()
	if not forest is Object or not (forest as Object).has_method("get_tree_positions"): return
	for at in (forest as Object).call("get_tree_positions"):
		var cell := Vector2i(floori(at.x / FOREST_CELL), floori(at.z / FOREST_CELL))
		_tree_cells[cell] = int(_tree_cells.get(cell, 0)) + 1


func trees_near(at: Vector3) -> int:
	var center := Vector2i(floori(at.x / FOREST_CELL), floori(at.z / FOREST_CELL))
	var total := 0
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			total += int(_tree_cells.get(center + Vector2i(dx, dz), 0))
	return total


## Peso 0..1 do clima da Floresta Corrompida para um ponto (1 dentro, some fora da borda).
static func corrupted_weight_at(at: Vector3) -> float:
	var center := Layout.corrupted_center()
	var offset := Vector2(at.x, at.z) - center
	var edge := Layout.corrupted_radius_at(atan2(offset.y, offset.x))
	return clampf(1.0 - (offset.length() - edge) / CORRUPTED_FADE, 0.0, 1.0)


func _process(delta: float) -> void:
	if not is_instance_valid(_player): return
	_clock += delta
	if _clock >= UPDATE_INTERVAL:
		_clock = 0.0
		_refresh()
	# Volumes deslizam devagar (sem degraus ao entrar/sair).
	var blend := minf(1.0, delta * 1.5)
	_slide(_night, corrupted_weight, CORRUPTED_DB, blend)
	_slide(_day, forest_weight, FOREST_DB, blend)


func _slide(player: AudioStreamPlayer, weight: float, loudest: float, blend: float) -> void:
	var target := loudest + linear_to_db(maxf(weight, 0.0001)) if weight > 0.001 else -80.0
	player.volume_db = lerpf(player.volume_db, target, blend)
	if player.volume_db > -60.0 and not player.playing: player.play()
	elif player.volume_db <= -60.0 and player.playing and weight <= 0.001: player.stop()


func _refresh() -> void:
	var at := _player.global_position
	var ground := float(_terrain.get_height(at.x, at.z)) if is_instance_valid(_terrain) and _terrain.has_method("get_height") else at.y
	# No avião/planando bem alto a ambientação do chão some.
	var low := 1.0 - smoothstep(18.0, 50.0, at.y - ground)
	var indoor := false
	var settlements: Variant = _world.get("settlements") if is_instance_valid(_world) else null
	if settlements is Object and (settlements as Object).has_method("find_interior"):
		indoor = int((settlements as Object).call("find_interior", at)) >= 0
	corrupted_weight = corrupted_weight_at(at) * low
	var density := clampf(float(trees_near(at)) / float(FOREST_FULL), 0.0, 1.0)
	forest_weight = density * low * (1.0 - corrupted_weight) * (0.35 if indoor else 1.0)
	if is_instance_valid(_atmosphere) and _atmosphere.has_method("set_mystic_weight"):
		_atmosphere.set_mystic_weight(corrupted_weight)
	# Faíscas roxas no ar seguem o jogador dentro da Floresta Corrompida.
	_motes.global_position = at + Vector3(0, 1.5, 0)
	_motes.emitting = corrupted_weight > 0.15
	_motes.visible = corrupted_weight > 0.01
	# Som de cura: vem da árvore de cura viva mais próxima.
	heal_distance = INF
	var nearest := Vector3.INF
	if is_instance_valid(_environment) and _environment.has_method("get_healing_fig_positions"):
		for point in _environment.call("get_healing_fig_positions"):
			var distance: float = at.distance_to(point)
			if distance < heal_distance:
				heal_distance = distance
				nearest = point
	if heal_distance <= HEAL_REACH:
		_heal.global_position = nearest + Vector3(0, 4.0, 0)
		if not _heal.playing: _heal.play()
	elif _heal.playing:
		_heal.stop()


func _make_motes() -> CPUParticles3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.18, 0.18)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = Aura021._make_spark_texture()
	material.disable_receive_shadows = true
	quad.material = material
	var particles := CPUParticles3D.new()
	particles.name = "CorruptedAirMotes"
	particles.mesh = quad
	particles.local_coords = false
	particles.amount = MOTES[_quality]
	particles.lifetime = 5.0
	particles.emitting = false
	particles.visible = false
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = Vector3(13.0, 3.0, 13.0)
	particles.direction = Vector3.UP
	particles.spread = 180.0
	particles.gravity = Vector3(0, 0.05, 0)
	particles.initial_velocity_min = 0.05
	particles.initial_velocity_max = 0.35
	particles.scale_amount_min = 0.5
	particles.scale_amount_max = 1.4
	# Pisca como vaga-lume: acende, apaga, acende de novo e some.
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.80, 0.42, 1.0, 0.0))
	ramp.set_color(1, Color(0.60, 0.22, 1.0, 0.0))
	ramp.add_point(0.15, Color(0.92, 0.60, 1.0, 1.0))
	ramp.add_point(0.35, Color(0.70, 0.30, 1.0, 0.15))
	ramp.add_point(0.55, Color(0.95, 0.66, 1.0, 1.0))
	ramp.add_point(0.80, Color(0.66, 0.26, 1.0, 0.4))
	particles.color_ramp = ramp
	particles.visibility_aabb = AABB(Vector3(-16, -6, -16), Vector3(32, 14, 32))
	return particles


func _exit_tree() -> void:
	for player in [_night, _day]:
		if is_instance_valid(player): player.stop()
	if is_instance_valid(_heal): _heal.stop()
	if is_instance_valid(_atmosphere) and _atmosphere.has_method("set_mystic_weight"):
		_atmosphere.set_mystic_weight(0.0)
