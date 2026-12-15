class_name CartoonForest
extends Node3D
## Bosques estáticos em MultiMeshes, com LOD e um pool limitado de troncos físicos.
## Toda a distribuição e a geometria são geradas uma vez, ao chamar setup().

const TREE_SHADER: Shader = preload("res://art/tree.gdshader")
const TREE_SHADER_LITE: Shader = preload("res://art/tree_lite.gdshader")
const CORRUPTED_SHADER: Shader = preload("res://art/corrupted_tree_020.gdshader")
## 0.2.0: índice visual das árvores místicas da Floresta Corrompida (não muda _varieties).
const CORRUPTED_VISUAL := 3
const Layout = preload("res://scripts/world_layout.gd")
const Controlled = preload("res://scripts/controlled_layout_012.gd")
const BARK_TEXTURE: Texture2D = preload("res://art/tree_bark.png")
const BARK_NORMAL: Texture2D = preload("res://art/tree_bark_normal.png")
const FOLIAGE_TEXTURE: Texture2D = preload("res://art/tree_foliage.png")
const FOLIAGE_NORMAL: Texture2D = preload("res://art/tree_foliage_normal.png")
const BATCH_SIZE: float = 64.0
const TRUNK_POOL_SIZE: int = 32
const TRUNK_UPDATE_INTERVAL: float = 0.25
const REGION_NAMES: Array[StringName] = Layout.FOREST_NAMES
const REGION_CENTERS: Array[Vector2] = Layout.FOREST_CENTERS
const REGION_RADII: Array[Vector2] = Layout.FOREST_RADII

@export_range(80, 1000, 1) var max_trees: int = 780
@export_range(30.0, 110.0, 5.0) var near_distance: float = 45.0
@export_range(120.0, 360.0, 10.0) var far_distance: float = 220.0
@export var trunk_collisions: bool = true
@export_range(15.0, 35.0, 1.0) var trunk_collision_distance: float = 25.0

var _quality_profile: String = "balanced"
var _quality_level: int = 1
var _building_clearings: Array[Rect2] = Layout.get_building_clearings()
var _terrain: CartoonTerrain
var _player: Node3D
var _built: bool = false
var _positions := PackedVector3Array()
var _transforms: Array[Transform3D] = []
var _varieties := PackedInt32Array()
var _scales := PackedFloat32Array()
var _tones := PackedFloat32Array()
var _region_counts: Dictionary = {&"northwest": 0, &"east": 0, &"southwest": 0}
var _material: ShaderMaterial
var _corrupted_material: ShaderMaterial
var _near_meshes: Array[ArrayMesh] = []
var _far_meshes: Array[ArrayMesh] = []
var _batches: Array[MultiMeshInstance3D] = []
var _trunk_bodies: Array[StaticBody3D] = []
var _active_ids := PackedInt32Array()
var _nearest_ids := PackedInt32Array()
var _nearest_distances := PackedFloat32Array()
var _active_trunks: int = 0
var _collision_timer: float = 0.0
var _fig_clearings: Array = []
var _aerial_view := false

# Buffers de construção reutilizados ao combinar os três modelos de árvore.
var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _material_uvs := PackedVector2Array()
var _texture_uvs := PackedVector2Array()
var _tangents := PackedFloat32Array()
var _indices := PackedInt32Array()


func _ready() -> void:
	set_physics_process(false)


func configure_quality(profile: String) -> void:
	_quality_profile = profile if profile in ["economy", "balanced", "high", "ultra"] else "balanced"
	_quality_level = ["economy", "balanced", "high", "ultra"].find(_quality_profile)
	near_distance = [34.0, 55.0, 80.0, 105.0][_quality_level]
	if is_instance_valid(_material):
		_material.shader = TREE_SHADER_LITE if _quality_level == 0 else TREE_SHADER
		_material.set_shader_parameter("quality_level", float(_quality_level))
		_material.set_shader_parameter("wind_strength", [0.06, 0.12, 0.18, 0.24][_quality_level])
	if is_instance_valid(_corrupted_material):
		_corrupted_material.set_shader_parameter("quality_level", float(_quality_level))
	for batch in _batches:
		var near: bool = batch.name.ends_with("_0")
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _quality_level >= 2 and near else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.visibility_range_begin = 0.0 if near else near_distance
		batch.visibility_range_end = near_distance if near else far_distance

	set_aerial_view(_aerial_view)

