class_name PoiSites019
extends Node3D
## 0.1.9: seis locais novos do mapa — Laboratório Omega, Bunker, Armazéns, Usina,
## Posto de Observação e Floresta Corrompida. Geometria original em blocos, cones e
## rampas: um lote de malha por material e local (poucas draw calls), colisão real em
## StaticBody3D e a mesma lista de obstáculos exportada para o servidor (world.json).
## Nada depende do perfil gráfico, do FPS ou de sorteio por partida.

const Layout = preload("res://scripts/world_layout.gd")
const MATERIALS := ["matte", "metal", "glow"]
const SINK := 0.6
const VISIBILITY := [210.0, 300.0, 380.0, 460.0]

var _terrain: Node3D
var _trees := PackedVector3Array()
var _built := false
var _quality := "balanced"
var _aerial := false
var _materials: Dictionary = {}
var _instances: Array[MeshInstance3D] = []
var _bodies: Array[StaticBody3D] = []
var _obstacles: Array = []
var _convex: Array = []
var _footprints: Array = [] # {"transform", "half": Vector2} no plano, para spawn/loot/props.
var _loot: Array = []
var _sites: Array = [] # {"id", "transform", "radius"}
var _entrances: Array = [] # 0.2.0: {"outside", "inside"} no mundo, no nível do piso.
var _floors: Array = [] # 0.2.1: pisos internos {"transform", "half": Vector2, "y"} para baús, drops e bots.
var _shapes := 0
var _triangles := 0
# Estado do local em construção.
var _site_transform := Transform3D.IDENTITY
var _body: StaticBody3D
var _buffers: Dictionary = {}
var _posts: Dictionary = {}


func setup(terrain: Node3D, trees: PackedVector3Array = PackedVector3Array()) -> void:
	if _built or not is_instance_valid(terrain): return
	_terrain = terrain
	_trees = trees
	_prepare_materials()
	for site in Layout.POI_SITES:
		_build_site(site)
	_built = true
	configure_quality(_quality)


func configure_quality(profile: String) -> void:
	_quality = profile if profile in ["economy", "balanced", "high", "ultra"] else "balanced"
	var level := ["economy", "balanced", "high", "ultra"].find(_quality)
	var fx := get_node_or_null("CorruptedForest020")
	if fx != null: fx.configure_quality(_quality)
	for instance in _instances:
		instance.visibility_range_end = 1800.0 if _aerial else VISIBILITY[level]
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if level == 0 or instance.get_meta("kind", "") == "glow" \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for key in ["matte", "metal"]:
		if _materials.has(key):
			_materials[key].shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX if level == 0 else BaseMaterial3D.SHADING_MODE_PER_PIXEL


func get_obstacle_boxes() -> Array: return _obstacles.duplicate(true)
func get_convex_obstacles() -> Array: return _convex.duplicate(true)
func get_loot_points() -> Array: return _loot.duplicate(true)
func get_sites() -> Array: return _sites.duplicate(true)
func get_entrances() -> Array: return _entrances.duplicate(true)
func get_footprints() -> Array: return _footprints.duplicate(true)
func get_floors() -> Array: return _floors.duplicate(true)


## 0.2.1: altura do piso interno (laboratório, bunker, usina) em x/z, ou NAN fora deles.
func get_floor_height(x: float, z: float) -> float:
	for item in _floors:
		var local: Vector3 = (item.transform as Transform3D).affine_inverse() * Vector3(x, (item.transform as Transform3D).origin.y, z)
		var half: Vector2 = item.half
		if absf(local.x) <= half.x and absf(local.z) <= half.y:
			if item.has("y_end"): return lerpf(float(item.y), float(item.y_end), clampf((local.z + half.y) / (half.y * 2.0), 0.0, 1.0))
			return float(item.y)
	return NAN


func set_aerial_view(value: bool) -> void:
	# 0.2.0: do avião e na queda os locais aparecem no mapa inteiro (poucos lotes).
	_aerial = value
	var level := ["economy", "balanced", "high", "ultra"].find(_quality)
	for instance in _instances:
		instance.visibility_range_end = 1800.0 if value else VISIBILITY[level]
	var fx := get_node_or_null("CorruptedForest020")
	if fx != null: fx.set_aerial_view(value)
func get_collision_shape_count() -> int: return _shapes
func get_triangle_count() -> int: return _triangles
func get_draw_instance_count() -> int: return _instances.size()


## Retângulos ocupados (com margem): spawn, zumbis, props e baús comuns evitam.
func blocks(x: float, z: float, margin: float = 0.8) -> bool:
	for footprint in _footprints:
		var local: Vector3 = (footprint.transform as Transform3D).affine_inverse() * Vector3(x, (footprint.transform as Transform3D).origin.y, z)
		var half: Vector2 = footprint.half
		if absf(local.x) <= half.x + margin and absf(local.z) <= half.y + margin: return true
	return false


func get_exclusion_regions() -> Array[AABB]:
	var regions: Array[AABB] = []
	for obstacle in _obstacles:
		regions.append(obstacle.aabb)
	for convex in _convex:
		var points: PackedVector3Array = convex.points
		var bounds := AABB(convex.transform * points[0], Vector3.ZERO)
		for point in points: bounds = bounds.expand(convex.transform * point)
		regions.append(bounds)
	return regions


# ---------------------------------------------------------------- construção

func _prepare_materials() -> void:
	var matte := StandardMaterial3D.new()
	matte.vertex_color_use_as_albedo = true
	matte.roughness = 0.86
	_materials["matte"] = matte
	var metal := StandardMaterial3D.new()
	metal.vertex_color_use_as_albedo = true
	metal.metallic = 0.55
	metal.roughness = 0.42
	_materials["metal"] = metal
	# Janelas, cristais e luzes: sem luz real (barato no celular), só cor própria.
	var glow := StandardMaterial3D.new()
	glow.vertex_color_use_as_albedo = true
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_materials["glow"] = glow


func _build_site(site: Dictionary) -> void:
	var at: Vector2 = site.at
	var base_y: float = _terrain.get_height(at.x, at.y)
	_site_transform = Transform3D(Basis(Vector3.UP, float(site.yaw)), Vector3(at.x, base_y, at.y))
	_buffers.clear()
	_posts.clear()
	for key in MATERIALS:
		_buffers[key] = {"vertices": PackedVector3Array(), "normals": PackedVector3Array(), "colors": PackedColorArray(), "indices": PackedInt32Array()}
	_body = StaticBody3D.new()
	_body.name = "Poi_" + str(site.id)
	_body.transform = _site_transform
	_body.collision_layer = 1
	_body.collision_mask = 0
	_body.add_to_group(&"world_prop")
	_body.set_meta(&"surface_type", {"lab": &"metal", "warehouses": &"metal", "power_plant": &"metal", "outpost": &"wood"}.get(str(site.id), &"rock"))
	add_child(_body)
	_bodies.append(_body)
	match str(site.id):
		"lab": _build_lab()
		"bunker": _build_bunker()
		"warehouses": _build_warehouses()
		"power_plant": _build_power_plant()
		"outpost": _build_outpost()
		"corrupted_forest": _build_corrupted_forest()
	_sites.append({"id": str(site.id), "transform": _site_transform, "radius": float(site.radius)})
	for key in MATERIALS:
		var buffer: Dictionary = _buffers[key]
		if (buffer.vertices as PackedVector3Array).is_empty(): continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = buffer.vertices
		arrays[Mesh.ARRAY_NORMAL] = buffer.normals
		arrays[Mesh.ARRAY_COLOR] = buffer.colors
		arrays[Mesh.ARRAY_INDEX] = buffer.indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, _materials[key])
		var instance := MeshInstance3D.new()
		instance.name = "PoiMesh_%s_%s" % [site.id, key]
		instance.mesh = mesh
		# Vértices estão no espaço do local; a malha vai para a posição dele no mapa.
		instance.transform = _site_transform
		instance.set_meta("kind", key)
		add_child(instance)
		_instances.append(instance)
		_triangles += (buffer.indices as PackedInt32Array).size() / 3


## Altura do terreno em coordenadas locais do local, relativa à base.
func _ground(x: float, z: float) -> float:
	var world := _site_transform * Vector3(x, 0, z)
	return float(_terrain.get_height(world.x, world.z)) - _site_transform.origin.y


## Menor e maior chão sob um retângulo local girado.
func _ground_span(x: float, z: float, size_x: float, size_z: float, yaw: float) -> Vector2:
	var low := INF
	var high := -INF
	var basis := Basis(Vector3.UP, yaw)
	for u in [-0.5, 0.0, 0.5]:
		for v in [-0.5, 0.0, 0.5]:
			var offset: Vector3 = basis * Vector3(float(u) * size_x, 0, float(v) * size_z)
			var h := _ground(x + offset.x, z + offset.z)
			low = minf(low, h)
			high = maxf(high, h)
	return Vector2(low, high)


## Caixa apoiada no chão: a base afunda até o ponto mais baixo do terreno.
func _block(x: float, z: float, size: Vector3, color: Color, material := "matte", collide := true, yaw := 0.0, lift := 0.0) -> float:
	var span := _ground_span(x, z, size.x, size.z, yaw)
	var top := span.y + lift + size.y
	var bottom := span.x - SINK if lift <= 0.0 else span.y + lift
	_box(Vector3(x, (top + bottom) * 0.5, z), Vector3(size.x, top - bottom, size.z), color, material, collide, Vector3(0, yaw, 0))
	if collide and lift <= 0.0: _footprint(Vector3(x, 0, z), Vector2(size.x, size.z) * 0.5, yaw)
	return top


func _box(center: Vector3, size: Vector3, color: Color, material := "matte", collide := true, rotation := Vector3.ZERO) -> void:
	var local := Transform3D(Basis.from_euler(rotation), center)
	_append(_unit_box(), local.scaled_local(size), color, material)
	if not collide: return
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.transform = local
	_body.add_child(collider)
	_shapes += 1
	var world := _site_transform * local
	_obstacles.append({"transform": world, "size": size, "aabb": world * AABB(-size * 0.5, size)})


## Cilindro/cone apoiado no chão (tanques, torres, troncos). Colisão convexa.
func _column(x: float, z: float, bottom_radius: float, top_radius: float, height: float, color: Color, material := "matte", collide := true, sides := 12, lift := 0.0, visible_mesh := true) -> void:
	var span := _ground_span(x, z, bottom_radius * 2.0, bottom_radius * 2.0, 0.0)
	var bottom := span.x - SINK if lift <= 0.0 else span.y + lift
	var top := span.y + lift + height
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = bottom_radius
	mesh.top_radius = top_radius
	mesh.height = top - bottom
	mesh.radial_segments = sides
	mesh.rings = 1
	var local := Transform3D(Basis.IDENTITY, Vector3(x, (top + bottom) * 0.5, z))
	if visible_mesh: _append(mesh, local, color, material)
	if collide:
		var points := PackedVector3Array()
		for index in sides:
			var angle := TAU * float(index) / float(sides)
			points.append(Vector3(cos(angle) * bottom_radius, -(top - bottom) * 0.5, sin(angle) * bottom_radius))
			points.append(Vector3(cos(angle) * top_radius, (top - bottom) * 0.5, sin(angle) * top_radius))
		_convex_shape(local, points)
		_footprint(Vector3(x, 0, z), Vector2(bottom_radius, bottom_radius), 0.0)


