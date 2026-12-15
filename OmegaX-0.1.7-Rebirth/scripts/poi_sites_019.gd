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
	var fx := CorruptedForest020.new()
	fx.name = "CorruptedForest020"
	add_child(fx)
	fx.setup(_site_transform.origin, _quality)


func _free_of_trees(local: Vector2, radius: float) -> bool:
	var world := _site_transform * Vector3(local.x, 0, local.y)
	for tree in _trees:
		if Vector2(tree.x - world.x, tree.z - world.z).length() < radius: return false
	return true