func set_aerial_view(value: bool) -> void:
	_aerial_view=value
	# 0.2.0 (LOD contínuo, como nos BRs grandes): do céu a ilha inteira aparece com o
	# modelo simples; o modelo próximo continua ligado pela distância da câmera, então
	# ao descer as árvores perto de você ganham detalhe aos poucos, sem uma troca
	# de toda a floresta ao mesmo tempo numa altura fixa.
	for batch in _batches:
		var near: bool=batch.name.ends_with("_0")
		batch.visible=true
		batch.visibility_range_begin=0.0 if near else near_distance
		batch.visibility_range_end=near_distance if near else (1800.0 if value else far_distance)
		batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if near and _quality_level>=2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func get_aerial_triangle_count() -> int:
	var total:=0
	for index in _positions.size():
		var mesh: ArrayMesh=_far_meshes[visual_kind(index)]
		var arrays: Array=mesh.surface_get_arrays(0)
		total+=(arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size()/3
	return total


func set_building_clearings(regions: Array[Rect2]) -> void:
	# Configurar antes de setup; posições físicas nunca dependem do perfil visual.
	if not _built:
		_building_clearings = regions.duplicate()


func setup(terrain: CartoonTerrain) -> void:
	if _built:
		return
	_terrain = terrain
	_fig_clearings=Controlled.reserved_fig_sites(terrain)
	_create_distribution()
	_material = ShaderMaterial.new()
	_material.shader = TREE_SHADER_LITE if _quality_level == 0 else TREE_SHADER
	_material.set_shader_parameter("bark_texture", BARK_TEXTURE)
	_material.set_shader_parameter("bark_normal", BARK_NORMAL)
	_material.set_shader_parameter("foliage_texture", FOLIAGE_TEXTURE)
	_material.set_shader_parameter("foliage_normal", FOLIAGE_NORMAL)
	_material.set_shader_parameter("quality_level", float(_quality_level))
	_material.set_shader_parameter("wind_strength", [0.06, 0.12, 0.18, 0.24][_quality_level])
	# 0.1.7: modelos esculpidos no Blender (tools/rebirth/build_trees_017.py).
	# Os construtores por primitivas continuam como reserva se um .glb faltar.
	_near_meshes = [_tree_mesh("oak", false), _tree_mesh("pine", false), _tree_mesh("birch", false)]
	_far_meshes = [_tree_mesh("oak", true), _tree_mesh("pine", true), _tree_mesh("birch", true)]
	# 0.2.0: árvore mística corrompida (tools/rebirth/build_corrupted_trees_020.py).
	_corrupted_material = ShaderMaterial.new()
	_corrupted_material.shader = CORRUPTED_SHADER
	_corrupted_material.set_shader_parameter("bark_texture", BARK_TEXTURE)
	_corrupted_material.set_shader_parameter("foliage_texture", FOLIAGE_TEXTURE)
	_corrupted_material.set_shader_parameter("quality_level", float(_quality_level))
	_near_meshes.append(_corrupted_mesh(false))
	_far_meshes.append(_corrupted_mesh(true))
	_create_batches()
	if trunk_collisions:
		_create_trunk_pool()
	_built = true
	set_physics_process(trunk_collisions and is_instance_valid(_player))
	if is_instance_valid(_player):
		_update_trunks()


func configure(player: Node3D) -> void:
	_player = player
	set_physics_process(_built and trunk_collisions and is_instance_valid(_player))
	if _built and is_instance_valid(_player):
		_update_trunks()


func get_tree_count() -> int:
	return _positions.size()


func get_tree_positions() -> PackedVector3Array:
	return _positions


func get_region_tree_counts() -> Dictionary:
	return _region_counts.duplicate()


func get_active_trunk_count() -> int:
	return _active_trunks


func get_batch_count() -> int:
	return _batches.size()


func _create_distribution() -> void:
	var rng := RandomNumberGenerator.new()
	var candidates: Array[Dictionary] = []
	var limit: float = minf(_terrain.get_map_half_extent() - 26.0, 230.0)
	for row in range(-32, 33):
		for column in range(-32, 33):
			rng.seed = int(column) * 73856093 ^ int(row) * 19349663 ^ 64117
			var point := Vector2(float(column) * 7.0 + rng.randf_range(-2.1, 2.1),
					float(row) * 7.0 + rng.randf_range(-2.1, 2.1))
			if absf(point.x) > limit or absf(point.y) > limit or point.length() < 38.0:
				continue
			var region: int = -1
			var ellipse_distance: float = INF
			for index in REGION_CENTERS.size():
				var distance: float = ((point - REGION_CENTERS[index]) / REGION_RADII[index]).length()
				if distance < ellipse_distance:
					ellipse_distance = distance
					region = index
			if ellipse_distance >= 1.0 or _is_clearing(point):
				continue
			var probability: float = lerpf(0.98, 0.70, smoothstep(0.65, 1.0, ellipse_distance))
			if rng.randf() > probability:
				continue
			# Clareiras grandes irregulares quebram a distribuição dentro dos bosques.
			var patches: float = 0.5 + 0.5 * sin(point.x * 0.036 + sin(point.y * 0.027)) * sin(point.y * 0.034)
			if patches < 0.10:
				continue
			var height: float = _terrain.get_height(point.x, point.y)
			if not _terrain.is_inside_map(point.x,point.y,8.0) or _terrain.is_water(point.x, point.y):
				continue
			if height > 38.0 or _terrain.get_normal(point.x, point.y).y < 0.84:
				continue
			var variety_roll: float = rng.randf()
			candidates.append({
				"position": Vector3(point.x, height, point.y),
				"region": region,
				"variety": 1 if variety_roll < (0.44 if region == 0 else 0.24) else (2 if variety_roll > 0.85 else 0),
				"scale": rng.randf_range(0.86, 1.30),
				"yaw": rng.randf() * TAU,
				"tone": rng.randf(),
				"priority": rng.randf()
			})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["priority"]) < float(b["priority"]))
	var count: int = mini(clampi(max_trees, 80, 1000), candidates.size())
	for index in count:
		var candidate: Dictionary = candidates[index]
		var at: Vector3 = candidate["position"]
		var size: float = candidate["scale"]
		_positions.append(at)
		_scales.append(size)
		_varieties.append(int(candidate["variety"]))
		_tones.append(float(candidate["tone"]))
		_transforms.append(Transform3D(Basis(Vector3.UP, float(candidate["yaw"])).scaled(Vector3.ONE * size), at))
		var region_name: StringName = REGION_NAMES[int(candidate["region"])]
		_region_counts[region_name] = int(_region_counts[region_name]) + 1


