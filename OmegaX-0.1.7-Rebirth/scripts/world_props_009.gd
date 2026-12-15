class_name WorldProps009
extends Node3D
## Arbustos, rochas e carros originais. A distribuição física é igual em todo perfil.
## Visuais em lotes espaciais; nenhuma atualização por quadro e nenhum rigid body.

const Controlled = preload("res://scripts/controlled_layout_012.gd")
const Coast = preload("res://scripts/coastline_012.gd")
const Layout = preload("res://scripts/world_layout.gd")
const PoiSites = preload("res://scripts/poi_sites_019.gd")
const PropModels021 = preload("res://scripts/prop_models_021.gd")
const COAST_PROP_MARGIN := 8.0
const BATCH_SIZE := 72.0
const BUSH_COUNT := 360
const ROCK_COUNT := 64
const CAR_COUNT := 18
const CAR_PAINTS := [Color(0.22, 0.55, 0.68), Color(0.79, 0.32, 0.24), Color(0.71, 0.67, 0.32), Color(0.39, 0.55, 0.38)]
const ROCK_POINTS := [Vector3(-0.75, 0.05, -0.55), Vector3(0.65, 0.02, -0.62), Vector3(0.9, 0.12, 0.24),
	Vector3(0.38, 0.03, 0.76), Vector3(-0.72, 0.10, 0.65), Vector3(-0.56, 0.78, -0.39),
	Vector3(0.34, 1.04, -0.30), Vector3(0.61, 0.66, 0.44), Vector3(-0.36, 0.83, 0.48)]

var _terrain: Node3D
var _settlements: Node3D
var _trees := PackedVector3Array()
var _records: Array[Dictionary] = []
var _batches: Array[MultiMeshInstance3D] = []
var _bodies: Array[StaticBody3D] = []
var _obstacles: Array = []
var _convex: Array = []
var _quality := "balanced"
var _built := false
var _fig_clearings: Array = []
var _aerial_view := false
var _aerial_batches: Array[MultiMeshInstance3D] = []
var _meshes: Dictionary = {}
var _materials: Dictionary = {}
var _buffers: Dictionary = {}
var _coast_removed := {"car":0,"rock":0,"bush":0}
## 0.1.9: locais novos do mapa (laboratório, bunker, armazéns, usina, posto e floresta corrompida).
var poi_sites: Node3D
var _poi_removed := {}


func _ready() -> void:
	set_process(false)
	set_physics_process(false)


func configure_quality(profile: String) -> void:
	_quality = profile if profile in ["economy", "balanced", "high", "ultra"] else "balanced"
	var level := ["economy", "balanced", "high", "ultra"].find(_quality)
	for batch in _batches:
		batch.visibility_range_end = [125.0, 205.0, 300.0, 400.0][level]
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if level >= 2 and batch.get_meta("kind", "") != "bush" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for material in _materials.values():
		material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX if level == 0 else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	if is_instance_valid(poi_sites): poi_sites.configure_quality(_quality)
	set_aerial_view(_aerial_view)


func setup(terrain: Node3D, settlements: Node3D, forest: Node3D = null) -> void:
	if _built or not is_instance_valid(terrain) or not is_instance_valid(settlements):
		return
	_terrain = terrain
	_fig_clearings=Controlled.reserved_fig_sites(terrain)
	_settlements = settlements
	if is_instance_valid(forest) and forest.has_method("get_tree_positions"):
		_trees = forest.get_tree_positions()
	_prepare_meshes()
	_distribute()
	_filter_coastal_props()
	_filter_poi_props()
	poi_sites = PoiSites.new()
	poi_sites.name = "PoiSites019"
	add_child(poi_sites)
	poi_sites.setup(terrain, _trees)
	# 0.2.1: o piso dos prédios entra na "altura onde se pisa" (baús, drops, zumbis, bots).
	if is_instance_valid(settlements) and settlements.has_method("set_floor_provider"):
		settlements.set_floor_provider(poi_sites.get_floor_height)
	# Gerar colisores depois da validação; nenhum bloco invisível permanece na praia.
	for record in _records:
		if record.type == "car": _add_car_collision(record)
		elif record.type == "rock": _add_rock_collision(record)
	_create_batches()
	_create_aerial_batches()
	_built = true
	configure_quality(_quality)


