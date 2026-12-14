class_name MysticFigSculpture015
extends RefCounted
## Authored elder fig: swept fluted wood, connected forks and layered fig leaves.
## All geometry is deterministic and shared by every tree. Edit the branch
## centre-lines / canopy lobes below; no imported opaque assets are required.
const BARK_SHADER = preload("res://art/fig_bark_015.gdshader")
const LEAF_SHADER = preload("res://art/fig_leaf_015.gdshader")
const VEIN_SHADER = preload("res://art/fig_crevice_015.gdshader")
# 0.2.1: árvore de cura renovada — cachos de flores de luz, frutos e coração de cristal.
const BLOOM_SHADER = preload("res://art/healing_bloom_021.gdshader")
const HEART_SHADER = preload("res://art/healing_heart_021.gdshader")
const Aura021 = preload("res://scripts/healing_tree_aura_021.gd")
const WOOD_COLOR := Color(.56,.50,.63)          # casca prateada-lilás (as árvores comuns são marrons)
const CANOPY_TOP := Color(.40,.27,.60)
const CANOPY_UNDER := Color(.19,.11,.31)
const LEAF_COLOR := Color(.53,.37,.78)
const HEART_AT := Vector3(.42,5.55,1.22)
static var _wood: ArrayMesh
static var _leaves: ArrayMesh
static var _light: ArrayMesh
static var _blooms: ArrayMesh
static var _heart: ArrayMesh
static var _bloom_material: ShaderMaterial
static var _heart_material: ShaderMaterial
static var _bloom_tool: SurfaceTool
static var _bark_material: ShaderMaterial
static var _char_material: ShaderMaterial
static var _leaf_material: ShaderMaterial
static var _light_material: ShaderMaterial
static var _burn_material: ShaderMaterial
static var _wood_tool: SurfaceTool
static var _leaf_tool: SurfaceTool
static var _light_tool: SurfaceTool

static func create(charred := false) -> Node3D:
	_ensure_resources()
	var root := Node3D.new()
	root.name = "CharredFig" if charred else "LivingFig"
	root.add_child(_instance("SculptedWood",_wood,_char_material if charred else _bark_material))
	if not charred:
		root.add_child(_instance("FigLeafCanopy",_leaves,_leaf_material))
		var veins := _instance("CreviceLight",_light,_light_material)
		veins.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(veins)
		var blooms := _instance("HealingBlooms",_blooms,_bloom_material)
		blooms.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(blooms)
		var heart := _instance("HealingHeart",_heart,_heart_material)
		heart.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		heart.position = HEART_AT
		heart.scale = Vector3.ONE * 1.5
		root.add_child(heart)
		root.add_child(Aura021.create())
	root.set_meta("visual_asset","healing_tree_021" if not charred else "authored_fig_015")
	return root

static func conform_roots(root: Node3D, slope: Vector2) -> void:
	# Six world trees reuse vertex buffers. Only the tiny per-tree root shader
	# parameters differ, so buttress tips follow the real local terrain plane.
	for label in ["SculptedWood","CreviceLight"]:
		var visual := root.get_node_or_null(label) as MeshInstance3D
		if visual == null: continue
		var material := visual.material_override.duplicate() as ShaderMaterial
		material.set_shader_parameter("root_ground_slope",slope)
		visual.material_override = material
		if label == "CreviceLight":
			var ember := _burn_material.duplicate() as ShaderMaterial
			ember.set_shader_parameter("root_ground_slope",slope)
			root.set_meta("living_crevice_material",material)
			root.set_meta("burning_crevice_material",ember)

static func set_burning(root: Node3D, burning: bool) -> void:
	var aura := root.get_node_or_null("HealingAura") as Node3D
	if aura != null: aura.visible = not burning
	var blooms := root.get_node_or_null("HealingBlooms") as MeshInstance3D
	if blooms != null:
		if not root.has_meta("burning_bloom_material"):
			var hot := _bloom_material.duplicate() as ShaderMaterial
			hot.set_shader_parameter("burning",1.0)
			root.set_meta("burning_bloom_material",hot)
		blooms.material_override = root.get_meta("burning_bloom_material") if burning else _bloom_material
	var veins := root.get_node_or_null("CreviceLight") as MeshInstance3D
	if veins != null:
		veins.material_override = root.get_meta("burning_crevice_material",_burn_material) if burning else root.get_meta("living_crevice_material",_light_material)

