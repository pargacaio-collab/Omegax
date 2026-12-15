extends RefCounted
## 0.2.4: geometria procedural do zumbi (comum e corrompido usam o mesmo corpo).
## Cada peça é uma malha facetada com cores por vértice: camisa rasgada, cinto,
## costelas expostas, mandíbula caída com dentes, mãos com garras e sapatos.
## O corrompido recebe a paleta roxa e cristais saindo das costas e do ombro.
## Malhas compartilhadas por todos os zumbis; cada parte é uma única chamada de desenho.

const PALETTES := {
	false: {
		"skin": Color(0.34, 0.70, 0.24), "dark_skin": Color(0.19, 0.42, 0.15),
		"coat": Color(0.29, 0.22, 0.39), "coat_dark": Color(0.20, 0.15, 0.28),
		"pants": Color(0.16, 0.20, 0.23), "belt": Color(0.27, 0.18, 0.11),
		"wound": Color(0.40, 0.07, 0.07), "bone": Color(0.86, 0.82, 0.66),
		"socket": Color(0.06, 0.05, 0.04), "hair": Color(0.11, 0.12, 0.08),
		"shoe": Color(0.13, 0.10, 0.09), "sole": Color(0.06, 0.05, 0.05),
		"crystal": Color(0.0, 0.0, 0.0), "crystal_core": Color(0.0, 0.0, 0.0),
	},
	true: {
		"skin": Color(0.52, 0.30, 0.78), "dark_skin": Color(0.30, 0.14, 0.48),
		"coat": Color(0.14, 0.09, 0.20), "coat_dark": Color(0.09, 0.06, 0.13),
		"pants": Color(0.10, 0.07, 0.14), "belt": Color(0.16, 0.10, 0.20),
		"wound": Color(0.86, 0.42, 1.0), "bone": Color(0.78, 0.72, 0.88),
		"socket": Color(0.05, 0.02, 0.08), "hair": Color(0.07, 0.04, 0.10),
		"shoe": Color(0.08, 0.06, 0.10), "sole": Color(0.04, 0.03, 0.05),
		"crystal": Color(0.62, 0.30, 0.95), "crystal_core": Color(0.92, 0.66, 1.0),
	},
}

static var _palette: Dictionary = PALETTES[false]


static func build(corrupted: bool) -> Dictionary:
	_palette = PALETTES[corrupted]
	var result := {
		"torso": _torso(corrupted),
		"head_detail": _head_detail(),
		"upper_arm": _upper_arm(),
		"forearm": _forearm(),
		"thigh": _thigh(),
		"shin": _shin(),
	}
	_palette = PALETTES[false]
	return result


## Crânio com a pele lisa: usa o material de pele do zumbi (sem cor por vértice).
static func cranium() -> ArrayMesh:
	var tool := _begin()
	_tube(tool, [[-0.085, 0.085, 0.085, 0.0, -0.005], [-0.035, 0.122, 0.128, 0.0, 0.0],
		[0.05, 0.142, 0.15, 0.0, 0.005], [0.125, 0.128, 0.14, 0.0, 0.01], [0.168, 0.075, 0.085, 0.0, 0.012]],
		Color.WHITE, true, true)
	# Maçãs do rosto fundas e queixo pontudo dão a cara magra do morto-vivo.
	_box(tool, Vector3(0, -0.1, -0.06), Vector3(0.1, 0.05, 0.08), Color.WHITE)
	return tool.commit()


static func _c(id: String) -> Color:
	return _palette[id]


static func _begin() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool


static func _face(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color, outward: Vector3) -> void:
	var normal := (c - a).cross(b - a).normalized()
	if normal.dot(outward) < 0.0:
		var swap := b
		b = c
		c = swap
		normal = -normal
	for point in [a, b, c]:
		tool.set_color(color)
		tool.set_normal(normal)
		tool.add_vertex(point)


static func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, outward: Vector3) -> void:
	_face(tool, a, b, c, color, outward)
	_face(tool, a, c, d, color, outward)