## Rampa que sobe ao longo de +z local (de "from" até "to" de altura), largura w.
func _ramp(x: float, z: float, width: float, length: float, rise: float, yaw: float, color: Color) -> void:
	var basis := Basis(Vector3.UP, yaw)
	var start := _ground(x, z)
	var points := PackedVector3Array([
		Vector3(-width * 0.5, -SINK, -length * 0.5), Vector3(width * 0.5, -SINK, -length * 0.5),
		Vector3(-width * 0.5, -SINK, length * 0.5), Vector3(width * 0.5, -SINK, length * 0.5),
		Vector3(-width * 0.5, 0.02, -length * 0.5), Vector3(width * 0.5, 0.02, -length * 0.5),
		Vector3(-width * 0.5, rise, length * 0.5), Vector3(width * 0.5, rise, length * 0.5)])
	var local := Transform3D(basis, Vector3(x, start, z))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for quad in [[4, 5, 7, 6], [0, 2, 3, 1], [0, 1, 5, 4], [2, 6, 7, 3], [0, 4, 6, 2], [1, 3, 7, 5]]:
		var a: Vector3 = points[quad[0]]
		var b: Vector3 = points[quad[1]]
		var c: Vector3 = points[quad[2]]
		var d: Vector3 = points[quad[3]]
		var normal := (b - a).cross(c - a).normalized()
		for vertex in [a, b, c, a, c, d]:
			tool.set_normal(normal)
			tool.add_vertex(vertex)
	_append(tool.commit(), local, color, "matte")
	_convex_shape(local, points)
	_footprint(Vector3(x, 0, z), Vector2(width, length) * 0.5, yaw)
	# 0.2.1: rampa também é piso (sobe de 0 até "rise" ao longo do comprimento).
	var world := _site_transform * local
	_floors.append({"transform": world, "half": Vector2(width, length) * 0.5,
		"y": world.origin.y + 0.02, "y_end": world.origin.y + rise})


func _sphere(center: Vector3, radius: float, color: Color, material := "matte") -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	_append(mesh, Transform3D(Basis.IDENTITY, center), color, material)


func _convex_shape(local: Transform3D, points: PackedVector3Array) -> void:
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.transform = local
	_body.add_child(collider)
	_shapes += 1
	_convex.append({"transform": _site_transform * local, "points": points})


func _footprint(center: Vector3, half: Vector2, yaw: float) -> void:
	_footprints.append({"transform": _site_transform * Transform3D(Basis(Vector3.UP, yaw), center), "half": half})


## Ponto de baú no chão do local (coordenadas locais); "approach" é por onde se chega.
func _loot_point(x: float, z: float, approach_x: float, approach_z: float, facing := 0.0, floor := NAN) -> void:
	var at := _site_transform * Vector3(x, 0, z)
	var from := _site_transform * Vector3(approach_x, 0, approach_z)
	# A chegada fica no mesmo rumo, mas a 2.2 m: dentro do alcance real (3 m) de abrir o baú.
	var flat := Vector3(from.x - at.x, 0, from.z - at.z)
	if flat.length() > 2.2: from = Vector3(at.x, 0, at.z) + flat.normalized() * 2.2
	at.y = _terrain.get_height(at.x, at.z)
	from.y = _terrain.get_height(from.x, from.z)
	# Hotfix 0.2.1: a frente do baú (lado -z do modelo) olha para quem chega,
	# nunca para a parede. "facing" só vale se não houver direção de chegada.
	var yaw := _site_transform.basis.get_euler().y + facing
	var toward := Vector3(from.x - at.x, 0, from.z - at.z)
	if toward.length() > 0.2: yaw = facing_yaw(toward)
	if not is_nan(floor):
		# 0.2.0: baú dentro de um prédio fica sobre o piso, e a chegada também.
		at.y = _site_transform.origin.y + floor
		from.y = at.y
		_loot.append({"position": at, "approach": from, "yaw": yaw, "indoor": true})
		return
	_loot.append({"position": at, "approach": from, "yaw": yaw})


## Giro (rotation.y) que deixa a frente do baú (-z local) apontando para "toward".
static func facing_yaw(toward: Vector3) -> float:
	return atan2(-toward.x, -toward.z)


var _unit: BoxMesh
func _unit_box() -> BoxMesh:
	if _unit == null:
		_unit = BoxMesh.new()
		_unit.size = Vector3.ONE
	return _unit


func _append(mesh: Mesh, local: Transform3D, color: Color, material: String) -> void:
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if indices.is_empty():
		indices.resize(vertices.size())
		for index in vertices.size(): indices[index] = index
	var buffer: Dictionary = _buffers[material]
	var out_vertices: PackedVector3Array = buffer.vertices
	var out_normals: PackedVector3Array = buffer.normals
	var out_colors: PackedColorArray = buffer.colors
	var out_indices: PackedInt32Array = buffer.indices
	# 0.2.4: solta a referência do dicionário antes de crescer os arrays. Os arrays
	# empacotados são copiados na escrita: com a referência dupla, cada peça copiava
	# o lote inteiro (custo quadrático no carregamento do mapa).
	buffer.vertices = PackedVector3Array()
	buffer.normals = PackedVector3Array()
	buffer.colors = PackedColorArray()
	buffer.indices = PackedInt32Array()
	var offset := out_vertices.size()
	var normal_basis := local.basis.inverse().transposed()
	for index in vertices.size():
		var vertex: Vector3 = local * vertices[index]
		out_vertices.append(vertex)
		out_normals.append((normal_basis * normals[index]).normalized())
		# Sujeira perto do chão, igual às casas: integra os blocos ao terreno.
		var dirt := clampf(1.0 - (vertex.y - _ground(vertex.x, vertex.z)) / 1.3, 0.0, 1.0) * 0.16 if material == "matte" else 0.0
		out_colors.append(color.lerp(Color(0.24, 0.24, 0.17), dirt))
	for index in indices: out_indices.append(index + offset)
	buffer.vertices = out_vertices
	buffer.normals = out_normals
	buffer.colors = out_colors
	buffer.indices = out_indices


func _fence(from: Vector2, to: Vector2, gap_center := -1.0, gap := 0.0) -> void:
	var length := from.distance_to(to)
	var yaw := atan2(-(to.y - from.y), to.x - from.x)
	var segments: Array = [[0.0, length]]
	if gap_center >= 0.0: segments = [[0.0, gap_center - gap * 0.5], [gap_center + gap * 0.5, length]]
	for part in segments:
		var a: float = part[0]
		var b: float = part[1]
		if b - a < 0.5: continue
		var mid := from.lerp(to, (a + b) * 0.5 / length)
		_block(mid.x, mid.y, Vector3(b - a, 2.1, 0.12), Color(0.55, 0.60, 0.62), "metal", true, yaw)
		var posts := ceili((b - a) / 3.0)
		for index in posts + 1:
			var post := from.lerp(to, (a + (b - a) * float(index) / float(posts)) / length)
			# Hotfix 0.2.1: um poste só por ponto (dois iguais no canto piscavam).
			var key := Vector2i(roundi(post.x * 10.0), roundi(post.y * 10.0))
			if _posts.has(key): continue
			_posts[key] = true
			_block(post.x, post.y, Vector3(0.18, 2.4, 0.18), Color(0.30, 0.33, 0.36), "metal", false)


## 0.2.0: prédio oco com porta aberta (sem folha de porta), piso, paredes, teto e
## colisão em cada parede. "door" é o lado da entrada: "+z", "-z", "+x" ou "-x".
## Devolve {"floor": altura do piso, "top": topo do telhado} no espaço do local.
func _hollow(cx: float, cz: float, size: Vector3, wall: Color, floor_color: Color, roof_color: Color, door := "+z",
		door_width := 2.4, door_height := 2.7, material := "matte") -> Dictionary:
	const T := 0.3
	var span := _ground_span(cx, cz, size.x, size.z, 0.0)
	var floor := span.y + 0.12
	var top := floor + size.y
	_floors.append({"transform": _site_transform * Transform3D(Basis.IDENTITY, Vector3(cx, 0, cz)),
		"half": Vector2(size.x, size.z) * 0.5, "y": (_site_transform * Vector3(cx, floor, cz)).y})
	# Piso: cobre o terreno inteiro por dentro (sem grama atravessando).
	_box(Vector3(cx, (floor + span.x - SINK) * 0.5, cz), Vector3(size.x, floor - span.x + SINK, size.z), floor_color, "matte", true)
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var walls := {"+z": [Vector3(cx, 0, cz + hz - T * 0.5), size.x, true], "-z": [Vector3(cx, 0, cz - hz + T * 0.5), size.x, true],
		"+x": [Vector3(cx + hx - T * 0.5, 0, cz), size.z - T * 2.0, false], "-x": [Vector3(cx - hx + T * 0.5, 0, cz), size.z - T * 2.0, false]}
	# Hotfix 0.2.1: as laterais ficam ENTRE a frente e o fundo. Antes as quatro
	# paredes se cruzavam nos cantos com faces no mesmo plano (parede "tremendo").
	var wall_height := top - floor
	for side in walls:
		var center: Vector3 = walls[side][0]
		var length: float = walls[side][1]
		var along_x: bool = walls[side][2]
		var mid_y := floor + wall_height * 0.5
		if side != door:
			_box(Vector3(center.x, mid_y, center.z), Vector3(length, wall_height, T) if along_x else Vector3(T, wall_height, length), wall, material, true)
			continue
		# Parede da entrada: dois trechos e a verga acima do vão.
		var piece := (length - door_width) * 0.5
		for sign in [-1.0, 1.0]:
			var offset: float = (door_width * 0.5 + piece * 0.5) * float(sign)
			var at := center + (Vector3(offset, 0, 0) if along_x else Vector3(0, 0, offset))
			_box(Vector3(at.x, mid_y, at.z), Vector3(piece, wall_height, T) if along_x else Vector3(T, wall_height, piece), wall, material, true)
		var lintel := wall_height - door_height
		_box(Vector3(center.x, floor + door_height + lintel * 0.5, center.z), Vector3(door_width, lintel, T) if along_x else Vector3(T, lintel, door_width), wall, material, true)
		# Batente escuro em volta do vão (marca a entrada de longe).
		var frame := wall.darkened(0.45)
		_box(Vector3(center.x, floor + door_height + 0.06, center.z), Vector3(door_width + 0.3, 0.16, T + 0.06) if along_x else Vector3(T + 0.06, 0.16, door_width + 0.3), frame, "matte", false)
		var outward_dir := (Vector3(0, 0, 1) if side == "+z" else Vector3(0, 0, -1)) if along_x else (Vector3(1, 0, 0) if side == "+x" else Vector3(-1, 0, 0))
		_entrances.append({"outside": _site_transform * (center + outward_dir * 3.2 + Vector3(0, floor, 0)),
			"inside": _site_transform * (center - outward_dir * 2.0 + Vector3(0, floor, 0))})
		# Degrau/rampa curta quando o piso fica acima do chão na porta.
		var outward := (Vector3(0, 0, 1) if side == "+z" else Vector3(0, 0, -1)) if along_x else (Vector3(1, 0, 0) if side == "+x" else Vector3(-1, 0, 0))
		var step := center + outward * 0.9
		var rise := floor - _ground(step.x, step.z)
		if rise > 0.08:
			var yaw := atan2(-outward.x, -outward.z)
			_ramp(step.x, step.z, door_width, 1.5, rise, yaw, floor_color.darkened(0.15))
	# Teto (dá para andar em cima) e beiral.
	_box(Vector3(cx, top + 0.15, cz), Vector3(size.x + 0.4, 0.3, size.z + 0.4), roof_color, "matte", true)
	_dress_hollow(cx, cz, size, floor, top, wall, floor_color, roof_color, door, door_width, door_height)
	_footprint(Vector3(cx, 0, cz), Vector2(size.x, size.z) * 0.5, 0.0)
	return {"floor": floor, "top": top + 0.3}


## Luminária de teto (painel que brilha, sem luz real: barato no celular).
func _ceiling_light(x: float, z: float, y: float, length := 2.4) -> void:
	_box(Vector3(x, y - 0.06, z), Vector3(length, 0.08, 0.4), Color(0.95, 0.98, 1.0), "glow", false)


func _crate(x: float, z: float, size := 1.2, yaw := 0.0, lift := 0.0) -> float:
	return _block(x, z, Vector3.ONE * size, Color(0.62, 0.45, 0.26), "matte", true, yaw, lift)


func _container(x: float, z: float, yaw: float, color: Color) -> void:
	var top := _block(x, z, Vector3(2.45, 2.6, 6.1), color, "metal", true, yaw)
	# Frisos das portas: só visual, mesma caixa de colisão.
	var basis := Basis(Vector3.UP, yaw)
	for side in [-1.0, 1.0]:
		var offset: Vector3 = basis * Vector3(0, 0, side * 3.07)
		_box(Vector3(x + offset.x, top - 1.3, z + offset.z), Vector3(2.3, 2.4, 0.06), color.darkened(0.3), "metal", false, Vector3(0, yaw, 0))


# ---------------------------------------------------------------- locais