func _is_clearing(point: Vector2) -> bool:
	for center in _fig_clearings:
		if point.distance_to(center)<14.0:return true
	for clearing in _building_clearings:
		if clearing.has_point(point):
			return true
	# Meadow and a winding access corridor retain breathable spaces between woods.
	return point.distance_to(Vector2(-180, -10)) < 30.0 \
			or (absf(point.y - (sin(point.x * 0.018) * 17.0 - 7.0)) < 10.0 and absf(point.x) < 85.0)


func _create_batches() -> void:
	var groups: Dictionary = {}
	for index in _positions.size():
		var at: Vector3 = _positions[index]
		var key := Vector3i(floori(at.x / BATCH_SIZE), floori(at.z / BATCH_SIZE), visual_kind(index))
		var members: PackedInt32Array = groups.get(key, PackedInt32Array())
		members.append(index)
		groups[key] = members
	for group_key in groups:
		var key: Vector3i = group_key
		var members: PackedInt32Array = groups[key]
		var center := Vector3((float(key.x) + 0.5) * BATCH_SIZE, 0.0, (float(key.y) + 0.5) * BATCH_SIZE)
		for member in members:
			center.y += _positions[member].y + 4.0 * _scales[member]
		center.y /= float(members.size())
		for lod in 2:
			var instances := MultiMesh.new()
			instances.transform_format = MultiMesh.TRANSFORM_3D
			instances.use_custom_data = true
			instances.mesh = _near_meshes[key.z] if lod == 0 else _far_meshes[key.z]
			instances.instance_count = members.size()
			var bounds := AABB()
			for local_index in members.size():
				var member: int = members[local_index]
				var local_transform: Transform3D = _transforms[member]
				local_transform.origin -= center
				instances.set_instance_transform(local_index, local_transform)
				instances.set_instance_custom_data(local_index, Color(_tones[member], float(_varieties[member]) * 0.5, 0.0, 1.0))
				var tree_bounds: AABB = (local_transform * instances.mesh.get_aabb()).grow(0.65)
				bounds = tree_bounds if local_index == 0 else bounds.merge(tree_bounds)
			instances.custom_aabb = bounds
			var batch := MultiMeshInstance3D.new()
			batch.name = "Trees_%d_%d_%d_%d" % [key.x, key.y, key.z, lod]
			batch.position = center
			batch.multimesh = instances
			batch.material_override = _corrupted_material if key.z == CORRUPTED_VISUAL else _material
			if key.z == CORRUPTED_VISUAL: batch.add_to_group(&"corrupted_trees")
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _quality_level >= 2 and lod == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			batch.visibility_range_begin = 0.0 if lod == 0 else near_distance
			batch.visibility_range_end = near_distance if lod == 0 else far_distance
			batch.visibility_range_begin_margin = 0.0
			batch.visibility_range_end_margin = 0.0
			add_child(batch)
			_batches.append(batch)