func set_aerial_view(value: bool) -> void:
	_aerial_view=value
	for batch in _batches:batch.visible=not value
	for batch in _aerial_batches:batch.visible=value
	if is_instance_valid(poi_sites):poi_sites.set_aerial_view(value)


func get_aerial_triangle_count() -> int:
	var total:=0
	for batch in _aerial_batches:
		var mesh: Mesh=batch.multimesh.mesh
		total+=mesh.get_faces().size()/3*batch.multimesh.instance_count
	return total


func _create_aerial_batches() -> void:
	# Trois lots opacos: arbustos octaédricos, rochas baixas e silhuetas de carros.
	for kind in ["bush","rock","car"]:
		var mesh: Mesh
		if kind=="car":
			var tool:=SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			for spec in [[Vector3(1.9,.85,4.2),Vector3(0,.65,0)],[Vector3(1.55,.65,2.0),Vector3(0,1.35,.15)]]:
				var box:=BoxMesh.new()
				box.size=spec[0]
				tool.append_from(box,0,Transform3D(Basis.IDENTITY,spec[1]))
			mesh=tool.commit()
		else:
			var sphere:=SphereMesh.new()
			sphere.radial_segments=4
			sphere.rings=1
			sphere.radius=1.15 if kind=="bush" else .85
			sphere.height=1.8 if kind=="bush" else 1.4
			mesh=sphere
		var members: Array=[]
		for record in _records:
			if record.type==kind:members.append(record)
		var instances:=MultiMesh.new()
		instances.transform_format=MultiMesh.TRANSFORM_3D
		instances.use_colors=true
		instances.mesh=mesh
		instances.instance_count=members.size()
		var bounds:=AABB()
		for index in members.size():
			var record: Dictionary=members[index]
			var at: Vector3=record.position+Vector3.UP*(.8 if kind=="bush" else (.5 if kind=="rock" else 0.0))
			var transform:=Transform3D(Basis(Vector3.UP,record.yaw).scaled(record.scale),at)
			instances.set_instance_transform(index,transform)
			instances.set_instance_color(index,CAR_PAINTS[record.variant%4] if kind=="car" else (Color(.25,.40,.16) if kind=="bush" else Color(.47,.46,.42)))
			var current: AABB=transform*mesh.get_aabb()
			bounds=current if index==0 else bounds.merge(current)
		instances.custom_aabb=bounds
		var visual:=MultiMeshInstance3D.new()
		visual.name="AerialProps_"+kind
		visual.multimesh=instances
		var material:=StandardMaterial3D.new()
		material.vertex_color_use_as_albedo=true
		material.shading_mode=BaseMaterial3D.SHADING_MODE_PER_VERTEX
		material.roughness=1
		visual.material_override=material
		visual.visibility_range_end=1800.0
		visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual.visible=_aerial_view
		add_child(visual)
		_aerial_batches.append(visual)


func get_prop_records() -> Array[Dictionary]:
	return _records.duplicate(true)


func get_obstacle_boxes() -> Array:
	var result: Array = _obstacles.duplicate(true)
	if is_instance_valid(poi_sites): result.append_array(poi_sites.get_obstacle_boxes())
	return result


func get_convex_obstacles() -> Array:
	var result: Array = _convex.duplicate(true)
	if is_instance_valid(poi_sites): result.append_array(poi_sites.get_convex_obstacles())
	return result


## 0.1.9: pontos de baú dos locais novos (sempre ativos em toda partida).
## 0.2.0: retângulos reais das construções dos locais (minimapa).
## 0.2.1: mapeamento dos locais novos (laboratório, bunker, armazéns, usina, posto,
## floresta corrompida) para os bots, no jogo e no servidor. Pontos na porta (fora e
## dentro), na chegada dos baús internos e em volta de cada construção, para contornar
## paredes e muros em vez de ficar preso neles.
func get_poi_navigation_points() -> Array:
	var points: Array = []
	if not is_instance_valid(poi_sites) or not is_instance_valid(_settlements): return points
	var add := func(at: Vector3, indoor: bool) -> void:
		if not at.is_finite(): return
		if not indoor and poi_sites.blocks(at.x, at.z, 0.45): return
		at.y = _settlements.get_walkable_height(at.x, at.z) + 0.05
		points.append(at)
	for entrance in poi_sites.get_entrances():
		add.call(entrance.outside, false)
		add.call(entrance.inside, true)
	for point in poi_sites.get_loot_points():
		if bool(point.get("indoor", false)): add.call(point.approach, true)
	for footprint in poi_sites.get_footprints():
		var transform: Transform3D = footprint.transform
		var half: Vector2 = footprint.half
		for sx in [-1.0, 0.0, 1.0]:
			for sz in [-1.0, 0.0, 1.0]:
				if sx == 0.0 and sz == 0.0: continue
				add.call(transform * Vector3(sx * (half.x + 1.6), 0, sz * (half.y + 1.6)), false)
	return points


