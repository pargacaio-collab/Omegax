class_name FlightModels012
extends RefCounted
## Geometria original, agrupada por material para não multiplicar draw calls.
const ShipEnergy = preload("res://scripts/ship_energy_015.gd")
static var _meshes: Dictionary = {}
static var _material: StandardMaterial3D
static var _glow: StandardMaterial3D

static func _vertex_material(glowing := false) -> StandardMaterial3D:
	if glowing:
		if _glow == null:
			_glow = StandardMaterial3D.new()
			_glow.vertex_color_use_as_albedo = true
			_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_glow.emission_enabled = true
			_glow.emission = Color(0.35,0.04,0.8)
			_glow.emission_energy_multiplier = 0.65
		return _glow
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.metallic = 0.6
		_material.roughness = 0.48
	return _material

static func _append(tool: SurfaceTool, primitive: Mesh, transform: Transform3D, color: Color) -> void:
	var arrays := primitive.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		indices.resize(points.size())
		for n in points.size(): indices[n] = n
	for index in indices:
		tool.set_color(color)
		tool.set_normal((transform.basis.inverse().transposed()*normals[index]).normalized())
		tool.add_vertex(transform*points[index])

static func _box(tool: SurfaceTool, at: Vector3, scale: Vector3, color: Color, yaw := 0.0) -> void:
	var mesh := BoxMesh.new()
	mesh.size = scale
	_append(tool,mesh,Transform3D(Basis(Vector3.UP,yaw),at),color)

static func _sphere(tool: SurfaceTool, at: Vector3, size: Vector3, color: Color, radial := 12, rings := 6) -> void:
	var mesh := SphereMesh.new()
	mesh.radial_segments = radial
	mesh.rings = rings
	mesh.radius = 0.5
	mesh.height = 1.0
	_append(tool,mesh,Transform3D(Basis.IDENTITY.scaled(size),at),color)

static func _node(mesh: Mesh, glow := false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _vertex_material(glow)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if glow else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return node

# Flight assets are actual indexed, flat-shaded geometry. Two shared materials
# cover hulls, dark recesses, titanium trim and violet emitters on every instance.
const GRAPHITE := Color("252B3B")
const ARMOR := Color("414D64")
const TITANIUM := Color("8490A6")
const SHADOW := Color("101624")
const PURPLE := Color("63399A")
const VIOLET := Color("A963FF")
const CORE := Color("E1BAFF")

static func _surface() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool

static func _finish(tool: SurfaceTool) -> ArrayMesh:
	tool.index()
	return tool.commit()

# Godot uses clockwise front faces. Each face is explicitly oriented away from
# its volume, avoiding mirrored negative scales and invisible opposite wings.
static func _face(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		color: Color, outward: Vector3) -> void:
	var normal := (c-a).cross(b-a).normalized()
	if normal.dot(outward) < 0.0:
		var swap := b
		b = c
		c = swap
		normal = -normal
	for point in [a,b,c]:
		tool.set_color(color)
		tool.set_normal(normal)
		tool.add_vertex(point)

static func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		d: Vector3, color: Color, outward: Vector3) -> void:
	_face(tool,a,b,c,color,outward)
	_face(tool,a,c,d,color,outward)

# Convex plate with a real beveled side, rather than a stack of rectangular boxes.
static func _plate(tool: SurfaceTool, top: Array, thickness: Vector3, color: Color) -> void:
	var center := Vector3.ZERO
	for point: Vector3 in top: center += point + thickness*0.5
	center /= float(top.size())
	for index in range(1,top.size()-1):
		_face(tool,top[0],top[index],top[index+1],color,
			(top[0]+top[index]+top[index+1])/3.0-center)
		_face(tool,top[0]+thickness,top[index]+thickness,top[index+1]+thickness,
			color.darkened(0.28),(top[0]+top[index]+top[index+1])/3.0+thickness-center)
	for index in top.size():
		var next := (index+1)%top.size()
		_quad(tool,top[index],top[next],top[next]+thickness,top[index]+thickness,
			color.darkened(0.12),(top[index]+top[next]+thickness)*0.5-center)

# Chamfered eight-sided fuselage. Sections contain z, half-width, lower/upper y.
static func _hull(tool: SurfaceTool, sections: Array, color: Color, at := Vector3.ZERO) -> void:
	var rings: Array = []
	var center := Vector3.ZERO
	for section in sections:
		var z: float = section[0]
		var w: float = section[1]
		var low: float = section[2]
		var high: float = section[3]
		var bevel := (high-low)*0.26
		var ring := [Vector3(-w*.72,high,z),Vector3(w*.72,high,z),
			Vector3(w,high-bevel,z),Vector3(w,low+bevel,z),
			Vector3(w*.72,low,z),Vector3(-w*.72,low,z),
			Vector3(-w,low+bevel,z),Vector3(-w,high-bevel,z)]
		for index in ring.size(): ring[index] += at
		rings.append(ring)
		center += Vector3(0,(low+high)*.5,z)+at
	center /= float(sections.size())
	for section_index in rings.size()-1:
		var a: Array = rings[section_index]
		var b: Array = rings[section_index+1]
		for edge in 8:
			var next := (edge+1)%8
			var shade := color.lightened(.07) if edge==0 else color
			if edge in [3,4,5]: shade = color.darkened(.24)
			_quad(tool,a[edge],a[next],b[next],b[edge],shade,
				(a[edge]+a[next]+b[edge]+b[next])*.25-center)
	for index in [0,rings.size()-1]:
		var ring: Array = rings[index]
		for n in range(1,7):
			_face(tool,ring[0],ring[n],ring[n+1],color.darkened(.12),
				Vector3.FORWARD if index==0 else Vector3.BACK)