func _create_trunk_pool() -> void:
	var shape := CylinderShape3D.new()
	shape.radius = 0.46
	shape.height = 3.8
	_active_ids.resize(TRUNK_POOL_SIZE)
	_nearest_ids.resize(TRUNK_POOL_SIZE)
	_nearest_distances.resize(TRUNK_POOL_SIZE)
	_active_ids.fill(-1)
	for index in TRUNK_POOL_SIZE:
		var body := StaticBody3D.new()
		body.name = "TrunkCollider%02d" % index
		body.collision_layer = 0
		body.collision_mask = 2
		var collision := CollisionShape3D.new()
		collision.shape = shape
		body.add_child(collision)
		add_child(body)
		_trunk_bodies.append(body)


func _physics_process(delta: float) -> void:
	_collision_timer += delta
	if _collision_timer < TRUNK_UPDATE_INTERVAL:
		return
	_collision_timer = 0.0
	_update_trunks()


func _update_trunks() -> void:
	if _trunk_bodies.is_empty() or not is_instance_valid(_player):
		return
	var count: int = 0
	var player_position: Vector3 = _player.global_position
	var max_distance_squared: float = trunk_collision_distance * trunk_collision_distance
	for tree_index in _positions.size():
		var delta: Vector3 = _positions[tree_index] - player_position
		var distance_squared: float = delta.x * delta.x + delta.z * delta.z
		if distance_squared >= max_distance_squared:
			continue
		var slot: int = mini(count, TRUNK_POOL_SIZE - 1)
		if count == TRUNK_POOL_SIZE and distance_squared >= _nearest_distances[slot]:
			continue
		while slot > 0 and distance_squared < _nearest_distances[slot - 1]:
			_nearest_distances[slot] = _nearest_distances[slot - 1]
			_nearest_ids[slot] = _nearest_ids[slot - 1]
			slot -= 1
		_nearest_distances[slot] = distance_squared
		_nearest_ids[slot] = tree_index
		count = mini(count + 1, TRUNK_POOL_SIZE)
	for slot in TRUNK_POOL_SIZE:
		var tree_index: int = _nearest_ids[slot] if slot < count else -1
		if tree_index == _active_ids[slot]:
			continue
		_active_ids[slot] = tree_index
		var body: StaticBody3D = _trunk_bodies[slot]
		if tree_index < 0:
			body.collision_layer = 0
		else:
			var size: float = _scales[tree_index]
			body.position = _positions[tree_index] + Vector3.UP * (1.9 * size)
			body.scale = Vector3.ONE * size
			body.collision_layer = 1
	_active_trunks = count


func _begin_mesh() -> void:
	_vertices = PackedVector3Array()
	_normals = PackedVector3Array()
	_material_uvs = PackedVector2Array()
	_texture_uvs = PackedVector2Array()
	_tangents = PackedFloat32Array()
	_indices = PackedInt32Array()


func _finish_mesh() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_TEX_UV] = _material_uvs
	arrays[Mesh.ARRAY_TEX_UV2] = _texture_uvs
	arrays[Mesh.ARRAY_TANGENT] = _tangents
	arrays[Mesh.ARRAY_INDEX] = _indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result