func get_poi_footprints() -> Array:
	return poi_sites.get_footprints() if is_instance_valid(poi_sites) else []


func get_poi_loot_points() -> Array:
	return poi_sites.get_loot_points() if is_instance_valid(poi_sites) else []


## 0.1.9: pedras, arbustos e carros dentro de um local novo são retirados depois
## do sorteio (sem refazer o sorteio, que mudaria todos os outros objetos).
func _filter_poi_props() -> void:
	var kept: Array[Dictionary] = []
	_poi_removed = {}
	for record in _records:
		var at: Vector3 = record.position
		if Layout.poi_at(Vector2(at.x, at.z), 3.0) >= 0:
			_poi_removed[record.type] = int(_poi_removed.get(record.type, 0)) + 1
			continue
		kept.append(record)
	_records = kept


func get_exclusion_regions() -> Array[AABB]:
	var regions: Array[AABB] = []
	for record in _records:
		if record.type == "bush":
			continue
		var local: AABB
		if record.type == "car":
			local = AABB(Vector3(-1.03, -0.2, -2.2), Vector3(2.06, 2.2, 4.4))
		else:
			local = AABB(Vector3(-0.78, -0.2, -0.66) * record.scale, Vector3(1.7, 1.4, 1.45) * record.scale)
		regions.append(Transform3D(Basis(Vector3.UP, record.yaw), record.position) * local)
	if is_instance_valid(poi_sites): regions.append_array(poi_sites.get_exclusion_regions())
	return regions


func get_counts() -> Dictionary:
	var counts := {"bush": 0, "rock": 0, "car": 0}
	for record in _records:
		counts[record.type] += 1
	return counts


func is_spawn_clear(x: float, z: float) -> bool:
	if not is_instance_valid(_settlements) or not _settlements.is_spawn_clear(x, z):
		return false
	if is_instance_valid(poi_sites) and poi_sites.blocks(x, z):
		return false
	for record in _records:
		if record.type == "bush":
			continue
		var point: Vector3 = record.position
		var radius: float = 3.2 if record.type == "car" else float(record.scale.x) * 1.25
		if Vector2(x - point.x, z - point.z).length_squared() < radius * radius:
			return false
	return true


func _clear(point: Vector2, radius: float, avoid_trees := true) -> bool:
	for center in _fig_clearings:
		if point.distance_to(center)<10.0+radius:return false
	if point.length() < 30.0 or not _terrain.is_inside_map(point.x, point.y, radius + 8.0) \
			or _terrain.is_water(point.x, point.y):
		return false
	for offset in [Vector2.ZERO, Vector2(radius, 0), Vector2(-radius, 0), Vector2(0, radius), Vector2(0, -radius)]:
		var at: Vector2 = point + offset
		if not _settlements.is_spawn_clear(at.x, at.y):
			return false
	if avoid_trees:
		for tree in _trees:
			if point.distance_squared_to(Vector2(tree.x, tree.z)) < pow(radius + 0.8, 2):
				return false
	for record in _records:
		var other: Vector3 = record.position
		var other_radius: float = 2.7 if record.type == "car" else float(record.scale.x) * 0.9
		if point.distance_squared_to(Vector2(other.x, other.z)) < pow(radius + other_radius + 0.5, 2):
			return false
	return true