# Open surface of revolution along Z (no caps): nacelles and hollow tunnels.
static func _lathe(tool: SurfaceTool, at: Vector3, profile: Array, color: Color,
		segments := 16, inward := false) -> void:
	for step in profile.size() - 1:
		var z0: float = profile[step][0]
		var r0: float = profile[step][1]
		var z1: float = profile[step + 1][0]
		var r1: float = profile[step + 1][1]
		for index in segments:
			var a := TAU * index / segments
			var b := TAU * (index + 1) / segments
			var da := Vector3(cos(a), sin(a), 0)
			var db := Vector3(cos(b), sin(b), 0)
			var outward := (da + db).normalized() * (-1.0 if inward else 1.0)
			var shade := color.darkened(0.2) if sin((a + b) * 0.5) < -0.3 else color
			_quad(tool, at + da * r0 + Vector3(0, 0, z0), at + db * r0 + Vector3(0, 0, z0),
				at + db * r1 + Vector3(0, 0, z1), at + da * r1 + Vector3(0, 0, z1), shade, outward)

# Machined polygonal annulus, with a visible bore, lips and inner wall.
static func _ring(tool: SurfaceTool, at: Vector3, radius: float, bore: float,
		depth: float, color: Color, vertical := false, segments := 16) -> void:
	var axis := Vector3.UP if vertical else Vector3.BACK
	var tangent := Vector3.BACK if vertical else Vector3.UP
	for index in segments:
		var a := TAU*index/segments
		var b := TAU*(index+1)/segments
		var radial_a := Vector3.RIGHT*cos(a)+tangent*sin(a)
		var radial_b := Vector3.RIGHT*cos(b)+tangent*sin(b)
		var outward := (radial_a+radial_b).normalized()
		var near_a := at+radial_a*radius+axis*depth*.5
		var near_b := at+radial_b*radius+axis*depth*.5
		var inner_a := at+radial_a*bore+axis*depth*.5
		var inner_b := at+radial_b*bore+axis*depth*.5
		var far_a := near_a-axis*depth
		var far_b := near_b-axis*depth
		var back_a := inner_a-axis*depth
		var back_b := inner_b-axis*depth
		_quad(tool,near_a,near_b,inner_b,inner_a,color,axis)
		_quad(tool,far_a,far_b,near_b,near_a,color.darkened(.15),outward)
		_quad(tool,inner_a,inner_b,back_b,back_a,color.darkened(.35),-outward)
		_quad(tool,back_a,back_b,far_b,far_a,color.darkened(.2),-axis)

static func _disc(tool: SurfaceTool, at: Vector3, radius: float, color: Color,
		vertical := false, segments := 16) -> void:
	var axis := Vector3.UP if vertical else Vector3.BACK
	var tangent := Vector3.BACK if vertical else Vector3.UP
	for index in segments:
		var a := TAU*index/segments
		var b := TAU*(index+1)/segments
		_face(tool,at,at+(Vector3.RIGHT*cos(a)+tangent*sin(a))*radius,
			at+(Vector3.RIGHT*cos(b)+tangent*sin(b))*radius,color,axis)
		_face(tool,at,at+(Vector3.RIGHT*cos(a)+tangent*sin(a))*radius,
			at+(Vector3.RIGHT*cos(b)+tangent*sin(b))*radius,color,-axis)

static func _rod(tool: SurfaceTool, start: Vector3, end: Vector3, radius: float, color: Color) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = start.distance_to(end)
	mesh.radial_segments = 6
	mesh.rings = 0
	var direction := (end-start).normalized()
	var right := Vector3.FORWARD.cross(direction).normalized()
	if right.length_squared()<.01: right=Vector3.RIGHT
	var basis := Basis(right,direction,right.cross(direction).normalized())
	_append(tool,mesh,Transform3D(basis,(start+end)*.5),color)

## 0.2.4: NAVE DE TRANSPORTE OMEGA refeita em tamanho de transporte de verdade
## (cerca de 48 m de comprimento e 46 m de envergadura) para caber todos os
## jogadores: casco largo de passageiros com janelas acesas, cabine elevada,
## rampa traseira, asas enflechadas com quatro turbinas (hélice de admissão,
## carenagem e bocal roxo) e um motor principal na cauda. Mesmo estilo da nave
## anterior: grafite e titânio com costuras violeta. Frente = -Z, metros.
const SHIP_LENGTH := 48.0
const ENGINE_SOCKETS := {
	"EngineLeft": [Vector3(-10.4, -2.3, 12.35), 1.32, 8.5],
	"EngineRight": [Vector3(10.4, -2.3, 12.35), 1.32, 8.5],
	"EngineOuterLeft": [Vector3(-17.2, -2.2, 13.6), 1.05, 6.8],
	"EngineOuterRight": [Vector3(17.2, -2.2, 13.6), 1.05, 6.8],
	"EngineCenter": [Vector3(0.0, 1.55, 21.55), 1.62, 10.0],
}