static func _instance(label: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.material_override = material
	return node

static func _tool() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool

static func _material(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	return material

static func _ensure_resources() -> void:
	if _wood != null: return
	_wood_tool = _tool()
	_leaf_tool = _tool()
	_light_tool = _tool()
	_bloom_tool = _tool()
	# The irregular core remains inside the unchanged .85 m physical trunk.
	_sweep([Vector3(0,-.20,0),Vector3(-.06,.35,.01),Vector3(.06,1.4,.02),Vector3(-.09,2.6,.06),Vector3(.06,3.55,-.02),Vector3(.12,4.45,-.08),Vector3(.55,5.44,-.39),Vector3(1.05,6.19,-.64),Vector3(1.42,6.86,-.88),Vector3(1.64,7.64,-1.07),Vector3(1.46,8.17,-1.30)], [.83,.79,.72,.67,.58,.45,.37,.27,.19,.10,.024], 15, 5, .4, 5)
	# Buttresses join below the trunk surface and taper beneath terrain.
	for n in 7:
		var angle := float(n)*TAU/7.0+.18
		var direction := Vector3(cos(angle),0,sin(angle))
		var side := Vector3(-direction.z,0,direction.x)
		_sweep([direction*.32+Vector3.UP*.88,direction*.72+Vector3.UP*.39,direction*1.25+side*.12+Vector3.UP*.16,direction*1.95+side*.17-Vector3.UP*.04,direction*2.65+side*.12-Vector3.UP*.17], [.46,.40,.26,.13,.018], 10, 3, float(n)*1.7, 1)
	# Asymmetric, rising and then arching limbs form the visible forked crown.
	# Child limbs overlap their parent by their basal radius: no floating rods.
	var boughs := [
		[Vector3(.04,3.58,.03),Vector3(-.70,4.35,.08),Vector3(-1.47,4.92,.29),Vector3(-2.45,5.32,.55),Vector3(-3.48,5.83,.74),Vector3(-4.55,6.31,.72)],
		[Vector3(.04,3.94,-.06),Vector3(.75,4.63,.16),Vector3(1.48,5.13,.43),Vector3(2.52,5.44,.76),Vector3(3.62,5.95,1.07),Vector3(4.43,6.54,1.23)],
		[Vector3(.08,4.39,-.04),Vector3(.12,5.15,-.60),Vector3(.25,5.86,-1.31),Vector3(.02,6.47,-2.20),Vector3(-.15,7.06,-3.26),Vector3(-.54,7.49,-4.02)],
		[Vector3(-.02,4.10,.05),Vector3(-.42,4.85,.75),Vector3(-.72,5.47,1.48),Vector3(-1.08,5.83,2.44),Vector3(-1.38,6.39,3.43),Vector3(-1.52,6.96,4.01)]
	]
	for n in boughs.size():
		var path: Array = boughs[n]
		_sweep(path,[.46,.39,.29,.20,.11,.024],12,4,float(n)*2.3+1.5,3,Vector3.UP)
		for twig in 3:
			var start: Vector3 = path[twig+2]
			var tip: Vector3 = path[twig+3]
			var lateral := Vector3(-(tip-start).z,0,(tip-start).x).normalized()
			if twig%2==0: lateral = -lateral
			var end := tip+lateral*(.95+float(twig)*.16)+Vector3.UP*(.70+float(twig)*.13)
			_sweep([start,start.lerp(end,.38)+Vector3.UP*.22,start.lerp(end,.76)+Vector3.UP*.16,end],[.21-float(twig)*.035,.15-float(twig)*.025,.078,.012],9,3,float(n*3+twig)+.8,1,(tip-start).normalized())
	# The central leader is a continuous extension of the trunk, without a
	# capped stub hidden in the fork. Its smaller lateral twigs meet it inside.
	_sweep([Vector3(.55,5.44,-.39),Vector3(.18,6.10,-.63),Vector3(-.37,6.72,-.92),Vector3(-.96,7.19,-1.15)],[.19,.14,.075,.012],9,3,14.8,1,Vector3(.5,.8,-.25).normalized())
	_sweep([Vector3(1.05,6.19,-.64),Vector3(1.70,6.68,-.62),Vector3(2.22,7.18,-.58),Vector3(2.66,7.58,-.64)],[.15,.12,.065,.012],9,3,16.2,1,Vector3(.5,.8,-.25).normalized())
	# Separate, overlapping umbrella lobes preserve negative space at the forks.
	# Centre, horizontal spread, height and depth are authored rather than random.
	var crowns := [
		[Vector3(-3.80,6.73,.60),Vector3(2.00,.92,1.72)],
		[Vector3(-2.10,7.14,.12),Vector3(2.37,1.05,1.90)],
		[Vector3(3.70,7.03,1.05),Vector3(1.99,.90,1.80)],
		[Vector3(2.13,7.51,.16),Vector3(2.10,1.05,1.90)],
		[Vector3(-.82,7.69,-3.00),Vector3(2.18,.90,1.78)],
		[Vector3(1.48,7.89,-2.05),Vector3(2.04,1.00,1.76)],
		[Vector3(-1.50,7.18,3.10),Vector3(2.34,.94,1.74)],
		[Vector3(.85,6.88,2.40),Vector3(2.06,.82,1.68)],
		[Vector3(.20,8.39,-.72),Vector3(2.40,1.15,1.92)],
		[Vector3(-2.65,6.63,2.00),Vector3(1.75,.72,1.55)],
		[Vector3(3.69,6.61,-1.10),Vector3(1.71,.76,1.53)]
	]
	for n in crowns.size():
		_canopy(crowns[n][0],crowns[n][1],n)
		_wisteria(crowns[n][0],crowns[n][1],n)
	_wood_tool.index()
	_leaf_tool.index()
	_light_tool.index()
	# 0.1.9: níveis de detalhe automáticos. Longe da câmera a copa cai de ~24 mil
	# para ~3,7 mil triângulos (antes as 6 figueiras somavam 195 mil por quadro).
	_wood = _with_lods(_wood_tool.commit())
	_leaves = _with_lods(_leaf_tool.commit())
	_light = _with_lods(_light_tool.commit())
	# Flores e frutos de luz: malha leve sem LOD (quads pequenos somem com a distância).
	_blooms = _bloom_tool.commit()
	_heart = _heart_mesh()
	_wood_tool = null
	_leaf_tool = null
	_light_tool = null
	_bloom_tool = null
	_bloom_material = _material(BLOOM_SHADER)
	_heart_material = _material(HEART_SHADER)
	_bark_material = _material(BARK_SHADER)
	_char_material = _material(BARK_SHADER)
	_char_material.set_shader_parameter("charred",1.0)
	_leaf_material = _material(LEAF_SHADER)
	_light_material = _material(VEIN_SHADER)
	_burn_material = _material(VEIN_SHADER)
	_burn_material.set_shader_parameter("burning",1.0)

static func _with_lods(mesh: ArrayMesh) -> ArrayMesh:
	if mesh == null or mesh.get_surface_count() == 0: return mesh
	var importer := ImporterMesh.new()
	for surface in mesh.get_surface_count():
		importer.add_surface(mesh.surface_get_primitive_type(surface), mesh.surface_get_arrays(surface))
	importer.generate_lods(25.0, 60.0, [])
	# Sem simplificador disponível, manter a malha original (mesma aparência).
	if importer.get_surface_lod_count(0) == 0: return mesh
	var result := importer.get_mesh()
	return result if result != null and result.get_surface_count() == mesh.get_surface_count() else mesh


## Alcance de desenho por qualidade: no Mínimo a árvore distante some com fade suave.
static func apply_draw_range(root: Node3D, quality_level: int) -> void:
	var limit: float = [240.0, 420.0, 0.0, 0.0][clampi(quality_level, 0, 3)]
	for child in root.get_children():
		if child is GeometryInstance3D:
			var visual := child as GeometryInstance3D
			visual.visibility_range_end = limit
			visual.visibility_range_end_margin = 20.0 if limit > 0.0 else 0.0
			visual.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			if quality_level == 0 and child.name == "FigLeafCanopy":
				visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Aura021.apply_quality(root.get_node_or_null("HealingAura") as Node3D, quality_level)


static func lod_count(mesh: Mesh) -> int:
	if mesh == null or mesh.get_surface_count() == 0: return 0
	var surface: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
	return (surface.get("lods", []) as Array).size()


static func _catmull(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: float) -> Vector3:
	return (b*2.0+(c-a)*t+(a*2.0-b*5.0+c*4.0-d)*t*t+(-a+b*3.0-c*3.0+d)*t*t*t)*.5

static func _frame(path: Array, radii: Array, sample: int, subdivisions: int) -> Array:
	var segment := mini(sample/subdivisions,path.size()-2)
	var t := minf(float(sample)/float(subdivisions)-float(segment),1.0)
	var a: Vector3 = path[maxi(0,segment-1)]
	var b: Vector3 = path[segment]
	var c: Vector3 = path[segment+1]
	var d: Vector3 = path[mini(path.size()-1,segment+2)]
	var center := _catmull(a,b,c,d,t)
	var before := _catmull(a,b,c,d,maxf(0.0,t-.008))
	var after := _catmull(a,b,c,d,minf(1.0,t+.008))
	var tangent := (after-before).normalized()
	var right := tangent.cross(Vector3.FORWARD).normalized()
	if right.length_squared()<.2: right = tangent.cross(Vector3.RIGHT).normalized()
	var side := tangent.cross(right).normalized()
	return [center,right,side,lerpf(float(radii[segment]),float(radii[segment+1]),smoothstep(0.0,1.0,t))]

static func _sweep(path: Array, radii: Array, sides: int, subdivisions: int, seed: float, seams: int, join_axis := Vector3.ZERO) -> void:
	var steps := (path.size()-1)*subdivisions
	var rings: Array[PackedVector3Array] = []
	var normals: Array[PackedVector3Array] = []
	for row in steps+1:
		var frame := _frame(path,radii,row,subdivisions)
		var ring := PackedVector3Array()
		var ring_normals := PackedVector3Array()
		for sector in sides:
			var angle := float(sector)*TAU/float(sides)
			var wave := .045*sin(float(row)*.34+seed+angle*3.0)
			var radial: Vector3 = frame[1]*cos(angle+wave)+frame[2]*sin(angle+wave)
			var flute := 1.0+.09*sin(angle*5.0+seed)+.055*cos(angle*9.0+float(row)*.19+seed)
			var point: Vector3 = frame[0]+radial*float(frame[3])*flute
			ring.append(point)
			var smooth_normal := radial
			if not join_axis.is_zero_approx() and row<subdivisions*2:
				var offset: Vector3 = point-path[0]
				var parent_normal := (offset-join_axis*offset.dot(join_axis)).normalized()
				var merge := .90*(1.0-smoothstep(0.0,1.6,float(row)/float(subdivisions)))
				smooth_normal = radial.lerp(parent_normal,merge).normalized()
			ring_normals.append(smooth_normal)
		rings.append(ring)
		normals.append(ring_normals)
	for row in steps:
		for sector in sides:
			var next := (sector+1)%sides
			var tone := .96+.04*sin(float(sector)*2.41+seed)+.02*sin(float(row)*.63)
			var color := WOOD_COLOR*tone
			var uv_a := Vector2(float(sector)/float(sides),float(row)*.20)
			var uv_b := Vector2(float(sector+1)/float(sides),float(row+1)*.20)
			_smooth_quad(_wood_tool,rings[row][sector],rings[row][next],rings[row+1][next],rings[row+1][sector],normals[row][sector],normals[row][next],normals[row+1][next],normals[row+1][sector],color,uv_a,uv_b)
	# Bark crevices are inset ribbons following the actual swept wood profile.
	# They fork with the limb network, instead of orbiting the tree as rings.
	for seam in seams:
		var angle := float(seam)*TAU/float(seams)+seed*.34
		for row in range(1,steps-1):
			var f0 := _frame(path,radii,row,subdivisions)
			var f1 := _frame(path,radii,row+1,subdivisions)
			var a0 := angle+.045*sin(float(row)*.34+seed+angle*3.0)
			var a1 := angle+.045*sin(float(row+1)*.34+seed+angle*3.0)
			var radial0: Vector3 = f0[1]*cos(a0)+f0[2]*sin(a0)
			var radial1: Vector3 = f1[1]*cos(a1)+f1[2]*sin(a1)
			var flute0 := 1.0+.09*sin(angle*5.0+seed)+.055*cos(angle*9.0+float(row)*.19+seed)
			var flute1 := 1.0+.09*sin(angle*5.0+seed)+.055*cos(angle*9.0+float(row+1)*.19+seed)
			var a: Vector3 = f0[0]+radial0*(float(f0[3])*flute0+.009)
			var b: Vector3 = f1[0]+radial1*(float(f1[3])*flute1+.009)
			var width := (.016+.014*(.5+.5*sin(float(row)*.73+seed)))*minf(1.0,float(f0[3])*3.4)
			var across0: Vector3 = (-f0[1]*sin(a0)+f0[2]*cos(a0))*width
			var across1: Vector3 = (-f1[1]*sin(a1)+f1[2]*cos(a1))*width
			_smooth_quad(_light_tool,a-across0,a+across0,b+across1,b-across1,radial0,radial0,radial1,radial1,Color(1,1,1),Vector2(0,float(row)*.16+seed),Vector2(1,float(row+1)*.16+seed))

static func _vertex(tool: SurfaceTool, point: Vector3, normal: Vector3, color: Color, uv: Vector2) -> void:
	tool.set_normal(normal)
	tool.set_color(color)
	tool.set_uv(uv)
	tool.add_vertex(point)

static func _smooth_quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3, color: Color, uv_a: Vector2, uv_b: Vector2) -> void:
	var points := [a,b,c,d]
	var normal_list := [na,nb,nc,nd]
	var tex := [uv_a,Vector2(uv_b.x,uv_a.y),uv_b,Vector2(uv_a.x,uv_b.y)]
	var order := [0,1,2,0,2,3]
	if (c-a).cross(b-a).dot(na+nb+nc+nd)<0.0: order = [0,2,1,0,3,2]
	for index in order: _vertex(tool,points[index],normal_list[index],color,tex[index])

static func _canopy(center: Vector3, size: Vector3, seed: int) -> void:
	const SECTORS := 22
	const RINGS := 5
	var rings: Array[PackedVector3Array] = []
	# A scalloped umbrella surface with locally drooping serrated edges.
	for row in RINGS+1:
		var ring := PackedVector3Array()
		var radial := float(row)/float(RINGS)
		for sector in SECTORS:
			var angle := float(sector)*TAU/float(SECTORS)
			var lobes := 1.0+.145*sin(angle*5.0+float(seed)*1.67)+.072*cos(angle*9.0-float(seed)*.8)
			var edge := radial*lobes
			var height := pow(maxf(0.0,1.0-radial*radial),.67)
			var ripple := (.09*sin(angle*4.0+float(seed)+radial*5.0)+.072*cos(angle*9.0+radial*8.0))*radial
			ring.append(center+Vector3(cos(angle)*size.x*edge,size.y*(height+ripple-.13*radial),sin(angle)*size.z*edge))
		rings.append(ring)
	for row in RINGS:
		for sector in SECTORS:
			if row in [2,3] and (sector+seed*3)%11==0: continue
			var next := (sector+1)%SECTORS
			var shade := .80+.20*(.5+.5*sin(float(seed*17+sector*5+row*11)))
			var color := CANOPY_TOP*shade
			var na := (Vector3.UP+Vector3(cos(float(sector)*TAU/SECTORS),0,sin(float(sector)*TAU/SECTORS))*float(row)*.16).normalized()
			var nb := (Vector3.UP+Vector3(cos(float(next)*TAU/SECTORS),0,sin(float(next)*TAU/SECTORS))*float(row)*.16).normalized()
			_smooth_quad(_leaf_tool,rings[row][sector],rings[row][next],rings[row+1][next],rings[row+1][sector],na,nb,nb,na,color,Vector2(0,0),Vector2(1,1))
	# A second scalloped shell closes the shade side with real leaf masses.
	var underside: Array[PackedVector3Array] = []
	for row in 4:
		var radial := float(row)/3.0
		var ring := PackedVector3Array()
		for sector in SECTORS:
			var angle := float(sector)*TAU/float(SECTORS)
			var lobes := 1.0+.145*sin(angle*5.0+float(seed)*1.67)+.072*cos(angle*9.0-float(seed)*.8)
			var height := -.44+.31*radial+.06*sin(angle*5.0+radial*8.0+float(seed))*radial
			ring.append(center+Vector3(cos(angle)*size.x*radial*lobes,size.y*height,sin(angle)*size.z*radial*lobes))
		underside.append(ring)
	for row in 3:
		for sector in SECTORS:
			if row>0 and (sector+seed*3)%11==0: continue
			var next := (sector+1)%SECTORS
			_smooth_quad(_leaf_tool,underside[row][sector],underside[row][next],underside[row+1][next],underside[row+1][sector],Vector3.DOWN,Vector3.DOWN,Vector3.DOWN,Vector3.DOWN,CANOPY_UNDER,Vector2.ZERO,Vector2.ONE)
	for n in 58:
		var angle := float(n)*2.3999632+float(seed)*1.47
		var radial := sqrt((float(n)+.5)/58.0)
		var at := center+Vector3(cos(angle)*size.x*radial,size.y*(-.46+.27*radial),sin(angle)*size.z*radial)
		_fig_leaf(at,Vector3(cos(angle)*.35,-1.0,sin(angle)*.35).normalized(),.38+.12*sin(float(n)*5.8),float(n)*.63+float(seed),seed+n)
	# Actual broad five-lobed fig leaves articulate the silhouette and catch sun.
	for n in 95:
		var angle := float(n)*2.3999632+float(seed)*1.74
		var radial := sqrt((float(n)+.5)/95.0)
		var edge := radial*(1.0+.145*sin(angle*5.0+float(seed)*1.67))
		var at := center+Vector3(cos(angle)*size.x*edge,size.y*(pow(maxf(0.0,1.0-radial*radial),.67)+.05),sin(angle)*size.z*edge)
		var outward := Vector3(cos(angle)*radial,.82+(1.0-radial),sin(angle)*radial).normalized()
		var length := .32+.18*(.5+.5*sin(float(n)*7.21+float(seed)))
		_fig_leaf(at,outward,length,float(n)*.71+float(seed),seed+n)

static func _triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color, outward: Vector3) -> void:
	var normal := (c-a).cross(b-a).normalized()
	if normal.dot(outward)<0.0:
		var swap := b
		b = c
		c = swap
		normal = -normal
	_vertex(tool,a,normal,color,Vector2(.5,.5))
	_vertex(tool,b,normal,color,Vector2(0,0))
	_vertex(tool,c,normal,color,Vector2(1,1))

