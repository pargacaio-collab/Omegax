extends RefCounted
## 0.2.1: modelos novos, feitos do zero, dos objetos espalhados pelo mapa:
## pedras (rochas facetadas com musgo/estratos), arbustos (folhagem em tufos, com
## flores numa das variações) e carros abandonados (carroceria com perfil arredondado,
## caixas de roda, vidros, faróis, para-choques e ferrugem).
## As colisões NÃO mudam: a pedra segue o mesmo casco convexo (ROCK_POINTS) e o carro
## cabe nas mesmas duas caixas; o mapa de navegação dos bots continua válido.
## Tudo em cores de vértice com os dois materiais já usados (fosco e vidro).

var _materials: Dictionary
var _buffers: Dictionary = {}


func _init(materials: Dictionary) -> void:
	_materials = materials


# ------------------------------------------------------------------ base

func _start() -> void:
	_buffers.clear()
	for key in ["matte", "glass"]:
		_buffers[key] = {"vertices": PackedVector3Array(), "normals": PackedVector3Array(), "colors": PackedColorArray(), "indices": PackedInt32Array()}


func _finish() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for key in ["matte", "glass"]:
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


## Triângulo plano (facetado). `outward` escolhe o lado da frente.
func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color, outward: Vector3, material := "matte") -> void:
	var normal := (c - a).cross(b - a)
	if normal.length_squared() < 1e-12:
		return
	if normal.dot(outward) < 0.0:
		var swap := b
		b = c
		c = swap
		normal = -normal
	normal = normal.normalized()
	var buffer: Dictionary = _buffers[material]
	var start: int = buffer.vertices.size()
	for vertex in [a, b, c]:
		buffer.vertices.append(vertex)
		buffer.normals.append(normal)
		buffer.colors.append(color)
	buffer.indices.append_array(PackedInt32Array([start, start + 1, start + 2]))


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, outward: Vector3, material := "matte") -> void:
	_tri(a, b, c, color, outward, material)
	_tri(a, c, d, color, outward, material)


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


func _box(at: Vector3, size: Vector3, color: Color, rotation_at := Vector3.ZERO, material := "matte") -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	_append(mesh, at, size, color, rotation_at, material)


func _cylinder(at: Vector3, radius: float, length: float, color: Color, rotation_at: Vector3, segments := 12, material := "matte") -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = segments
	mesh.rings = 1
	_append(mesh, at, Vector3.ONE, color, rotation_at, material)


static func _hash(v: Vector3, seed: float) -> float:
	var h := sin(v.x * 12.9898 + v.y * 78.233 + v.z * 37.719 + seed * 4.1414) * 43758.5453
	return h - floor(h)