static func _panel_seam(tool: SurfaceTool, section: Array) -> void:
	# Junta de painel: anel fino e escuro um pouco acima do casco.
	var z: float = section[0]
	_hull(tool, [[z - 0.07, section[1] + 0.035, section[2] - 0.035, section[3] + 0.035],
		[z + 0.07, section[1] + 0.035, section[2] - 0.035, section[3] + 0.035]], SHADOW)

static func _nacelle(tool: SurfaceTool, energy: SurfaceTool, at: Vector3, radius: float, length: float) -> void:
	# Carenagem: casco redondo e oco, aberto na frente para ver a hélice.
	var r := radius
	_lathe(tool, at, [[-length * 0.5, r * 1.0], [-length * 0.36, r * 1.12], [length * 0.18, r * 1.1],
		[length * 0.5, r * 0.94]], GRAPHITE, 20)
	# Parede interna escura do túnel de admissão, vista de dentro.
	_lathe(tool, at, [[-length * 0.5, r * 0.86], [-length * 0.5 + 1.3, r * 0.8]], SHADOW, 20, true)
	# Admissão: lábio de titânio, hélice com 12 pás e cone central.
	var intake := at + Vector3(0, 0, -length * 0.5)
	_ring(tool, intake, r * 1.08, r * 0.84, 0.36, TITANIUM, false, 20)
	_disc(tool, intake + Vector3(0, 0, 1.3), r * 0.82, SHADOW, false, 20)
	for blade in 12:
		var angle := TAU * blade / 12.0
		var direction := Vector3(cos(angle), sin(angle), 0)
		var mesh := BoxMesh.new()
		mesh.size = Vector3(r * 0.56, r * 0.14, 0.05)
		var basis := Basis(Vector3.BACK, angle) * Basis(Vector3.RIGHT, 0.55)
		_append(tool, mesh, Transform3D(basis, intake + Vector3(0, 0, 0.9) + direction * r * 0.46), TITANIUM.darkened(0.15))
	_sphere(tool, intake + Vector3(0, 0, 0.8), Vector3(r * 0.3, r * 0.3, r * 0.46), TITANIUM.lightened(0.1), 12, 6)
	# Tampa interna da traseira, atrás do bocal.
	_disc(tool, at + Vector3(0, 0, length * 0.5 - 0.25), r * 0.95, SHADOW, false, 20)
	# Faixas de serviço e escape: anéis escalonados, bocal roxo e núcleo claro.
	for band in [-0.18, 0.06, 0.3]:
		_ring(tool, at + Vector3(0, 0, length * band), r * 1.17, r * 1.08, 0.14, SHADOW, false, 16)
	var outlet := at + Vector3(0, 0, length * 0.5)
	_ring(tool, outlet, r * 0.96, r * 0.74, 0.5, TITANIUM.darkened(0.18), false, 20)
	_ring(tool, outlet + Vector3(0, 0, 0.32), r * 0.8, r * 0.64, 0.24, SHADOW, false, 20)
	for petal in 10:
		# Pétalas do bocal (bocal variável), como em turbinas reais.
		var angle := TAU * (petal + 0.5) / 10.0
		var mesh := BoxMesh.new()
		mesh.size = Vector3(r * 0.42, 0.06, 0.62)
		var dir := Vector3(cos(angle), sin(angle), 0)
		var basis := Basis(Vector3.BACK, angle + PI * 0.5)
		_append(tool, mesh, Transform3D(basis, outlet + Vector3(0, 0, 0.45) + dir * r * 0.86), TITANIUM.darkened(0.3))
	_ring(tool, outlet + Vector3(0, 0, 0.12), r * 0.7, r * 0.58, 0.16, PURPLE, false, 20)
	_disc(energy, outlet + Vector3(0, 0, -0.06), r * 0.6, VIOLET, false, 20)
	_disc(energy, outlet + Vector3(0, 0, -0.04), r * 0.32, CORE, false, 16)
	_rod(energy, at + Vector3(-r * 1.11, 0, -length * 0.3), at + Vector3(-r * 1.11, 0, length * 0.2), 0.05, VIOLET)
	_rod(energy, at + Vector3(r * 1.11, 0, -length * 0.3), at + Vector3(r * 1.11, 0, length * 0.2), 0.05, VIOLET)

