class_name GrassField
extends Node3D
## Grama opaca em um pool fixo de MultiMeshes; não cria nós enquanto o jogador anda.
## Os índices de célula e as sementes usam coordenadas anteriores ao recentramento.

const CHUNK_SIZE: float = 8.0
const GRID_WIDTH: int = 5
const GRID_RADIUS: int = 2
# Raio garantido mesmo quando o jogador está na borda de uma célula.
const RENDER_DISTANCES := [16.0, 32.0, 48.0, 64.0, 96.0, 128.0]
const GRID_WIDTHS := [5, 9, 13, 17, 13, 17]
const CHUNK_SIZES := [8.0, 8.0, 8.0, 8.0, 16.0, 16.0]
const BLADE_DETAIL: Texture2D = preload("res://art/grass_blade_detail.png")
const CHUNKS_PER_TICK: int = 4
const UNASSIGNED := Vector2i(2147483647, 2147483647)
const GRASS_SHADER: Shader = preload("res://art/grass_blades.gdshader")
const GRASS_SHADER_LITE: Shader = preload("res://art/grass_blades_lite.gdshader")
const NOISE_FBM: Texture2D = preload("res://art/noise_fbm_019.png")

@export var enabled: bool = true:
	set(value):
		enabled = value
		if is_node_ready():
			_apply_enabled()
@export_enum("Baixa", "Média", "Alta", "Muito Alta", "Épica", "Máxima") var distance_quality: int = 0
@export_range(4, 12, 1) var blades_per_side: int = 8
@export_range(0.0, 0.08, 0.005) var wind_strength: float = 0.025

var _player: Node3D
var _terrain: CartoonTerrain
var _chunks: Array[MultiMeshInstance3D] = []
var _chunk_cells: Array[Vector2i] = []
var _chunk_buffers: Array[PackedFloat32Array] = []
var _mesh: ArrayMesh
var _material: ShaderMaterial
var _rng := RandomNumberGenerator.new()
var _world_offset := Vector3.ZERO
var _last_cell: Vector2i = UNASSIGNED
var _last_center := Vector3(INF, 0.0, INF)
var _density_side: int = 8
var _grid_width: int = GRID_WIDTH
var _grid_radius: int = GRID_RADIUS
var _chunk_density_sides: Array[int] = []
var _chunk_has_grass: Array[bool] = []
var _pending_cells: Array[Vector2i] = []
var _first_fill: bool = true
var _chunk_size: float = CHUNK_SIZE
var _quality_level: int = 1
var _exclusion_regions: Array[AABB] = []
var _aerial_view := false
var _cell_cache: Dictionary = {}
var _world_preloaded := false
var _preload_builds := 0
var _runtime_builds := 0
var _arrival_visibility := 1.0
var _last_air_visible := false
var _initial_prepared := false
var _background_keys: Array[Vector3i] = []
var _background_cursor := 0
var _priority_keys: Array[Vector3i] = []
var _prefetch_cell := UNASSIGNED
var _background_active := false
var _background_peak_usec := 0
var _background_builds := 0
var _background_job: Dictionary = {}
var _background_row_peak_usec := 0


func _ready() -> void:
	_apply_enabled()


func configure_quality(profile: String) -> void:
	_quality_level = ["economy", "balanced", "high", "ultra"].find(profile)
	if _quality_level < 0:
		_quality_level = 1
	blades_per_side = [4, 8, 10, 12][_quality_level]
	wind_strength = [0.025, 0.045, 0.065, 0.08][_quality_level]
	if is_instance_valid(_material):
		_material.shader = GRASS_SHADER_LITE if _quality_level == 0 else GRASS_SHADER
		_material.set_shader_parameter("quality_level", float(_quality_level))
		_material.set_shader_parameter("wind_strength", wind_strength)


func set_exclusion_regions(regions: Array) -> void:
	_cell_cache.clear()
	_background_job.clear()
	_prefetch_cell = UNASSIGNED
	_priority_keys.clear()
	_initial_prepared = false
	_background_active = false
	_world_preloaded = false
	_exclusion_regions.clear()
	for region in regions:
		if region is AABB:
			_exclusion_regions.append(region)
	_last_cell = UNASSIGNED
	_chunk_cells.fill(UNASSIGNED)
	_first_fill = true


