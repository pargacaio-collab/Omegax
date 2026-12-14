extends RefCounted
## 0.2.1: baú novo, feito do zero — "Relicário Omega": corpo roxo-obsidiana com cantos
## arredondados, faixas de metal escuro com runas roxas acesas, tampa abaulada (arco)
## com cristais de energia, fechadura octogonal com o X do Omega brilhando e alças.
## Mantém o que o jogo usa do baú antigo: mesma área (1,0 x 0,72), mesma dobradiça
## (HINGE), base sólida com parede grossa e boca aberta, tampa com forro por baixo e
## uma superfície de desenho por parte (mesmo material de metal com a gema acesa).
const Base015 = preload("res://scripts/chest_model_patch3_015.gd")
# Alfa da cor = etiqueta do material (0 metal, 0,35 forro, 1 energia acesa).
const BODY := Color(0.15, 0.08, 0.27, 0.0)
const BODY_DARK := Color(0.07, 0.04, 0.14, 0.0)
# Metal escuro levemente arroxeado (no lugar do dourado do primeiro esboço).
const GOLD := Color(0.36, 0.31, 0.47, 0.0)
const GOLD_DARK := Color(0.19, 0.15, 0.28, 0.0)
const DARK := Color(0.04, 0.02, 0.08, 0.0)
const LINER := Color(0.38, 0.12, 0.58, 0.35)
const BED := Color(0.24, 0.07, 0.40, 0.35)
const ENERGY := Color(0.64, 0.22, 1.0, 1.0)
const CORE := Color(0.90, 0.66, 1.0, 1.0)
const HINGE := Vector3(0, 0.58, 0.31)