static func _fig_leaf(at: Vector3, direction: Vector3, length: float, turn: float, seed: int) -> void:
	var side := direction.cross(Vector3.UP).normalized()
	var forward := side.cross(direction).normalized()
	var normal := direction
	var right := side*cos(turn)+forward*sin(turn)
	var up := -side*sin(turn)+forward*cos(turn)
	# Seven tapering fingers form the recognizable palmate fig-leaf edge.
	var outline := [Vector2(0,-.55),Vector2(-.24,-.33),Vector2(-.69,-.13),Vector2(-.45,.10),Vector2(-.73,.40),Vector2(-.30,.35),Vector2(0,.98),Vector2(.28,.36),Vector2(.70,.45),Vector2(.45,.08),Vector2(.65,-.15),Vector2(.24,-.32)]
	var tone := .83+.24*(.5+.5*sin(float(seed)*4.37))
	var color := LEAF_COLOR*tone
	for n in outline.size():
		var next := (n+1)%outline.size()
		var a: Vector2 = outline[n]
		var b: Vector2 = outline[next]
		_triangle(_leaf_tool,at+normal*length*.10,at+(right*a.x+up*a.y)*length,at+(right*b.x+up*b.y)*length,color.lightened(.04 if n%3==0 else 0.0),normal)


## 0.2.1: cachos pendentes de flores de luz (como glicínias) sob a borda de cada copa,
## e frutos de luz. UV.y marca o quanto o ponto balança (0 no galho, 1 na ponta).
static func _wisteria(center: Vector3, size: Vector3, seed: int) -> void:
	for strand in 9:
		var angle := float(strand)*TAU/9.0+float(seed)*.83
		var radial := .55+.38*(.5+.5*sin(float(strand)*2.7+float(seed)))
		var attach := center+Vector3(cos(angle)*size.x*radial,size.y*(-.44+.31*radial),sin(angle)*size.z*radial)
		var length := 1.05+.85*(.5+.5*sin(float(strand)*4.1+float(seed)*1.9))
		var phase := fmod(float(strand)*.137+float(seed)*.291,1.0)
		var drift := Vector3(cos(angle),0,sin(angle))*.18
		for step in 8:
			var s := float(step)/7.0
			var at := attach+Vector3.DOWN*length*s+drift*s*s
			var radius := .17*(1.0-.55*s)
			var tone := Color(.80,.56,1.0).lerp(Color(1.0,.46,.90),s)
			_bloom_cross(at,radius,tone,phase,s)
	for fruit in 5:
		var angle := float(fruit)*2.3999+float(seed)*1.3
		var radial := .25+.5*float(fruit)/4.0
		var at := center+Vector3(cos(angle)*size.x*radial,size.y*(-.44+.31*radial)-.30,sin(angle)*size.z*radial)
		_bloom_orb(at,.14,Color(1.0,.80,.98),fmod(float(fruit)*.21+float(seed)*.17,1.0))