## Canopy do piloto: casco de vidro escuro com arestas de titânio, faixa de
## reflexo clara e luzes internas suaves do painel.
static func _cockpit(tool: SurfaceTool, energy: SurfaceTool) -> void:
	var sections := [[-24.0, 0.7, 1.45, 2.3], [-22.2, 1.75, 2.35, 3.55], [-19.6, 2.55, 3.15, 4.5],
		[-17.0, 2.6, 3.7, 4.98], [-15.2, 2.2, 3.95, 5.12]]
	_hull(tool, sections, Color("15263A"))
	var frame := TITANIUM.lightened(0.05)
	var rings: Array = []
	for section in sections:
		var z: float = section[0]
		var w: float = section[1]
		var low: float = section[2]
		var high: float = section[3]
		var bevel := (high - low) * 0.26
		rings.append([Vector3(-w, high - bevel, z), Vector3(-w * 0.72, high, z), Vector3(w * 0.72, high, z), Vector3(w, high - bevel, z)])
	# Arestas longitudinais (as quinas do vidro) e travessas em cada seção.
	for edge in 4:
		for step in rings.size() - 1:
			_rod(tool, rings[step][edge] + Vector3.UP * 0.02, rings[step + 1][edge] + Vector3.UP * 0.02, 0.075, frame)
	for step in range(1, rings.size()):
		var ring: Array = rings[step]
		for edge in 3:
			_rod(tool, ring[edge] + Vector3.UP * 0.02, ring[edge + 1] + Vector3.UP * 0.02, 0.07, frame)
	# Montante central do para-brisa e base da cabine.
	_rod(tool, Vector3(0, 2.32, -24.0), Vector3(0, 3.57, -22.2), 0.065, frame)
	for side in [-1.0, 1.0]:
		var base: Array = []
		for section in sections:
			base.append(Vector3(side * float(section[1]), float(section[2]) + (float(section[3]) - float(section[2])) * 0.32, float(section[0])))
		for step in base.size() - 1:
			_rod(tool, base[step], base[step + 1], 0.09, GRAPHITE.lightened(0.1))
		# Reflexo do céu no vidro lateral (faixa clara estreita).
		_rod(energy, Vector3(side * 1.95, 3.35, -21.4), Vector3(side * 2.4, 4.2, -18.2), 0.035, Color("9FC4FF"))
	# Painel aceso visto através do vidro (fica dentro, sob o vidro).
	_box(energy, Vector3(0, 3.0, -21.6), Vector3(2.2, 0.12, 0.4), Color("6FE3FF"))


