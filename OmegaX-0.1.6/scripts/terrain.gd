class_name CartoonTerrain
extends Node3D
## Terreno finito original: campinas, colinas suaves e maciços periféricos.
## A malha e a colisão compartilham os mesmos triângulos da amostragem de altura.

const MAP_SIZE: float = 576.0
const HALF_EXTENT: float = MAP_SIZE * 0.5
# A área cresce 12,5% por lado sem aumentar o orçamento de malha/física.
const GRID_STEP: float = 4.5
const GRID_CELLS: int = 128
const GRID_SAMPLES: int = 129
const CHUNK_SIZE: float = 72.0
const CHUNK_CELLS: int = 16
const CHUNKS_PER_SIDE: int = 8
const WATER_LEVEL: float = 5.2
const WATER_MAX_DEPTH: float = 0.60
const WATER_BANK_WIDTH: float = 18.0
const LAKE_CENTERS: Array[Vector2] = [Vector2(-95.0, 75.0), Vector2(115.0, 85.0)]
const LAKE_RADII: Array[Vector2] = [Vector2(30.0, 23.0), Vector2(32.0, 25.0)]
const RIVER_HALF_WIDTH: float = 7.5
const RIVER_POINTS: Array[Vector2] = [Vector2(-95, 75), Vector2(-73, 60), Vector2(-48, 67), Vector2(-24, 87), Vector2(4, 91), Vector2(29, 78), Vector2(56, 68), Vector2(82, 78), Vector2(115, 85)]
const Coast = preload("res://scripts/coastline_012.gd")

var _heights := PackedFloat32Array()
var _normals := PackedVector3Array()
var _built: bool = false
var _chunk_meshes: Array[MeshInstance3D] = []
var _mountain_routes: Array[PackedVector3Array] = []
var _mountain_routes_built := false


func _ready() -> void:
	set_process(false)
	set_physics_process(false)


func setup(material: Material) -> void:
	_ensure_height_data()
	if _built:
		for visual in _chunk_meshes:
			visual.material_override = material
		return
	_built = true
	for chunk_z in CHUNKS_PER_SIDE:
		for chunk_x in CHUNKS_PER_SIDE:
			_build_chunk(chunk_x, chunk_z, material)
	_build_boundaries()


func get_spawn_position() -> Vector3:
	return Vector3(0.0, get_height(0.0, 0.0) + 0.05, 0.0)


func get_map_half_extent() -> float:
	return HALF_EXTENT


func is_inside_map(x: float, z: float, margin: float = 0.0) -> bool:
	return Coast.contains(x,z,margin)


func get_mesh_triangle_count() -> int:
	return GRID_CELLS * GRID_CELLS * 2 if _built else 0


func get_chunk_count() -> int:
	return _chunk_meshes.size()


func get_water_level(x: float, z: float) -> float:
	if not Coast.contains(x,z): return Coast.OCEAN_Y
	if not is_inside_map(x, z, 12.0) or get_water_signed_distance(x, z) > 0.0:
		return -INF
	return WATER_LEVEL


func get_water_depth(x: float, z: float) -> float:
	var level: float = get_water_level(x, z)
	if not is_finite(level):
		return 0.0
	return maxf(level - get_height(x, z), 0.0)


func is_water(x: float, z: float) -> bool:
	return get_water_depth(x, z) > 0.035


func get_water_signed_distance(x: float, z: float) -> float:
	# A máscara é estável e independente do renderer; serve a áudio e vegetação.
	var point := Vector2(x, z)
	if point.length_squared() < 32.0 * 32.0:
		return INF
	var signed_distance: float = INF
	for index in LAKE_CENTERS.size():
		var radii: Vector2 = LAKE_RADII[index]
		var elliptical: float = ((point - LAKE_CENTERS[index]) / radii).length()
		signed_distance = minf(signed_distance, (elliptical - 1.0) * minf(radii.x, radii.y))
	for index in RIVER_POINTS.size() - 1:
		var from: Vector2 = RIVER_POINTS[index]
		var segment: Vector2 = RIVER_POINTS[index + 1] - from
		var t: float = clampf((point - from).dot(segment) / segment.length_squared(), 0.0, 1.0)
		var distance: float = point.distance_to(from + segment * t) - RIVER_HALF_WIDTH
		signed_distance = minf(signed_distance, distance)
	return signed_distance