static func _bloom_cross(at: Vector3, radius: float, color: Color, phase: float, hang: float) -> void:
	for turn in 2:
		var side := Vector3(1,0,0) if turn == 0 else Vector3(0,0,1)
		var top := at+Vector3.UP*radius*1.2
		var bottom := at+Vector3.DOWN*radius*1.2
		var left := at-side*radius
		var right := at+side*radius
		var normal := side.cross(Vector3.UP)
		for tri in [[top,right,bottom],[top,bottom,left]]:
			for point in tri:
				_bloom_tool.set_normal(normal)
				_bloom_tool.set_color(color)
				_bloom_tool.set_uv(Vector2(phase,hang+(point.y-at.y)*.05))
				_bloom_tool.add_vertex(point)

static func _bloom_orb(at: Vector3, radius: float, color: Color, phase: float) -> void:
	var tips := [Vector3.UP,Vector3.DOWN]
	var ring := [Vector3.RIGHT,Vector3.BACK,Vector3.LEFT,Vector3.FORWARD]
	for tip in tips:
		for n in 4:
			var a: Vector3 = ring[n]
			var b: Vector3 = ring[(n+1)%4]
			var tri := [tip,a,b] if tip.y > 0.0 else [tip,b,a]
			var normal: Vector3 = (tip+a+b).normalized()
			for point in tri:
				_bloom_tool.set_normal(normal)
				_bloom_tool.set_color(color)
				_bloom_tool.set_uv(Vector2(phase,.25))
				_bloom_tool.add_vertex(at+(point as Vector3)*radius)

## Coração de cristal: bipirâmide hexagonal alongada (centrada na origem; o shader gira).
static func _heart_mesh() -> ArrayMesh:
	var tool := _tool()
	var top := Vector3(0,.78,0)
	var bottom := Vector3(0,-.62,0)
	for n in 6:
		var a := Vector3(cos(float(n)*TAU/6.0)*.36,.05,sin(float(n)*TAU/6.0)*.36)
		var b := Vector3(cos(float(n+1)*TAU/6.0)*.36,.05,sin(float(n+1)*TAU/6.0)*.36)
		for tri in [[top,b,a],[bottom,a,b]]:
			var normal: Vector3 = ((tri[1]-tri[0]) as Vector3).cross(tri[2]-tri[0]).normalized()
			if normal.dot((tri[0]+tri[1]+tri[2])/3.0) < 0.0:
				tri = [tri[0],tri[2],tri[1]]
				normal = -normal
			for point in tri:
				tool.set_normal(normal)
				tool.add_vertex(point)
	return tool.commit()