## Icosaedro subdividido (direções unitárias + faces).
static func _icosphere(subdivisions: int) -> Dictionary:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var points: Array = [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	for i in points.size(): points[i] = (points[i] as Vector3).normalized()
	var faces: Array = [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	for level in subdivisions:
		var cache := {}
		var next: Array = []
		for face in faces:
			var mids: Array = []
			for k in 3:
				var a: int = face[k]
				var b: int = face[(k + 1) % 3]
				var key := Vector2i(mini(a, b), maxi(a, b))
				if not cache.has(key):
					points.append(((points[a] as Vector3) + (points[b] as Vector3)).normalized())
					cache[key] = points.size() - 1
				mids.append(cache[key])
			next.append([face[0], mids[0], mids[2]])
			next.append([face[1], mids[1], mids[0]])
			next.append([face[2], mids[2], mids[1]])
			next.append([mids[0], mids[1], mids[2]])
		faces = next
	return {"points": points, "faces": faces}


# ------------------------------------------------------------------ pedra

## Planos do casco convexo dos pontos de colisão (normal para fora, d).
static func _hull_planes(points: Array) -> Array:
	var planes: Array = []
	var center := Vector3.ZERO
	for p in points: center += p
	center /= float(points.size())
	for i in points.size():
		for j in range(i + 1, points.size()):
			for k in range(j + 1, points.size()):
				var a: Vector3 = points[i]
				var normal: Vector3 = ((points[j] as Vector3) - a).cross((points[k] as Vector3) - a)
				if normal.length_squared() < 1e-8: continue
				normal = normal.normalized()
				if normal.dot(a - center) < 0: normal = -normal
				var d := normal.dot(a)
				var outside := false
				for p in points:
					if normal.dot(p) - d > 0.0005:
						outside = true
						break
				if not outside: planes.append([normal, d])
	return planes


func make_rock(variant: int, hull_points: Array) -> ArrayMesh:
	_start()
	var planes := _hull_planes(hull_points)
	var center := Vector3.ZERO
	for p in hull_points: center += p
	center /= float(hull_points.size())
	center.y = 0.42
	var sphere := _icosphere(2)
	var shaped: Array = []
	for direction in sphere.points:
		var dir: Vector3 = direction
		var reach := INF
		for plane in planes:
			var n: Vector3 = plane[0]
			var along := n.dot(dir)
			if along > 0.0001:
				reach = minf(reach, (float(plane[1]) - n.dot(center)) / along)
		# Cantos levemente arredondados e lascas: fica dentro do casco de colisão.
		var chip := 0.86 + 0.12 * _hash(dir, float(variant)) + 0.02 * dir.y
		var point := center + dir * reach * minf(chip, 0.985)
		if dir.y < -0.35: point.y = minf(point.y, -0.10)   # base enterrada no chão
		shaped.append(point)
	var base := Color(0.50, 0.52, 0.53) if variant == 0 else Color(0.66, 0.58, 0.45)
	for face in sphere.faces:
		var a: Vector3 = shaped[face[0]]
		var b: Vector3 = shaped[face[1]]
		var c: Vector3 = shaped[face[2]]
		var mid := (a + b + c) / 3.0
		var normal := (c - a).cross(b - a).normalized()
		if normal.dot(mid - center) < 0: normal = -normal
		var shade := 0.90 + 0.18 * _hash(mid, 3.0 + variant)
		var color := base * shade
		if variant == 0:
			# Granito cinza: topo com musgo, base mais escura e úmida.
			if normal.y > 0.72 and mid.y > 0.55: color = Color(0.30, 0.47, 0.20).lerp(Color(0.38, 0.55, 0.24), _hash(mid, 9.0))
			elif mid.y < 0.18: color = color.darkened(0.22)
		else:
			# Arenito: faixas (estratos) claras e escuras pela altura.
			var band := int(floor(mid.y / 0.17)) % 3
			color = color.lightened(0.10) if band == 0 else (color.darkened(0.10) if band == 2 else color)
			if mid.y < 0.15: color = color.darkened(0.18)
		color.a = 1.0
		_tri(a, b, c, Color(clampf(color.r, 0, 1), clampf(color.g, 0, 1), clampf(color.b, 0, 1)), normal)
	# Seixos soltos ao redor (sem colisão, só no chão).
	for i in 3:
		var angle := float(i) * 2.1 + 0.6 + float(variant)
		var at := Vector3(cos(angle) * 1.05, 0.02, sin(angle) * 0.95)
		var pebble := SphereMesh.new()
		pebble.radius = 0.5
		pebble.height = 1.0
		pebble.radial_segments = 6
		pebble.rings = 3
		var s := 0.12 + 0.05 * float(i)
		_append(pebble, at, Vector3(s * 1.3, s * 0.55, s), base.darkened(0.08 * float(i)), Vector3(0, angle, 0))
	return _finish()


# ------------------------------------------------------------------ arbusto

func _leaf_cluster(at: Vector3, radius: Vector3, color: Color, seed: float, flatten := 0.0) -> void:
	var sphere := _icosphere(1)
	var shaped: Array = []
	for direction in sphere.points:
		var dir: Vector3 = direction
		var bump := 0.82 + 0.30 * _hash(dir * 3.0, seed)
		var point := Vector3(dir.x * radius.x, dir.y * radius.y, dir.z * radius.z) * bump
		if point.y < -radius.y * (0.55 - flatten): point.y = -radius.y * (0.55 - flatten)
		shaped.append(at + point)
	for face in sphere.faces:
		var a: Vector3 = shaped[face[0]]
		var b: Vector3 = shaped[face[1]]
		var c: Vector3 = shaped[face[2]]
		var mid := (a + b + c) / 3.0
		var normal := (c - a).cross(b - a).normalized()
		if normal.dot(mid - at) < 0: normal = -normal
		# Folhas de cima mais claras (sol), de baixo mais escuras (sombra).
		var light := clampf(0.5 + 0.5 * normal.y, 0.0, 1.0)
		var tone := color.darkened(0.22 * (1.0 - light)).lightened(0.10 * light)
		tone = tone.lerp(tone.lightened(0.12), _hash(mid, seed + 1.0) * 0.6)
		_tri(a, b, c, tone, normal)


func make_bush(variant: int) -> ArrayMesh:
	_start()
	var base := Color(0.20, 0.43, 0.14) if variant == 0 else Color(0.26, 0.47, 0.17)
	# Galhos curtos aparecem embaixo; o arbusto continua atravessável.
	var bark := Color(0.33, 0.22, 0.12)
	for i in 3:
		var angle := float(i) * TAU / 3.0 + 0.3
		_box(Vector3(cos(angle) * 0.18, 0.22, sin(angle) * 0.16), Vector3(0.07, 0.46, 0.07), bark, Vector3(sin(angle) * 0.35, 0, cos(angle) * 0.35))
	var clusters: Array = [
		[Vector3(0, 0.78, 0), Vector3(0.78, 0.62, 0.70)],
		[Vector3(0.62, 0.55, 0.22), Vector3(0.55, 0.48, 0.52)],
		[Vector3(-0.58, 0.52, 0.30), Vector3(0.52, 0.46, 0.50)],
		[Vector3(0.18, 0.50, -0.60), Vector3(0.56, 0.45, 0.48)],
		[Vector3(-0.40, 0.62, -0.40), Vector3(0.48, 0.48, 0.46)],
		[Vector3(0.10, 1.12, 0.10), Vector3(0.46, 0.40, 0.44)],
	]
	for i in clusters.size():
		var spec: Array = clusters[i]
		var shade := base.lightened(0.05 * float(i % 3)) if i % 2 == 0 else base.darkened(0.06)
		_leaf_cluster(spec[0], spec[1], shade, float(i) * 1.7 + float(variant) * 9.0, 0.15)
	if variant == 1:
		# Arbusto florido: flores pequenas brancas e rosadas por cima da folhagem.
		var petals := [Color(0.98, 0.93, 0.96), Color(0.96, 0.62, 0.78), Color(1.0, 0.86, 0.42)]
		var flower := SphereMesh.new()
		flower.radius = 0.5
		flower.height = 1.0
		flower.radial_segments = 4
		flower.rings = 2
		# Cada flor fica na superfície de um tufo, do lado de cima/fora.
		for i in 16:
			var spec: Array = clusters[i % clusters.size()]
			var center: Vector3 = spec[0]
			var radius: Vector3 = spec[1]
			var angle := float(i) * 2.399 + 0.5
			var up := 0.35 + 0.5 * fmod(float(i) * 0.618, 1.0)
			var dir := Vector3(cos(angle) * sqrt(1.0 - up * up), up, sin(angle) * sqrt(1.0 - up * up))
			var at := center + Vector3(dir.x * radius.x, dir.y * radius.y, dir.z * radius.z) * 1.02
			_append(flower, at, Vector3(0.17, 0.10, 0.17), petals[i % petals.size()])
	return _finish()


# ------------------------------------------------------------------ carro

## Desloca cada vértice do polígono para dentro (contorno chanfrado).
static func _inset(polygon: PackedVector2Array, amount: float) -> PackedVector2Array:
	var area := 0.0
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i + 1) % polygon.size()]
		area += a.x * b.y - b.x * a.y
	var orientation := 1.0 if area > 0 else -1.0
	var result := PackedVector2Array()
	for i in polygon.size():
		var prev := polygon[(i - 1 + polygon.size()) % polygon.size()]
		var here := polygon[i]
		var next := polygon[(i + 1) % polygon.size()]
		var e1 := (here - prev).normalized()
		var e2 := (next - here).normalized()
		var n1 := Vector2(-e1.y, e1.x) * orientation
		var n2 := Vector2(-e2.y, e2.x) * orientation
		var bisector := (n1 + n2)
		if bisector.length_squared() < 1e-6: bisector = n1
		bisector = bisector.normalized()
		var factor := 1.0 / maxf(0.55, bisector.dot(n1))
		result.append(here + bisector * amount * factor)
	return result