func get_height(x: float, z: float) -> float:
	_ensure_height_data()
	var sample_x: float = clampf((x + HALF_EXTENT) / GRID_STEP, 0.0, float(GRID_CELLS))
	var sample_z: float = clampf((z + HALF_EXTENT) / GRID_STEP, 0.0, float(GRID_CELLS))
	var cell_x: int = mini(floori(sample_x), GRID_CELLS - 1)
	var cell_z: int = mini(floori(sample_z), GRID_CELLS - 1)
	var u: float = sample_x - float(cell_x)
	var v: float = sample_z - float(cell_z)
	var a: float = _height_at(cell_x, cell_z)
	var b: float = _height_at(cell_x + 1, cell_z)
	var c: float = _height_at(cell_x, cell_z + 1)
	var d: float = _height_at(cell_x + 1, cell_z + 1)
	if u + v <= 1.0:
		return a + (b - a) * u + (c - a) * v
	return d + (c - d) * (1.0 - u) + (b - d) * (1.0 - v)


func get_normal(x: float, z: float) -> Vector3:
	_ensure_height_data()
	var sample_x: float = clampf((x + HALF_EXTENT) / GRID_STEP, 0.0, float(GRID_CELLS))
	var sample_z: float = clampf((z + HALF_EXTENT) / GRID_STEP, 0.0, float(GRID_CELLS))
	var cell_x: int = mini(floori(sample_x), GRID_CELLS - 1)
	var cell_z: int = mini(floori(sample_z), GRID_CELLS - 1)
	var u: float = sample_x - float(cell_x)
	var v: float = sample_z - float(cell_z)
	var a: Vector3 = _normals[cell_z * GRID_SAMPLES + cell_x]
	var b: Vector3 = _normals[cell_z * GRID_SAMPLES + cell_x + 1]
	var c: Vector3 = _normals[(cell_z + 1) * GRID_SAMPLES + cell_x]
	var d: Vector3 = _normals[(cell_z + 1) * GRID_SAMPLES + cell_x + 1]
	if u + v <= 1.0:
		return (a * (1.0 - u - v) + b * u + c * v).normalized()
	return (d * (u + v - 1.0) + c * (1.0 - u) + b * (1.0 - v)).normalized()


func get_surface_normal(x: float, z: float) -> Vector3:
	return get_normal(x, z)


func is_sandy_surface(x: float, z: float) -> bool:
	# Toda a faixa esculpida da costa é praia; inclua a largura de um tufo.
	# A segunda condição espelha a mistura de areia do shader do próprio chão.
	if Coast.signed_distance(x,z) >= -Coast.INNER_BLEND-1.0: return true
	var shore := smoothstep(220.0,248.0,Vector2(x,z).length())*(1.0-smoothstep(-0.8,3.2,get_height(x,z)))
	return shore >= 0.15


func is_rocky_surface(x: float, z: float) -> bool:
	# Mesma transição de encosta/altitude usada pelo material cartoon do chão.
	# O piso de madeira e os objetos continuam identificados pelos seus colisores.
	return not is_water(x, z) and (get_normal(x, z).y < 0.87 or get_height(x, z) > 32.0)


func _ensure_height_data() -> void:
	if not _heights.is_empty():
		return
	_heights.resize(GRID_SAMPLES * GRID_SAMPLES)
	_normals.resize(GRID_SAMPLES * GRID_SAMPLES)
	for z_index in GRID_SAMPLES:
		for x_index in GRID_SAMPLES:
			var x: float = float(x_index) * GRID_STEP - HALF_EXTENT
			var z: float = float(z_index) * GRID_STEP - HALF_EXTENT
			_heights[z_index * GRID_SAMPLES + x_index] = Coast.apply_height(_landform(x, z),x,z)
	for z_index in GRID_SAMPLES:
		for x_index in GRID_SAMPLES:
			var x0: int = maxi(x_index - 1, 0)
			var x1: int = mini(x_index + 1, GRID_CELLS)
			var z0: int = maxi(z_index - 1, 0)
			var z1: int = mini(z_index + 1, GRID_CELLS)
			var dx: float = (_height_at(x1, z_index) - _height_at(x0, z_index)) / (float(x1 - x0) * GRID_STEP)
			var dz: float = (_height_at(x_index, z1) - _height_at(x_index, z0)) / (float(z1 - z0) * GRID_STEP)
			_normals[z_index * GRID_SAMPLES + x_index] = Vector3(-dx, 1.0, -dz).normalized()