func _distribute() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 904092
	var limit: float = float(_terrain.get_map_half_extent()) - 14.0
	var houses: Array = _settlements.get_building_positions()
	for index in CAR_COUNT:
		for attempt in 160:
			var house: Vector3 = houses[index % houses.size()] if not houses.is_empty() else Vector3.ZERO
			var angle := rng.randf() * TAU
			var distance := rng.randf_range(13.0, 34.0)
			var point := Vector2(house.x, house.z) + Vector2(cos(angle), sin(angle)) * distance
			if not _clear(point, 3.0) or float(_terrain.get_normal(point.x, point.y).y) < 0.96:
				continue
			var yaw := rng.randf() * TAU
			var at := Vector3(point.x, _terrain.get_height(point.x, point.y), point.y)
			var record := {"type": "car", "position": at, "yaw": yaw, "scale": Vector3.ONE, "variant": index % 4}
			_records.append(record)
			break
	for index in ROCK_COUNT:
		for attempt in 140:
			var point := Vector2(rng.randf_range(-limit, limit), rng.randf_range(-limit, limit))
			# Montanhas e bordas recebem afloramentos maiores; as campinas têm pedras menores.
			var height: float = _terrain.get_height(point.x, point.y)
			var large := height > 25.0 or maxf(absf(point.x), absf(point.y)) > 232.0
			var size := rng.randf_range(2.1, 4.5) if large else rng.randf_range(0.85, 1.9)
			if not _clear(point, size) or float(_terrain.get_normal(point.x, point.y).y) < 0.77:
				continue
			var at := Vector3(point.x, height - 0.12, point.y)
			var record := {"type": "rock", "position": at, "yaw": rng.randf() * TAU,
				"scale": Vector3(size, size * rng.randf_range(0.74, 1.15), size * rng.randf_range(0.8, 1.2)), "variant": index % 2}
			_records.append(record)
			break
	for index in BUSH_COUNT:
		for attempt in 100:
			var point := Vector2(rng.randf_range(-limit, limit), rng.randf_range(-limit, limit))
			var size := rng.randf_range(0.72, 1.44)
			if not _clear(point, 0.8, false) or float(_terrain.get_normal(point.x, point.y).y) < 0.88:
				continue
			var height: float = _terrain.get_height(point.x, point.y)
			if height > 36.0:
				continue
			_records.append({"type": "bush", "position": Vector3(point.x, height - 0.06, point.y), "yaw": rng.randf() * TAU,
				"scale": Vector3(size, rng.randf_range(0.75, 1.2), size), "variant": index % 2})
			break


func _filter_coastal_props() -> void:
	# Preservar o sorteio e todos os objetos interiores. A regra antiga incentivava
	# rochas gigantes nos eixos >232m e validava apenas a normal do centro,
	# mesmo quando o resto da base ficava suspenso sobre a praia esculpida.
	var kept: Array[Dictionary] = []
	for record in _records:
		if is_coastal_placement_valid(record): kept.append(record)
		else: _coast_removed[record.type] += 1
	_records = kept


func is_coastal_placement_valid(record: Dictionary) -> bool:
	var at: Vector3 = record.position
	var scale_at: Vector3 = record.scale
	var kind := str(record.type)
	var radius := 2.7 if kind == "car" else ((1.35 if kind == "rock" else 0.95)*maxf(scale_at.x,scale_at.z))
	var distance := Coast.signed_distance(at.x,at.z)
	# A faixa esculpida é praia/encosta costeira, não um ponto de afloramentos.
	if distance > -(Coast.INNER_BLEND+radius+COAST_PROP_MARGIN): return false
	# Objetos longe da costa permanecem exatamente nas mesmas coordenadas.
	if distance < -64.0: return true
	var lowest := INF
	var highest := -INF
	var minimum_normal := 0.94 if kind == "car" else (0.87 if kind == "rock" else 0.88)
	for index in 12:
		var offset := Vector2.from_angle(float(index)*TAU/12.0)*radius
		var point := Vector2(at.x,at.z)+offset
		if _terrain.is_water(point.x,point.y) or _terrain.get_normal(point.x,point.y).y < minimum_normal: return false
		var height: float = _terrain.get_height(point.x,point.y)
		lowest=minf(lowest,height);highest=maxf(highest,height)
	return highest-lowest <= (0.6 if kind == "car" else (maxf(0.75,scale_at.y*0.45) if kind == "rock" else 1.1))


func get_coastal_removals() -> Dictionary:
	return _coast_removed.duplicate()


## 0.1.9: quantos objetos do sorteio caíram dentro de um local novo e foram retirados.
func get_poi_removals() -> Dictionary:
	return _poi_removed.duplicate()