## Extrude um perfil lateral (z, y) na largura, com chanfro nas bordas.
func _extrude(profile: PackedVector2Array, half_width: float, bevel: float, color: Color, side_color: Color, material := "matte") -> void:
	var inner := _inset(profile, bevel)
	var center2 := Vector2.ZERO
	for p in profile: center2 += p
	center2 /= float(profile.size())
	var triangles := Geometry2D.triangulate_polygon(inner)
	if triangles.is_empty():
		# Contorno chanfrado inválido: usa o perfil cheio (nunca deixa a lateral aberta).
		inner = profile
		triangles = Geometry2D.triangulate_polygon(inner)
	for side in [-1.0, 1.0]:
		var x: float = side * half_width
		for t in range(0, triangles.size(), 3):
			var a := inner[triangles[t]]
			var b := inner[triangles[t + 1]]
			var c := inner[triangles[t + 2]]
			_tri(Vector3(x, a.y, a.x), Vector3(x, b.y, b.x), Vector3(x, c.y, c.x), side_color, Vector3(side, 0, 0), material)
	var x_in := half_width - bevel
	for i in profile.size():
		var j := (i + 1) % profile.size()
		var p := profile[i]
		var q := profile[j]
		var edge_mid := (p + q) * 0.5
		var away2 := (edge_mid - center2)
		var edge := q - p
		var normal2 := Vector2(-edge.y, edge.x).normalized()
		if normal2.dot(away2) < 0: normal2 = -normal2
		var out := Vector3(0, normal2.y, normal2.x)
		# Faixa do meio (teto, capô, assoalho) e as duas faixas chanfradas.
		_quad(Vector3(-x_in, p.y, p.x), Vector3(x_in, p.y, p.x), Vector3(x_in, q.y, q.x), Vector3(-x_in, q.y, q.x), color, out, material)
		for side in [-1.0, 1.0]:
			var pi := inner[i]
			var qi := inner[j]
			_quad(Vector3(side * x_in, p.y, p.x), Vector3(side * x_in, q.y, q.x), Vector3(side * half_width, qi.y, qi.x), Vector3(side * half_width, pi.y, pi.x),
				color.lerp(side_color, 0.5), (out + Vector3(side, 0, 0)).normalized(), material)