func _height_at(x_index: int, z_index: int) -> float:
	return _heights[z_index * GRID_SAMPLES + x_index]


func _landform(x: float, z: float) -> float:
	# Ondulações largas deixam grandes trechos caminháveis, em vez de ruído fino.
	var rolling: float = 3.8 + sin(x * 0.022 + z * 0.006) * 2.8 + cos(z * 0.027 - x * 0.005) * 2.2
	rolling += sin((x + z) * 0.036) * 1.1
	var hills: float = _hill(x, z, 75.0, -42.0, 62.0, 52.0, 8.0)
	hills += _hill(x, z, -90.0, 32.0, 62.0, 68.0, 11.0)
	hills += _hill(x, z, 55.0, 122.0, 72.0, 58.0, 12.0)
	# Maciços distintos formam montanhas e saddles, mantendo vales entre regiões.
	var mountains: float = _hill(x, z, -98.0, -184.0, 61.0, 51.0, 49.0)
	mountains = maxf(mountains, _hill(x, z, -6.0, -202.0, 59.0, 47.0, 59.0))
	mountains = maxf(mountains, _hill(x, z, 94.0, -175.0, 68.0, 57.0, 44.0))
	mountains = maxf(mountains, _plateau(x, z, 183.0, -20.0, 55.0, 87.0, 35.0))
	mountains = maxf(mountains, _hill(x, z, -181.0, 155.0, 68.0, 65.0, 54.0))
	mountains = maxf(mountains, _hill(x, z, 191.0, 158.0, 74.0, 71.0, 46.0))
	mountains = maxf(mountains, _hill(x, z, 15.0, 216.0, 81.0, 57.0, 30.0))
	var height: float = maxf(rolling + hills + mountains, 0.0)
	# A clareira inicial é plana e liga gradualmente às colinas vizinhas.
	var radius: float = Vector2(x, z).length()
	height *= smoothstep(25.0, 57.0, radius)
	var water_distance: float = get_water_signed_distance(x, z)
	if water_distance <= 0.0:
		# Um leito raso e caminhável: não existe colisão sólida na superfície da água.
		var depth: float = WATER_MAX_DEPTH * (1.0 - smoothstep(-5.0, 0.0, water_distance))
		return WATER_LEVEL - depth
	if water_distance < WATER_BANK_WIDTH:
		var bank_weight: float = 1.0 - smoothstep(0.0, WATER_BANK_WIDTH, water_distance)
		height = lerpf(height, WATER_LEVEL + 0.12, bank_weight)
	return height


func _hill(x: float, z: float, cx: float, cz: float, rx: float, rz: float, height: float) -> float:
	var px: float = (x - cx) / rx
	var pz: float = (z - cz) / rz
	return height * exp(-1.8 * (px * px + pz * pz))


func _plateau(x: float, z: float, cx: float, cz: float, rx: float, rz: float, height: float) -> float:
	var px: float = (x - cx) / rx
	var pz: float = (z - cz) / rz
	var radius: float = sqrt(px * px + pz * pz)
	return height * (1.0 - smoothstep(0.42, 1.30, radius))