func get_chunk_size() -> float:
	return _chunk_size


func configure(player: Node3D, terrain: CartoonTerrain = null) -> void:
	_player = player
	if _terrain != terrain:
		_cell_cache.clear()
		_background_job.clear()
		_prefetch_cell = UNASSIGNED
		_priority_keys.clear()
		_initial_prepared = false
		_background_active = false
		_world_preloaded = false
		_terrain = terrain
		_last_cell = UNASSIGNED
		_chunk_cells.fill(UNASSIGNED)
		_first_fill = true
	if is_node_ready():
		_apply_enabled()


func set_aerial_view(value: bool) -> void:
	_aerial_view=value
	_apply_enabled()


func _apply_enabled() -> void:
	if enabled and _chunks.is_empty(): _build_pool()
	set_physics_process(enabled and is_instance_valid(_player))
	visible = enabled and not _aerial_view
	if visible and is_instance_valid(_player): _refresh()


func _physics_process(delta: float) -> void:
	if not enabled or not is_instance_valid(_player): return
	if _initial_prepared:
		_queue_near_priority(_player.global_position)
		_process_background(450)
	var height := _player.global_position.y - (_terrain.get_height(_player.global_position.x,_player.global_position.z) if is_instance_valid(_terrain) else 0.0)
	# Preparar o pool antes do pouso. A grama não nasce toda no primeiro quadro
	# no chão; os buffers já estão em RAM desde a tela de carregamento.
	var air_visible := _aerial_view and height < 55.0
	if _aerial_view and not air_visible:
		visible = false
		_last_air_visible = false
		return
	if air_visible and not _last_air_visible: _arrival_visibility = 0.0
	_last_air_visible = air_visible
	visible = true
	var arriving := _arrival_visibility < 1.0
	_arrival_visibility = move_toward(_arrival_visibility,1.0,delta*0.9)
	_material.set_shader_parameter("arrival_visibility",_arrival_visibility)
	# Durante a chegada, chunks fora do raio atual nem são enviados à GPU.
	if arriving: _last_center = Vector3(INF, 0.0, INF)
	_refresh()


func prepare_initial_data(progress: Callable = Callable()) -> void:
	if _initial_prepared or not enabled or not is_instance_valid(_terrain): return
	# Um pool de destino inicial, em vez de milhões de tuplos da ilha inteira.
	# Casas/árvores/colisões e materiais já estão criados pelo setup do mundo.
	var at := _player.global_position
	if not _terrain.is_inside_map(at.x,at.z,0.0): at = _terrain.get_spawn_position()
	_queue_near_priority(at)
	var total := maxi(1,_priority_keys.size())
	var completed := 0
	var started := Time.get_ticks_usec()
	while not _priority_keys.is_empty():
		var key: Vector3i = _priority_keys.pop_front()
		if not _cell_cache.has(key):
			_cell_cache[key] = _build_cell_data(Vector2i(key.x,key.y),key.z)
			_preload_builds += 1
		completed += 1
		if Time.get_ticks_usec()-started>4000:
			if progress.is_valid():progress.call(float(completed)/total)
			await get_tree().process_frame
			started=Time.get_ticks_usec()
	_initial_prepared = true
	# Only the current view and its next cell need buffers. Filling every
	# density of the entire island during flight delayed the physical frame.
	_background_keys.clear()
	_background_cursor = 0
	_background_active = false
	if progress.is_valid(): progress.call(1.0)


func is_initial_prepared() -> bool:
	return _initial_prepared or not enabled