func _build_lab() -> void:
	var white := Color(0.86, 0.89, 0.90)
	var teal := Color(0.16, 0.55, 0.60)
	var glass := Color(0.35, 0.95, 1.0)
	# 0.2.0: prédio principal com entrada aberta e laboratório por dentro.
	var room := _hollow(0, -4, Vector3(16, 5.6, 9), white, Color(0.72, 0.76, 0.78), teal, "+z", 2.6, 2.8)
	var floor: float = room.floor
	var top: float = room.top
	_box(Vector3(-4.6, floor + 2.6, 0.53), Vector3(5.2, 1.1, 0.06), glass, "glow", false)
	_box(Vector3(4.6, floor + 2.6, 0.53), Vector3(5.2, 1.1, 0.06), glass, "glow", false)
	_box(Vector3(0, floor + 2.6, -8.53), Vector3(15.2, 1.1, 0.06), glass, "glow", false)
	_box(Vector3(0, floor + 3.25, 1.4), Vector3(6, 0.25, 2.6), teal, "matte", false)
	# Por dentro: bancadas, armários, tanque de amostras brilhando e luminárias.
	for x in [-5.0, 5.0]:
		_box(Vector3(float(x), floor + 0.5, -4.0), Vector3(3.6, 1.0, 1.2), Color(0.80, 0.83, 0.85), "metal", true)
		_box(Vector3(float(x), floor + 1.08, -4.0), Vector3(3.4, 0.12, 1.0), Color(0.20, 0.24, 0.26), "matte", false)
		_box(Vector3(float(x) - 0.8, floor + 1.35, -4.0), Vector3(0.35, 0.45, 0.35), Color(0.4, 1.0, 0.7), "glow", false)
	_box(Vector3(-7.25, floor + 1.4, -6.5), Vector3(0.7, 2.8, 2.4), Color(0.62, 0.66, 0.70), "metal", true)
	_box(Vector3(7.25, floor + 1.4, -6.5), Vector3(0.7, 2.8, 2.4), Color(0.62, 0.66, 0.70), "metal", true)
	_column(0, -6.6, 0.9, 0.9, 0.3, Color(0.3, 0.32, 0.35), "metal", false, 12, floor - _ground(0, -6.6))
	_box(Vector3(0, floor + 1.4, -6.6), Vector3(1.1, 2.2, 1.1), Color(0.45, 0.95, 1.0), "glow", true)
	for x in [-4.0, 0.0, 4.0]:
		_ceiling_light(float(x), -4.0, top - 0.3)
	_loot_point(-2.2, -6.9, -2.2, -3.5, 0.0, floor)
	# Cúpula de pesquisa e antena com prato no telhado.
	_sphere(Vector3(-4, top + 0.5, -5), 2.3, Color(0.78, 0.84, 0.88), "metal")
	_box(Vector3(5, top + 4.25, -6), Vector3(0.28, 8.5, 0.28), Color(0.4, 0.42, 0.45), "metal", false)
	_box(Vector3(5, top + 7.5, -5.4), Vector3(2.4, 2.4, 0.18), Color(0.80, 0.82, 0.84), "metal", false, Vector3(-0.5, 0, 0))
	_box(Vector3(5, top + 8.9, -6), Vector3(0.35, 0.35, 0.35), Color(1.0, 0.25, 0.2), "glow", false)
	# Tanques químicos e contêineres de pesquisa (cobertura no pátio).
	_column(-11, -6, 1.4, 1.4, 3.6, Color(0.82, 0.86, 0.32), "metal")
	_column(-11, -1.8, 1.4, 1.4, 3.6, Color(0.82, 0.86, 0.32), "metal")
	_box(Vector3(-11, _ground(-11, -3.9) + 2.4, -3.9), Vector3(0.35, 0.35, 2.6), Color(0.4, 0.42, 0.45), "metal", false)
	_container(10.5, 7, 0.0, teal)
	_container(-6, 10, PI * 0.5, Color(0.80, 0.42, 0.20))
	_crate(4, 9.5)
	_crate(5.3, 9.5)
	_crate(4.6, 9.5, 1.1, 0.3, 1.2)
	_block(11.5, -5, Vector3(3.2, 1.1, 1.6), Color(0.28, 0.31, 0.34), "metal")
	# Cerca de segurança com quatro entradas.
	var half := 17.0
	_fence(Vector2(-half, -half), Vector2(half, -half), half, 6.0)
	_fence(Vector2(half, -half), Vector2(half, half), half, 6.0)
	_fence(Vector2(half, half), Vector2(-half, half), half, 6.0)
	_fence(Vector2(-half, half), Vector2(-half, -half), half, 6.0)
	_loot_point(-12, 6, -12, 9)
	_detail_lab(floor, top)


func _build_bunker() -> void:
	var concrete := Color(0.56, 0.57, 0.55)
	var earth := Color(0.40, 0.42, 0.26)
	var sand := Color(0.70, 0.62, 0.42)
	# 0.2.0: casamata com entrada aberta nos fundos e sala de comando por dentro;
	# dá para subir no teto pelas rampas de terra laterais.
	var room := _hollow(0, 0, Vector3(11, 3.0, 8), concrete, concrete.darkened(0.25), concrete.darkened(0.1), "-z", 2.2, 2.4)
	var floor: float = room.floor
	var top: float = room.top
	_box(Vector3(0, floor + 1.9, 4.03), Vector3(8.5, 0.35, 0.08), Color(0.05, 0.05, 0.06), "matte", false)
	_box(Vector3(-3.6, floor + 0.45, 2.9), Vector3(2.6, 0.9, 1.0), Color(0.24, 0.27, 0.22), "metal", true)
	_box(Vector3(-3.6, floor + 1.1, 3.25), Vector3(2.4, 0.5, 0.1), Color(0.3, 1.0, 0.45), "glow", false)
	_box(Vector3(4.6, floor + 0.9, 1.5), Vector3(1.0, 1.8, 3.2), Color(0.30, 0.32, 0.28), "metal", true)
	for x in [-2.5, 2.5]:
		_ceiling_light(float(x), 0.0, top - 0.3, 1.8)
	_loot_point(1.5, 2.2, 1.5, -0.8, PI, floor)
	_ramp(-8.6, 0, 3.2, 6.2, top - _ground(-8.6, 0), PI * 0.5, earth)
	_ramp(8.6, 0, 3.2, 6.2, top - _ground(8.6, 0), -PI * 0.5, earth)
	_box(Vector3(3.5, top + 2.6, -2.5), Vector3(0.18, 5.0, 0.18), Color(0.35, 0.36, 0.34), "metal", false)
	_box(Vector3(3.5, top + 5.1, -2.5), Vector3(0.25, 0.25, 0.25), Color(1.0, 0.3, 0.2), "glow", false)
	# Trincheira de sacos de areia (cobertura baixa, dá para escalar).
	for spec in [[0, 9.5, 9.0, 0.0], [-9.5, 7.5, 5.0, 0.9], [9.5, 7.5, 5.0, -0.9], [0, -9.0, 7.0, 0.0]]:
		_block(float(spec[0]), float(spec[1]), Vector3(float(spec[2]), 1.1, 1.0), sand, "matte", true, float(spec[3]))
	# Barreiras antitanque em X.
	for spec in [[-12, -4], [12, -5], [-5, 14], [6, 14]]:
		for angle in [0.75, -0.75]:
			_block(float(spec[0]), float(spec[1]), Vector3(2.6, 0.5, 0.5), Color(0.33, 0.30, 0.27), "metal", angle > 0.0, angle)
	_loot_point(0, 6.5, 5.5, 6.5, PI)
	_detail_bunker(floor, top)


func _build_warehouses() -> void:
	var wall := Color(0.62, 0.30, 0.22)
	var roof := Color(0.42, 0.45, 0.48)
	for spec in [[-7.5, 0.0], [7.5, 0.0]]:
		var cx: float = spec[0]
		var cz: float = spec[1]
		# Galpão aberto nos lados longos: entra-se andando; telhado alto não bloqueia.
		var span := _ground_span(cx, cz, 10, 14, 0.0)
		var height := 5.6
		_block(cx, cz - 7.0, Vector3(10, height, 0.3), wall)
		_block(cx - 4.85, cz + 1.5, Vector3(0.3, height, 7.0), wall)
		for z in [-6.8, -2.0, 2.0, 6.8]:
			_block(cx + 4.85, cz + float(z), Vector3(0.35, height, 0.35), Color(0.32, 0.34, 0.36), "metal")
		_box(Vector3(cx, span.y + height + 0.25, cz), Vector3(10.8, 0.4, 15), roof, "metal", true)
		_box(Vector3(cx, span.y + height + 0.9, cz), Vector3(0.6, 1.0, 14.9), roof.darkened(0.2), "metal", false)
		# Pilhas de caixas e paletes como cobertura interna.
		_crate(cx - 2.5, cz - 4.5)
		_crate(cx - 1.2, cz - 4.5)
		_crate(cx - 1.85, cz - 4.5, 1.1, 0.2, 1.2)
		_crate(cx + 2.0, cz + 3.5, 1.3, 0.4)
		_block(cx - 2.0, cz + 4.5, Vector3(2.4, 0.25, 1.6), Color(0.55, 0.40, 0.24), "matte", true)
	_container(0, 12, PI * 0.5, Color(0.22, 0.42, 0.66))
	_container(-14, 9, 0.2, Color(0.70, 0.55, 0.18))
	_block(15, -6, Vector3(2.0, 2.2, 3.2), Color(0.85, 0.62, 0.12), "metal")
	_loot_point(-7.5, 0.5, -3.0, 0.5)
	_loot_point(7.5, 0.5, 12.0, 0.5)
	_detail_warehouses()


func _build_power_plant() -> void:
	var concrete := Color(0.74, 0.74, 0.71)
	var brick := Color(0.58, 0.30, 0.24)
	# Torre de resfriamento (cone) e casa de turbinas com chaminé.
	_column(-6, -6, 6.0, 4.3, 15.0, concrete, "matte", true, 16)
	_column(-6, -6, 4.32, 4.6, 0.6, concrete.darkened(0.15), "matte", false, 16, 14.4)
	# 0.2.0: casa de turbinas com entrada aberta e a turbina por dentro.
	var room := _hollow(7, -3, Vector3(9, 6.6, 7), brick, Color(0.45, 0.46, 0.46), Color(0.30, 0.31, 0.32), "+z", 2.6, 3.0)
	var floor: float = room.floor
	var top: float = room.top
	_box(Vector3(4.2, floor + 4.2, 0.53), Vector3(2.6, 1.0, 0.06), Color(1.0, 0.78, 0.35), "glow", false)
	_box(Vector3(9.8, floor + 4.2, 0.53), Vector3(2.6, 1.0, 0.06), Color(1.0, 0.78, 0.35), "glow", false)
	var turbine := CylinderMesh.new()
	turbine.top_radius = 1.25
	turbine.bottom_radius = 1.25
	turbine.height = 5.0
	turbine.radial_segments = 14
	turbine.rings = 1
	_append(turbine, Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(7, floor + 1.45, -4.6)), Color(0.55, 0.60, 0.40), "metal")
	_box(Vector3(7, floor + 0.55, -4.6), Vector3(5.2, 1.1, 2.6), Color(0.30, 0.32, 0.30), "metal", true)
	_box(Vector3(10.7, floor + 0.7, -1.4), Vector3(0.9, 1.4, 2.4), Color(0.26, 0.28, 0.30), "metal", true)
	_box(Vector3(10.22, floor + 1.15, -1.4), Vector3(0.06, 0.6, 2.0), Color(1.0, 0.65, 0.2), "glow", false)
	for x in [5.0, 9.0]:
		_ceiling_light(float(x), -3.0, top - 0.3)
	_column(12.6, -5, 0.9, 0.75, 19.0, Color(0.70, 0.68, 0.66), "matte", true, 10)
	_box(Vector3(12.6, _ground(12.6, -5) + 17.0, -5), Vector3(1.9, 0.5, 1.9), Color(0.85, 0.25, 0.22), "matte", false)
	# Pátio de transformadores cercado e torres de transmissão.
	for x in [-3.0, 0.5, 4.0]:
		_block(float(x), 8.5, Vector3(2.2, 2.3, 1.8), Color(0.40, 0.48, 0.38), "metal")
		_block(float(x), 8.5, Vector3(0.4, 0.8, 0.4), Color(0.85, 0.82, 0.72), "matte", false, 0.0, 2.3)
	_fence(Vector2(-6, 12.5), Vector2(7, 12.5))
	_fence(Vector2(-6, 5.5), Vector2(-6, 12.5))
	for spec in [[-15.5, 6.0], [15.5, 9.0]]:
		var px: float = spec[0]
		var pz: float = spec[1]
		var g := _ground(px, pz)
		for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			_box(Vector3(px + corner.x * 0.9, g + 5.5, pz + corner.y * 0.9), Vector3(0.22, 11.0, 0.22), Color(0.45, 0.47, 0.50), "metal", false, Vector3(corner.y * 0.06, 0, -corner.x * 0.06))
		_box(Vector3(px, g + 9.5, pz), Vector3(5.0, 0.25, 0.25), Color(0.45, 0.47, 0.50), "metal", false)
		_box(Vector3(px, g + 5.5, pz), Vector3(1.6, 1.6, 1.6), Color(0.45, 0.47, 0.50), "metal", true)
	# Tubulação baixa entre a torre e a casa de turbinas (dá para pular por cima).
	_box(Vector3(1.0, _ground(1.0, -3) + 0.9, -3), Vector3(4.5, 0.7, 0.7), Color(0.62, 0.64, 0.66), "metal", true)
	_loot_point(4.2, -1.6, 7.0, -1.6, 0.0, floor)
	_loot_point(-12, 8, -12, 11)
	_detail_power_plant(floor, top)