func _prepare_meshes() -> void:
	var matte := StandardMaterial3D.new()
	matte.vertex_color_use_as_albedo = true
	matte.roughness = 0.95
	matte.metallic_specular = 0.16
	_materials.matte = matte
	var glass := StandardMaterial3D.new()
	glass.vertex_color_use_as_albedo = true
	glass.roughness = 0.23
	glass.metallic = 0.22
	glass.metallic_specular = 0.62
	_materials.glass = glass
	# 0.2.1: modelos novos (scripts/prop_models_021.gd); as colisões continuam as mesmas.
	var models = PropModels021.new(_materials)
	for variant in 2:
		_meshes["bush%d" % variant] = models.make_bush(variant)
		_meshes["rock%d" % variant] = models.make_rock(variant, ROCK_POINTS)
	for variant in 4:
		_meshes["car%d" % variant] = models.make_car(variant, CAR_PAINTS[variant])


func _create_batches() -> void:
	var groups := {}
	for record in _records:
		var at: Vector3 = record.position
		var cell := Vector2i(floori(at.x / BATCH_SIZE), floori(at.z / BATCH_SIZE))
		var key := "%s%d_%d_%d" % [record.type, record.variant, cell.x, cell.y]
		if not groups.has(key):
			groups[key] = {"kind": record.type, "variant": record.variant, "origin": Vector3(cell.x * BATCH_SIZE, 0, cell.y * BATCH_SIZE), "items": []}
		groups[key].items.append(record)
	for key in groups:
		var group: Dictionary = groups[key]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = _meshes["%s%d" % [group.kind, group.variant]]
		multimesh.instance_count = group.items.size()
		for index in group.items.size():
			var record: Dictionary = group.items[index]
			var basis := Basis(Vector3.UP, record.yaw).scaled(record.scale)
			multimesh.set_instance_transform(index, Transform3D(basis, record.position - group.origin))
		var visual := MultiMeshInstance3D.new()
		visual.name = "Scenery_" + str(key)
		visual.position = group.origin
		visual.multimesh = multimesh
		visual.set_meta("kind", group.kind)
		visual.visibility_range_end_margin = 12.0
		add_child(visual)
		_batches.append(visual)


func _add_car_collision(record: Dictionary) -> void:
	var transform := Transform3D(Basis(Vector3.UP, record.yaw), record.position)
	var body := StaticBody3D.new()
	body.name = "AbandonedCar%d" % _bodies.size()
	body.transform = transform
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta(&"surface_type", &"metal")
	body.add_to_group(&"world_prop")
	add_child(body)
	for spec in [{"center": Vector3(0, 0.64, 0), "size": Vector3(1.90, 0.83, 4.18)},
			{"center": Vector3(0, 1.24, 0.13), "size": Vector3(1.58, 0.70, 2.05)}]:
		var shape := BoxShape3D.new()
		shape.size = spec.size
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.position = spec.center
		body.add_child(collider)
		var world := transform * Transform3D(Basis.IDENTITY, spec.center)
		_obstacles.append({"transform": world, "size": spec.size, "aabb": world * AABB(-spec.size * 0.5, spec.size)})
	_bodies.append(body)


func _add_rock_collision(record: Dictionary) -> void:
	var transform := Transform3D(Basis(Vector3.UP, record.yaw), record.position)
	var points := PackedVector3Array()
	for point in ROCK_POINTS:
		points.append(point * record.scale)
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var body := StaticBody3D.new()
	body.name = "RockOutcrop%d" % _bodies.size()
	body.transform = transform
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta(&"surface_type", &"rock")
	body.add_to_group(&"world_prop")
	add_child(body)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	_convex.append({"transform": transform, "points": points})
	_bodies.append(body)


func _start_mesh() -> void:
	_buffers.clear()
	for key in ["matte", "glass"]:
		_buffers[key] = {"vertices": PackedVector3Array(), "normals": PackedVector3Array(), "colors": PackedColorArray(), "indices": PackedInt32Array()}


func _append(mesh: Mesh, at: Vector3, scale_at: Vector3, color: Color, rotation_at := Vector3.ZERO, material := "matte") -> void:
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var buffer: Dictionary = _buffers[material]
	var offset: int = buffer.vertices.size()
	var transform := Transform3D(Basis.from_euler(rotation_at).scaled(scale_at), at)
	var normal_transform := transform.basis.inverse().transposed()
	for index in vertices.size():
		buffer.vertices.append(transform * vertices[index])
		buffer.normals.append((normal_transform * normals[index]).normalized())
		buffer.colors.append(color)
	for index in indices:
		buffer.indices.append(index + offset)
	_buffers[material] = buffer