func _queue_near_priority(at: Vector3) -> void:
	if not is_instance_valid(_terrain) or not _terrain.is_inside_map(at.x,at.z,0.0): return
	var cell := Vector2i(floori((at.x+_world_offset.x)/_chunk_size),floori((at.z+_world_offset.z)/_chunk_size))
	if cell == _prefetch_cell:return
	_prefetch_cell = cell
	if not _background_job.is_empty():
		var key: Vector3i = _background_job.key
		if maxi(absi(key.x-cell.x),absi(key.y-cell.y)) > _grid_radius+4: _background_job.clear()
	_priority_keys.clear()
	var queued: Dictionary = {}
	if not _world_preloaded:
		# Keep a generous resident border around the unchanged render pool.
		# Rebuilding an evicted cell is deterministic, including its wind seed.
		for key: Vector3i in _cell_cache.keys():
			if maxi(absi(key.x-cell.x),absi(key.y-cell.y)) > _grid_radius+4:
				_cell_cache.erase(key)
	for ring in _grid_radius+2:
		for row in range(-ring,ring+1):
			for column in range(-ring,ring+1):
				if maxi(absi(row),absi(column))!=ring:continue
				var coordinate := cell+Vector2i(column,row)
				var key := Vector3i(coordinate.x,coordinate.y,_side_for_ring(mini(ring,_grid_radius)))
				if not _cell_cache.has(key):
					_priority_keys.append(key)
					queued[key] = true
	# Crossing a cell boundary changes density in a narrow ring. Queue those
	# exact next variants after the current pool, rather than all map variants.
	for ring in _grid_radius+2:
		for row in range(-ring,ring+1):
			for column in range(-ring,ring+1):
				if maxi(absi(row),absi(column))!=ring:continue
				var coordinate := cell+Vector2i(column,row)
				for next_ring in [maxi(0,ring-1),mini(_grid_radius,ring+1)]:
					var key := Vector3i(coordinate.x,coordinate.y,_side_for_ring(next_ring))
					if not _cell_cache.has(key) and not queued.has(key):
						_priority_keys.append(key)
						queued[key] = true
	_background_active = not _priority_keys.is_empty() or not _background_job.is_empty()


func _process_background(budget_usec: int) -> void:
	if not _background_active:return
	var started := Time.get_ticks_usec()
	var built := 0
	while Time.get_ticks_usec()-started<budget_usec and built<8:
		if _background_job.is_empty():
			if _priority_keys.is_empty():
				_background_active=false
				break
			var key: Vector3i = _priority_keys.pop_front()
			if _cell_cache.has(key):continue
			_background_job = _begin_cell_data(Vector2i(key.x,key.y),key.z)
			_background_job.key = key
		# A dense 24x24 cell may exceed the frame budget on mobile. Resume
		# one deterministic row at a time; foreground builds can safely share RNG.
		var row_started := Time.get_ticks_usec()
		_build_cell_rows(_background_job,1)
		_background_row_peak_usec = maxi(_background_row_peak_usec,Time.get_ticks_usec()-row_started)
		if int(_background_job.row) >= int(_background_job.side):
			_cell_cache[_background_job.key] = _finish_cell_data(_background_job)
			_background_job.clear()
			_background_builds+=1
			built+=1
	_background_peak_usec=maxi(_background_peak_usec,Time.get_ticks_usec()-started)


func preload_world_data(progress: Callable = Callable()) -> void:
	if _world_preloaded or not enabled or not is_instance_valid(_terrain): return
	var variants: Array[int] = []
	for ring in _grid_radius+1:
		var side := _side_for_ring(ring)
		if not variants.has(side): variants.append(side)
	var edge := ceili(_terrain.get_map_half_extent()/_chunk_size)+1
	var total := (edge*2)*(edge*2)*variants.size()
	var complete := 0
	var started := Time.get_ticks_usec()
	for x in range(-edge,edge):
		for z in range(-edge,edge):
			for side in variants:
				var key := Vector3i(x,z,side)
				if not _cell_cache.has(key):
					_cell_cache[key] = _build_cell_data(Vector2i(x,z),side)
					_preload_builds += 1
				complete += 1
				if Time.get_ticks_usec()-started > 7000:
					if progress.is_valid(): progress.call(float(complete)/float(total))
					await get_tree().process_frame
					started = Time.get_ticks_usec()
	_world_preloaded = true
	if progress.is_valid(): progress.call(1.0)
	# Completar o pool do ponto inicial ainda sob a tela opaca.
	if is_instance_valid(_player):
		_refresh()
		while not _pending_cells.is_empty(): _refresh()