func _build_outpost() -> void:
	var wood := Color(0.48, 0.34, 0.22)
	var platform_y := 5.4
	var g := _ground(0, 0)
	# Quatro pernas, plataforma com parapeito e telhado; rampa de madeira para subir.
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_block(corner.x * 2.0, corner.y * 2.0, Vector3(0.4, g + platform_y - _ground(corner.x * 2.0, corner.y * 2.0), 0.4), wood.darkened(0.2))
		_box(Vector3(corner.x * 2.0, g + platform_y + 1.7, corner.y * 2.0), Vector3(0.22, 3.4, 0.22), wood.darkened(0.2), "matte", false)
	_box(Vector3(0, g + platform_y - 0.15, 0), Vector3(4.8, 0.3, 4.8), wood, "matte", true)
	for side in [[0.0, -2.35, 4.8, 0.12], [-2.35, 0.0, 0.12, 4.8], [2.35, 0.0, 0.12, 4.8]]:
		_box(Vector3(float(side[0]), g + platform_y + 0.5, float(side[1])), Vector3(float(side[2]), 1.0, float(side[3])), wood.lightened(0.1), "matte", true)
	for x in [-1.75, 1.75]:
		_box(Vector3(float(x), g + platform_y + 0.5, 2.35), Vector3(1.3, 1.0, 0.12), wood.lightened(0.1), "matte", true)
	_box(Vector3(0, g + platform_y + 3.5, 0), Vector3(5.4, 0.25, 5.4), Color(0.30, 0.33, 0.24), "matte", true)
	_box(Vector3(1.6, g + platform_y + 1.25, -1.6), Vector3(0.5, 0.5, 0.7), Color(1.0, 0.95, 0.7), "glow", false)
	# A rampa chega pela abertura do parapeito (lado +z).
	var ramp_length := 11.5
	_ramp(0, 2.4 + ramp_length * 0.5, 1.6, ramp_length, g + platform_y - _ground(0, 2.4 + ramp_length * 0.5), PI, wood)
	# Sacos de areia na base.
	for spec in [[-5.0, -3.0, 0.6], [5.0, -3.5, -0.6], [-4.0, 5.0, -0.9]]:
		_block(float(spec[0]), float(spec[1]), Vector3(3.0, 1.0, 0.9), Color(0.70, 0.62, 0.42), "matte", true, float(spec[2]))
	_loot_point(-3.2, -6.0, -3.2, -9.0)
	_detail_outpost(platform_y)


func _build_corrupted_forest() -> void:
	var stone := Color(0.30, 0.27, 0.33)
	var crystal := Color(0.72, 0.30, 1.0)
	var bark := Color(0.13, 0.10, 0.13)
	# 0.2.0: no centro, a árvore-mãe corrompida (modelo do Blender em CorruptedForest020).
	# Só o tronco tem colisão: um cilindro escondido dentro da casca.
	_column(0, 0, 0.9, 0.62, 5.0, bark, "matte", true, 8, 0.0, false)
	# Círculo de pedras antigas em volta das raízes.
	for index in 8:
		var angle := TAU * float(index) / 8.0
		var at := Vector2(cos(angle), sin(angle)) * 7.2
		var tall := 2.6 if index % 2 == 0 else 1.6
		_block(at.x, at.y, Vector3(0.9, tall, 0.7), stone, "matte", true, -angle)
	# Cristais roxos espalhados entre as árvores (sem invadir troncos).
	var spots := [Vector2(10, 3), Vector2(-9, 8), Vector2(4, -12), Vector2(-13, -6), Vector2(15, -9), Vector2(-4, 16),
		Vector2(13, 13), Vector2(-17, 4), Vector2(1, 19), Vector2(-11, -15), Vector2(18, 1), Vector2(8, -18)]
	for index in spots.size():
		var spot: Vector2 = spots[index]
		if not _free_of_trees(spot, 2.2): continue
		_column(spot.x, spot.y, 0.42, 0.04, 1.6 + 0.4 * float(index % 3), crystal, "glow", true, 5)
		_column(spot.x + 0.7, spot.y - 0.4, 0.28, 0.03, 1.0, crystal.lightened(0.2), "glow", false, 5)
		_column(spot.x - 0.5, spot.y + 0.6, 0.22, 0.03, 0.8, crystal.darkened(0.15), "glow", false, 5)
	# Baús entre as raízes, com a chegada pelo lado (as raízes não deixam chegar pelo tronco).
	for angle in [deg_to_rad(67.5), deg_to_rad(247.5)]:
		var chest := Vector2(cos(angle), sin(angle)) * 5.0
		var side := Vector2(cos(angle + 0.44), sin(angle + 0.44)) * 5.0
		_loot_point(chest.x, chest.y, side.x, side.y)
	_detail_corrupted_forest()
	var fx := CorruptedForest020.new()
	fx.name = "CorruptedForest020"
	add_child(fx)
	fx.setup(_site_transform.origin, _quality)


func _free_of_trees(local: Vector2, radius: float) -> bool:
	var world := _site_transform * Vector3(local.x, 0, local.y)
	for tree in _trees:
		if Vector2(tree.x - world.x, tree.z - world.z).length() < radius: return false
	return true


# ---------------------------------------------------------------- 0.2.4: acabamento
# Tudo abaixo é só visual (sem colisão, sem pegada, sem obstáculo): os locais ganham
# rodapé, cornija, quinas, molduras, móveis, tubos, treliças e sinalização, sem mudar
# a jogabilidade nem a lista de obstáculos exportada para o servidor (world.json).

## Viga entre dois pontos (treliça, cabo, corrimão, tubo fino).
func _beam(a: Vector3, b: Vector3, thickness: float, color: Color, material := "metal") -> void:
	var length := a.distance_to(b)
	if length < 0.01: return
	var forward := (b - a) / length
	var up := Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x := up.cross(forward).normalized()
	var y := forward.cross(x).normalized()
	_append(_unit_box(), Transform3D(Basis(x, y, forward), (a + b) * 0.5).scaled_local(Vector3(thickness, thickness, length)), color, material)


## Cilindro solto (tubo, flange, tambor, poste). "axis" é a direção do eixo.
func _cylinder(center: Vector3, radius: float, height: float, color: Color, material := "metal", axis := Vector3.UP,
		sides := 10, top_radius := -1.0) -> void:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top_radius < 0.0 else top_radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	var y := axis.normalized()
	var helper := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
	var x := y.cross(helper).normalized()
	var z := x.cross(y).normalized()
	_append(mesh, Transform3D(Basis(x, y, z), center), color, material)


## Faixa em volta do prédio (por fora ou por dentro das paredes), com vão na porta.
func _band(cx: float, cz: float, size: Vector3, y0: float, y1: float, depth: float, color: Color,
		door := "", door_width := 0.0, inner := false, material := "matte") -> void:
	const T := 0.3
	var hx := size.x * 0.5 - T - depth * 0.5 if inner else size.x * 0.5 + depth * 0.5
	var hz := size.z * 0.5 - T - depth * 0.5 if inner else size.z * 0.5 + depth * 0.5
	var height := y1 - y0
	var mid := (y0 + y1) * 0.5
	for side in ["+z", "-z", "+x", "-x"]:
		var along_x: bool = side in ["+z", "-z"]
		var length := (hx * 2.0 + depth) if along_x else (hz * 2.0 - depth)
		var center := Vector3(cx, mid, cz + (hz if side == "+z" else -hz)) if along_x \
				else Vector3(cx + (hx if side == "+x" else -hx), mid, cz)
		if side == door and door_width > 0.0:
			var piece := (length - door_width) * 0.5
			if piece < 0.05: continue
			for sign in [-1.0, 1.0]:
				var offset: float = (door_width * 0.5 + piece * 0.5) * float(sign)
				var at := center + (Vector3(offset, 0, 0) if along_x else Vector3(0, 0, offset))
				_box(at, Vector3(piece, height, depth) if along_x else Vector3(depth, height, piece), color, material, false)
		else:
			_box(center, Vector3(length, height, depth) if along_x else Vector3(depth, height, length), color, material, false)


## Acabamento comum dos prédios ocos: rodapé, quinas, cornija, platibanda, batente,
## luminária da porta, calhas; por dentro rodapé, lambri, vigas e juntas do piso.
func _dress_hollow(cx: float, cz: float, size: Vector3, floor: float, ceiling: float, wall: Color,
		floor_color: Color, roof_color: Color, door: String, door_width: float, door_height: float) -> void:
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	_band(cx, cz, size, floor - 0.5, floor + 0.55, 0.1, wall.darkened(0.32), door, door_width)
	_band(cx, cz, size, ceiling - 0.38, ceiling - 0.02, 0.12, wall.lightened(0.12))
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_box(Vector3(cx + corner.x * (hx + 0.04), (floor - 0.5 + ceiling) * 0.5, cz + corner.y * (hz + 0.04)),
				Vector3(0.46, ceiling - floor + 0.5, 0.46), wall.darkened(0.16), "matte", false)
	# Platibanda baixa em volta do terraço (o teto continua andável).
	var roof := ceiling + 0.3
	_band(cx, cz, Vector3(size.x + 0.04, 0, size.z + 0.04), roof, roof + 0.32, 0.18, roof_color.darkened(0.18))
	# Calhas descendo em duas quinas.
	for corner in [Vector2(1, -1), Vector2(-1, -1)]:
		_cylinder(Vector3(cx + corner.x * (hx + 0.32), (floor + roof) * 0.5 - 0.2, cz + corner.y * (hz - 0.3)), 0.07,
				roof - floor + 0.4, Color(0.42, 0.44, 0.46), "metal", Vector3.UP, 6)
	# Batente, soleira e luminária sobre a entrada.
	var axis_x := door in ["+z", "-z"]
	var sign := 1.0 if door in ["+z", "+x"] else -1.0
	var face := (Vector3(cx, 0, cz + sign * (hz + 0.06)) if axis_x else Vector3(cx + sign * (hx + 0.06), 0, cz))
	var along := Vector3.RIGHT if axis_x else Vector3.BACK
	var out := (Vector3.BACK if axis_x else Vector3.RIGHT) * sign
	for side in [-1.0, 1.0]:
		var post := face + along * float(side) * (door_width * 0.5 + 0.12) + Vector3(0, floor + door_height * 0.5, 0)
		_box(post, (Vector3(0.24, door_height, 0.16) if axis_x else Vector3(0.16, door_height, 0.24)), wall.darkened(0.5), "matte", false)
	_box(face + Vector3(0, floor + 0.03, 0) - out * 0.3, (Vector3(door_width, 0.06, 0.9) if axis_x else Vector3(0.9, 0.06, door_width)),
			floor_color.darkened(0.25), "matte", false)
	_box(face + out * 0.12 + Vector3(0, floor + door_height + 0.42, 0), (Vector3(0.6, 0.14, 0.22) if axis_x else Vector3(0.22, 0.14, 0.6)),
			Color(0.20, 0.21, 0.22), "metal", false)
	_box(face + out * 0.16 + Vector3(0, floor + door_height + 0.33, 0), (Vector3(0.5, 0.05, 0.16) if axis_x else Vector3(0.16, 0.05, 0.5)),
			Color(1.0, 0.92, 0.7), "glow", false)
	# Por dentro.
	_band(cx, cz, size, floor, floor + 0.14, 0.04, floor_color.darkened(0.35), door, door_width, true)
	_band(cx, cz, size, floor + 0.14, floor + 1.05, 0.02, wall.darkened(0.14), door, door_width, true)
	_band(cx, cz, size, floor + 1.05, floor + 1.12, 0.05, wall.darkened(0.3), door, door_width, true)
	for z in [cz - hz + 1.5, cz + hz - 1.5]:
		_box(Vector3(cx, ceiling - 0.13, z), Vector3(size.x - 0.6, 0.26, 0.22), roof_color.darkened(0.25), "matte", false)
	var tile := 1.5
	var lines_x := floori((size.x - 0.6) / tile)
	for index in range(1, lines_x + 1):
		var x := cx - hx + 0.3 + index * tile
		if x > cx + hx - 0.4: break
		_box(Vector3(x, floor + 0.006, cz), Vector3(0.035, 0.014, size.z - 0.62), floor_color.darkened(0.22), "matte", false)
	var lines_z := floori((size.z - 0.6) / tile)
	for index in range(1, lines_z + 1):
		var z := cz - hz + 0.3 + index * tile
		if z > cz + hz - 0.4: break
		_box(Vector3(cx, floor + 0.006, z), Vector3(size.x - 0.62, 0.014, 0.035), floor_color.darkened(0.22), "matte", false)