## Tubo octogonal ao longo de Y. Seção: [y, raio_x, raio_z, centro_x, centro_z].
static func _tube(tool: SurfaceTool, sections: Array, color: Color, cap_bottom := false, cap_top := false) -> void:
	var rings: Array = []
	for section in sections:
		var ring: Array = []
		for index in 8:
			var angle := TAU * index / 8.0 + PI / 8.0
			ring.append(Vector3(section[3] + cos(angle) * section[1], section[0], section[4] + sin(angle) * section[2]))
		rings.append(ring)
	for step in rings.size() - 1:
		var a: Array = rings[step]
		var b: Array = rings[step + 1]
		var axis_a := Vector3(sections[step][3], sections[step][0], sections[step][4])
		var axis_b := Vector3(sections[step + 1][3], sections[step + 1][0], sections[step + 1][4])
		for edge in 8:
			var next := (edge + 1) % 8
			var middle: Vector3 = (a[edge] + a[next] + b[edge] + b[next]) * 0.25
			var shade := color.darkened(0.16) if (a[edge] as Vector3).z - axis_a.z > 0.02 else color
			_quad(tool, a[edge], a[next], b[next], b[edge], shade, middle - (axis_a + axis_b) * 0.5)
	for cap in [[cap_bottom, 0, Vector3.DOWN], [cap_top, rings.size() - 1, Vector3.UP]]:
		if not cap[0]:
			continue
		var ring: Array = rings[cap[1]]
		for n in range(1, 7):
			_face(tool, ring[0], ring[n], ring[n + 1], color.darkened(0.1), cap[2])


static func _box(tool: SurfaceTool, center: Vector3, size: Vector3, color: Color, basis := Basis.IDENTITY) -> void:
	var half := size * 0.5
	var corners: Array = []
	for i in 8:
		var local := Vector3(half.x * (1 if i & 1 else -1), half.y * (1 if i & 2 else -1), half.z * (1 if i & 4 else -1))
		corners.append(center + basis * local)
	var faces := [[0, 1, 3, 2, Vector3.BACK * -1], [4, 5, 7, 6, Vector3.BACK], [0, 2, 6, 4, Vector3.LEFT],
		[1, 3, 7, 5, Vector3.RIGHT], [0, 1, 5, 4, Vector3.DOWN], [2, 3, 7, 6, Vector3.UP]]
	for face in faces:
		var shade := color.darkened(0.14) if face[4] == Vector3.DOWN else color
		_quad(tool, corners[face[0]], corners[face[1]], corners[face[2]], corners[face[3]], shade, basis * face[4])


## Pirâmide de quatro lados (cristal, garra ou farrapo pontudo).
static func _spike(tool: SurfaceTool, base: Vector3, direction: Vector3, length: float, radius: float, color: Color) -> void:
	var axis := direction.normalized()
	var side := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
	var other := axis.cross(side).normalized()
	var tip := base + axis * length
	var points := [base + side * radius, base + other * radius, base - side * radius, base - other * radius]
	for index in 4:
		var a: Vector3 = points[index]
		var b: Vector3 = points[(index + 1) % 4]
		_face(tool, a, b, tip, color if index % 2 == 0 else color.darkened(0.22), (a + b) * 0.5 - base)
	_face(tool, points[0], points[1], points[2], color.darkened(0.3), -axis)
	_face(tool, points[0], points[2], points[3], color.darkened(0.3), -axis)