func _box(at: Vector3, dimensions: Vector3, color: Color, rotation_at := Vector3.ZERO, material := "matte") -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	_append(mesh, at, dimensions, color, rotation_at, material)


func _finish_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for key in _buffers:
		var buffer: Dictionary = _buffers[key]
		if buffer.vertices.is_empty():
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = buffer.vertices
		arrays[Mesh.ARRAY_NORMAL] = buffer.normals
		arrays[Mesh.ARRAY_COLOR] = buffer.colors
		arrays[Mesh.ARRAY_INDEX] = buffer.indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _materials[key])
	return mesh


func _make_bush(variant: int) -> ArrayMesh:
	_start_mesh()
	var leaf := SphereMesh.new()
	leaf.radius = 0.8
	leaf.height = 1.5
	leaf.radial_segments = 8
	leaf.rings = 3
	var green := Color(0.18, 0.40, 0.12) if variant == 0 else Color(0.25, 0.48, 0.15)
	_append(leaf, Vector3(0, 0.70, 0), Vector3(1.45, 0.98, 1.16), green)
	for index in 4:
		var angle := float(index) * TAU * 0.25 + 0.4
		var center := Vector3(cos(angle) * 0.70, 0.48 + float(index % 2) * 0.14, sin(angle) * 0.58)
		_append(leaf, center, Vector3(0.85, 0.76, 0.94), green.lightened(0.035 * float(index)))
	# Ramos ficam dentro da folhagem; arbusto é atravessável e não prende personagens.
	_box(Vector3(0, 0.31, 0), Vector3(0.16, 0.62, 0.15), Color(0.30, 0.20, 0.10))
	return _finish_mesh()


func _make_rock(variant: int) -> ArrayMesh:
	_start_mesh()
	var faces := [[0, 1, 6], [0, 6, 5], [1, 2, 6], [2, 7, 6], [2, 3, 7], [3, 4, 8],
		[3, 8, 7], [4, 0, 5], [4, 5, 8], [5, 6, 8], [6, 7, 8], [0, 4, 3], [0, 3, 1], [1, 3, 2]]
	var buffer: Dictionary = _buffers.matte
	var color := Color(0.49, 0.51, 0.51) if variant == 0 else Color(0.61, 0.57, 0.47)
	for face in faces:
		var a: Vector3 = ROCK_POINTS[face[0]]
		var b: Vector3 = ROCK_POINTS[face[1]]
		var c: Vector3 = ROCK_POINTS[face[2]]
		# Godot usa frente horária: a normal visual aponta para fora do centro.
		var normal := (c - a).cross(b - a).normalized()
		var center := (a + b + c) / 3.0 - Vector3(0, 0.42, 0)
		if normal.dot(center) < 0:
			var swap := b
			b = c
			c = swap
			normal = -normal
		var start: int = buffer.vertices.size()
		for vertex in [a, b, c]:
			buffer.vertices.append(vertex)
			buffer.normals.append(normal)
			buffer.colors.append(color.lightened(maxf(normal.y, 0) * 0.09))
		buffer.indices.append_array(PackedInt32Array([start, start + 1, start + 2]))
	_buffers.matte = buffer
	return _finish_mesh()