## Moldura de janela com peitoril e travessas, num plano de z (ou de x se "lateral").
func _window_frame(center: Vector3, width: float, height: float, color: Color, lateral := false, mullion := 1.3) -> void:
	var span := func(w: float, h: float, d: float) -> Vector3: return Vector3(d, h, w) if lateral else Vector3(w, h, d)
	var along := Vector3.BACK if lateral else Vector3.RIGHT
	_box(center + Vector3(0, height * 0.5 + 0.06, 0), span.call(width + 0.3, 0.12, 0.16), color, "matte", false)
	_box(center - Vector3(0, height * 0.5 + 0.08, 0), span.call(width + 0.4, 0.14, 0.26), color, "matte", false)
	for side in [-1.0, 1.0]:
		_box(center + along * float(side) * (width * 0.5 + 0.06), span.call(0.12, height + 0.24, 0.16), color, "matte", false)
	var count := int(round(width / mullion))
	for index in range(1, count):
		_box(center + along * (-width * 0.5 + width * float(index) / float(count)), span.call(0.07, height, 0.12), color.darkened(0.15), "matte", false)


## Sacos de areia empilhados por cima do bloco de colisão (mesmo volume, cara de saco).
func _sandbags(x: float, z: float, length: float, yaw: float, height := 1.1, depth := 1.0) -> void:
	var basis := Basis(Vector3.UP, yaw)
	var ground := _ground_span(x, z, length, depth, yaw).y
	var rows := 3
	var row_height := height / float(rows)
	for row in rows:
		var count := maxi(2, int(round(length / 0.62)))
		var bag := length / float(count)
		var shift := bag * 0.5 if row % 2 == 1 else 0.0
		for index in count:
			var u := -length * 0.5 + bag * (float(index) + 0.5) + shift
			if u > length * 0.5 - bag * 0.25: continue
			var tone := Color(0.72, 0.64, 0.44).darkened(0.05 * float((index * 3 + row) % 4))
			var at: Vector3 = Vector3(x, 0, z) + basis * Vector3(u, 0, 0)
			at.y = ground + row_height * (float(row) + 0.5)
			_box(at, Vector3(bag * 0.96, row_height * 0.95, depth + 0.06), tone, "matte", false, Vector3(0, yaw, 0))


## Algarismo de sete segmentos pintado na parede (galpões numerados).
func _digit(center: Vector3, digit: int, height: float, color: Color, mirror := false) -> void:
	const SEGMENTS := {1: "bc", 2: "abged", 3: "abgcd", 4: "fgbc"}
	var w := height * 0.5
	var t := height * 0.13
	var s := -1.0 if mirror else 1.0
	var spec := {"a": [Vector3(0, height * 0.5, 0), Vector3(w, t, 0.04)], "g": [Vector3(0, 0, 0), Vector3(w, t, 0.04)],
		"d": [Vector3(0, -height * 0.5, 0), Vector3(w, t, 0.04)],
		"b": [Vector3(s * w * 0.5, height * 0.25, 0), Vector3(t, height * 0.5, 0.04)], "c": [Vector3(s * w * 0.5, -height * 0.25, 0), Vector3(t, height * 0.5, 0.04)],
		"f": [Vector3(-s * w * 0.5, height * 0.25, 0), Vector3(t, height * 0.5, 0.04)], "e": [Vector3(-s * w * 0.5, -height * 0.25, 0), Vector3(t, height * 0.5, 0.04)]}
	for segment in str(SEGMENTS.get(digit, "")):
		_box(center + spec[segment][0], spec[segment][1], color, "matte", false)


## Poste de luz do pátio com braço e luminária acesa.
func _lamp_post(x: float, z: float, toward: Vector2, height := 4.6) -> void:
	var g := _ground(x, z)
	var dir := toward.normalized() * 0.9
	_cylinder(Vector3(x, g + height * 0.5, z), 0.08, height, Color(0.28, 0.30, 0.33), "metal", Vector3.UP, 8)
	_beam(Vector3(x, g + height - 0.1, z), Vector3(x + dir.x, g + height + 0.05, z + dir.y), 0.07, Color(0.28, 0.30, 0.33))
	_box(Vector3(x + dir.x, g + height, z + dir.y), Vector3(0.5, 0.14, 0.3), Color(0.22, 0.23, 0.25), "metal", false)
	_box(Vector3(x + dir.x, g + height - 0.09, z + dir.y), Vector3(0.4, 0.04, 0.22), Color(1.0, 0.93, 0.72), "glow", false)


## Faixa zebrada amarela e preta no chão (de "a" até "b"), em pedaços de "step".
func _hazard(a: Vector3, b: Vector3, width: float, step := 0.5) -> void:
	var length := a.distance_to(b)
	var count := maxi(1, int(length / step))
	for index in count:
		var p := a.lerp(b, (float(index) + 0.5) / float(count))
		var dir := (b - a).normalized()
		var color := Color(0.95, 0.76, 0.12) if index % 2 == 0 else Color(0.12, 0.12, 0.12)
		_box(p, Vector3(width, 0.02, length / float(count) * 0.98) if absf(dir.z) > absf(dir.x) else Vector3(length / float(count) * 0.98, 0.02, width),
				color, "matte", false)


func _detail_lab(floor: float, top: float) -> void:
	var white := Color(0.86, 0.89, 0.90)
	var teal := Color(0.16, 0.55, 0.60)
	var ceiling := top - 0.3
	var frame := white.darkened(0.28)
	_window_frame(Vector3(-4.6, floor + 2.6, 0.56), 5.2, 1.1, frame)
	_window_frame(Vector3(4.6, floor + 2.6, 0.56), 5.2, 1.1, frame)
	_window_frame(Vector3(0, floor + 2.6, -8.56), 15.2, 1.1, frame, false, 1.9)
	# Marquise com pilares e letreiro com o símbolo Ω aceso.
	for x in [-2.75, 2.75]:
		_cylinder(Vector3(x, floor + 1.57, 2.55), 0.09, 3.14, teal.darkened(0.3), "metal", Vector3.UP, 8)
	_box(Vector3(0, floor + 3.42, 2.66), Vector3(6.0, 0.12, 0.1), Color(0.5, 1.0, 1.0), "glow", false)
	_box(Vector3(0, floor + 4.35, 0.6), Vector3(4.8, 0.95, 0.1), teal.darkened(0.35), "matte", false)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.22
	ring.outer_radius = 0.33
	ring.rings = 12
	ring.ring_segments = 6
	_append(ring, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-1.6, floor + 4.38, 0.68)), Color(0.45, 1.0, 1.0), "glow")
	for index in 3:
		_box(Vector3(-0.6 + index * 1.05, floor + 4.36, 0.67), Vector3(0.8, 0.16 if index != 1 else 0.3, 0.04), Color(0.9, 1.0, 1.0), "glow", false)
	_box(Vector3(0.45, floor + 4.08, 0.67), Vector3(2.9, 0.05, 0.04), Color(0.45, 1.0, 1.0), "glow", false)
	# Bancadas: monitores acesos, capela de exaustão com duto e frascos.
	for x in [-5.0, 5.0]:
		_box(Vector3(x + 0.7, floor + 1.18, -4.35), Vector3(0.12, 0.2, 0.12), Color(0.2, 0.22, 0.24), "metal", false)
		_box(Vector3(x + 0.7, floor + 1.5, -4.35), Vector3(0.78, 0.5, 0.06), Color(0.12, 0.13, 0.15), "metal", false)
		_box(Vector3(x + 0.7, floor + 1.5, -4.31), Vector3(0.68, 0.4, 0.02), Color(0.35, 0.85, 1.0), "glow", false)
		_box(Vector3(x + 0.7, floor + 1.15, -3.9), Vector3(0.6, 0.03, 0.22), Color(0.16, 0.17, 0.19), "metal", false)
		_box(Vector3(x, floor + 3.1, -4.2), Vector3(3.5, 0.55, 1.0), Color(0.74, 0.78, 0.80), "metal", false)
		_box(Vector3(x, floor + 2.8, -3.72), Vector3(3.3, 0.06, 0.04), Color(0.95, 0.98, 1.0), "glow", false)
		_box(Vector3(x, (floor + 3.38 + ceiling) * 0.5, -4.4), Vector3(0.45, ceiling - floor - 3.38, 0.45), Color(0.62, 0.66, 0.70), "metal", false)
		for jar in 4:
			_cylinder(Vector3(x - 1.4 + jar * 0.28, floor + 1.24, -3.75), 0.07, 0.2, [Color(0.4, 1.0, 0.7), Color(1.0, 0.5, 0.9), Color(0.5, 0.8, 1.0), Color(1.0, 0.9, 0.4)][jar], "glow", Vector3.UP, 6)
	# Prateleiras no fundo com amostras, pastas e caixas.
	for x0 in [-6.6, 2.6]:
		for post in 3:
			_box(Vector3(x0 + post * 2.0, floor + 1.1, -7.95), Vector3(0.06, 2.2, 0.42), Color(0.45, 0.48, 0.52), "metal", false)
		for level in 3:
			var y: float = floor + 0.5 + level * 0.75
			_box(Vector3(x0 + 2.0, y, -7.95), Vector3(4.1, 0.05, 0.44), Color(0.58, 0.62, 0.66), "metal", false)
			for item in 6:
				var ix: float = x0 + 0.3 + item * 0.65
				if (item + level) % 3 == 0:
					_box(Vector3(ix, y + 0.17, -7.95), Vector3(0.36, 0.3, 0.3), Color(0.62, 0.47, 0.3), "matte", false)
				else:
					_cylinder(Vector3(ix, y + 0.12, -7.95), 0.08, 0.2, [Color(0.4, 1.0, 0.7), Color(0.5, 0.8, 1.0), Color(1.0, 0.5, 0.9)][item % 3], "glow", Vector3.UP, 6)
	# Quadros brancos na parede da frente.
	for x in [-5.0, 5.0]:
		_box(Vector3(x, floor + 1.9, 0.17), Vector3(2.5, 1.25, 0.04), Color(0.2, 0.22, 0.24), "matte", false)
		_box(Vector3(x, floor + 1.9, 0.14), Vector3(2.35, 1.1, 0.03), Color(0.96, 0.97, 0.98), "glow", false)
		for line in 3:
			_box(Vector3(x - 0.3 + line * 0.15, floor + 2.2 - line * 0.25, 0.12), Vector3(1.3 - line * 0.3, 0.03, 0.01), [teal, Color(0.8, 0.2, 0.2), Color(0.2, 0.3, 0.7)][line], "matte", false)
	# Tubulação no teto, faixa zebrada e tampas do tanque de amostras.
	for z in [-7.5, -7.85]:
		_cylinder(Vector3(0, ceiling - 0.4, z), 0.09, 15.0, Color(0.55, 0.6, 0.64), "metal", Vector3.RIGHT, 8)
	for x in [-6.0, -2.0, 2.0, 6.0]:
		_box(Vector3(x, ceiling - 0.25, -7.67), Vector3(0.06, 0.4, 0.6), Color(0.35, 0.37, 0.4), "metal", false)
	_cylinder(Vector3(0, floor + 0.36, -6.6), 0.7, 0.16, Color(0.3, 0.32, 0.35), "metal", Vector3.UP, 12)
	_cylinder(Vector3(0, floor + 2.58, -6.6), 0.7, 0.22, Color(0.3, 0.32, 0.35), "metal", Vector3.UP, 12)
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_box(Vector3(corner.x * 0.6, floor + 1.45, -6.6 + corner.y * 0.6), Vector3(0.06, 2.1, 0.06), Color(0.55, 0.6, 0.64), "metal", false)
	for index in 16:
		var angle := TAU * index / 16.0
		_box(Vector3(cos(angle) * 1.3, floor + 0.012, -6.6 + sin(angle) * 1.3), Vector3(0.42, 0.016, 0.16),
				Color(0.95, 0.76, 0.12) if index % 2 == 0 else Color(0.12, 0.12, 0.12), "matte", false, Vector3(0, -angle, 0))
	# Terraço: placas solares inclinadas e máquinas de ar-condicionado.
	for z in [-2.0, -4.3]:
		_box(Vector3(1.3, top + 0.75, z), Vector3(3.0, 0.08, 1.8), Color(0.14, 0.22, 0.42), "metal", false, Vector3(-0.4, 0, 0))
		_box(Vector3(1.3, top + 0.8, z), Vector3(3.04, 0.04, 0.06), Color(0.7, 0.72, 0.75), "metal", false, Vector3(-0.4, 0, 0))
		for x in [0.1, 2.5]:
			_box(Vector3(x, top + 0.35, z + 0.5), Vector3(0.08, 0.7, 0.08), Color(0.5, 0.52, 0.55), "metal", false)
	for spec in [[-6.6, -1.3], [6.4, -1.6]]:
		_box(Vector3(spec[0], top + 0.45, spec[1]), Vector3(1.4, 0.9, 1.0), Color(0.78, 0.8, 0.82), "metal", false)
		_cylinder(Vector3(spec[0], top + 0.92, spec[1]), 0.38, 0.05, Color(0.15, 0.16, 0.18), "metal", Vector3.UP, 10)
	# Pátio: postes de luz nos cantos e calçada até a portaria.
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_lamp_post(corner.x * 14.5, corner.y * 14.5, -corner)
	for index in 8:
		var z: float = 1.6 + index * 2.0
		var g := _ground(0, z)
		_box(Vector3(0, g + 0.03, z), Vector3(2.8, 0.06, 2.02), Color(0.66, 0.67, 0.66), "matte", false)
		_box(Vector3(0, g + 0.065, z), Vector3(0.14, 0.012, 0.9), Color(0.95, 0.95, 0.92), "matte", false)
	for x in [-1.6, 1.6]:
		_box(Vector3(x, _ground(x, 17.0) + 1.3, 17.0), Vector3(0.12, 2.6, 0.12), Color(0.95, 0.76, 0.12), "metal", false)
	_box(Vector3(0, _ground(0, 17.0) + 2.55, 17.0), Vector3(3.4, 0.5, 0.08), Color(0.12, 0.13, 0.15), "metal", false)
	_box(Vector3(0, _ground(0, 17.0) + 2.55, 17.05), Vector3(3.0, 0.08, 0.02), Color(0.45, 1.0, 1.0), "glow", false)