## Anel retangular com cantos arredondados (mesma quantidade de pontos em todos).
static func _ring(width: float, depth: float, height: float, radius: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	var corners := [Vector2(width - radius, -depth + radius), Vector2(width - radius, depth - radius), Vector2(-width + radius, depth - radius), Vector2(-width + radius, -depth + radius)]
	for c in 4:
		var center: Vector2 = corners[c]
		for step in 4:
			var angle := -PI * 0.5 + float(c) * PI * 0.5 + float(step) / 3.0 * PI * 0.5
			points.append(Vector3(center.x + cos(angle) * radius, height, center.y + sin(angle) * radius))
	return points


static func base_mesh() -> ArrayMesh:
	var tool := Base015._tool()
	# Volume único e fechado (parede grossa, fundo grosso, boca aberta).
	var sole := _ring(0.47, 0.31, 0.03, 0.06)
	var plinth := _ring(0.525, 0.365, 0.075, 0.08)
	var plinth_top := _ring(0.525, 0.365, 0.135, 0.08)
	var body_low := _ring(0.495, 0.335, 0.15, 0.07)
	var body_high := _ring(0.48, 0.325, 0.49, 0.07)
	var collar := _ring(0.515, 0.36, 0.505, 0.08)
	var collar_top := _ring(0.515, 0.36, 0.565, 0.08)
	var mouth := _ring(0.43, 0.275, 0.565, 0.05)
	var well := _ring(0.40, 0.245, 0.155, 0.045)
	Base015._join(tool, sole, plinth, GOLD_DARK, false)
	Base015._join(tool, plinth, plinth_top, GOLD, false)
	Base015._join(tool, plinth_top, body_low, GOLD_DARK, false, Vector3.UP)
	Base015._join(tool, body_low, body_high, BODY, false)
	Base015._join(tool, body_high, collar, GOLD_DARK, false)
	Base015._join(tool, collar, collar_top, GOLD, false)
	Base015._join(tool, collar_top, mouth, GOLD, false, Vector3.UP)
	Base015._join(tool, mouth, well, LINER, true)
	Base015._face(tool, well, Vector3.UP, BED)
	Base015._face(tool, sole, Vector3.DOWN, DARK)
	var shell_count: int = (tool.commit_to_arrays()[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	# Fundo forrado com almofada em losangos (relevo baixo, fechado).
	for x in [-0.2, 0.0, 0.2]:
		Base015._beam(tool, Vector3(x, 0.162, -0.19), Vector3(x, 0.162, 0.19), 0.014, 0.012, LINER)
	# Faixas douradas verticais na frente e atrás, com rebites.
	for x in [-0.30, 0.30]:
		for z in [-1.0, 1.0]:
			var face_z: float = z * 0.336
			Base015._beam(tool, Vector3(x, 0.15, face_z), Vector3(x, 0.50, face_z + z * 0.012), 0.07, 0.022, GOLD)
			for y in [0.22, 0.42]:
				Base015._beam(tool, Vector3(x, y, face_z + z * 0.012), Vector3(x, y, face_z + z * 0.03), 0.022, 0.022, GOLD_DARK)
	# Cantoneiras douradas nos quatro cantos verticais.
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			var at := Vector3(cx * 0.455, 0, cz * 0.30)
			Base015._beam(tool, at + Vector3(0, 0.15, 0), at + Vector3(0, 0.49, 0), 0.075, 0.075, GOLD_DARK)
	# Fechadura octogonal com o X do Omega aceso (identidade do baú antigo).
	var clasp := PackedVector2Array([Vector2(-0.11, 0.27), Vector2(-0.07, 0.23), Vector2(0.07, 0.23), Vector2(0.11, 0.27), Vector2(0.11, 0.45), Vector2(0.07, 0.49), Vector2(-0.07, 0.49), Vector2(-0.11, 0.45)])
	Base015._plate(tool, clasp, -0.34, 0.03, GOLD, GOLD_DARK)
	var socket := PackedVector2Array([Vector2(-0.08, 0.28), Vector2(-0.05, 0.255), Vector2(0.05, 0.255), Vector2(0.08, 0.28), Vector2(0.08, 0.44), Vector2(0.05, 0.465), Vector2(-0.05, 0.465), Vector2(-0.08, 0.44)])
	Base015._plate(tool, socket, -0.371, 0.006, DARK, GOLD_DARK)
	Base015._beam(tool, Vector3(-0.05, 0.295, -0.381), Vector3(0.05, 0.425, -0.381), 0.02, 0.006, ENERGY)
	Base015._beam(tool, Vector3(0.05, 0.295, -0.382), Vector3(-0.05, 0.425, -0.382), 0.02, 0.006, ENERGY)
	# Runas acesas: duas na frente (fora das faixas) e três atrás.
	var rune_spots: Array = [[-0.38, -0.34], [0.38, -0.34], [-0.15, 0.34], [0.0, 0.34], [0.15, 0.34]]
	for spot in rune_spots:
		var rx: float = spot[0]
		var rz: float = spot[1] + (-0.004 if spot[1] < 0 else 0.004)
		# Losango com um traço no meio (runa própria, não é letra).
		var diamond := [Vector3(rx, 0.41, rz), Vector3(rx + 0.04, 0.33, rz), Vector3(rx, 0.25, rz), Vector3(rx - 0.04, 0.33, rz)]
		for k in 4:
			Base015._beam(tool, diamond[k], diamond[(k + 1) % 4], 0.011, 0.006, ENERGY)
		Base015._beam(tool, Vector3(rx, 0.30, rz), Vector3(rx, 0.36, rz), 0.012, 0.006, CORE)
	# Linhas de energia finas acima do rodapé (frente e laterais).
	Base015._beam(tool, Vector3(-0.40, 0.165, -0.342), Vector3(-0.14, 0.165, -0.342), 0.012, 0.006, ENERGY)
	Base015._beam(tool, Vector3(0.14, 0.165, -0.342), Vector3(0.40, 0.165, -0.342), 0.012, 0.006, ENERGY)
	# Alças laterais douradas (argolas em U) sobre placas escuras.
	for side in [-1.0, 1.0]:
		var x: float = side * 0.49
		var plate := PackedVector3Array([Vector3(x, 0.26, -0.13), Vector3(x, 0.42, -0.13), Vector3(x, 0.42, 0.13), Vector3(x, 0.26, 0.13)])
		Base015._face(tool, plate, Vector3(side, 0, 0), BODY_DARK)
		var outer: float = x + side * 0.05
		Base015._beam(tool, Vector3(x, 0.38, -0.09), Vector3(outer, 0.38, -0.09), 0.025, 0.025, GOLD)
		Base015._beam(tool, Vector3(x, 0.38, 0.09), Vector3(outer, 0.38, 0.09), 0.025, 0.025, GOLD)
		Base015._beam(tool, Vector3(outer, 0.38, -0.10), Vector3(outer, 0.38, 0.10), 0.026, 0.026, GOLD)
		Base015._beam(tool, Vector3(x + side * 0.004, 0.30, -0.09), Vector3(x + side * 0.004, 0.30, 0.09), 0.010, 0.006, ENERGY)
	for x in [-0.31, 0.31]:
		_hinge(tool, Vector3(x, 0.58, 0.31))
	var mesh := tool.commit()
	mesh.set_meta("solid_basin", true)
	mesh.set_meta("basin_triangle_count", shell_count)
	mesh.set_meta("design", "Cofre Omega 0.2.1")
	return mesh


static func lid_mesh() -> ArrayMesh:
	var tool := Base015._tool()
	# Tampa abaulada: arco de 9 pontos; o último segmento é a face de baixo fechada.
	# Contorno convexo: as pontas descem retas até a base (lado da face sem ambiguidade).
	var section := PackedVector2Array([Vector2(-0.352, 0.58)])
	for k in 9:
		var t := float(k) / 8.0 * PI
		section.append(Vector2(-0.352 * cos(t), 0.605 + 0.235 * sin(t)))
	section.append(Vector2(0.352, 0.58))
	var left := Base015._section(section, -0.525, 0.90)
	var left_shoulder := Base015._section(section, -0.47, 1.0)
	var right_shoulder := Base015._section(section, 0.47, 1.0)
	var right := Base015._section(section, 0.525, 0.90)
	Base015._sweep(tool, left, left_shoulder, GOLD)
	Base015._sweep(tool, left_shoulder, right_shoulder, BODY)
	Base015._sweep(tool, right_shoulder, right, GOLD)
	Base015._face(tool, left, Vector3.LEFT, GOLD_DARK)
	Base015._face(tool, right, Vector3.RIGHT, GOLD_DARK)
	# Forro de baixo (aparece com o baú aberto), fechado e voltado para baixo.
	var surround := Base015._ring(0.46, 0.282, 0.578, 0.055)
	var inset := Base015._ring(0.42, 0.245, 0.567, 0.045)
	Base015._join(tool, surround, inset, GOLD_DARK, false)
	Base015._face(tool, inset, Vector3.DOWN, LINER)
	Base015._face(tool, surround, Vector3.UP, DARK)
	# Faixas douradas que seguem o arco, alinhadas com as da base.
	for x in [-0.30, 0.30]:
		for i in range(1, section.size() - 2):
			var a := Vector3(x, section[i].y + 0.012, section[i].x * 1.01)
			var b := Vector3(x, section[i + 1].y + 0.012, section[i + 1].x * 1.01)
			Base015._beam(tool, a, b, 0.07, 0.022, GOLD)
			Base015._beam(tool, a + Vector3.UP * 0.013, b + Vector3.UP * 0.013, 0.012, 0.006, ENERGY)
	# Filete de energia no topo e emblema dourado com gema.
	for i in range(3, section.size() - 4):
		var a := Vector3(-0.22, section[i].y + 0.008, section[i].x)
		var b := Vector3(-0.22, section[i + 1].y + 0.008, section[i + 1].x)
		Base015._beam(tool, a, b, 0.012, 0.008, ENERGY)
		Base015._beam(tool, a + Vector3(0.44, 0, 0), b + Vector3(0.44, 0, 0), 0.012, 0.008, ENERGY)
	Base015._beam(tool, Vector3(0, 0.842, -0.07), Vector3(0, 0.842, 0.07), 0.15, 0.02, GOLD)
	# Cristais de energia brotando do topo (aglomerado roxo aceso).
	for crystal in [[Vector3(0, 0.85, 0), Vector3(0.0, 1.0, -0.02), 0.05], [Vector3(-0.04, 0.85, 0.02), Vector3(-0.10, 0.95, 0.04), 0.035], [Vector3(0.04, 0.85, -0.01), Vector3(0.11, 0.93, -0.05), 0.035]]:
		Base015._beam(tool, crystal[0], crystal[1], crystal[2], crystal[2], ENERGY)
		Base015._beam(tool, crystal[1], (crystal[1] as Vector3) + ((crystal[1] as Vector3) - (crystal[0] as Vector3)) * 0.18, float(crystal[2]) * 0.45, float(crystal[2]) * 0.45, CORE)
	# Aba da fechadura que desce sobre o escudo da base.
	var hasp := PackedVector2Array([Vector2(-0.06, 0.62), Vector2(0.06, 0.62), Vector2(0.06, 0.53), Vector2(0.0, 0.49), Vector2(-0.06, 0.53)])
	Base015._plate(tool, hasp, -0.372, 0.022, GOLD, GOLD_DARK)
	# Friso dourado ao longo da borda da frente da tampa.
	Base015._beam(tool, Vector3(-0.46, 0.595, -0.365), Vector3(0.46, 0.595, -0.365), 0.03, 0.02, GOLD_DARK)
	var source := tool.commit()
	var arrays := source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for index in vertices.size(): vertices[index] -= HINGE
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.set_meta("solid_lid", true)
	return mesh


static func _hinge(tool: SurfaceTool, at: Vector3) -> void:
	# Pino de oito lados dourado, com tampas fechadas.
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	for index in 8:
		var angle := float(index) * TAU / 8.0
		var radial := Vector3(0, cos(angle) * 0.04, sin(angle) * 0.04)
		a.append(at + Vector3.LEFT * 0.06 + radial)
		b.append(at + Vector3.RIGHT * 0.06 + radial)
	Base015._face(tool, a, Vector3.LEFT, GOLD_DARK)
	Base015._face(tool, b, Vector3.RIGHT, GOLD_DARK)
	for index in 8:
		var next := (index + 1) % 8
		Base015._face(tool, PackedVector3Array([a[index], a[next], b[next], b[index]]), ((a[index] + a[next]) * 0.5 - at).normalized(), GOLD)
