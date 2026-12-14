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

static func ship() -> Node3D:
	if not _meshes.has("ship"):
		var metal := _surface()
		var energy := _surface()
		# Long tapered keel, broken shoulder silhouette and raised flight deck.
		_hull(metal,[[-12.1,.24,-.47,-.17],[-10.4,1.3,-.82,.28],
			[-7.1,2.45,-1.12,.62],[-2.7,3.0,-1.17,.74],
			[3.7,3.17,-1.02,.66],[7.1,2.55,-.8,.45],[8.1,1.85,-.58,.17]],GRAPHITE)
		_hull(metal,[[-9.0,.48,.35,.61],[-7.15,1.42,.51,1.75],
			[-4.7,1.62,.60,1.95],[-3.25,1.32,.65,1.2]],TITANIUM.darkened(.15))
		# Inset canopy panes remain faceted and surrounded by a titanium frame.
		_hull(metal,[[-8.62,.47,.64,.73],[-7.05,1.30,.75,1.76],
			[-4.85,1.48,.81,1.93],[-3.62,1.17,.8,1.27]],Color("172C46"))
		for side in [-1.0,1.0]:
			var x: float = side
			# Canards, broad swept wing and a separate outer armor panel.
			_plate(metal,[Vector3(x*2.05,.35,-7.1),Vector3(x*4.65,.14,-4.8),
				Vector3(x*4.1,.1,-3.5),Vector3(x*2.65,.34,-4.1)],Vector3(0,-.18,0),ARMOR)
			_plate(metal,[Vector3(x*2.72,.30,-2.9),Vector3(x*8.5,.03,1.55),
				Vector3(x*10.05,-.08,5.8),Vector3(x*8.62,-.10,6.9),
				Vector3(x*3.0,.14,4.65)],Vector3(0,-.34,0),ARMOR)
			_plate(metal,[Vector3(x*5.85,.055,.26),Vector3(x*8.31,.10,1.94),
				Vector3(x*9.68,.005,5.65),Vector3(x*8.61,-.015,6.43),
				Vector3(x*6.8,.07,4.85)],Vector3(0,-.09,0),GRAPHITE)
			_plate(metal,[Vector3(x*3.2,.41,-2.31),Vector3(x*5.69,.28,-.32),
				Vector3(x*5.24,.25,3.89),Vector3(x*3.33,.38,3.57)],Vector3(0,-.12,0),TITANIUM.darkened(.22))
			# Thin leading edges are structural alloy; violet follows a recessed seam.
			_rod(metal,Vector3(x*3.1,.36,-2.45),Vector3(x*8.37,.08,1.70),.055,TITANIUM)
			_rod(energy,Vector3(x*5.97,.08,.69),Vector3(x*8.16,.12,2.25),.033,VIOLET)
			_rod(energy,Vector3(x*8.16,.12,2.25),Vector3(x*9.24,.04,5.21),.033,VIOLET)
			# Pod is lofted into the wing root and finishes in a deeply inset socket.
			_hull(metal,[[-1.7,.36,-.68,.05],[.1,.88,-.98,.36],
				[5.9,1.05,-1.12,.50],[7.5,.98,-1.03,.4]],GRAPHITE,Vector3(x*4.65,0,0))
			_plate(metal,[Vector3(x*4.07,.43,.3),Vector3(x*5.16,.43,.3),
				Vector3(x*5.27,.53,5.5),Vector3(x*4.0,.53,5.5)],Vector3(0,-.13,0),ARMOR)
			# Inlet recess and seven separated cooling louvers.
			_box(metal,Vector3(x*3.0,.77,.1),Vector3(.48,.09,3.8),SHADOW)
			for vent in 7:
				_box(metal,Vector3(x*3.0,.84,-1.43+vent*.49),Vector3(.37,.055,.12),TITANIUM.darkened(.25))
			# Recessed side gills read from both top and side camera angles.
			for vent in 5:
				_box(metal,Vector3(x*3.16,-.15,-2.0+vent*.55),Vector3(.045,.43,.27),SHADOW)
			_ring(metal,Vector3(x*4.65,-.28,7.55),1.02,.79,.84,TITANIUM.darkened(.18))
			_ring(metal,Vector3(x*4.65,-.28,7.91),.86,.70,.32,SHADOW)
			_ring(metal,Vector3(x*4.65,-.28,7.87),.695,.57,.18,PURPLE)
			_ring(metal,Vector3(x*4.65,-.28,8.08),.82,.765,.075,TITANIUM)
			_disc(energy,Vector3(x*4.65,-.28,7.83),.565,VIOLET)
			_disc(energy,Vector3(x*4.65,-.28,7.85),.31,CORE)
			# Canted twin tail fins: thin polygonal armor with inset violet markings.
			_plate(metal,[Vector3(x*2.02,.53,3.7),Vector3(x*2.48,2.72,5.50),
				Vector3(x*2.71,2.83,7.42),Vector3(x*2.38,.39,7.23)],Vector3(x*.13,0,0),ARMOR)
			_rod(energy,Vector3(x*2.51,2.42,5.61),Vector3(x*2.67,2.53,6.98),.04,VIOLET)
		# Spine armor and a small central auxiliary engine.
		_hull(metal,[[-2.45,.72,.72,.85],[.0,.84,.70,1.23],
			[4.3,.68,.6,1.04],[6.6,.44,.44,.65]],ARMOR)
		_ring(metal,Vector3(0,-.22,8.04),.63,.45,.42,TITANIUM.darkened(.22))
		_ring(metal,Vector3(0,-.22,8.22),.46,.34,.15,SHADOW)
		_disc(energy,Vector3(0,-.22,8.20),.33,VIOLET)
		# Nose identification light and cockpit seam.
		_rod(energy,Vector3(-.38,.31,-10.34),Vector3(.38,.31,-10.34),.035,CORE)
		_rod(metal,Vector3(0,1.78,-7.0),Vector3(0,1.965,-4.85),.045,TITANIUM)
		_meshes.ship = _finish(metal)
		_meshes.ship_energy = _finish(energy)
	var root := Node3D.new()
	root.name = "OmegaTransportShip"
	root.set_meta("design_name","NAVE DE TRANSPORTE OMEGA")
	var body := _node(_meshes.ship)
	body.name = "AngularTitaniumHull"
	root.add_child(body)
	var glow := _node(_meshes.ship_energy,true)
	glow.name = "PurpleThrusters"
	glow.material_override = ShipEnergy.light_material()
	root.add_child(glow)
	# Each outlet is a stationary child in the ship's local coordinate system.
	# The energy flows within translucent shader ribbons and local particles.
	ShipEnergy.attach(glow, "EngineLeft", Vector3(-4.65, -0.28, 8.09), 0.47, 2.6)
	ShipEnergy.attach(glow, "EngineRight", Vector3(4.65, -0.28, 8.09), 0.47, 2.6)
	ShipEnergy.attach(glow, "EngineCenter", Vector3(0, -0.22, 8.28), 0.25, 1.55)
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