func _detail_bunker(floor: float, top: float) -> void:
	var concrete := Color(0.56, 0.57, 0.55)
	var ceiling := top - 0.3
	# Seteira com aba de concreto e camuflagem pintada.
	_box(Vector3(0, floor + 2.32, 4.3), Vector3(9.2, 0.18, 0.56), concrete.darkened(0.12), "matte", false)
	_box(Vector3(0, floor + 1.66, 4.12), Vector3(8.8, 0.1, 0.24), concrete.darkened(0.2), "matte", false)
	var patches := [[-4.2, 0.7, 1.6, 0.9, 0], [-1.4, 0.4, 2.0, 0.6, 1], [2.2, 0.8, 1.4, 1.0, 2], [4.4, 0.35, 1.0, 0.55, 0],
		[-3.0, 2.65, 1.8, 0.5, 2], [1.0, 2.7, 2.2, 0.45, 0], [3.9, 2.6, 1.2, 0.6, 1], [0.0, 1.2, 1.2, 0.4, 2]]
	var camo := [Color(0.36, 0.38, 0.22), Color(0.42, 0.33, 0.22), Color(0.24, 0.26, 0.19)]
	for spec in patches:
		_box(Vector3(spec[0], floor + spec[1], 4.04), Vector3(spec[2], spec[3], 0.04), camo[spec[4]], "matte", false)
		_box(Vector3(spec[0] + 0.3, floor + spec[1] + 0.1, 4.05), Vector3(spec[2] * 0.55, spec[3] * 0.7, 0.04), camo[(spec[4] + 1) % 3], "matte", false)
	# Porta blindada aberta, encostada na parede, com volante; zebrado no batente e sirene.
	_box(Vector3(2.25, floor + 1.2, -4.2), Vector3(2.2, 2.4, 0.16), Color(0.33, 0.36, 0.30), "metal", false)
	for y in [0.5, 1.2, 1.9]:
		_box(Vector3(2.25, floor + y, -4.3), Vector3(2.0, 0.08, 0.05), Color(0.25, 0.27, 0.23), "metal", false)
	var wheel := TorusMesh.new()
	wheel.inner_radius = 0.2
	wheel.outer_radius = 0.26
	wheel.rings = 10
	wheel.ring_segments = 4
	_append(wheel, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(2.25, floor + 1.2, -4.34)), Color(0.6, 0.15, 0.12), "metal")
	for side in [-1.0, 1.0]:
		for index in 6:
			_box(Vector3(side * 1.25, floor + 0.2 + index * 0.4, -4.12), Vector3(0.14, 0.38, 0.06),
					Color(0.95, 0.76, 0.12) if index % 2 == 0 else Color(0.12, 0.12, 0.12), "matte", false)
	_cylinder(Vector3(-1.7, floor + 2.75, -4.25), 0.14, 0.22, Color(1.0, 0.2, 0.15), "glow", Vector3.BACK, 8)
	# Periscópios e respiros no teto.
	for spec in [[-3.0, -1.5], [-1.2, 1.6], [2.0, 1.8]]:
		_cylinder(Vector3(spec[0], top + 0.45, spec[1]), 0.16, 0.9, Color(0.36, 0.38, 0.34), "metal", Vector3.UP, 8)
		_cylinder(Vector3(spec[0], top + 0.95, spec[1]), 0.3, 0.12, Color(0.3, 0.32, 0.28), "metal", Vector3.UP, 8)
	# Sacos de areia de verdade por cima dos blocos de cobertura.
	for spec in [[0, 9.5, 9.0, 0.0], [-9.5, 7.5, 5.0, 0.9], [9.5, 7.5, 5.0, -0.9], [0, -9.0, 7.0, 0.0]]:
		_sandbags(float(spec[0]), float(spec[1]), float(spec[2]), float(spec[3]))
	# Por dentro: rádios no console, cadeira, mapa na parede, armários, caixas de munição.
	_box(Vector3(-4.5, floor + 1.06, 2.75), Vector3(0.6, 0.32, 0.36), Color(0.22, 0.26, 0.2), "metal", false)
	_box(Vector3(-4.5, floor + 1.1, 2.56), Vector3(0.4, 0.12, 0.02), Color(1.0, 0.7, 0.2), "glow", false)
	_beam(Vector3(-4.3, floor + 1.2, 2.8), Vector3(-4.2, floor + 1.75, 2.85), 0.025, Color(0.15, 0.15, 0.15))
	_box(Vector3(-2.8, floor + 0.95, 2.6), Vector3(0.5, 0.06, 0.35), Color(0.15, 0.16, 0.15), "metal", false)
	_box(Vector3(-3.6, floor + 0.48, 1.85), Vector3(0.5, 0.07, 0.5), Color(0.25, 0.22, 0.2), "matte", false)
	_box(Vector3(-3.6, floor + 0.85, 1.62), Vector3(0.5, 0.6, 0.06), Color(0.25, 0.22, 0.2), "matte", false)
	_box(Vector3(-3.6, floor + 0.23, 1.85), Vector3(0.08, 0.46, 0.08), Color(0.2, 0.2, 0.2), "metal", false)
	_box(Vector3(-5.18, floor + 1.75, -1.5), Vector3(0.03, 1.2, 2.0), Color(0.80, 0.76, 0.6), "matte", false)
	for pin in [[-1.0, 1.9], [-1.8, 1.5], [-1.3, 2.1], [-2.1, 1.8]]:
		_box(Vector3(-5.16, floor + pin[1], pin[0]), Vector3(0.03, 0.06, 0.06), Color(0.85, 0.15, 0.12), "matte", false)
	_beam(Vector3(-5.15, floor + 1.4, -2.3), Vector3(-5.15, floor + 2.0, -0.8), 0.02, Color(0.15, 0.3, 0.7), "matte")
	for index in 3:
		var x: float = 2.6 + index * 0.62
		_box(Vector3(x, floor + 1.0, -3.45), Vector3(0.58, 2.0, 0.48), Color(0.36, 0.42, 0.34), "metal", false)
		_box(Vector3(x, floor + 1.6, -3.2), Vector3(0.3, 0.04, 0.02), Color(0.18, 0.2, 0.17), "metal", false)
	for level in 2:
		_box(Vector3(3.6, floor + 0.2 + level * 0.41, 3.4), Vector3(0.8, 0.4, 0.5), Color(0.33, 0.38, 0.22), "metal", false)
	_cylinder(Vector3(0, ceiling - 0.25, 3.45), 0.1, 10.0, Color(0.42, 0.44, 0.4), "metal", Vector3.RIGHT, 8)
	_cylinder(Vector3(0, ceiling - 0.25, 3.15), 0.06, 10.0, Color(0.6, 0.2, 0.15), "metal", Vector3.RIGHT, 6)
	_box(Vector3(-1.8, ceiling - 0.2, -3.55), Vector3(0.3, 0.2, 0.2), Color(1.0, 0.2, 0.15), "glow", false)