func is_world_preloaded() -> bool:
	return _world_preloaded or not enabled


func get_preload_stats() -> Dictionary:
	var bytes := 0
	for entry in _cell_cache.values(): bytes += (entry.buffer as PackedFloat32Array).size()*4
	return {"ready":is_world_preloaded(),"entries":_cell_cache.size(),"bytes":bytes,"preload_builds":_preload_builds,"runtime_builds":_runtime_builds,"initial_ready":is_initial_prepared(),"background_active":_background_active,"background_builds":_background_builds,"background_peak_usec":_background_peak_usec,"background_row_peak_usec":_background_row_peak_usec}


func _refresh() -> void:
	var center := Vector3(_player.global_position.x, 0.0, _player.global_position.z)
	var center_changed := center != _last_center
	if center_changed:
		_material.set_shader_parameter("grass_center", center)
		_last_center = center
	var cell := Vector2i(
			floori((center.x + _world_offset.x) / _chunk_size),
			floori((center.z + _world_offset.z) / _chunk_size))
	if cell != _last_cell:
		_last_cell = cell
		_pending_cells.clear()
		# Centro primeiro; trocar de célula cancela trabalhos que ficaram para trás.
		for ring in range(_grid_radius + 1):
			for row in range(-ring, ring + 1):
				for column in range(-ring, ring + 1):
					if maxi(absi(row), absi(column)) != ring:
						continue
					var coordinate := cell + Vector2i(column, row)
					var slot: int = _slot_for(coordinate)
					if _chunk_cells[slot] != coordinate or _chunk_density_sides[slot] != _side_for_ring(ring):
						if _chunk_cells[slot] != coordinate:
							_chunks[slot].visible = false
						_pending_cells.append(coordinate)
	# O preset baixo conserva o pool original; níveis maiores distribuem a geração.
	# Na primeira configuração, os 25 chunks próximos já ficam prontos para jogar.
	var budget: int = _pending_cells.size() if _grid_width == GRID_WIDTH else CHUNKS_PER_TICK
	if _first_fill:
		budget = maxi(budget, mini(25, _pending_cells.size()))
		_first_fill = false
	for index in mini(budget, _pending_cells.size()):
		var coordinate: Vector2i = _pending_cells.pop_front()
		var slot: int = _slot_for(coordinate)
		_populate_chunk(_chunks[slot], coordinate)
		_chunk_cells[slot] = coordinate
	if center_changed:
		for index in _chunks.size():
			_update_chunk_visibility(index,center)


func _update_chunk_visibility(index: int, center: Vector3) -> void:
	var chunk := _chunks[index]
	var shown := _chunk_has_grass[index]
	if shown:
		# AABB includes every tuft and its wind displacement. Beyond fade_end
		# every vertex has zero coverage; skipping that draw changes no pixel.
		var bounds: AABB = chunk.multimesh.custom_aabb
		var low := chunk.position + bounds.position
		var high := low + bounds.size
		var dx := maxf(low.x-center.x,maxf(0.0,center.x-high.x))
		var dz := maxf(low.z-center.z,maxf(0.0,center.z-high.z))
		var reach := get_render_distance() * maxf(_arrival_visibility, 0.08)
		shown = dx*dx+dz*dz < reach*reach
	if chunk.visible != shown: chunk.visible = shown


func _slot_for(coordinate: Vector2i) -> int:
	return posmod(coordinate.x, _grid_width) + posmod(coordinate.y, _grid_width) * _grid_width


func _side_for_ring(ring: int) -> int:
	# As células de 16m preservam a densidade por metro perto da câmera.
	var near_side: int = _density_side * roundi(_chunk_size / CHUNK_SIZE)
	var distance: float = float(ring) * _chunk_size
	if distance <= 16.0:
		return near_side
	if distance <= 32.0:
		return maxi(2, near_side / 2)
	if distance <= 64.0:
		return maxi(2, near_side / 4)
	return maxi(2, near_side / 8)