func _build_chunk(chunk_x: int, chunk_z: int, material: Material) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var side: int = CHUNK_CELLS + 1
	vertices.resize(side * side)
	normals.resize(side * side)
	uvs.resize(side * side)
	for local_z in side:
		for local_x in side:
			var global_x: int = chunk_x * CHUNK_CELLS + local_x
			var global_z: int = chunk_z * CHUNK_CELLS + local_z
			var index: int = local_z * side + local_x
			vertices[index] = Vector3(float(local_x) * GRID_STEP, _height_at(global_x, global_z), float(local_z) * GRID_STEP)
			normals[index] = _normals[global_z * GRID_SAMPLES + global_x]
			uvs[index] = Vector2(float(global_x) / float(GRID_CELLS), float(global_z) / float(GRID_CELLS))
	for local_z in CHUNK_CELLS:
		for local_x in CHUNK_CELLS:
			var a: int = local_z * side + local_x
			var b: int = a + 1
			var c: int = a + side
			var d: int = c + 1
			# Faces em sentido horário, conforme a convenção de frente do Godot.
			indices.append_array(PackedInt32Array([a, b, c, b, d, c]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var body := StaticBody3D.new()
	body.name = "TerrainChunk_%02d_%02d" % [chunk_x, chunk_z]
	body.position = Vector3(float(chunk_x) * CHUNK_SIZE - HALF_EXTENT, 0.0, float(chunk_z) * CHUNK_SIZE - HALF_EXTENT)
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta(&"surface_type", &"grass")
	body.add_to_group(&"ground")
	add_child(body)
	var visual := MeshInstance3D.new()
	visual.name = "Visual"
	visual.mesh = mesh
	visual.material_override = material
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(visual)
	_chunk_meshes.append(visual)
	var faces := PackedVector3Array()
	faces.resize(indices.size())
	for index in indices.size():
		faces[index] = vertices[indices[index]]
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = shape
	body.add_child(collision)


func _build_boundaries() -> void:
	for index in 4:
		var shape := BoxShape3D.new()
		var along_x: bool = index < 2
		shape.size = Vector3(3.0, 200.0, MAP_SIZE) if along_x else Vector3(MAP_SIZE, 200.0, 3.0)
		var body := StaticBody3D.new()
		body.name = "MapBoundary%d" % index
		body.collision_layer = 1
		body.collision_mask = 2
		var direction: float = -1.0 if index % 2 == 0 else 1.0
		body.position = Vector3(direction * (HALF_EXTENT - 2.0), 80.0, 0.0) if along_x else Vector3(0.0, 80.0, direction * (HALF_EXTENT - 2.0))
		add_child(body)
		var collision := CollisionShape3D.new()
		collision.shape = shape
		body.add_child(collision)


func get_mountain_routes() -> Array[PackedVector3Array]:
	# Rotas sobre o relevo original: não altera alturas, malha nem colisão.
	if _mountain_routes_built:return _mountain_routes
	_mountain_routes_built=true
	_ensure_height_data()
	var grid:=AStarGrid2D.new()
	grid.region=Rect2i(0,0,GRID_SAMPLES,GRID_SAMPLES)
	grid.cell_size=Vector2.ONE*GRID_STEP
	grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for z in GRID_SAMPLES:
		for x in GRID_SAMPLES:
			var world_x:float=x*GRID_STEP-HALF_EXTENT
			var world_z:float=z*GRID_STEP-HALF_EXTENT
			var cell:=Vector2i(x,z)
			var walkable:=is_inside_map(world_x,world_z,8.0) and _normals[z*GRID_SAMPLES+x].y>=.72 and not is_water(world_x,world_z)
			grid.set_point_solid(cell,not walkable)
			if walkable:grid.set_point_weight_scale(cell,1.0+(1.0-_normals[z*GRID_SAMPLES+x].y)*4.0)
	for peak in [Vector2(-98,-184),Vector2(-6,-202),Vector2(94,-175),Vector2(183,-20),Vector2(-181,155),Vector2(191,158),Vector2(15,216)]:
		var foot:Vector2=peak-peak.normalized()*90.0
		var start:=_nearest_route_cell(grid,Vector2i(((foot+Vector2.ONE*HALF_EXTENT)/GRID_STEP).round()))
		var finish:=_nearest_route_cell(grid,Vector2i(((peak+Vector2.ONE*HALF_EXTENT)/GRID_STEP).round()))
		var ids:=grid.get_id_path(start,finish)
		var path:=PackedVector3Array()
		for cell in ids:
			var x:float=cell.x*GRID_STEP-HALF_EXTENT
			var z:float=cell.y*GRID_STEP-HALF_EXTENT
			path.append(Vector3(x,get_height(x,z)+.025,z))
		if path.size()>2:_mountain_routes.append(path)
	return _mountain_routes


func _nearest_route_cell(grid:AStarGrid2D,preferred:Vector2i) -> Vector2i:
	if grid.region.has_point(preferred) and not grid.is_point_solid(preferred):return preferred
	for radius in range(1,16):
		for z in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				if maxi(absi(x),absi(z))!=radius:continue
				var at:=preferred+Vector2i(x,z)
				if grid.region.has_point(at) and not grid.is_point_solid(at):return at
	return preferred