func _arch(points: PackedVector2Array, center_z: float, center_y: float, radius: float, reverse: bool) -> void:
	var steps := 7
	for k in steps + 1:
		var angle := PI * float(k) / float(steps)
		if reverse: angle = PI - angle
		points.append(Vector2(center_z + cos(angle) * radius, center_y + sin(angle) * radius))


func make_car(variant: int, paint: Color) -> ArrayMesh:
	_start()
	var wagon := variant % 2 == 1
	var dark := Color(0.09, 0.10, 0.12)
	var chrome := Color(0.62, 0.64, 0.62)
	var glass := Color(0.20, 0.33, 0.40)
	var rust := Color(0.47, 0.29, 0.18)
	var front_axle := -1.30
	var rear_axle := 1.34
	var wheel_y := 0.37
	# Corpo inferior: frente em -Z, caixas de roda recortadas no perfil.
	var body := PackedVector2Array([Vector2(-2.09, 0.33), Vector2(-2.11, 0.58), Vector2(-2.03, 0.80), Vector2(-1.55, 0.90),
		Vector2(-0.82, 0.98), Vector2(1.20, 1.00)])
	if wagon:
		body.append_array(PackedVector2Array([Vector2(1.92, 0.98), Vector2(2.06, 0.86), Vector2(2.09, 0.56), Vector2(2.06, 0.33)]))
	else:
		body.append_array(PackedVector2Array([Vector2(1.36, 1.02), Vector2(1.98, 0.97), Vector2(2.08, 0.84), Vector2(2.10, 0.56), Vector2(2.06, 0.33)]))
	_arch(body, rear_axle, wheel_y - 0.04, 0.45, false)
	_arch(body, front_axle, wheel_y - 0.04, 0.45, false)
	# O arco foi gerado de 0 a PI (de +Z para -Z), o que mantém o contorno simples.
	_extrude(body, 0.94, 0.07, paint, paint.darkened(0.06))
	# Cabine: para-brisa inclinado, teto e vidro traseiro (perua com teto mais longo).
	var cabin := PackedVector2Array([Vector2(-0.80, 0.985), Vector2(-0.24, 1.50), Vector2(0.78, 1.53)])
	if wagon:
		cabin.append_array(PackedVector2Array([Vector2(1.12, 1.50), Vector2(1.15, 1.00)]))
	else:
		cabin.append_array(PackedVector2Array([Vector2(0.92, 1.50), Vector2(1.22, 1.005)]))
	_extrude(cabin, 0.78, 0.09, paint.lightened(0.04), paint.darkened(0.04))
	# Vidros laterais (dois por lado, coluna central pintada), para-brisa e traseiro.
	var pillar_z := 0.30
	for side in [-1.0, 1.0]:
		var x: float = side * 0.792
		var front_window := PackedVector2Array([Vector2(-0.60, 1.05), Vector2(-0.20, 1.40), Vector2(pillar_z - 0.06, 1.42), Vector2(pillar_z - 0.06, 1.05)])
		var rear_end := 1.00 if wagon else 0.92
		var rear_window := PackedVector2Array([Vector2(pillar_z + 0.06, 1.05), Vector2(pillar_z + 0.06, 1.43), Vector2(rear_end - 0.10, 1.43), Vector2(rear_end + (0.02 if wagon else 0.12), 1.05)])
		for window in [front_window, rear_window]:
			var tris := Geometry2D.triangulate_polygon(window)
			for t in range(0, tris.size(), 3):
				var a: Vector2 = window[tris[t]]
				var b: Vector2 = window[tris[t + 1]]
				var c: Vector2 = window[tris[t + 2]]
				_tri(Vector3(x, a.y, a.x), Vector3(x, b.y, b.x), Vector3(x, c.y, c.x), glass, Vector3(side, 0, 0), "glass")
		# Maçaneta, retrovisor e frisos da porta.
		_box(Vector3(side * 0.95, 0.86, -0.12), Vector3(0.03, 0.05, 0.18), chrome)
		_box(Vector3(side * 0.95, 0.86, 0.78), Vector3(0.03, 0.05, 0.16), chrome)
		_box(Vector3(side * 0.955, 0.66, 0.33), Vector3(0.012, 0.50, 0.025), paint.darkened(0.35))
		_box(Vector3(side * 0.955, 0.66, -0.80), Vector3(0.012, 0.50, 0.025), paint.darkened(0.35))
		_box(Vector3(side * 1.00, 1.06, -0.70), Vector3(0.16, 0.11, 0.20), paint.darkened(0.12))
		_box(Vector3(side * 1.07, 1.06, -0.70), Vector3(0.012, 0.08, 0.15), glass.lightened(0.2), Vector3.ZERO, "glass")
		# Soleira escura e ferrugem na parte de baixo das portas.
		_box(Vector3(side * 0.93, 0.40, 0.02), Vector3(0.06, 0.08, 1.50), dark)
		for patch in 3:
			var z := -0.55 + float(patch) * 0.62 + 0.1 * float(variant)
			_box(Vector3(side * 0.948, 0.50 + 0.04 * float(patch % 2), z), Vector3(0.012, 0.12 + 0.05 * float(patch % 2), 0.26), rust.lightened(0.04 * patch))
	# Para-brisa e vidro traseiro ficam POR FORA da lataria inclinada da cabine
	# (antes ficavam um pouco para dentro e a pintura aparecia por cima).
	var front_a := Vector2(-0.80, 0.985)
	var front_b := Vector2(-0.24, 1.50)
	var rear_a := Vector2(1.12, 1.50) if wagon else Vector2(0.92, 1.50)
	var rear_b := Vector2(1.15, 1.00) if wagon else Vector2(1.22, 1.005)
	for spec in [[front_a, front_b, 0.62, glass], [rear_a, rear_b, 0.60, glass.darkened(0.1)]]:
		var p0: Vector2 = spec[0]
		var p1: Vector2 = spec[1]
		var edge := p1 - p0
		var normal := Vector2(-edge.y, edge.x).normalized()
		if normal.y < 0: normal = -normal
		var lo := p0 + edge * 0.12 + normal * 0.018
		var hi := p0 + edge * 0.88 + normal * 0.018
		var half: float = spec[2]
		_quad(Vector3(-half, lo.y, lo.x), Vector3(half, lo.y, lo.x), Vector3(half - 0.05, hi.y, hi.x), Vector3(-half + 0.05, hi.y, hi.x),
			spec[3], Vector3(0, normal.y, normal.x), "glass")
	# Trinca no para-brisa (abandonado), feita de filetes, sem transparência.
	_box(Vector3(-0.22, 1.235, -0.535), Vector3(0.36, 0.012, 0.012), Color(0.78, 0.82, 0.80), Vector3(0.82, 0, 0.5))
	_box(Vector3(-0.10, 1.275, -0.505), Vector3(0.012, 0.012, 0.30), Color(0.78, 0.82, 0.80), Vector3(0.82, 0.6, 0))
	# Rodas: pneu, aro e cubo; uma roda murcha nas variações pares.
	for side in [-1.0, 1.0]:
		for axle in [front_axle, rear_axle]:
			var flat := 0.80 if variant % 2 == 0 and side > 0 and axle < 0 else 1.0
			var at := Vector3(side * 0.84, wheel_y * flat, axle)
			_append(_tire_mesh(), at, Vector3(1.0, flat, 1.0), dark, Vector3(0, 0, PI * 0.5))
			_cylinder(at + Vector3(side * 0.115, 0, 0), 0.22, 0.03, chrome.darkened(0.1), Vector3(0, 0, PI * 0.5), 10)
			_cylinder(at + Vector3(side * 0.135, 0, 0), 0.08, 0.03, dark.lightened(0.15), Vector3(0, 0, PI * 0.5), 6)
	# Frente: grade, faróis redondos, para-choque; traseira: lanternas e placa.
	_box(Vector3(0, 0.66, -2.105), Vector3(0.86, 0.22, 0.04), dark)
	for bar in 3:
		_box(Vector3(0, 0.60 + 0.06 * bar, -2.13), Vector3(0.82, 0.018, 0.02), chrome.darkened(0.15))
	for side in [-1.0, 1.0]:
		_cylinder(Vector3(side * 0.66, 0.68, -2.10), 0.12, 0.05, Color(0.95, 0.90, 0.68), Vector3(PI * 0.5, 0, 0), 10)
		_cylinder(Vector3(side * 0.66, 0.68, -2.085), 0.15, 0.03, chrome, Vector3(PI * 0.5, 0, 0), 10)
		_box(Vector3(side * 0.70, 0.76, 2.105), Vector3(0.34, 0.16, 0.04), Color(0.72, 0.12, 0.10))
		_box(Vector3(side * 0.70, 0.66, 2.105), Vector3(0.34, 0.05, 0.04), Color(0.95, 0.62, 0.20))
	for end in [-1.0, 1.0]:
		_box(Vector3(0, 0.42, end * 2.13), Vector3(1.86, 0.15, 0.10), chrome.darkened(0.25))
		_box(Vector3(0, 0.42, end * 2.175), Vector3(1.70, 0.05, 0.02), dark)
	_box(Vector3(0, 0.62, 2.112), Vector3(0.44, 0.15, 0.02), Color(0.92, 0.90, 0.80))
	_box(Vector3(0, 0.62, 2.118), Vector3(0.36, 0.05, 0.01), dark)
	if wagon:
		# Bagageiro no teto da perua.
		for side in [-1.0, 1.0]:
			_box(Vector3(side * 0.55, 1.58, 0.42), Vector3(0.05, 0.05, 1.20), dark.lightened(0.1))
		for z in [0.0, 0.42, 0.84]:
			_box(Vector3(0, 1.585, z), Vector3(1.10, 0.035, 0.05), dark.lightened(0.1))
	else:
		# Antena e pintura desbotada no capô.
		_box(Vector3(0.70, 1.22, 1.55), Vector3(0.012, 0.42, 0.012), dark, Vector3(-0.2, 0, 0))
	_quad(Vector3(-0.35, 0.995, -1.75), Vector3(0.30, 0.995, -1.78), Vector3(0.36, 1.012, -1.05), Vector3(-0.28, 1.012, -1.02),
		paint.lightened(0.16), Vector3.UP)
	_quad(Vector3(0.12, 1.545, 0.05), Vector3(0.52, 1.545, 0.08), Vector3(0.50, 1.545, 0.60), Vector3(0.10, 1.545, 0.55), rust.darkened(0.05), Vector3.UP)
	return _finish()


var _tire: Mesh

func _tire_mesh() -> Mesh:
	if _tire == null:
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.36
		mesh.bottom_radius = 0.36
		mesh.height = 0.24
		mesh.radial_segments = 14
		mesh.rings = 1
		_tire = mesh
	return _tire