func _append_primitive(shape: PrimitiveMesh, transform: Transform3D, leaf: bool) -> void:
	var arrays: Array = shape.surface_get_arrays(0)
	var source_vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var source_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var source_indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var source_uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var source_tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	var first: int = _vertices.size()
	var normal_basis: Basis = transform.basis.inverse().transposed()
	for index in source_vertices.size():
		var at: Vector3 = transform * source_vertices[index]
		_vertices.append(at)
		_normals.append((normal_basis * source_normals[index]).normalized())
		var gradient: float = clampf(at.y / 9.0, 0.0, 1.0)
		# UV.x seleciona tronco/copa; UV.y guarda a altura do gradiente pintado.
		# A paleta fica no shader, sem depender de COLOR ao usar MultiMesh no GLES3.
		_material_uvs.append(Vector2(1.0 if leaf else 0.0, gradient))
		_texture_uvs.append(source_uvs[index])
		var tangent := Vector3(source_tangents[index * 4], source_tangents[index * 4 + 1], source_tangents[index * 4 + 2])
		tangent = (transform.basis * tangent).normalized()
		_tangents.append_array(PackedFloat32Array([tangent.x, tangent.y, tangent.z, source_tangents[index * 4 + 3]]))
	for index in source_indices:
		_indices.append(first + index)


func _append_trunk(from: Vector3, to: Vector3, bottom_radius: float, top_radius: float, sides: int) -> void:
	var cylinder := CylinderMesh.new()
	cylinder.bottom_radius = bottom_radius
	cylinder.top_radius = top_radius
	cylinder.height = from.distance_to(to)
	cylinder.radial_segments = sides
	cylinder.rings = 0
	cylinder.cap_top = false
	cylinder.cap_bottom = false
	var up: Vector3 = (to - from).normalized()
	var right: Vector3 = Vector3.FORWARD.cross(up).normalized()
	var backward: Vector3 = right.cross(up).normalized()
	_append_primitive(cylinder, Transform3D(Basis(right, up, backward), (from + to) * 0.5), false)


func _append_cloud(at: Vector3, size: Vector3, far_lod: bool) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 5 if far_lod else (12 if _quality_level >= 2 else 10)
	sphere.rings = 1 if far_lod else (4 if _quality_level >= 2 else 3)
	_append_primitive(sphere, Transform3D(Basis.IDENTITY.scaled(size), at), true)


## Modelo exibido para a árvore: 0 carvalho, 1 pinheiro, 2 bétula, 3 corrompida.
func visual_kind(index: int) -> int:
	var at: Vector3 = _positions[index]
	return CORRUPTED_VISUAL if Layout.in_corrupted_zone(Vector2(at.x, at.z)) else _varieties[index]


func get_corrupted_tree_count() -> int:
	var total := 0
	for index in _positions.size():
		if visual_kind(index) == CORRUPTED_VISUAL: total += 1
	return total


func _corrupted_mesh(far_lod: bool) -> ArrayMesh:
	var lod := "far" if far_lod or _quality_level == 0 else ("hi" if _quality_level >= 2 else "near")
	var mesh := load_glb_mesh("res://art/models/trees/corrupted_tree_%s.glb" % lod)
	# Reserva: sem o .glb, usa o carvalho (com o material roxo).
	return mesh if mesh != null else _tree_mesh("oak", far_lod)


static func load_glb_mesh(path: String) -> ArrayMesh:
	if not ResourceLoader.exists(path): return null
	var scene := load(path) as PackedScene
	if scene == null: return null
	var root := scene.instantiate()
	var found := root.find_children("*", "MeshInstance3D", true, false)
	var mesh: ArrayMesh = (found[0] as MeshInstance3D).mesh as ArrayMesh if not found.is_empty() else null
	root.free()
	return mesh


func _tree_mesh(kind: String, far_lod: bool) -> ArrayMesh:
	# No perfil Mínimo até a árvore próxima usa a malha leve.
	# Alto/Ultra: copa detalhada; Equilibrado: copa leve; Mínimo: malha distante.
	var lod := "far" if far_lod or _quality_level == 0 else ("hi" if _quality_level >= 2 else "near")
	var path := "res://art/models/trees/tree_%s_%s.glb" % [kind, lod]
	if ResourceLoader.exists(path):
		var scene := load(path) as PackedScene
		if scene != null:
			var root := scene.instantiate()
			var found := root.find_children("*", "MeshInstance3D", true, false)
			var mesh: ArrayMesh = (found[0] as MeshInstance3D).mesh as ArrayMesh if not found.is_empty() else null
			root.free()
			if mesh != null:
				return mesh
	match kind:
		"oak": return _build_oak(far_lod)
		"pine": return _build_pine(far_lod)
	return _build_birch(far_lod)