func get_render_distance() -> float:
	return RENDER_DISTANCES[clampi(distance_quality, 0, RENDER_DISTANCES.size() - 1)]


func get_pending_chunk_count() -> int:
	return _pending_cells.size()


func rebase(offset: Vector3) -> void:
	# Chamar depois de deslocar o jogador, no mesmo tick da origem flutuante.
	_world_offset += Vector3(offset.x, 0.0, offset.z)
	for chunk in _chunks:
		chunk.position -= Vector3(offset.x, 0.0, offset.z)
	_last_center = Vector3(INF, 0.0, INF)
	if enabled and not _aerial_view and is_instance_valid(_player):
		_refresh()


func get_active_chunk_count() -> int:
	return _chunks.size() if enabled else 0


func get_total_instance_count() -> int:
	if not enabled:
		return 0
	var count: int = 0
	for chunk in _chunks:
		count += chunk.multimesh.instance_count
	return count


func _build_pool() -> void:
	# A densidade é uma configuração de inicialização, assim como a malha.
	_density_side = clampi(blades_per_side, 4, 12)
	distance_quality = clampi(distance_quality, 0, RENDER_DISTANCES.size() - 1)
	_grid_width = GRID_WIDTHS[distance_quality]
	_chunk_size = CHUNK_SIZES[distance_quality]
	_grid_radius = _grid_width / 2
	_mesh = _build_tuft_mesh()
	_material = ShaderMaterial.new()
	_material.shader = GRASS_SHADER_LITE if _quality_level == 0 else GRASS_SHADER
	_material.set_shader_parameter("blade_detail", BLADE_DETAIL)
	_material.set_shader_parameter("noise_fbm", NOISE_FBM)
	_material.set_shader_parameter("quality_level", float(_quality_level))
	_material.set_shader_parameter("wind_strength", wind_strength)
	_material.set_shader_parameter("fade_start", get_render_distance() * 0.75)
	_material.set_shader_parameter("fade_end", get_render_distance())
	for index in _grid_width * _grid_width:
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.use_custom_data = true
		instances.mesh = _mesh
		# Capacidade fixa; a densidade distante é reduzida ao preencher o chunk.
		instances.instance_count = 4 if distance_quality > 0 else _density_side * _density_side
		# Cada chunk tem bounds próprios; incluem as pontas e o pequeno vento.
		instances.custom_aabb = AABB(Vector3(-0.5, -0.02, -0.5), Vector3(_chunk_size + 1.0, 0.65, _chunk_size + 1.0))
		var chunk := MultiMeshInstance3D.new()
		chunk.name = "GrassChunk%02d" % index
		chunk.multimesh = instances
		chunk.material_override = _material
		chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk.visible = false
		add_child(chunk)
		_chunks.append(chunk)
		_chunk_cells.append(UNASSIGNED)
		_chunk_density_sides.append(2 if distance_quality > 0 else _density_side)
		_chunk_has_grass.append(false)
		var buffer := PackedFloat32Array()
		buffer.resize(instances.instance_count * 16)
		_chunk_buffers.append(buffer)
	_last_cell = UNASSIGNED


func _populate_chunk(chunk: MultiMeshInstance3D, coordinate: Vector2i) -> void:
	chunk.position = Vector3(coordinate.x*_chunk_size,0,coordinate.y*_chunk_size)-_world_offset
	var slot := _slot_for(coordinate)
	var ring := maxi(absi(coordinate.x-_last_cell.x),absi(coordinate.y-_last_cell.y))
	var side := _side_for_ring(ring)
	_chunk_density_sides[slot] = side
	var key := Vector3i(coordinate.x,coordinate.y,side)
	var data: Dictionary
	if _cell_cache.has(key): data = _cell_cache[key]
	else:
		data = _build_cell_data(coordinate,side)
		_cell_cache[key] = data
		# Direct editor scenes and sudden relocations may need a foreground
		# fill; normal travel prepares only the nearby deterministic buffers.
		_runtime_builds += 1
	var buffer: PackedFloat32Array = data.buffer
	if chunk.multimesh.instance_count != side*side: chunk.multimesh.instance_count = side*side
	_chunk_buffers[slot] = buffer
	chunk.multimesh.buffer = buffer
	chunk.multimesh.custom_aabb = data.bounds
	_chunk_has_grass[slot] = bool(data.visible)
	_update_chunk_visibility(slot,_last_center)