static func ship() -> Node3D:
	if not _meshes.has("ship"):
		var metal := _surface()
		var energy := _surface()
		# Casco de passageiros: largo e alto, nariz afilado e cauda que sobe.
		var fuselage := [[-26.0, 0.5, 0.25, 0.95], [-24.2, 1.7, -0.55, 1.95], [-21.0, 3.3, -1.45, 3.45],
			[-16.5, 4.4, -2.05, 4.55], [-9.0, 4.95, -2.3, 5.05], [3.0, 5.1, -2.35, 5.15],
			[11.5, 4.75, -2.0, 4.95], [16.5, 3.9, -1.05, 4.75], [20.4, 2.65, 0.25, 4.25], [21.3, 2.2, 0.55, 3.75]]
		_hull(metal, fuselage, GRAPHITE)
		for index in [2, 3, 4, 5, 6, 7]:
			_panel_seam(metal, fuselage[index])
		for z in [-12.5, -4.0, 7.5]:
			var w := 5.05 if z < 0 else 5.1
			_panel_seam(metal, [z, w, -2.33, 5.12])
		# Dorso blindado com espinha central e escotilhas de serviço.
		_hull(metal, [[-15.0, 2.3, 4.6, 5.55], [-2.0, 3.1, 5.0, 5.75], [10.0, 2.8, 4.8, 5.45], [16.0, 1.6, 4.5, 5.0]], ARMOR)
		for hatch in 4:
			_box(metal, Vector3(0, 5.8, -9.0 + hatch * 6.0), Vector3(1.6, 0.08, 2.2), TITANIUM.darkened(0.2))
		# Cabine elevada (hotfix 0.2.4): um único vidro facetado assentado no nariz,
		# com moldura de titânio nas arestas. Antes eram dois cascos quase iguais um
		# sobre o outro (vidro e moldura) e as faces brigavam na tela (z-fighting).
		_cockpit(metal, energy)
		_rod(energy, Vector3(-0.6, 0.7, -25.75), Vector3(0.6, 0.7, -25.75), 0.06, CORE)
		# Janelas dos passageiros acesas nas duas laterais (cabe todo mundo aqui dentro).
		for side in [-1.0, 1.0]:
			for window in 14:
				var z := -12.0 + window * 1.85
				var w := 5.08 if z < 4.0 else 4.9
				_box(metal, Vector3(side * w, 2.35, z), Vector3(0.12, 0.95, 0.95), SHADOW)
				_box(energy, Vector3(side * (w + 0.05), 2.35, z), Vector3(0.04, 0.72, 0.7), Color("C9A8FF"))
			# Porta de embarque, faixa violeta e grelhas de ventilação.
			_box(metal, Vector3(side * 5.1, 1.2, -14.6), Vector3(0.14, 3.4, 2.1), ARMOR)
			_box(metal, Vector3(side * 5.16, 1.2, -14.6), Vector3(0.05, 3.1, 0.06), SHADOW)
			_rod(energy, Vector3(side * 5.14, 3.6, -15.8), Vector3(side * 5.14, 3.6, 13.5), 0.045, VIOLET)
			for vent in 6:
				_box(metal, Vector3(side * 5.05, -0.95, 4.0 + vent * 0.9), Vector3(0.1, 0.9, 0.35), SHADOW)
			# Asa principal enflechada com painel externo, flaps e bordo de ataque de titânio.
			var x: float = side
			_plate(metal, [Vector3(x * 4.6, 0.35, -5.5), Vector3(x * 19.5, -0.2, 6.5), Vector3(x * 23.0, -0.25, 11.0),
				Vector3(x * 21.0, -0.3, 13.0), Vector3(x * 4.8, 0.1, 13.5)], Vector3(0, -0.75, 0), ARMOR)
			_plate(metal, [Vector3(x * 12.0, -0.02, 3.6), Vector3(x * 19.0, -0.16, 8.4), Vector3(x * 21.4, -0.2, 11.2),
				Vector3(x * 20.3, -0.22, 12.25), Vector3(x * 12.0, -0.12, 11.9)], Vector3(0, -0.12, 0), GRAPHITE)
			for flap in 3:
				var fx := 6.5 + flap * 4.6
				_plate(metal, [Vector3(x * fx, 0.12, 13.55), Vector3(x * (fx + 4.1), 0.02, 13.4),
					Vector3(x * (fx + 4.1), -0.05, 14.7), Vector3(x * fx, 0.05, 14.85)], Vector3(0, -0.22, 0), TITANIUM.darkened(0.25))
			_rod(metal, Vector3(x * 4.7, 0.42, -5.4), Vector3(x * 19.6, -0.12, 6.45), 0.12, TITANIUM)
			_rod(metal, Vector3(x * 19.6, -0.12, 6.45), Vector3(x * 23.05, -0.2, 10.95), 0.11, TITANIUM)
			_rod(energy, Vector3(x * 6.5, 0.4, -2.6), Vector3(x * 18.8, -0.04, 7.0), 0.05, VIOLET)
			_rod(energy, Vector3(x * 18.8, -0.04, 7.0), Vector3(x * 21.7, -0.1, 10.9), 0.05, VIOLET)
			# Luzes de navegação nas pontas (vermelha à esquerda, verde à direita).
			_sphere(energy, Vector3(x * 23.1, -0.2, 11.1), Vector3(0.36, 0.36, 0.36), Color("FF3B4E") if side < 0 else Color("3DFF8A"), 8, 4)
			# Canards perto da cabine.
			_plate(metal, [Vector3(x * 3.6, 1.0, -19.5), Vector3(x * 8.4, 0.75, -16.0), Vector3(x * 8.0, 0.7, -14.8),
				Vector3(x * 3.9, 0.95, -15.2)], Vector3(0, -0.28, 0), ARMOR)
			# Pilones e turbinas (interna maior, externa menor).
			_plate(metal, [Vector3(x * 9.6, -0.3, 6.5), Vector3(x * 11.2, -0.3, 6.5), Vector3(x * 11.2, -0.3, 11.0),
				Vector3(x * 9.6, -0.3, 11.0)], Vector3(0, -0.5, 0), ARMOR)
			_nacelle(metal, energy, Vector3(x * 10.4, -2.3, 7.4), 1.55, 9.9)
			_plate(metal, [Vector3(x * 16.5, -0.45, 8.9), Vector3(x * 17.9, -0.45, 8.9), Vector3(x * 17.9, -0.45, 12.0),
				Vector3(x * 16.5, -0.45, 12.0)], Vector3(0, -0.45, 0), ARMOR)
			_nacelle(metal, energy, Vector3(x * 17.2, -2.2, 9.6), 1.22, 8.0)
			# Derivas duplas inclinadas com marcação violeta.
			_plate(metal, [Vector3(x * 2.1, 4.5, 11.0), Vector3(x * 4.6, 10.2, 16.4), Vector3(x * 5.0, 10.4, 19.6),
				Vector3(x * 2.4, 4.3, 20.2)], Vector3(x * 0.3, 0, 0), ARMOR)
			_rod(energy, Vector3(x * 4.2, 9.3, 16.6), Vector3(x * 4.55, 9.5, 19.2), 0.06, VIOLET)
			_sphere(energy, Vector3(x * 5.0, 10.45, 19.5), Vector3(0.26, 0.26, 0.26), Color("F4F0FF"), 8, 4)
			# Estabilizadores horizontais.
			_plate(metal, [Vector3(x * 2.2, 3.0, 15.0), Vector3(x * 9.5, 2.7, 19.4), Vector3(x * 9.2, 2.65, 21.0),
				Vector3(x * 2.2, 2.9, 21.0)], Vector3(0, -0.3, 0), ARMOR)
		# Rampa traseira de carga (fechada) com contorno e trilhos.
		_plate(metal, [Vector3(-3.0, -0.95, 13.0), Vector3(3.0, -0.95, 13.0), Vector3(2.5, 0.35, 20.2), Vector3(-2.5, 0.35, 20.2)],
			Vector3(0, -0.12, 0), ARMOR)
		_rod(metal, Vector3(-3.05, -1.05, 13.0), Vector3(-2.55, 0.28, 20.2), 0.07, SHADOW)
		_rod(metal, Vector3(3.05, -1.05, 13.0), Vector3(2.55, 0.28, 20.2), 0.07, SHADOW)
		_rod(energy, Vector3(-2.2, -0.98, 13.3), Vector3(2.2, -0.98, 13.3), 0.05, VIOLET)
		# Barriga: trem de pouso recolhido (portas) e antenas.
		for door in [[-17.0, 0.0], [6.0, -3.2], [6.0, 3.2]]:
			_box(metal, Vector3(door[1], -2.42, door[0]), Vector3(2.0, 0.06, 3.6), ARMOR)
			_box(metal, Vector3(door[1], -2.45, door[0]), Vector3(0.05, 0.04, 3.5), SHADOW)
		_rod(metal, Vector3(0, 5.7, -13.0), Vector3(0.0, 7.1, -12.4), 0.05, TITANIUM)
		_sphere(energy, Vector3(0, -2.5, -2.0), Vector3(0.3, 0.2, 0.3), Color("FF3B4E"), 8, 4)
		# Motor principal da cauda.
		_ring(metal, Vector3(0, 1.55, 21.0), 2.1, 1.72, 0.9, TITANIUM.darkened(0.18), false, 24)
		_ring(metal, Vector3(0, 1.55, 21.35), 1.78, 1.5, 0.4, SHADOW, false, 24)
		_ring(metal, Vector3(0, 1.55, 21.2), 1.52, 1.25, 0.2, PURPLE, false, 24)
		_disc(energy, Vector3(0, 1.55, 21.5), 1.3, VIOLET, false, 24)
		_disc(energy, Vector3(0, 1.55, 21.52), 0.7, CORE, false, 18)
		_meshes.ship = _finish(metal)
		_meshes.ship_energy = _finish(energy)
	var root := Node3D.new()
	root.name = "OmegaTransportShip"
	root.set_meta("design_name","NAVE DE TRANSPORTE OMEGA")
	root.set_meta("length_m", SHIP_LENGTH)
	var body := _node(_meshes.ship)
	body.name = "AngularTitaniumHull"
	root.add_child(body)
	var glow := _node(_meshes.ship_energy,true)
	glow.name = "PurpleThrusters"
	glow.material_override = ShipEnergy.light_material()
	root.add_child(glow)
	# Cada saída fica parada no sistema local da nave; o jato corre no shader.
	for label in ENGINE_SOCKETS:
		var spec: Array = ENGINE_SOCKETS[label]
		ShipEnergy.attach(glow, label, spec[0], spec[1], spec[2])
	root.rotation = Vector3.ZERO
	return root