static func _torso(corrupted: bool) -> ArrayMesh:
	var tool := _begin()
	# Quadril e calça, cinto de couro com fivela.
	_tube(tool, [[0.7, 0.165, 0.118, 0.0, 0.0], [0.845, 0.178, 0.124, 0.0, 0.0]], _c("pants"), true)
	_tube(tool, [[0.826, 0.188, 0.132, 0.0, 0.0], [0.884, 0.188, 0.132, 0.0, 0.0]], _c("belt"))
	_box(tool, Vector3(0.03, 0.855, -0.134), Vector3(0.05, 0.04, 0.012), _c("bone").darkened(0.25))
	# Camisa rasgada, curvada para a frente (postura encurvada).
	_tube(tool, [[0.86, 0.19, 0.13, 0.0, 0.0], [1.0, 0.198, 0.138, 0.0, -0.012], [1.14, 0.228, 0.15, 0.0, -0.032],
		[1.25, 0.222, 0.142, 0.0, -0.052], [1.315, 0.13, 0.1, 0.0, -0.062]], _c("coat"), false, true)
	# Farrapos pendurados na barra da camisa.
	for index in 9:
		var angle := TAU * index / 9.0 + 0.3
		var at := Vector3(cos(angle) * 0.192, 0.87, sin(angle) * 0.133)
		var length := 0.07 + 0.05 * float((index * 7) % 3) / 2.0
		_spike(tool, at, Vector3(cos(angle) * 0.2, -1.0, sin(angle) * 0.2), length, 0.035, _c("coat_dark"))
	# Barriga aberta: pele, ferida e costelas aparentes.
	_box(tool, Vector3(-0.07, 0.97, -0.141), Vector3(0.12, 0.11, 0.012), _c("skin"))
	_box(tool, Vector3(-0.072, 0.97, -0.147), Vector3(0.075, 0.07, 0.008), _c("wound"))
	for rib in 3:
		_box(tool, Vector3(-0.072, 0.945 + rib * 0.024, -0.152), Vector3(0.08, 0.009, 0.008), _c("bone"))
	# Rasgo no ombro direito e mancha escura nas costas.
	_box(tool, Vector3(0.15, 1.235, -0.04), Vector3(0.1, 0.05, 0.12), _c("skin"))
	_box(tool, Vector3(0.155, 1.24, -0.04), Vector3(0.04, 0.052, 0.06), _c("wound"))
	_box(tool, Vector3(-0.05, 1.08, 0.148), Vector3(0.14, 0.12, 0.01), _c("coat_dark"))
	# Ombros ossudos e colarinho rasgado.
	for side in [-1.0, 1.0]:
		_box(tool, Vector3(side * 0.215, 1.235, -0.045), Vector3(0.1, 0.085, 0.13), _c("coat"), Basis(Vector3.BACK, side * 0.25))
		_spike(tool, Vector3(side * 0.07, 1.3, -0.13), Vector3(side * 0.3, -0.4, -1.0), 0.05, 0.03, _c("coat_dark"))
	# Pescoço magro com tendões.
	_tube(tool, [[1.27, 0.068, 0.062, 0.0, -0.062], [1.41, 0.058, 0.055, 0.0, -0.07]], _c("skin"))
	_box(tool, Vector3(0.03, 1.34, -0.122), Vector3(0.014, 0.1, 0.012), _c("dark_skin"))
	_box(tool, Vector3(-0.03, 1.34, -0.122), Vector3(0.014, 0.1, 0.012), _c("dark_skin"))
	if corrupted:
		# Cristais de corrupção rompendo as costas e o ombro esquerdo.
		var shards := [[Vector3(-0.08, 1.2, 0.13), Vector3(-0.3, 0.7, 1.0), 0.2, 0.045],
			[Vector3(0.05, 1.12, 0.14), Vector3(0.2, 0.5, 1.0), 0.16, 0.04],
			[Vector3(-0.02, 0.98, 0.135), Vector3(0.0, 0.2, 1.0), 0.11, 0.032],
			[Vector3(-0.21, 1.28, -0.02), Vector3(-0.5, 1.0, 0.2), 0.17, 0.04],
			[Vector3(-0.17, 1.27, 0.06), Vector3(-0.3, 1.0, 0.6), 0.12, 0.03]]
		for shard in shards:
			_spike(tool, shard[0], shard[1], shard[2], shard[3], _c("crystal"))
			_spike(tool, shard[0] + (shard[1] as Vector3).normalized() * 0.02, shard[1], shard[2] * 0.62, shard[3] * 0.45, _c("crystal_core"))
	return tool.commit()


static func _head_detail() -> ArrayMesh:
	var tool := _begin()
	# Sobrancelha saliente, órbitas fundas e nariz quebrado.
	_box(tool, Vector3(0, 0.058, -0.137), Vector3(0.23, 0.036, 0.042), _c("dark_skin"), Basis(Vector3.RIGHT, -0.15))
	for side in [-1.0, 1.0]:
		_box(tool, Vector3(side * 0.056, 0.022, -0.142), Vector3(0.062, 0.05, 0.02), _c("socket"))
		_box(tool, Vector3(side * 0.085, -0.032, -0.13), Vector3(0.036, 0.028, 0.018), _c("dark_skin"))
		# Orelhas, uma delas mordida.
		_box(tool, Vector3(side * 0.142, 0.02, 0.0), Vector3(0.026, 0.065 if side < 0 else 0.04, 0.05), _c("skin"))
	_box(tool, Vector3(0.006, -0.005, -0.152), Vector3(0.036, 0.055, 0.032), _c("dark_skin"), Basis(Vector3.BACK, 0.12))
	# Cabelo ralo com falhas.
	_box(tool, Vector3(-0.045, 0.163, 0.01), Vector3(0.11, 0.034, 0.15), _c("hair"))
	_box(tool, Vector3(0.065, 0.15, 0.06), Vector3(0.07, 0.034, 0.09), _c("hair"))
	_box(tool, Vector3(-0.11, 0.09, 0.05), Vector3(0.03, 0.1, 0.12), _c("hair"))
	_box(tool, Vector3(0.07, 0.145, -0.055), Vector3(0.055, 0.025, 0.045), _c("wound"))
	# Corte na bochecha.
	_box(tool, Vector3(-0.122, -0.035, -0.07), Vector3(0.016, 0.06, 0.05), _c("wound"))
	# Boca escancarada: dentes de cima, buraco escuro e mandíbula caída.
	_box(tool, Vector3(0.0, -0.05, -0.118), Vector3(0.12, 0.022, 0.03), _c("bone"))
	_box(tool, Vector3(0.0, -0.075, -0.112), Vector3(0.116, 0.036, 0.03), _c("socket"))
	var jaw := Basis(Vector3.RIGHT, 0.32)
	_box(tool, Vector3(0.01, -0.108, -0.055), Vector3(0.148, 0.044, 0.112), _c("dark_skin"), jaw)
	_box(tool, Vector3(0.01, -0.09, -0.103), Vector3(0.104, 0.018, 0.02), _c("bone"), jaw)
	return tool.commit()