func _detail_warehouses() -> void:
	var wall := Color(0.62, 0.30, 0.22)
	var roof := Color(0.42, 0.45, 0.48)
	var number := 1
	for spec in [[-7.5, 0.0], [7.5, 0.0]]:
		var cx: float = spec[0]
		var cz: float = spec[1]
		var g := _ground_span(cx, cz, 10, 14, 0.0).y
		var height := 5.6
		# Piso de concreto (antes era grama dentro do galpão).
		_box(Vector3(cx + 0.1, g - 0.12, cz), Vector3(9.7, 0.34, 13.9), Color(0.55, 0.56, 0.55), "matte", false)
		for z in range(-6, 7, 2):
			_box(Vector3(cx + 0.1, g + 0.052, cz + z), Vector3(9.6, 0.012, 0.03), Color(0.42, 0.43, 0.42), "matte", false)
		# Chapa ondulada: nervuras nas paredes por fora e por dentro.
		for index in 17:
			var x := cx - 4.8 + index * 0.6
			for z in [cz - 7.17, cz - 6.83]:
				_box(Vector3(x, g + height * 0.5, z), Vector3(0.09, height, 0.05), wall.darkened(0.18), "matte", false)
		for index in 12:
			var z := cz - 1.8 + index * 0.6
			for x in [cx - 5.02, cx - 4.68]:
				_box(Vector3(x, g + height * 0.5, z), Vector3(0.05, height, 0.09), wall.darkened(0.18), "matte", false)
		_box(Vector3(cx, g + 0.35, cz - 7.2), Vector3(10.0, 0.7, 0.06), wall.darkened(0.4), "matte", false)
		# Telhado: nervuras, claraboias, calhas e cumeeira.
		var roof_top := g + height + 0.45
		for index in 15:
			_box(Vector3(cx - 5.2 + index * 0.74, roof_top + 0.03, cz), Vector3(0.08, 0.06, 15.0), roof.darkened(0.15), "metal", false)
		for x in [cx - 2.6, cx + 2.6]:
			_box(Vector3(x, roof_top + 0.04, cz), Vector3(1.1, 0.05, 9.5), Color(0.62, 0.78, 0.86), "metal", false)
		for x in [cx - 5.45, cx + 5.45]:
			_box(Vector3(x, roof_top - 0.15, cz), Vector3(0.18, 0.16, 15.0), Color(0.36, 0.38, 0.40), "metal", false)
		# Treliças sob o telhado.
		var chord := g + height - 0.55
		for z in [cz - 4.5, cz - 1.5, cz + 1.5, cz + 4.5]:
			_beam(Vector3(cx - 4.8, chord, z), Vector3(cx + 4.8, chord, z), 0.14, Color(0.3, 0.32, 0.35))
			var under := g + height + 0.04
			for step in 4:
				var x0 := cx - 4.8 + step * 2.4
				var rising := step % 2 == 0
				_beam(Vector3(x0, chord if rising else under, z), Vector3(x0 + 2.4, under if rising else chord, z), 0.08, Color(0.3, 0.32, 0.35))
				_beam(Vector3(x0 + 2.4, chord, z), Vector3(x0 + 2.4, under, z), 0.07, Color(0.3, 0.32, 0.35))
		# Luminárias penduradas acesas.
		for z in [cz - 3.0, cz + 3.0]:
			_beam(Vector3(cx, g + height, z), Vector3(cx, g + 4.35, z), 0.025, Color(0.1, 0.1, 0.1))
			_cylinder(Vector3(cx, g + 4.2, z), 0.48, 0.3, Color(0.22, 0.36, 0.28), "metal", Vector3.UP, 10, 0.1)
			_cylinder(Vector3(cx, g + 4.05, z), 0.16, 0.06, Color(1.0, 0.92, 0.7), "glow", Vector3.UP, 8)
		# Estante industrial no fundo, com caixas e paletes.
		for post in 5:
			var x: float = cx - 4.4 + post * 2.0
			for z in [cz - 6.78, cz - 6.2]:
				_box(Vector3(x, g + 2.0, z), Vector3(0.08, 4.0, 0.08), Color(0.95, 0.5, 0.12), "metal", false)
		for level in 4:
			var y: float = g + 0.25 + level * 1.2
			_box(Vector3(cx - 0.4, y, cz - 6.49), Vector3(8.2, 0.08, 0.66), Color(0.2, 0.36, 0.66), "metal", false)
			for slot in 7:
				if (slot * 5 + level * 3 + number) % 4 == 0: continue
				var size := 0.42 + 0.12 * float((slot + level) % 3)
				_box(Vector3(cx - 4.0 + slot * 1.2, y + 0.04 + size * 0.5, cz - 6.49), Vector3(size * 1.3, size, 0.55),
						Color(0.62, 0.47, 0.3).darkened(0.06 * float(slot % 3)), "matte", false)
		# Zebrado na borda aberta e número grande pintado no fundo.
		_hazard(Vector3(cx + 4.6, g + 0.06, cz - 6.8), Vector3(cx + 4.6, g + 0.06, cz + 6.8), 0.35, 0.7)
		_box(Vector3(cx, g + 4.1, cz - 7.24), Vector3(2.0, 2.4, 0.04), Color(0.95, 0.78, 0.2), "matte", false)
		_digit(Vector3(cx, g + 4.1, cz - 7.28), number, 1.7, Color(0.12, 0.12, 0.12), true)
		_box(Vector3(cx, g + 4.1, cz - 6.78), Vector3(2.0, 2.4, 0.04), Color(0.95, 0.78, 0.2), "matte", false)
		_digit(Vector3(cx, g + 4.1, cz - 6.74), number, 1.7, Color(0.12, 0.12, 0.12))
		number += 1
	# Tambores perto dos contêineres e da caçamba.
	for spot in [Vector2(-11.6, 13.0), Vector2(-11.0, 13.7), Vector2(-12.2, 13.8), Vector2(15.0, -9.3), Vector2(15.7, -9.0)]:
		var g := _ground(spot.x, spot.y)
		_cylinder(Vector3(spot.x, g + 0.45, spot.y), 0.3, 0.9, Color(0.2, 0.42, 0.62) if spot.x < 0 else Color(0.75, 0.22, 0.15), "metal", Vector3.UP, 10)
		for y in [0.2, 0.7]:
			_cylinder(Vector3(spot.x, g + y, spot.y), 0.315, 0.05, Color(0.3, 0.3, 0.3), "metal", Vector3.UP, 10)


func _detail_power_plant(floor: float, top: float) -> void:
	var concrete := Color(0.74, 0.74, 0.71)
	var ceiling := top - 0.3
	# Torre de resfriamento: faixas, base com entradas de ar e escada externa.
	var g := _ground(-6, -6)
	for h in [4.5, 9.5]:
		var r: float = 6.0 - 1.7 * h / 15.0
		_cylinder(Vector3(-6, g + h, -6), r + 0.05, 0.4, concrete.darkened(0.14), "matte", Vector3.UP, 16, r - 0.06)
	_cylinder(Vector3(-6, g + 0.6, -6), 6.06, 1.2, Color(0.3, 0.31, 0.3), "matte", Vector3.UP, 16, 5.92)
	for index in 16:
		var angle := TAU * (index + 0.5) / 16.0
		_box(Vector3(-6 + cos(angle) * 6.04, g + 0.6, -6 + sin(angle) * 6.04), Vector3(0.35, 1.25, 0.35), concrete, "matte", false, Vector3(0, -angle, 0))
	for step in 30:
		var h: float = 0.5 + step * 0.48
		var r: float = 6.0 - 1.7 * h / 15.0 + 0.12
		_box(Vector3(-6 + r, g + h, -6), Vector3(0.06, 0.05, 0.55), Color(0.45, 0.47, 0.5), "metal", false)
	_beam(Vector3(-6 + 6.12, g + 0.3, -6.3), Vector3(-6 + 4.45, g + 15.0, -6.3), 0.06, Color(0.45, 0.47, 0.5))
	_beam(Vector3(-6 + 6.12, g + 0.3, -5.7), Vector3(-6 + 4.45, g + 15.0, -5.7), 0.06, Color(0.45, 0.47, 0.5))
	# Casa de turbinas: molduras das janelas.
	_window_frame(Vector3(4.2, floor + 4.2, 0.56), 2.6, 1.0, Color(0.4, 0.22, 0.18))
	_window_frame(Vector3(9.8, floor + 4.2, 0.56), 2.6, 1.0, Color(0.4, 0.22, 0.18))
	# Turbina com flanges, tampas, tubo para o teto e guarda-corpo.
	for x in [4.75, 6.2, 7.8, 9.25]:
		_cylinder(Vector3(x, floor + 1.45, -4.6), 1.38, 0.16, Color(0.42, 0.46, 0.3), "metal", Vector3.RIGHT, 14)
	for side in [-1.0, 1.0]:
		_cylinder(Vector3(7 + side * 2.6, floor + 1.45, -4.6), 0.8, 0.3, Color(0.3, 0.32, 0.3), "metal", Vector3.RIGHT, 12, 0.5)
	_cylinder(Vector3(8.2, (floor + 2.6 + ceiling) * 0.5, -4.6), 0.3, ceiling - floor - 2.6, Color(0.62, 0.64, 0.66), "metal", Vector3.UP, 10)
	_cylinder(Vector3(8.2, floor + 2.75, -4.6), 0.42, 0.14, Color(0.4, 0.42, 0.44), "metal", Vector3.UP, 10)
	_cylinder(Vector3(9.9, ceiling - 0.45, -4.6), 0.28, 3.4, Color(0.62, 0.64, 0.66), "metal", Vector3.RIGHT, 10)
	var rail := Color(0.95, 0.76, 0.12)
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_box(Vector3(7 + corner.x * 2.75, floor + 0.55, -4.6 + corner.y * 1.45), Vector3(0.07, 1.1, 0.07), rail, "metal", false)
	for y in [0.55, 1.05]:
		_beam(Vector3(4.25, floor + y, -3.15), Vector3(9.75, floor + y, -3.15), 0.05, rail)
	_hazard(Vector3(4.2, floor + 0.012, -2.85), Vector3(9.8, floor + 0.012, -2.85), 0.3, 0.6)
	# Painel de controle com botões e mostradores; passarela de manutenção no fundo.
	_box(Vector3(3.08, floor + 0.85, -4.5), Vector3(0.5, 1.7, 2.2), Color(0.28, 0.32, 0.36), "metal", false)
	for row in 3:
		for col in 5:
			var color: Color = [Color(1.0, 0.25, 0.2), Color(0.3, 1.0, 0.4), Color(1.0, 0.85, 0.2)][(row + col) % 3]
			_box(Vector3(3.34, floor + 1.0 + row * 0.18, -5.3 + col * 0.36), Vector3(0.03, 0.08, 0.1), color, "glow", false)
	for col in 3:
		_cylinder(Vector3(3.34, floor + 1.55, -5.1 + col * 0.6), 0.12, 0.03, Color(0.95, 0.95, 0.9), "glow", Vector3.RIGHT, 10)
	_box(Vector3(7.0, floor + 3.6, -5.7), Vector3(8.0, 0.08, 0.9), Color(0.35, 0.37, 0.4), "metal", false)
	for index in 5:
		var x: float = 3.2 + index * 1.9
		_beam(Vector3(x, floor + 3.6, -5.27), Vector3(x, floor + 4.6, -5.27), 0.05, rail)
		_beam(Vector3(x, floor + 3.6, -6.0), Vector3(x, ceiling, -6.0), 0.05, Color(0.35, 0.37, 0.4))
	_beam(Vector3(3.0, floor + 4.6, -5.27), Vector3(11.0, floor + 4.6, -5.27), 0.05, rail)
	# Chaminé listrada com escada.
	var cg := _ground(12.6, -5)
	for h in [13.0, 15.0]:
		var r: float = 0.9 - 0.15 * h / 19.0
		_cylinder(Vector3(12.6, cg + h, -5), r + 0.03, 0.9, Color(0.85, 0.25, 0.22), "matte", Vector3.UP, 10)
	_cylinder(Vector3(12.6, cg + 19.1, -5), 0.86, 0.3, Color(0.25, 0.25, 0.25), "metal", Vector3.UP, 10)
	for step in 36:
		_box(Vector3(12.6 - 0.95, cg + 0.5 + step * 0.5, -5), Vector3(0.05, 0.04, 0.45), Color(0.45, 0.47, 0.5), "metal", false)
	# Transformadores: aletas de refrigeração e isoladores.
	for x in [-3.0, 0.5, 4.0]:
		var tg := _ground_span(x, 8.5, 2.2, 1.8, 0.0).y
		for side in [-1.0, 1.0]:
			for fin in 5:
				_box(Vector3(x + side * 1.18, tg + 1.1, 7.9 + fin * 0.3), Vector3(0.16, 1.7, 0.05), Color(0.36, 0.44, 0.34), "metal", false)
		for index in 3:
			_cylinder(Vector3(x - 0.6 + index * 0.6, tg + 2.75, 8.5), 0.09, 0.7, Color(0.85, 0.82, 0.72), "matte", Vector3.UP, 6)
			_cylinder(Vector3(x - 0.6 + index * 0.6, tg + 3.12, 8.5), 0.06, 0.08, Color(0.5, 0.5, 0.5), "metal", Vector3.UP, 6)
	# Torres de transmissão: treliça e cabos.
	for spec in [[-15.5, 6.0], [15.5, 9.0]]:
		var px: float = spec[0]
		var pz: float = spec[1]
		var tg := _ground(px, pz)
		var leg := func(cx_sign: float, cz_sign: float, y: float) -> Vector3:
			var spread := 0.9 + 0.06 * (y - 5.5)
			return Vector3(px + cx_sign * spread, tg + y, pz + cz_sign * spread)
		for level in 3:
			var y0 := 0.6 + level * 3.0
			var y1 := y0 + 3.0
			for face in [[Vector2(-1, -1), Vector2(1, -1)], [Vector2(1, -1), Vector2(1, 1)], [Vector2(1, 1), Vector2(-1, 1)], [Vector2(-1, 1), Vector2(-1, -1)]]:
				var a: Vector2 = face[0]
				var b: Vector2 = face[1]
				_beam(leg.call(a.x, a.y, y0), leg.call(b.x, b.y, y1), 0.07, Color(0.45, 0.47, 0.50))
				_beam(leg.call(b.x, b.y, y0), leg.call(a.x, a.y, y1), 0.07, Color(0.45, 0.47, 0.50))
		_box(Vector3(px, tg + 10.4, pz), Vector3(0.22, 0.22, 3.2), Color(0.45, 0.47, 0.50), "metal", false)
		for end in [-2.4, 2.4]:
			_cylinder(Vector3(px + end, tg + 9.15, pz), 0.08, 0.5, Color(0.85, 0.82, 0.72), "matte", Vector3.UP, 6)
	var wire := Color(0.12, 0.12, 0.12)
	var ta := _ground(-15.5, 6.0)
	var tb := _ground(15.5, 9.0)
	for dz in [-1.5, 1.5]:
		_beam(Vector3(-15.5, ta + 10.4, 6.0 + dz), Vector3(15.5, tb + 10.4, 9.0 + dz), 0.03, wire)
	for x in [-3.0, 0.5, 4.0]:
		var tg := _ground_span(x, 8.5, 2.2, 1.8, 0.0).y
		_beam(Vector3(x, tg + 3.15, 8.5), Vector3(-13.1 if x < 0 else 13.1, (ta if x < 0 else tb) + 8.9, 6.0 if x < 0 else 9.0), 0.025, wire)
	# Tubulação baixa: flanges e apoios.
	var pg := _ground(1.0, -3)
	for x in [-0.8, 1.0, 2.8]:
		_cylinder(Vector3(x, pg + 0.9, -3), 0.46, 0.12, Color(0.45, 0.47, 0.5), "metal", Vector3.RIGHT, 10)
		_box(Vector3(x, pg + 0.25, -3), Vector3(0.2, 0.5, 0.9), Color(0.35, 0.36, 0.38), "metal", false)