func _build_oak(far_lod: bool) -> ArrayMesh:
	_begin_mesh()
	if far_lod:
		_append_trunk(Vector3(0, -0.22, 0), Vector3(0.25, 3.8, -0.05), 0.40, 0.20, 6)
		_append_cloud(Vector3(0, 5.7, 0), Vector3(2.7, 2.45, 2.4), true)
		_append_cloud(Vector3(-1.6, 5.1, 0.3), Vector3(1.8, 1.6, 1.8), true)
		_append_cloud(Vector3(1.6, 5.4, -0.25), Vector3(1.8, 1.65, 1.8), true)
	else:
		_append_trunk(Vector3(0, -0.22, 0), Vector3(0.12, 1.8, 0.02), 0.43, 0.31, 8)
		_append_trunk(Vector3(0.12, 1.8, 0.02), Vector3(0.25, 3.6, -0.05), 0.31, 0.20, 8)
		_append_trunk(Vector3(0.20, 2.8, 0), Vector3(-1.35, 4.0, 0.30), 0.22, 0.09, 6)
		_append_trunk(Vector3(0.22, 3.0, 0), Vector3(1.45, 4.2, -0.20), 0.21, 0.08, 6)
		_append_cloud(Vector3(0, 5.3, 0), Vector3(2.4, 1.8, 2.2), false)
		_append_cloud(Vector3(-1.4, 5.0, 0.35), Vector3(1.8, 1.45, 1.8), false)
		_append_cloud(Vector3(1.45, 5.25, -0.25), Vector3(1.85, 1.5, 1.7), false)
		_append_cloud(Vector3(0.2, 6.7, 0.15), Vector3(1.7, 1.65, 1.65), false)
		_append_cloud(Vector3(-0.8, 5.3, -1.45), Vector3(1.75, 1.50, 1.65), false)
		_append_cloud(Vector3(0.9, 5.7, 1.3), Vector3(1.85, 1.55, 1.70), false)
	return _finish_mesh()


func _append_pine_tier(bottom: float, radius: float, height: float, far_lod: bool) -> void:
	var cone := CylinderMesh.new()
	cone.bottom_radius = radius
	cone.top_radius = 0.045
	cone.height = height
	cone.radial_segments = 5 if far_lod else (12 if _quality_level >= 2 else 10)
	cone.rings = 0 if far_lod else 1
	cone.cap_bottom = true
	cone.cap_top = false
	_append_primitive(cone, Transform3D(Basis.IDENTITY, Vector3(0.18, bottom + height * 0.5, 0)), true)


func _build_pine(far_lod: bool) -> ArrayMesh:
	_begin_mesh()
	if far_lod:
		_append_trunk(Vector3(0, -0.20, 0), Vector3(0.18, 4.0, 0), 0.34, 0.15, 5)
	else:
		_append_trunk(Vector3(0, -0.20, 0), Vector3(0.1, 2, 0), 0.37, 0.26, 6)
		_append_trunk(Vector3(0.1, 2, 0), Vector3(0.18, 4.0, 0), 0.26, 0.15, 6)
	_append_pine_tier(2.65, 2.55, 3.6, far_lod)
	_append_pine_tier(4.25, 2.0, 3.3, far_lod)
	_append_pine_tier(6.05, 1.4, 2.9, far_lod)
	if not far_lod:
		_append_pine_tier(3.55, 2.35, 2.7, false)
		_append_pine_tier(5.20, 1.75, 2.4, false)
	return _finish_mesh()


func _build_birch(far_lod: bool) -> ArrayMesh:
	_begin_mesh()
	_append_trunk(Vector3(0, -0.22, 0), Vector3(0.2, 5.3, 0.15), 0.31, 0.13, 5 if far_lod else 8)
	if not far_lod:
		_append_trunk(Vector3(0.12, 3.8, 0.08), Vector3(-1.1, 5.4, 0.4), 0.15, 0.06, 6)
		_append_trunk(Vector3(0.15, 4.3, 0.10), Vector3(1.0, 6.1, -0.3), 0.13, 0.05, 6)
	_append_cloud(Vector3(0.25, 7.0, 0.05), Vector3(1.85, 2.35, 1.65), far_lod)
	_append_cloud(Vector3(-1.0, 5.8, 0.3), Vector3(1.50, 1.55, 1.40), far_lod)
	_append_cloud(Vector3(1.1, 6.2, -0.25), Vector3(1.45, 1.65, 1.35), far_lod)
	return _finish_mesh()