func _begin_cell_data(coordinate: Vector2i, side: int) -> Dictionary:
	_rng.seed = int(coordinate.x)*73856093 ^ int(coordinate.y)*19349663 ^ 87311
	var buffer := PackedFloat32Array()
	buffer.resize(side * side * 16)
	return {"coordinate":coordinate,"side":side,"row":0,"rng_state":_rng.state,"buffer":buffer,"bounds":AABB(),"has_bounds":false}


func _build_cell_data(coordinate: Vector2i, side: int) -> Dictionary:
	var job := _begin_cell_data(coordinate,side)
	_build_cell_rows(job,side)
	return _finish_cell_data(job)


func _build_cell_rows(job: Dictionary, rows: int) -> void:
	var coordinate: Vector2i = job.coordinate
	var side: int = job.side
	_rng.state = int(job.rng_state)
	var spacing: float = _chunk_size / float(side)
	var index: int = int(job.row)*side
	var bounds: AABB = job.bounds
	var has_bounds: bool = bool(job.has_bounds)
	var mesh_bounds: AABB = _mesh.get_aabb()
	var buffer: PackedFloat32Array = job.buffer
	var stop := mini(int(job.row)+rows,side)
	for row in range(int(job.row),stop):
		for column in side:
			var position := Vector3(
					(float(column) + _rng.randf_range(0.12, 0.88)) * spacing,
					0.012,
					(float(row) + _rng.randf_range(0.12, 0.88)) * spacing)
			var width: float = _rng.randf_range(0.75, 1.20)
			var height: float = _rng.randf_range(0.78, 1.30)
			var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(width, height, width))
			var world_x: float = float(coordinate.x) * _chunk_size + position.x
			var world_z: float = float(coordinate.y) * _chunk_size + position.z
			var visible_tuft: bool = true
			for exclusion in _exclusion_regions:
				if world_x >= exclusion.position.x - 0.4 and world_x <= exclusion.end.x + 0.4 \
						and world_z >= exclusion.position.z - 0.4 and world_z <= exclusion.end.z + 0.4:
					visible_tuft = false
					break
			if is_instance_valid(_terrain):
				visible_tuft = visible_tuft and _terrain.is_inside_map(world_x, world_z, 0.3)
				visible_tuft = visible_tuft and not _terrain.is_sandy_surface(world_x,world_z)
				if visible_tuft:
					var ground_height: float = _terrain.get_height(world_x, world_z)
					var normal: Vector3 = _terrain.get_normal(world_x, world_z).normalized()
					position.y = ground_height + 0.012
					visible_tuft = normal.y >= 0.80 and ground_height <= 32.0
					visible_tuft = visible_tuft and not _terrain.is_water(world_x, world_z)
					if visible_tuft:
						# Inclinação limitada mantém lâminas legíveis nas colinas.
						var angle: float = acos(clampf(normal.y, -1.0, 1.0))
						if angle > deg_to_rad(35.0):
							normal = Vector3.UP.slerp(normal, deg_to_rad(35.0) / angle)
						basis = Basis(Quaternion(Vector3.UP, normal)) * basis
			if not visible_tuft:
				basis = Basis.IDENTITY.scaled(Vector3.ZERO)
			var transform := Transform3D(basis, position)
			# Layout MultiMesh 3D: três linhas de matriz 3x4 e quatro floats custom.
			# Um upload por chunk evita chamadas individuais para cada tufo.
			var first: int = index * 16
			buffer[first] = basis.x.x
			buffer[first + 1] = basis.y.x
			buffer[first + 2] = basis.z.x
			buffer[first + 3] = position.x
			buffer[first + 4] = basis.x.y
			buffer[first + 5] = basis.y.y
			buffer[first + 6] = basis.z.y
			buffer[first + 7] = position.y
			buffer[first + 8] = basis.x.z
			buffer[first + 9] = basis.y.z
			buffer[first + 10] = basis.z.z
			buffer[first + 11] = position.z
			buffer[first + 12] = _rng.randf()
			buffer[first + 13] = _rng.randf()
			buffer[first + 14] = 0.0
			buffer[first + 15] = 1.0
			if visible_tuft:
				var tuft_bounds: AABB = transform * mesh_bounds
				bounds = bounds.merge(tuft_bounds) if has_bounds else tuft_bounds
				has_bounds = true
			index += 1
	job.row = stop
	job.rng_state = _rng.state
	job.bounds = bounds
	job.has_bounds = has_bounds
	job.buffer = buffer