# ASA-DELTA OMEGA (0.2.1): asa-delta de verdade, feita do zero. Vela com
# curvatura e faixas em V, tubo de bordo de ataque, quilha, mastro, trapézio
# com barra de controle (as mãos seguram nela) e luzes na borda de fuga.
# Valores de cor: ~0.40 = cor principal da paleta, ~0.85 = faixa/acabamento,
# quase preto = recesso (mantém a cor do vértice). Frente do planador = -Z.
const SAIL_MAIN := Color(0.40, 0.40, 0.40)
const SAIL_STRIPE := Color(0.86, 0.86, 0.86)
const SAIL_UNDER := Color(0.30, 0.30, 0.30)
const GLIDER_SPAN := 2.25
const GLIDER_BREAK := 1.29

static func _glider_leading(x: float) -> Vector3:
	return Vector3(x, 0.20 - 0.035 * x, -1.0 + 0.72 * x)

static func _glider_trailing(x: float) -> Vector3:
	# Recortes suaves entre as varetas, como o bordo de fuga de uma vela real.
	var scallop := 0.045 * absf(sin(x / GLIDER_SPAN * PI * 4.0))
	return Vector3(x, 0.15 - 0.03 * x, 0.92 - 0.06 * x - scallop)

static func _glider_point(x: float, u: float) -> Vector3:
	var lead := _glider_leading(x)
	var trail := _glider_trailing(x)
	var point := lead.lerp(trail, u)
	var chord := lead.distance_to(trail)
	point.y += sin(PI * pow(u, 0.8)) * chord * 0.075
	return point

static func _glider_sail_color(column: int, columns: int, row: int) -> Color:
	# Faixa no bordo de ataque e uma faixa larga no meio de cada painel.
	return SAIL_STRIPE if row == 0 or column == columns / 2 else SAIL_MAIN

# Painel de vela com espessura, entre as envergaduras x0..x1 (lado positivo),
# espelhado por side e escrito no espaço local do pivô (offset).
static func _glider_sail(tool: SurfaceTool, side: float, x0: float, x1: float, offset: Vector3, columns: int, rows := 5) -> void:
	var thickness := Vector3(0, -0.014, 0)
	var grid: Array = []
	for i in columns + 1:
		var x := lerpf(x0, x1, float(i) / columns)
		var line: Array = []
		for j in rows + 1:
			var point := _glider_point(x, float(j) / rows)
			point.x *= side
			line.append(point - offset)
		grid.append(line)
	for i in columns:
		for j in rows:
			var a: Vector3 = grid[i][j]
			var b: Vector3 = grid[i + 1][j]
			var c: Vector3 = grid[i + 1][j + 1]
			var d: Vector3 = grid[i][j + 1]
			var color := _glider_sail_color(i, columns, j)
			_quad(tool, a, b, c, d, color, Vector3.UP)
			_quad(tool, a + thickness, b + thickness, c + thickness, d + thickness, SAIL_UNDER, Vector3.DOWN)
	# Bordas fechadas: a vela é um sólido fino, sem faces soltas.
	for i in columns:
		for j in [0, rows]:
			var a: Vector3 = grid[i][j]
			var b: Vector3 = grid[i + 1][j]
			_quad(tool, a, b, b + thickness, a + thickness, SAIL_UNDER, Vector3.FORWARD if j == 0 else Vector3.BACK)
	for j in rows:
		for i in [0, columns]:
			var a: Vector3 = grid[i][j]
			var b: Vector3 = grid[i][j + 1]
			_quad(tool, a, b, b + thickness, a + thickness, SAIL_UNDER, Vector3.RIGHT * side * (1.0 if i == columns else -1.0))