func _make_car(variant: int) -> ArrayMesh:
	_start_mesh()
	var paint: Color = CAR_PAINTS[variant]
	var black := Color(0.10, 0.12, 0.14)
	var chrome := Color(0.54, 0.56, 0.52)
	var glass := Color(0.23, 0.39, 0.46)
	_box(Vector3(0, 0.63, 0), Vector3(1.86, 0.64, 4.14), paint)
	_box(Vector3(0, 0.97, -1.31), Vector3(1.82, 0.16, 1.48), paint.lightened(0.05), Vector3(0.04, 0, 0))
	_box(Vector3(0, 0.95, 1.48), Vector3(1.82, 0.18, 1.12), paint.darkened(0.08))
	_box(Vector3(0, 1.44, 0.13), Vector3(1.59, 0.18, 1.90), paint)
	_box(Vector3(0, 1.21, -0.79), Vector3(1.51, 0.48, 0.06), glass, Vector3(0.40, 0, 0), "glass")
	_box(Vector3(0, 1.21, 1.04), Vector3(1.51, 0.43, 0.06), glass.darkened(0.12), Vector3(-0.36, 0, 0), "glass")
	for side in [-1.0, 1.0]:
		# Door panels and pillars outline the old sedan without expensive transparency.
		_box(Vector3(side * 0.926, 0.82, 0.12), Vector3(0.04, 0.47, 1.94), paint.darkened(0.06))
		for z in [-0.33, 0.55]:
			_box(Vector3(side * 0.793, 1.22, z), Vector3(0.045, 0.40, 0.79), glass, Vector3.ZERO, "glass")
			_box(Vector3(side * 0.958, 0.92, z + 0.21), Vector3(0.05, 0.055, 0.20), chrome)
		for z in [-0.82, 0.11, 1.04]:
			_box(Vector3(side * 0.81, 1.23, z), Vector3(0.06, 0.48, 0.075), paint)
		_box(Vector3(side * 1.02, 1.08, -0.66), Vector3(0.21, 0.12, 0.20), paint.darkened(0.2))
		# Four flattened tires and simple hubs; one flat tire makes the abandonment clear.
		for axle in [-1.30, 1.34]:
			var wheel := CylinderMesh.new()
			wheel.top_radius = 0.37
			wheel.bottom_radius = 0.37
			wheel.height = 0.22
			wheel.radial_segments = 10
			var flattened := 0.76 if variant % 2 == 0 and side > 0 and axle < 0 else 1.0
			_append(wheel, Vector3(side * 0.91, 0.37 * flattened, axle), Vector3(1, flattened, 1), black, Vector3(0, 0, PI * 0.5))
			var hub := CylinderMesh.new()
			hub.top_radius = 0.19
			hub.bottom_radius = 0.19
			hub.height = 0.012
			hub.radial_segments = 8
			_append(hub, Vector3(side * 1.03, 0.37 * flattened, axle), Vector3.ONE, chrome, Vector3(0, 0, PI * 0.5))
	for end in [-1.0, 1.0]:
		_box(Vector3(0, 0.44, end * 2.10), Vector3(1.91, 0.14, 0.12), chrome.darkened(0.20))
		_box(Vector3(0, 0.65, end * 2.085), Vector3(0.62, 0.20, 0.025), black)
		for side in [-1.0, 1.0]:
			_box(Vector3(side * 0.67, 0.76, end * 2.09), Vector3(0.41, 0.21, 0.04), Color(0.86, 0.78, 0.48) if end < 0 else Color(0.57, 0.14, 0.10))
	# Poeira, ferrugem e vidro trincado preservam o sedan e seus lotes/colisores.
	var rust:=Color("744A2F")
	for side in [-1.0,1.0]:
		for patch in 4:
			var z:float=-1.52+patch*.88
			_box(Vector3(side*.949,.49+float(patch%2)*.12,z),Vector3(.014,.19+float(patch%2)*.1,.46),rust.lightened(.035*patch))
		_box(Vector3(side*.938,.35,.1),Vector3(.018,.09,3.2),Color("4C4337"))
		# Rachaduras geométricas não usam transparência nem novos materiais.
		_box(Vector3(side*.821,1.23,-.31),Vector3(.014,.30,.018),Color("9CA59B"),Vector3(.36,0,0))
	_box(Vector3(-.29,1.072,-1.35),Vector3(.52,.014,.72),rust.darkened(.05),Vector3(.04,0,.03))
	_box(Vector3(.22,1.543,.26),Vector3(.94,.016,.82),paint.lightened(.10))
	_box(Vector3(-.35,1.21,-.826),Vector3(.022,.40,.012),Color("C5C6B5"),Vector3(.40,0,-.28))
	_box(Vector3(-.23,1.30,-.862),Vector3(.28,.018,.012),Color("B5BAA8"),Vector3(.40,0,.42))
	# Faded paint and a rust patch are broad stylized details, not noisy textures.
	_box(Vector3(0.38, 1.060, -1.36), Vector3(0.58, 0.012, 0.43), paint.lightened(0.15), Vector3(0.04, 0, 0))
	_box(Vector3(-0.942, 0.61, 1.16), Vector3(0.012, 0.20, 0.38), Color(0.43, 0.27, 0.16))
	return _finish_mesh()
