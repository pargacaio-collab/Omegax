extends RefCounted
## Omega reliquary: two shared, solid meshes. The basin has a continuous inner
## skin and the vaulted lid has a closed underside; neither relies on backfaces.
const GRAPHITE := Color(0.075, 0.086, 0.115, 0.0)
const PANEL := Color(0.12, 0.139, 0.18, 0.0)
const BEVEL := Color(0.25, 0.28, 0.34, 0.0)
const DARK := Color(0.037, 0.044, 0.065, 0.0)
const LINER := Color(0.175, 0.19, 0.235, 0.35)
const BED := Color(0.095, 0.105, 0.145, 0.35)
const ENERGY := Color(0.51, 0.10, 0.95, 1.0)
const CORE := Color(0.76, 0.42, 1.0, 1.0)
const HINGE := Vector3(0, 0.58, 0.31)

static func base_mesh() -> ArrayMesh:
	var tool := _tool()
	# One closed thick-walled volume, including the base's underside. Every
	# ring join chooses an explicit normal: inner walls point INTO the cavity.
	var sole := _ring(0.455,0.295,0.035,0.07)
	var skid := _ring(0.525,0.37,0.105,0.09)
	var lower := _ring(0.505,0.35,0.17,0.085)
	var upper := _ring(0.485,0.335,0.49,0.065)
	var collar := _ring(0.52,0.365,0.565,0.085)
	var mouth := _ring(0.432,0.277,0.565,0.055)
	var well := _ring(0.402,0.247,0.155,0.055)
	_join(tool,sole,skid,BEVEL,false)
	_join(tool,skid,lower,DARK,false)
	_join(tool,lower,upper,GRAPHITE,false)
	_join(tool,upper,collar,PANEL,false)
	_join(tool,collar,mouth,BEVEL,false,Vector3.UP)
	_join(tool,mouth,well,LINER,true)
	_face(tool,well,Vector3.UP,BED)
	_face(tool,sole,Vector3.DOWN,DARK)
	var shell_count: int = (tool.commit_to_arrays()[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	# The lined bed has shallow closed ribs. No dark open void or loose loot
	# is faked inside; the real launched items remain entirely authoritative.
	for x in [-0.27,-0.135,0.135,0.27]:
		_beam(tool,Vector3(x,0.159,-0.17),Vector3(x,0.159,0.17),0.012,0.008,LINER)
	for z in [-0.18,0.18]:
		_beam(tool,Vector3(-0.31,0.16,z),Vector3(0.31,0.16,z),0.012,0.009,PANEL)
	# Forward armor has stepped shoulders and a recessed mechanical clasp.
	for side in [-1.0,1.0]:
		var front := PackedVector2Array([Vector2(side*0.13,0.205),Vector2(side*0.35,0.18),Vector2(side*0.425,0.245),Vector2(side*0.405,0.43),Vector2(side*0.33,0.485),Vector2(side*0.13,0.455)])
		_plate(tool,front,-0.348,0.023,GRAPHITE,BEVEL)
		_beam(tool,Vector3(side*0.155,0.427,-0.376),Vector3(side*0.32,0.451,-0.376),0.011,0.005,ENERGY)
		_beam(tool,Vector3(side*0.32,0.451,-0.376),Vector3(side*0.387,0.397,-0.376),0.011,0.005,ENERGY)
		# Corner buttresses connect the raised upper armor to the skids.
		var guard := PackedVector2Array([Vector2(side*0.375,0.095),Vector2(side*0.475,0.12),Vector2(side*0.455,0.255),Vector2(side*0.405,0.29),Vector2(side*0.38,0.23)])
		_plate(tool,guard,-0.343,0.026,PANEL,BEVEL)
		_side(tool,side)
	# Original X latch: metal octagon, inner socket and solid energy bars.
	var clasp := PackedVector2Array([Vector2(-0.105,0.265),Vector2(-0.065,0.225),Vector2(0.065,0.225),Vector2(0.105,0.265),Vector2(0.105,0.45),Vector2(0.065,0.49),Vector2(-0.065,0.49),Vector2(-0.105,0.45)])
	_plate(tool,clasp,-0.36,0.03,BEVEL,PANEL)
	var socket := PackedVector2Array([Vector2(-0.076,0.275),Vector2(-0.047,0.25),Vector2(0.047,0.25),Vector2(0.076,0.275),Vector2(0.076,0.435),Vector2(0.047,0.465),Vector2(-0.047,0.465),Vector2(-0.076,0.435)])
	_plate(tool,socket,-0.392,0.006,DARK,PANEL)
	_beam(tool,Vector3(-0.048,0.29,-0.404),Vector3(0.048,0.422,-0.404),0.018,0.006,ENERGY)
	_beam(tool,Vector3(0.048,0.29,-0.405),Vector3(-0.048,0.422,-0.405),0.018,0.006,ENERGY)
	for x in [-0.31,0.31]:
		_hinge(tool,Vector3(x,0.58,0.31))
	var mesh := tool.commit()
	mesh.set_meta("solid_basin",true)
	mesh.set_meta("basin_triangle_count",shell_count)
	return mesh

static func lid_mesh() -> ArrayMesh:
	var tool := _tool()
	# A vaulted cross-section with chamfered end-caps, rather than a stacked
	# rectangular lid. The last segment is the real closed lower surface.
	var section := PackedVector2Array([Vector2(-0.36,0.58),Vector2(-0.38,0.64),Vector2(-0.31,0.748),Vector2(-0.16,0.817),Vector2(0.025,0.832),Vector2(0.20,0.783),Vector2(0.34,0.68),Vector2(0.35,0.58)])
	var left := _section(section,-0.525,0.90)
	var left_shoulder := _section(section,-0.465,1.0)
	var right_shoulder := _section(section,0.465,1.0)
	var right := _section(section,0.525,0.90)
	_sweep(tool,left,left_shoulder,BEVEL)
	_sweep(tool,left_shoulder,right_shoulder,GRAPHITE)
	_sweep(tool,right_shoulder,right,BEVEL)
	_face(tool,left,Vector3.LEFT,PANEL)
	_face(tool,right,Vector3.RIGHT,PANEL)
	# A separate shallow metallic liner is a closed embossed panel below the
	# structural underside. It faces down, then toward the viewer when open.
	var surround := _ring(0.46,0.282,0.578,0.055)
	var inset := _ring(0.42,0.245,0.567,0.045)
	_join(tool,surround,inset,BEVEL,false)
	_face(tool,inset,Vector3.DOWN,LINER)
	_face(tool,surround,Vector3.UP,DARK)
	for x in [-0.31,0.31]:
		_beam(tool,Vector3(x,0.561,-0.18),Vector3(x,0.561,0.18),0.015,0.008,PANEL)
	_beam(tool,Vector3(-0.095,0.558,-0.065),Vector3(0.095,0.558,0.065),0.012,0.004,ENERGY)
	_beam(tool,Vector3(0.095,0.557,-0.065),Vector3(-0.095,0.557,0.065),0.012,0.004,ENERGY)
	# Segmented longitudinal rails follow the vaulted roof and join its shell.
	for x in [-0.335,0.335]:
		for i in range(1,6):
			var a := Vector3(x,section[i].y+0.008,section[i].x)
			var b := Vector3(x,section[i+1].y+0.008,section[i+1].x)
			_beam(tool,a,b,0.039,0.012,BEVEL)
			_beam(tool,a+Vector3.UP*0.008,b+Vector3.UP*0.008,0.009,0.005,ENERGY)
	# Raised top spine and original X crest use metal surfaces with thickness.
	_beam(tool,Vector3(0,0.842,-0.105),Vector3(0,0.841,0.075),0.255,0.015,PANEL)
	_beam(tool,Vector3(-0.073,0.854,-0.067),Vector3(0.073,0.854,0.035),0.016,0.006,ENERGY)
	_beam(tool,Vector3(0.073,0.855,-0.067),Vector3(-0.073,0.855,0.035),0.016,0.006,ENERGY)
	var tongue := PackedVector2Array([Vector2(-0.065,0.53),Vector2(0,0.505),Vector2(0.065,0.53),Vector2(0.065,0.63),Vector2(-0.065,0.63)])
	_plate(tool,tongue,-0.379,0.025,DARK,BEVEL)
	_beam(tool,Vector3(-0.035,0.60,-0.407),Vector3(0.035,0.60,-0.407),0.011,0.005,CORE)
	var source := tool.commit()
	var arrays := source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for index in vertices.size(): vertices[index]-=HINGE
	arrays[Mesh.ARRAY_VERTEX]=vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.set_meta("solid_lid",true)
	return mesh

static func _tool() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool

static func _ring(width: float, depth: float, height: float, cut: float) -> PackedVector3Array:
	return PackedVector3Array([Vector3(-width+cut,height,-depth),Vector3(width-cut,height,-depth),Vector3(width,height,-depth+cut),Vector3(width,height,depth-cut),Vector3(width-cut,height,depth),Vector3(-width+cut,height,depth),Vector3(-width,height,depth-cut),Vector3(-width,height,-depth+cut)])

static func _join(tool: SurfaceTool, first: PackedVector3Array, second: PackedVector3Array, color: Color, inward: bool, explicit_normal := Vector3.ZERO) -> void:
	for index in first.size():
		var next := (index+1)%first.size()
		var normal := explicit_normal
		if normal==Vector3.ZERO:
			normal=(first[next]-first[index]).cross(second[index]-first[index]).normalized()
			var radial := Vector3((first[index].x+first[next].x)*0.5,0,(first[index].z+first[next].z)*0.5)
			if normal.dot(radial)<0:normal=-normal
			if inward:normal=-normal
		_face(tool,PackedVector3Array([first[index],first[next],second[next],second[index]]),normal,color)

static func _face(tool: SurfaceTool, points: PackedVector3Array, normal: Vector3, color: Color) -> void:
	if points.size()<3:return
	# Godot front faces wind clockwise. Normals alone do not affect culling.
	var reverse := (points[1]-points[0]).cross(points[2]-points[0]).dot(normal)>0
	for index in range(1,points.size()-1):
		var triangle: Array = [0,index+1,index] if reverse else [0,index,index+1]
		var geometric := -(points[triangle[1]]-points[triangle[0]]).cross(points[triangle[2]]-points[triangle[0]])
		if geometric.length_squared()<0.00000000001:continue
		geometric=geometric.normalized()
		for vertex in triangle:
			tool.set_normal(geometric)
			tool.set_color(color)
			tool.add_vertex(points[vertex])

static func _section(points: PackedVector2Array, x: float, scale: float) -> PackedVector3Array:
	var result := PackedVector3Array()
	for point in points:result.append(Vector3(x,0.58+(point.y-0.58)*scale,point.x*scale))
	return result

static func _sweep(tool: SurfaceTool, a: PackedVector3Array, b: PackedVector3Array, color: Color) -> void:
	for index in a.size():
		var next := (index+1)%a.size()
		var center := (a[index]+a[next]+b[index]+b[next])*0.25
		var normal := (a[next]-a[index]).cross(b[index]-a[index]).normalized()
		var radial := Vector3(0,center.y-0.69,center.z)
		if normal.dot(radial)<0:normal=-normal
		_face(tool,PackedVector3Array([a[index],a[next],b[next],b[index]]),normal,color)

static func _plate(tool: SurfaceTool, outline: PackedVector2Array, z: float, depth: float, color: Color, edge: Color) -> void:
	var back := PackedVector3Array()
	var front := PackedVector3Array()
	var center := Vector2.ZERO
	for p in outline:center+=p
	center/=float(outline.size())
	for point in outline:
		back.append(Vector3(point.x,point.y,z))
		var inner := point.move_toward(center,0.009)
		front.append(Vector3(inner.x,inner.y,z-depth))
	_face(tool,back,Vector3.BACK,color)
	_face(tool,front,Vector3.FORWARD,color)
	for index in outline.size():
		var next := (index+1)%outline.size()
		var center3 := (back[index]+back[next]+front[index]+front[next])*0.25
		var normal := Vector3(center3.x-center.x,center3.y-center.y,-depth*0.5).normalized()
		_face(tool,PackedVector3Array([back[index],back[next],front[next],front[index]]),normal,edge)

static func _beam(tool: SurfaceTool, from: Vector3, to: Vector3, width: float, depth: float, color: Color) -> void:
	var axis := (to-from).normalized()
	var reference := Vector3.UP if absf(axis.dot(Vector3.UP))<0.96 else Vector3.FORWARD
	var right := axis.cross(reference).normalized()*width*0.5
	var up := axis.cross(right).normalized()*depth*0.5
	var a := PackedVector3Array([from-right-up,from+right-up,from+right+up,from-right+up])
	var b := PackedVector3Array([to-right-up,to+right-up,to+right+up,to-right+up])
	_face(tool,a,-axis,color);_face(tool,b,axis,color)
	for index in 4:
		var next := (index+1)%4
		var normal := ((a[index]+a[next])*0.5-from).normalized()
		_face(tool,PackedVector3Array([a[index],a[next],b[next],b[index]]),normal,color)

static func _side(tool: SurfaceTool, side: float) -> void:
	# Solid inset lifting rail and angular backing within the original footprint.
	var x := side*0.513
	var panel := PackedVector3Array([Vector3(x,0.22,-0.21),Vector3(x,0.43,-0.21),Vector3(x,0.48,-0.14),Vector3(x,0.48,0.15),Vector3(x,0.40,0.23),Vector3(x,0.22,0.23)])
	_face(tool,panel,Vector3(side,0,0),PANEL)
	var back := PackedVector3Array()
	for point in panel:back.append(point-Vector3(side*0.009,0,0))
	_face(tool,back,Vector3(-side,0,0),DARK)
	var center := Vector3(x,0.34,0.01)
	for index in panel.size():
		var next := (index+1)%panel.size()
		var normal := (panel[index]+panel[next])*0.5-center
		_face(tool,PackedVector3Array([back[index],back[next],panel[next],panel[index]]),normal.normalized(),BEVEL)
	for z in [-0.12,0.12]:
		_beam(tool,Vector3(side*0.485,0.355,z),Vector3(side*0.525,0.355,z),0.03,0.025,BEVEL)
	_beam(tool,Vector3(side*0.525,0.355,-0.12),Vector3(side*0.525,0.355,0.12),0.028,0.025,BEVEL)
	_beam(tool,Vector3(side*0.516,0.255,-0.14),Vector3(side*0.516,0.285,-0.08),0.008,0.004,ENERGY)
	_beam(tool,Vector3(side*0.516,0.285,-0.08),Vector3(side*0.516,0.285,0.15),0.008,0.004,ENERGY)

static func _hinge(tool: SurfaceTool, at: Vector3) -> void:
	# Eight-sided pin with closed end caps, entirely shared with the basin.
	var a := PackedVector3Array();var b := PackedVector3Array()
	for index in 8:
		var angle := float(index)*TAU/8.0
		var radial := Vector3(0,cos(angle)*0.038,sin(angle)*0.038)
		a.append(at+Vector3.LEFT*0.055+radial);b.append(at+Vector3.RIGHT*0.055+radial)
	_face(tool,a,Vector3.LEFT,DARK);_face(tool,b,Vector3.RIGHT,DARK)
	for index in 8:
		var next := (index+1)%8
		_face(tool,PackedVector3Array([a[index],a[next],b[next],b[index]]),((a[index]+a[next])*0.5-at).normalized(),BEVEL)