static func _glider_frame(tool: SurfaceTool, glow: SurfaceTool, side: float, x0: float, x1: float, offset: Vector3, battens: Array) -> void:
	var steps := 3
	for k in steps:
		var a := _glider_leading(lerpf(x0, x1, float(k) / steps))
		var b := _glider_leading(lerpf(x0, x1, float(k + 1) / steps))
		a.x *= side
		b.x *= side
		_rod(tool, a - offset + Vector3(0, 0.012, 0), b - offset + Vector3(0, 0.012, 0), 0.032, TITANIUM)
	for x: float in battens:
		var last := Vector3.ZERO
		for k in 3:
			var point := _glider_point(x, 0.08 + 0.84 * float(k) / 2.0) + Vector3(0, 0.012, 0)
			point.x *= side
			if k > 0: _rod(tool, last - offset, point - offset, 0.011, SHADOW)
			last = point
	for k in steps:
		var a := _glider_trailing(lerpf(x0, x1, float(k) / steps)) + Vector3(0, 0.004, 0.006)
		var b := _glider_trailing(lerpf(x0, x1, float(k + 1) / steps)) + Vector3(0, 0.004, 0.006)
		a.x *= side
		b.x *= side
		_rod(glow, a - offset, b - offset, 0.012, VIOLET)

static func _build_glider() -> void:
	var metal := _surface()
	var energy := _surface()
	# Quilha (keel) do nariz à cauda, com ponteira e capa de cauda.
	_rod(metal, Vector3(0, .205, -1.04), Vector3(0, .17, .98), .03, TITANIUM)
	_sphere(metal, Vector3(0, .215, -1.06), Vector3(.13, .1, .17), ARMOR, 6, 3)
	_box(metal, Vector3(0, .17, .98), Vector3(.07, .06, .07), ARMOR)
	# Mastro (king post) com o emblema Omega aceso no topo.
	_rod(metal, Vector3(0, .2, -.02), Vector3(0, .56, .02), .022, TITANIUM)
	_ring(metal, Vector3(0, .6, .02), .085, .055, .03, ARMOR, false, 12)
	_disc(energy, Vector3(0, .6, .02), .055, CORE, false, 12)
	for side in [-1.0, 1.0]:
		# Cabos de estai do mastro às pontas do bordo de ataque.
		_rod(metal, Vector3(0, .56, .02), Vector3(side * GLIDER_BREAK, .17, -.07), .006, SHADOW)
		# Trapézio: tubos descendo até a barra de controle.
		_rod(metal, Vector3(side * .05, .16, -.02), Vector3(side * .47, -.27, -.02), .024, TITANIUM)
		_sphere(metal, Vector3(side * .47, -.27, -.02), Vector3(.06, .06, .06), ARMOR, 6, 3)
		# Manoplas de espuma exatamente sob as mãos (GripLeft/GripRight).
		_rod(metal, Vector3(side * .25, -.27, -.02), Vector3(side * .39, -.27, -.02), .036, SHADOW)
		_rod(metal, Vector3(side * .245, -.27, -.02), Vector3(side * .255, -.27, -.02), .042, TITANIUM)
		_rod(metal, Vector3(side * .385, -.27, -.02), Vector3(side * .395, -.27, -.02), .042, TITANIUM)
		# Luz de navegação no nariz.
		_sphere(energy, Vector3(side * .05, .2, -1.08), Vector3(.03, .03, .03), CORE, 6, 3)
	_rod(metal, Vector3(-.47, -.27, -.02), Vector3(.47, -.27, -.02), .022, TITANIUM)
	# Ponto de suspensão do piloto.
	_box(metal, Vector3(0, .13, -.02), Vector3(.12, .06, .14), ARMOR)
	_meshes.glider_core = _finish(metal)
	_meshes.glider_core_energy = _finish(energy)
	for side in [-1.0, 1.0]:
		var suffix := "left" if side < 0 else "right"
		var inner := _surface()
		var inner_glow := _surface()
		var inner_offset := Vector3(side * .35, .02, 0)
		_glider_sail(inner, side, 0.0, GLIDER_BREAK, inner_offset, 6)
		_glider_frame(inner, inner_glow, side, 0.0, GLIDER_BREAK, inner_offset, [0.38, 0.78, 1.15])
		_meshes["glider_inner_" + suffix] = _finish(inner)
		_meshes["glider_inner_glow_" + suffix] = _finish(inner_glow)
		var outer := _surface()
		var outer_glow := _surface()
		var outer_offset := Vector3(side * GLIDER_BREAK, .02, .26)
		_glider_sail(outer, side, GLIDER_BREAK, GLIDER_SPAN, outer_offset, 4)
		_glider_frame(outer, outer_glow, side, GLIDER_BREAK, GLIDER_SPAN, outer_offset, [1.55, 1.9])
		# Winglet na ponta e luz de ponta de asa.
		var tip := _glider_point(GLIDER_SPAN, 0.45)
		tip.x *= side
		tip -= outer_offset
		_plate(outer, [tip + Vector3(0, 0, -.16), tip + Vector3(0, .2, .02), tip + Vector3(0, .16, .16), tip + Vector3(0, 0, .2)], Vector3(side * .02, 0, 0), ARMOR)
		_sphere(outer_glow, tip + Vector3(side * .015, .17, .1), Vector3(.045, .045, .045), CORE, 6, 3)
		_meshes["glider_outer_" + suffix] = _finish(outer)
		_meshes["glider_outer_glow_" + suffix] = _finish(outer_glow)