func _detail_outpost(platform_y: float) -> void:
	var wood := Color(0.48, 0.34, 0.22)
	var g := _ground(0, 0)
	var deck := g + platform_y
	# Tábuas do piso e do parapeito.
	for index in 12:
		_box(Vector3(0, deck + 0.004, -2.2 + index * 0.4), Vector3(4.7, 0.01, 0.03), wood.darkened(0.35), "matte", false)
	for y in [0.33, 0.66]:
		_box(Vector3(0, deck + y, -2.43), Vector3(4.8, 0.03, 0.03), wood.darkened(0.3), "matte", false)
		for x in [-2.43, 2.43]:
			_box(Vector3(x, deck + y, 0), Vector3(0.03, 0.03, 4.8), wood.darkened(0.3), "matte", false)
	# Mãos-francesas em X entre as pernas.
	for face in [[Vector2(-2, -2), Vector2(2, -2)], [Vector2(2, -2), Vector2(2, 2)], [Vector2(2, 2), Vector2(-2, 2)], [Vector2(-2, 2), Vector2(-2, -2)]]:
		var a: Vector2 = face[0]
		var b: Vector2 = face[1]
		_beam(Vector3(a.x, _ground(a.x, a.y) + 0.5, a.y), Vector3(b.x, deck - 0.4, b.y), 0.12, wood.darkened(0.25), "matte")
		_beam(Vector3(b.x, _ground(b.x, b.y) + 0.5, b.y), Vector3(a.x, deck - 0.4, a.y), 0.12, wood.darkened(0.25), "matte")
		_beam(Vector3(a.x, deck - 0.35, a.y), Vector3(b.x, deck - 0.35, b.y), 0.14, wood.darkened(0.2), "matte")
	# Telhado de duas águas por cima da laje, com cumeeira.
	var roof := deck + 3.5 + 0.125
	for side in [-1.0, 1.0]:
		_box(Vector3(0, roof + 0.48, side * 1.38), Vector3(5.8, 0.1, 3.0), Color(0.30, 0.33, 0.24), "matte", false, Vector3(side * 0.33, 0, 0))
	_box(Vector3(0, roof + 0.98, 0), Vector3(5.9, 0.12, 0.2), Color(0.22, 0.24, 0.18), "matte", false)
	for side in [-1.0, 1.0]:
		_beam(Vector3(side * 2.75, roof, -2.7), Vector3(side * 2.75, roof + 0.95, 0), 0.1, wood.darkened(0.2), "matte")
		_beam(Vector3(side * 2.75, roof, 2.7), Vector3(side * 2.75, roof + 0.95, 0), 0.1, wood.darkened(0.2), "matte")
	# Bandeira no topo.
	_cylinder(Vector3(2.5, roof + 2.0, -2.5), 0.04, 2.6, Color(0.7, 0.7, 0.72), "metal", Vector3.UP, 6)
	_box(Vector3(2.5, roof + 2.95, -2.05), Vector3(0.03, 0.55, 0.85), Color(0.95, 0.45, 0.12), "matte", false)
	_box(Vector3(2.5, roof + 2.95, -2.05), Vector3(0.035, 0.12, 0.86), Color(0.98, 0.96, 0.9), "matte", false)
	# Mesa com rádio, binóculo e mapa; moldura do lampião.
	_box(Vector3(-1.2, deck + 0.75, -1.7), Vector3(1.1, 0.06, 0.62), wood.lightened(0.15), "matte", false)
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_box(Vector3(-1.2 + corner.x * 0.48, deck + 0.37, -1.7 + corner.y * 0.25), Vector3(0.06, 0.74, 0.06), wood.darkened(0.2), "matte", false)
	_box(Vector3(-1.45, deck + 0.9, -1.8), Vector3(0.36, 0.24, 0.22), Color(0.25, 0.3, 0.22), "metal", false)
	_box(Vector3(-1.45, deck + 0.93, -1.68), Vector3(0.24, 0.06, 0.02), Color(1.0, 0.7, 0.2), "glow", false)
	_beam(Vector3(-1.3, deck + 1.0, -1.85), Vector3(-1.25, deck + 1.55, -1.9), 0.02, Color(0.15, 0.15, 0.15))
	for side in [-1.0, 1.0]:
		_cylinder(Vector3(-0.95 + side * 0.05, deck + 0.82, -1.6), 0.035, 0.12, Color(0.12, 0.12, 0.12), "metal", Vector3.BACK, 6)
	_box(Vector3(-0.85, deck + 0.785, -1.85), Vector3(0.4, 0.01, 0.3), Color(0.85, 0.8, 0.62), "matte", false)
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_box(Vector3(1.6 + corner.x * 0.26, deck + 1.25, -1.6 + corner.y * 0.36), Vector3(0.04, 0.8, 0.04), Color(0.2, 0.2, 0.2), "metal", false)
	_box(Vector3(1.6, deck + 1.68, -1.6), Vector3(0.6, 0.08, 0.8), Color(0.2, 0.2, 0.2), "metal", false)
	# Rampa: travessas antiderrapantes e corrimãos.
	var ramp_length := 11.5
	var center_z := 2.4 + ramp_length * 0.5
	var start := _ground(0, center_z)
	var rise := deck - start
	var slope := atan2(rise, ramp_length)
	var surface := func(z: float) -> float: return start + 0.02 + rise * clampf((2.4 + ramp_length - z) / ramp_length, 0.0, 1.0)
	var cleat := 2.8
	while cleat < 2.4 + ramp_length - 0.3:
		_box(Vector3(0, surface.call(cleat) + 0.03, cleat), Vector3(1.5, 0.05, 0.08), wood.darkened(0.3), "matte", false, Vector3(slope, 0, 0))
		cleat += 0.55
	for x in [-0.86, 0.86]:
		var z := 2.6
		while z <= 2.4 + ramp_length:
			_box(Vector3(x, surface.call(z) + 0.45, z), Vector3(0.08, 0.9, 0.08), wood.darkened(0.2), "matte", false)
			z += 2.3
		_beam(Vector3(x, surface.call(2.6) + 0.9, 2.6), Vector3(x, surface.call(2.4 + ramp_length) + 0.9, 2.4 + ramp_length), 0.07, wood.lightened(0.05), "matte")
	for spec in [[-5.0, -3.0, 0.6], [5.0, -3.5, -0.6], [-4.0, 5.0, -0.9]]:
		_sandbags(float(spec[0]), float(spec[1]), 3.0, float(spec[2]), 1.0, 0.9)


func _detail_corrupted_forest() -> void:
	var stone := Color(0.30, 0.27, 0.33)
	var crystal := Color(0.72, 0.30, 1.0)
	# Pedras antigas com runas acesas e topo lascado.
	for index in 8:
		var angle := TAU * float(index) / 8.0
		var at := Vector2(cos(angle), sin(angle)) * 7.2
		var tall := 2.6 if index % 2 == 0 else 1.6
		var basis := Basis(Vector3.UP, -angle)
		var top := _ground_span(at.x, at.y, 0.9, 0.7, -angle).y + tall
		var base := Vector3(at.x, 0, at.y)
		for rune in 3:
			var local := Vector3(-0.462, top - 0.55 - rune * 0.42, 0)
			var p: Vector3 = base + basis * Vector3(local.x, 0, 0)
			p.y = local.y
			_box(p, Vector3(0.02, 0.26, 0.05), Color(0.85, 0.5, 1.0), "glow", false, Vector3(0, -angle, 0))
			_box(p + basis * Vector3(0, 0.05 * (1 if rune % 2 == 0 else -1), 0), Vector3(0.02, 0.04, 0.2), Color(0.85, 0.5, 1.0), "glow", false, Vector3(0, -angle, 0))
		_box(Vector3(at.x, top + 0.08, at.y), Vector3(1.02, 0.2, 0.8), stone.darkened(0.15), "matte", false, Vector3(0.08 * (index % 3 - 1), -angle, 0.06))
		_box(Vector3(at.x, _ground(at.x, at.y) + 0.12, at.y), Vector3(1.3, 0.3, 1.0), stone.darkened(0.3), "matte", false, Vector3(0, -angle + 0.3, 0))
	# Veios roxos brilhando no chão, das raízes até o círculo de pedras.
	for index in 8:
		var angle := TAU * (float(index) + 0.5) / 8.0
		var points: Array = []
		for step in 5:
			var r := 1.4 + step * 1.35
			var wiggle := sin(float(step) * 1.7 + float(index)) * 0.18
			var p := Vector2(cos(angle + wiggle), sin(angle + wiggle)) * r
			points.append(Vector3(p.x, _ground(p.x, p.y) + 0.03, p.y))
		for step in points.size() - 1:
			_beam(points[step], points[step + 1], 0.09 - step * 0.012, crystal.lightened(0.15), "glow")
	# Bases de rocha e lascas inclinadas em volta dos cristais.
	var spots := [Vector2(10, 3), Vector2(-9, 8), Vector2(4, -12), Vector2(-13, -6), Vector2(15, -9), Vector2(-4, 16),
		Vector2(13, 13), Vector2(-17, 4), Vector2(1, 19), Vector2(-11, -15), Vector2(18, 1), Vector2(8, -18)]
	for index in spots.size():
		var spot: Vector2 = spots[index]
		if not _free_of_trees(spot, 2.2): continue
		var g := _ground(spot.x, spot.y)
		_box(Vector3(spot.x + 0.1, g + 0.1, spot.y), Vector3(1.5, 0.32, 1.2), stone.darkened(0.35), "matte", false, Vector3(0.05, float(index) * 0.7, -0.04))
		for shard in 3:
			var angle := float(index) * 1.3 + shard * 2.1
			var dir := Vector3(cos(angle) * 0.5, 1.0, sin(angle) * 0.5).normalized()
			var base := Vector3(spot.x + cos(angle) * 0.55, g + 0.1, spot.y + sin(angle) * 0.55)
			_cylinder(base + dir * 0.35, 0.16, 0.7, crystal.darkened(0.1 * shard), "glow", dir, 5, 0.02)