static func _upper_arm() -> ArrayMesh:
	var tool := _begin()
	# Manga rasgada até o meio do braço; depois pele magra.
	_tube(tool, [[0.03, 0.086, 0.086, 0.0, 0.0], [-0.12, 0.08, 0.08, 0.0, 0.0]], _c("coat"), false, true)
	for index in 4:
		var angle := TAU * index / 4.0 + 0.5
		_spike(tool, Vector3(cos(angle) * 0.078, -0.115, sin(angle) * 0.078), Vector3(cos(angle) * 0.2, -1.0, sin(angle) * 0.2), 0.05, 0.03, _c("coat_dark"))
	_tube(tool, [[-0.1, 0.062, 0.062, 0.0, 0.0], [-0.27, 0.05, 0.052, 0.0, 0.0]], _c("skin"))
	_box(tool, Vector3(0.0, -0.272, 0.01), Vector3(0.075, 0.05, 0.07), _c("dark_skin"))
	return tool.commit()


static func _forearm() -> ArrayMesh:
	var tool := _begin()
	_tube(tool, [[0.01, 0.052, 0.054, 0.0, 0.0], [-0.12, 0.054, 0.05, 0.0, 0.0], [-0.225, 0.04, 0.038, 0.0, 0.0]], _c("skin"))
	_box(tool, Vector3(0.0, -0.1, -0.05), Vector3(0.03, 0.07, 0.012), _c("wound"))
	# Mão ossuda com quatro garras curvadas e polegar.
	_box(tool, Vector3(0.0, -0.265, -0.005), Vector3(0.075, 0.085, 0.034), _c("skin"))
	for finger in 4:
		var x := -0.027 + finger * 0.018
		var bend := Basis(Vector3.RIGHT, 0.5)
		_box(tool, Vector3(x, -0.33, -0.018), Vector3(0.014, 0.06, 0.016), _c("dark_skin"), bend)
		_spike(tool, Vector3(x, -0.355, -0.035), Vector3(0, -0.6, -1.0), 0.03, 0.008, _c("bone"))
	_box(tool, Vector3(-0.045, -0.26, -0.02), Vector3(0.014, 0.05, 0.016), _c("dark_skin"), Basis(Vector3.BACK, -0.5))
	return tool.commit()


static func _thigh() -> ArrayMesh:
	var tool := _begin()
	_tube(tool, [[0.02, 0.1, 0.1, 0.0, 0.0], [-0.2, 0.09, 0.094, 0.0, 0.0], [-0.385, 0.076, 0.08, 0.0, 0.0]], _c("pants"), false, true)
	# Joelho rasgado mostrando a pele e remendo escuro.
	_box(tool, Vector3(0.0, -0.33, -0.075), Vector3(0.08, 0.07, 0.012), _c("skin"))
	_box(tool, Vector3(0.0, -0.33, -0.08), Vector3(0.04, 0.035, 0.008), _c("wound"))
	_box(tool, Vector3(0.091, -0.12, 0.0), Vector3(0.012, 0.09, 0.08), _c("coat_dark"))
	return tool.commit()


static func _shin() -> ArrayMesh:
	var tool := _begin()
	# Barra da calça esfarrapada acima do tornozelo.
	_tube(tool, [[0.02, 0.078, 0.08, 0.0, 0.0], [-0.2, 0.07, 0.072, 0.0, 0.0]], _c("pants"))
	for index in 5:
		var angle := TAU * index / 5.0
		_spike(tool, Vector3(cos(angle) * 0.068, -0.195, sin(angle) * 0.07), Vector3(cos(angle) * 0.15, -1.0, sin(angle) * 0.15), 0.045, 0.028, _c("pants").darkened(0.2))
	_tube(tool, [[-0.18, 0.05, 0.052, 0.0, 0.0], [-0.345, 0.042, 0.045, 0.0, 0.0]], _c("skin"))
	# Sapato gasto com sola, bico e cadarço.
	_box(tool, Vector3(0.0, -0.372, -0.045), Vector3(0.118, 0.075, 0.235), _c("shoe"))
	_box(tool, Vector3(0.0, -0.405, -0.048), Vector3(0.126, 0.022, 0.25), _c("sole"))
	_box(tool, Vector3(0.0, -0.36, -0.15), Vector3(0.11, 0.05, 0.04), _c("shoe").lightened(0.08))
	_box(tool, Vector3(0.0, -0.335, -0.075), Vector3(0.05, 0.012, 0.08), _c("bone").darkened(0.35))
	return tool.commit()