static func glider(color_id: String = "violet") -> Node3D:
	if not _meshes.has("glider_core"): _build_glider()
	var root := Node3D.new()
	root.name = "OmegaGravityGlider"
	root.set_meta("design_name","ASA-DELTA OMEGA")
	root.set_meta("deployment",1.0)
	var core := _node(_meshes.glider_core)
	core.name = "GliderCore"
	root.add_child(core)
	# Shared rigid grip anchors. Wing folding/banking never moves these handles.
	for side in [-1.0, 1.0]:
		var grip := Marker3D.new()
		grip.name = "GripLeft" if side < 0.0 else "GripRight"
		grip.position = Vector3(side * 0.32, -0.27, -0.02)
		core.add_child(grip)
	var energy := _node(_meshes.glider_core_energy,true)
	energy.name = "PurpleGravityCore"
	energy.set_meta("glider_energy", true)
	root.add_child(energy)
	for side in [-1.0,1.0]:
		var suffix := "left" if side<0 else "right"
		var title := "Left" if side<0 else "Right"
		var wing := _node(_meshes["glider_inner_"+suffix])
		wing.name = "GliderWing"+title
		wing.position = Vector3(side*.35,.02,0)
		core.add_child(wing)
		var wing_glow := _node(_meshes["glider_inner_glow_"+suffix],true)
		wing_glow.name = "PurpleWingSeam"
		wing_glow.set_meta("glider_energy", true)
		wing.add_child(wing_glow)
		var outer := _node(_meshes["glider_outer_"+suffix])
		outer.name = "OuterWing"+title
		outer.position = Vector3(side*.94,0,.26)
		wing.add_child(outer)
		var outer_energy := _node(_meshes["glider_outer_glow_"+suffix],true)
		outer_energy.set_meta("glider_energy", true)
		outer.add_child(outer_energy)
	# The four articulated pivots are immutable for this instance. Cache them
	# once instead of traversing eight node paths per actor/rendered frame.
	root.set_meta("animation_pivots", [core.get_node("GliderWingLeft"), core.get_node("GliderWingLeft/OuterWingLeft"),
		core.get_node("GliderWingRight"), core.get_node("GliderWingRight/OuterWingRight")])
	preload("res://scripts/glider_palette_015.gd").apply(root, color_id)
	return root

# Presentation only. Root attachment, body rig and authority are never moved.
# Handles stay under the hands while articulated wing panels bank and fold.
static func animate_glider(glider_node: Node3D, deployment: float, bank: float, delta: float, immediate := false) -> void:
	if not is_instance_valid(glider_node): return
	var open := clampf(deployment,0.0,1.0)
	var roll := clampf(bank,-1.0,1.0)
	var previous: Vector2 = glider_node.get_meta("animation_target",Vector2(INF,INF))
	if not immediate and bool(glider_node.get_meta("animation_settled",false)) and previous.is_equal_approx(Vector2(open,roll)):
		return
	var pivots: Array = glider_node.get_meta("animation_pivots",[])
	if pivots.size()!=4: return
	var fold := 1.0-smoothstep(0.0,1.0,open)
	var response := 1.0 if immediate or open<=.001 else 1.0-exp(-maxf(delta,0.0)*13.0)
	var settled := true
	for index in 2:
		var side := -1.0 if index==0 else 1.0
		var wing: Node3D = pivots[index*2]
		var outer: Node3D = pivots[index*2+1]
		var angle: float = -side*fold*1.18+roll*.14
		var z := lerp_angle(wing.rotation.z,angle,response)
		if absf(angle_difference(z,angle))<.0001: z=angle
		else: settled=false
		var wing_rotation := Vector3(0,side*fold*.20,z)
		var outer_rotation := Vector3(0,side*fold*1.15,-side*fold*.45-roll*.08)
		if not wing.rotation.is_equal_approx(wing_rotation): wing.rotation=wing_rotation
		if not outer.rotation.is_equal_approx(outer_rotation): outer.rotation=outer_rotation
	glider_node.set_meta("animation_target",Vector2(open,roll))
	glider_node.set_meta("animation_settled",settled)
	if not is_equal_approx(float(glider_node.get_meta("deployment",-1.0)),open): glider_node.set_meta("deployment",open)

static func fig_tree(charred := false) -> Node3D:
	const FigSculpture = preload("res://scripts/mystic_fig_sculpture_015.gd")
	return FigSculpture.create(charred)


static func _prism(tool:SurfaceTool,base:Array,height:float,color:Color) -> void:
	var points:Array=[]
	for point in base:points.append(point)
	for point in base:points.append(point+Vector3.UP*height)
	var center:=Vector3.ZERO
	for point in points:center+=point
	center/=float(points.size())
	var faces=[[0,2,1],[0,3,2],[4,5,6],[4,6,7],[0,1,5],[0,5,4],[1,2,6],[1,6,5],[2,3,7],[2,7,6],[3,0,4],[3,4,7]]
	for face in faces:
		var a:Vector3=points[face[0]]
		var b:Vector3=points[face[1]]
		var c:Vector3=points[face[2]]
		var normal:Vector3=(c-a).cross(b-a).normalized()
		if normal.dot((a+b+c)/3.0-center)<0.0:
			var old_b:=b
			b=c
			c=old_b
			normal=-normal
		for point in [a,b,c]:
			tool.set_normal(normal)
			tool.set_color(color)
			tool.add_vertex(point)