func _finish_cell_data(job: Dictionary) -> Dictionary:
	var bounds: AABB = job.bounds
	return {"buffer":job.buffer,"bounds":bounds.grow(0.20) if bool(job.has_bounds) else AABB(Vector3.ZERO,Vector3(_chunk_size,0.1,_chunk_size)),"visible":bool(job.has_bounds)}


func tuft_blade_count() -> int:
	return 9 if _quality_level >= 2 else 6


func _build_tuft_mesh() -> ArrayMesh:
	# 0.1.9: touceira cheia de nove lâminas largas espalhadas num raio de ~16 cm.
	# Tufos vizinhos se sobrepõem e formam um tapete contínuo, sem o chão liso
	# aparecendo entre "adesivos" de grama. Lâminas externas mais baixas e
	# inclinadas para fora, centrais mais altas (silhueta arredondada).
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var heights := [0.40, 0.33, 0.36, 0.27, 0.30, 0.24, 0.29, 0.22, 0.26]
	var radii := [0.02, 0.07, 0.08, 0.12, 0.11, 0.15, 0.13, 0.17, 0.16]
	# Mínimo/Equilibrado: 6 lâminas (1/3 menos triângulos), um pouco mais largas
	# para manter a cobertura; Alto/Ultra mantêm as 9.
	var blade_count := tuft_blade_count()
	var width_scale := 1.0 if blade_count >= 9 else 1.22
	for blade in blade_count:
		var around: float = float(blade) * 2.39996
		var height: float = heights[blade]
		var radius: float = radii[blade]
		var lean: float = 0.05 + radius * 0.9
		var offset := Vector3(radius * cos(around), 0.0, radius * sin(around))
		# A lâmina olha para fora da touceira e se curva para longe do centro.
		var rotation := Basis(Vector3.UP, -around + PI * 0.5 + 0.35 * float(blade % 3 - 1))
		var width: float = (0.052 if blade % 2 == 0 else 0.044) * width_scale
		var points: Array[Vector3] = [
			Vector3(-width, 0.0, 0.0),
			Vector3(width, 0.0, 0.0),
			Vector3(-width * 0.78, height * 0.42, lean * 0.22),
			Vector3(width * 0.82, height * 0.42, lean * 0.22),
			Vector3(-width * 0.40, height * 0.78, lean * 0.62),
			Vector3(width * 0.46, height * 0.78, lean * 0.62),
			Vector3(width * 0.05, height, lean * 1.10)]
		var blade_uvs: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(0.1, 0.42), Vector2(0.9, 0.42), Vector2(0.3, 0.78), Vector2(0.7, 0.78), Vector2(0.5, 1)]
		var base: int = vertices.size()
		for vertex in points.size():
			vertices.append(rotation * points[vertex] + offset)
			normals.append(rotation * Vector3(0.0, 0.85, -0.52).normalized())
			uvs.append(blade_uvs[vertex])
		for triangle_index in [0, 1, 2, 1, 3, 2, 2, 3, 4, 3, 5, 4, 4, 5, 6]:
			indices.append(base + triangle_index)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result
