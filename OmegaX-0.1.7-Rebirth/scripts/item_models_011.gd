class_name ItemModels011
extends RefCounted
## Malhas originais de loot. Cada modelo combina as peças em uma superfície
## colorida por vértice e reaproveita a mesma malha/material entre instâncias.

const Catalog = preload("res://scripts/item_catalog_011.gd")
static var _meshes: Dictionary = {}
static var _material: StandardMaterial3D


static func material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.roughness = 0.76
		_material.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
		_material.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	return _material


static func create_item(id: String) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	model.name = "Item_" + id
	model.mesh = mesh_for(id)
	model.material_override = material()
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.visibility_range_end = 85.0
	if id in ["mini_shield", "big_shield"]:
		var size := 0.72 if id == "mini_shield" else 1.0
		var cap := MeshInstance3D.new()
		cap.name = "ShieldCap"
		var key := "cap_" + id
		if not _meshes.has(key):
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			_lathe_profile(tool, [Vector2(0.056, -0.02)*size, Vector2(0.056, 0.02)*size,
				Vector2(0.044, 0.02)*size, Vector2(0.044, 0.027)*size],
				[Color("171B26"), Color("171B26"), Color("B95EFF")])
			_meshes[key] = tool.commit()
		cap.mesh = _meshes[key]
		cap.position.y = 0.43*size
		cap.material_override = material()
		cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model.add_child(cap)
	elif id == "medkit":
		var lid := Node3D.new()
		lid.name = "MedkitLid"
		lid.position = Vector3(0, 0.20, 0.11)
		model.add_child(lid)
		var lid_mesh := MeshInstance3D.new()
		lid_mesh.name = "LidAndHandle"
		lid_mesh.mesh = _medkit_piece("lid")
		lid_mesh.material_override = material()
		lid.add_child(lid_mesh)
		for label in ["StoredDressing", "TreatmentDressing"]:
			var dressing := MeshInstance3D.new()
			dressing.name = label
			dressing.mesh = _medkit_piece("dressing")
			dressing.material_override = material()
			dressing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			model.add_child(dressing)
		model.get_node("StoredDressing").position = Vector3(-0.055, 0.163, 0)
		model.get_node("TreatmentDressing").visible = false
	return model


static func set_consumption_progress(model: Node3D, id: String, progress: float, resolved: Dictionary = {}) -> void:
	if not is_instance_valid(model): return
	if bool(resolved.get("closed_prop", false)):
		set_held_item_closed(model, id)
		return
	if id == "medkit":
		var choreography := medkit_choreography(progress) if resolved.is_empty() else resolved
		var lid := model.get_node_or_null("MedkitLid") as Node3D
		if lid != null: lid.rotation.x = choreography.lid
		var dressing := model.get_node_or_null("TreatmentDressing") as Node3D
		var stored := model.get_node_or_null("StoredDressing") as Node3D
		if dressing != null:
			dressing.visible = not bool(choreography.get("fp_prop_only", false)) and progress >= 0.365 and progress < 0.82
			dressing.transform = choreography.dressing
		if stored != null: stored.visible = bool(choreography.get("fp_prop_only", false)) or not (progress >= 0.365 and progress < 0.82)
		return
	if id not in ["mini_shield", "big_shield"]: return
	var cap := model.get_node_or_null("ShieldCap") as Node3D
	if cap == null: return
	var phase := clampf(progress, 0.0, 1.0)
	var size := 0.72 if id == "mini_shield" else 1.0
	var opening := smoothstep(0.08, 0.19, phase)
	cap.visible = phase < 0.22
	cap.position = Vector3(0, (0.43 + opening*0.025)*size, 0)
	cap.rotation.y = opening*1.7


static func set_held_item_closed(model: Node3D, id: String) -> void:
	if not is_instance_valid(model): return
	if id == "medkit":
		var lid := model.get_node_or_null("MedkitLid") as Node3D
		if lid != null: lid.rotation = Vector3.ZERO
		var dressing := model.get_node_or_null("TreatmentDressing") as Node3D
		if dressing != null: dressing.hide()
		var stored := model.get_node_or_null("StoredDressing") as Node3D
		if stored != null: stored.show()
	elif id in ["mini_shield", "big_shield"]:
		var cap := model.get_node_or_null("ShieldCap") as Node3D
		if cap == null: return
		cap.show()
		cap.position = Vector3(0, 0.43 * (0.72 if id == "mini_shield" else 1.0), 0)
		cap.rotation = Vector3.ZERO


static func _hand_frame(fingers: Vector3, outward: Vector3) -> Basis:
	return Basis(fingers.cross(outward).normalized(), fingers.normalized(), outward.normalized())


static func _rear_grip_frame(frame: Transform3D, mirrored: bool) -> Transform3D:
	if not mirrored: return frame
	var mirror := Basis.from_scale(Vector3(-1, 1, 1))
	return Transform3D(_hand_frame(mirror * frame.basis.y, mirror * frame.basis.z), mirror * frame.origin)


static func shield_choreography(item: String, progress: float, mirrored: bool = false) -> Dictionary:
	# -Z is the presented X panel. Both palms stay on the opposite +Z
	# hemisphere, so the front of the canister remains completely clear.
	var phase := clampf(progress, 0.0, 1.0)
	var size := 0.72 if item == "mini_shield" else 1.0
	var radius := 0.105 * size
	var opening := smoothstep(0.055, 0.12, phase) * (1.0 - smoothstep(0.19, 0.27, phase))
	var right_out := Vector3(-sin(0.55), 0, cos(0.55))
	var left_out := Vector3(sin(0.55), 0, cos(0.55))
	var right := Transform3D(_hand_frame(Vector3.UP.cross(right_out), right_out), right_out * (radius + 0.036) + Vector3.UP * 0.205 * size)
	var left := Transform3D(_hand_frame(-Vector3.UP.cross(left_out), left_out), left_out * (radius + 0.036) + Vector3.UP * 0.115 * size)
	var neck_radius := 0.056 * size
	# Lift outside the wide body before moving inward toward the neck.
	# A direct diagonal interpolation cut through the canister at .08/.24.
	var cap_height := smoothstep(0.0, 0.70, opening)
	var cap_inset := smoothstep(0.65, 1.0, opening)
	left.origin = left_out * lerpf(radius + 0.036, neck_radius + 0.036, cap_inset) + Vector3.UP * lerpf(0.115, 0.455, cap_height) * size
	right = _rear_grip_frame(right, mirrored)
	left = _rear_grip_frame(left, mirrored)
	return {"right": right, "left": left, "right_radius": radius,
		"left_radius": lerpf(radius, neck_radius, cap_inset),
		"drinking": smoothstep(0.25, 0.37, phase) * (1.0 - smoothstep(0.76, 0.90, phase))}


static func medkit_choreography(progress: float, treatment_frame: Transform3D = Transform3D.IDENTITY, mirrored: bool = false) -> Dictionary:
	# The tray is supported UNDER its rear rim. The working hand grips the
	# rear corner and never enters the case, crosses a wall, or follows the lid.
	var phase := clampf(progress, 0.0, 1.0)
	var opening := smoothstep(0.13, 0.285, phase) * (1.0 - smoothstep(0.86, 0.965, phase))
	var support := Transform3D(_hand_frame(Vector3.UP, Vector3.BACK), Vector3(0.112, 0.075, 0.175))
	var rear := Transform3D(_hand_frame(Vector3.UP, Vector3.BACK), Vector3(-0.218, 0.145, 0.165))
	var pickup := Transform3D(rear.basis, rear.origin + Vector3(0, 0.018, 0))
	# A generous exterior route goes around the right rear corner, below
	# the solid floor, staying behind the rear wall before treating the arm.
	var below_rear := Transform3D(rear.basis, Vector3(-0.235, -0.14, 0.18))
	var below_front := Transform3D(rear.basis, Vector3(0, -0.10, 0.30))
	support = _rear_grip_frame(support, mirrored)
	rear = _rear_grip_frame(rear, mirrored)
	pickup = _rear_grip_frame(pickup, mirrored)
	below_rear = _rear_grip_frame(below_rear, mirrored)
	below_front = _rear_grip_frame(below_front, mirrored)
	var fallback := _rear_grip_frame(Transform3D(_hand_frame(Vector3.FORWARD, Vector3.UP), Vector3(0.27, -0.09, -0.30)), mirrored)
	var treatment := treatment_frame if treatment_frame != Transform3D.IDENTITY else fallback
	var press := sin((phase - 0.55) * TAU * 4.0) * 0.003 * smoothstep(0.54, 0.59, phase) * (1.0 - smoothstep(0.69, 0.73, phase))
	treatment.origin += treatment.basis.z * press
	var work := rear
	if phase < 0.365: work = rear.interpolate_with(pickup, smoothstep(0.20, 0.365, phase))
	elif phase < 0.425: work = pickup.interpolate_with(below_rear, smoothstep(0.365, 0.425, phase))
	elif phase < 0.48: work = below_rear.interpolate_with(below_front, smoothstep(0.425, 0.48, phase))
	elif phase < 0.55: work = below_front.interpolate_with(treatment, smoothstep(0.48, 0.55, phase))
	elif phase < 0.73: work = treatment
	elif phase < 0.78: work = treatment.interpolate_with(below_front, smoothstep(0.73, 0.78, phase))
	elif phase < 0.82: work = below_front.interpolate_with(below_rear, smoothstep(0.78, 0.82, phase))
	elif phase < 0.86: work = below_rear.interpolate_with(pickup, smoothstep(0.82, 0.86, phase))
	else: work = pickup.interpolate_with(rear, smoothstep(0.86, 0.965, phase))
	var gauze_frame := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0.05, -0.034))
	return {"left": support, "right": work, "lid": opening * 1.78,
		"dressing": work * gauze_frame, "left_curl": 0.64, "right_curl": 0.64}


static func _medkit_piece(piece: String) -> ArrayMesh:
	var key := "medkit_" + piece
	if _meshes.has(key): return _meshes[key]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	if piece == "lid":
		_box(tool, Vector3(0, 0.009, -0.11), Vector3(0.37, 0.03, 0.23), Color("E6EDF1"))
		_box(tool, Vector3(0, -0.009, -0.11), Vector3(0.332, 0.009, 0.192), Color("A4ADB6"))
		# An actual open handle, gripped while lifting the hinged cover.
		for side in [-1.0, 1.0]:
			_box(tool, Vector3(side*0.063, 0.039, -0.11), Vector3(0.018, 0.058, 0.026), Color("788591"))
		_box(tool, Vector3(0, 0.065, -0.11), Vector3(0.14, 0.017, 0.028), Color("788591"))
	else:
		_box(tool, Vector3.ZERO, Vector3(0.059, 0.014, 0.049), Color("EAE5DA"))
		for line in 4:
			_box(tool, Vector3(0, 0.0075, (line-1.5)*0.011), Vector3(0.052, 0.001, 0.002), Color("C5C3B7"))
	_meshes[key] = tool.commit()
	return _meshes[key]


static func mesh_for(id: String) -> ArrayMesh:
	if _meshes.has(id): return _meshes[id]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark := Color("171B26")
	var steel := Color("A4ADB6")
	var violet := Color("8B27D7")
	if id in ["mini_shield", "big_shield"]:
		var size := 1.0 if id == "big_shield" else 0.72
		# Original Omega ion canister: no beverage logo, grapes or brand texture.
		# One closed exterior replaces nested, capped cylinders. The previous
		# bottle/base both emitted a bottom disc at exactly .05 * size, so the
		# depth buffer alternated between steel and black when seen from below.
		var profile := [Vector2(0.102, 0.05), Vector2(0.102, 0.08),
			Vector2(0.10, 0.08), Vector2(0.10, 0.095),
			Vector2(0.105, 0.095), Vector2(0.105, 0.265),
			Vector2(0.10, 0.265), Vector2(0.10, 0.2925),
			Vector2(0.102, 0.2925), Vector2(0.102, 0.3275),
			Vector2(0.10, 0.3275), Vector2(0.10, 0.33),
			Vector2(0.045, 0.33), Vector2(0.045, 0.391),
			Vector2(0.048, 0.391), Vector2(0.048, 0.403),
			Vector2(0.045, 0.403), Vector2(0.045, 0.4225),
			Vector2(0.034, 0.4225), Vector2(0.034, 0.4205)]
		for index in profile.size(): profile[index] *= size
		var bottle_steel := Color("697391")
		var neck_steel := Color("CAD1EC")
		_lathe_profile(tool, profile, [dark, dark, bottle_steel, Color("6F21B5"),
			Color("6F21B5"), Color("6F21B5"), bottle_steel, dark, dark, dark,
			bottle_steel, bottle_steel, neck_steel, violet, violet, violet,
			neck_steel, neck_steel, Color("1D1030")])
		_box(tool, Vector3(0, 0.21*size, -0.106*size), Vector3(0.13, 0.10, 0.009)*size, Color("242034"))
		# A single extruded X has no duplicate, coplanar face at its crossing.
		_cross(tool, Transform3D(Basis(Vector3.BACK, PI*0.25), Vector3(0, 0.21, -0.113)*size),
			Vector2(0.072, 0.072)*size, Vector2(0.014, 0.014)*size, 0.010*size, Color("E7C7FF"))
		for side in [-1.0, 1.0]:
			_box(tool, Vector3(side*0.082, 0.19, -0.063)*size, Vector3(0.012, 0.17, 0.018)*size, Color("A247E9"))
	elif id == "medkit":
		# A real shallow tray and hinged lid; the use animation can expose its
		# contents instead of waving a closed solid case between both palms.
		# The floor and base used to share their entire downward-facing plane
		# at y=.020. A watertight tray now owns each exterior surface once.
		_medkit_basin(tool, Color("D8E4E9"), dark)
		for side in [-1.0, 1.0]:
			_cross(tool, Transform3D(Basis.IDENTITY, Vector3(0, 0.14, side*0.114)),
				Vector2(0.125, 0.12), Vector2(0.04, 0.037), 0.010, violet)
		_box(tool, Vector3(0, 0.061, 0), Vector3(0.318, 0.012, 0.178), Color("788591"))
		_box(tool, Vector3(0, 0.125, 0.015), Vector3(0.009, 0.13, 0.17), Color("A4ADB6"))
		_box(tool, Vector3(0.07, 0.11, 0.015), Vector3(0.065, 0.075, 0.11), Color("B7A8DA"))
		_box(tool, Vector3(0, 0.193, -0.119), Vector3(0.055, 0.043, 0.015), steel)
	elif id == "grenade":
		_sphere(tool, Vector3(0,0.12,0),Vector3(0.095,0.125,0.095),dark)
		_cylinder(tool,Vector3(0,0.15,0),0.098,0.04,Color("64825D"))
		_cylinder(tool,Vector3(0,0.26,0),0.04,0.06,steel)
		_box(tool,Vector3(0.04,0.29,0),Vector3(0.14,0.018,0.03),steel)
	elif id == "impulse_grenade":
		_sphere(tool, Vector3(0,0.12,0),Vector3(0.10,0.10,0.10),Color("1F6FB8"))
		_cylinder(tool,Vector3(0,0.12,0),0.104,0.035,Color("9ADBFF"))
		_cylinder(tool,Vector3(0,0.225,0),0.035,0.05,steel)
		_box(tool,Vector3(0,0.255,0),Vector3(0.08,0.016,0.03),steel)
	elif id.begins_with("ammo_"):
		_box(tool,Vector3(0,0.045,0),Vector3(0.25,0.09,0.16),dark)
		for index in 3:
			var x := float(index-1)*0.07
			_cylinder(tool,Vector3(x,0.12,0),0.026,0.17,Color("AE793E"))
			_cylinder(tool,Vector3(x,0.22,0),0.025,0.05,steel,0.0)
	elif Catalog.is_weapon(id):
		# Silhuetas dos seis IDs reais, sem criar um tipo de arma adicional.
		if id == "melee":
			_box(tool,Vector3(-0.16,0,0),Vector3(0.22,0.06,0.07),Color("67442D"))
			_box(tool,Vector3(0.12,0,0),Vector3(0.36,0.025,0.085),steel)
			_box(tool,Vector3(-0.045,0,0),Vector3(0.035,0.1,0.14),dark)
		else:
			var length: float = {"rifle":0.86,"smg":0.58,"shotgun":0.96,"sniper":1.12,"heavy":0.94,"dmr":1.0,"tactical_shotgun":0.92,"compact_smg":0.48}.get(id,0.8)
			var body_color: Color = {"rifle":Color("484F5B"),"smg":Color("307375"),"shotgun":Color("744A32"),"sniper":Color("655477"),"heavy":Color("667044"),"dmr":Color("216B85"),"tactical_shotgun":Color("33363D"),"compact_smg":Color("6B8C2E")}.get(id,dark)
			_box(tool,Vector3(-0.04,0.02,0),Vector3(length*0.43,0.105,0.095),body_color)
			_box(tool,Vector3(-length*0.33,-0.005,0),Vector3(length*0.25,0.09,0.075),Color("735138"))
			_box(tool,Vector3(length*0.31,0.035,0),Vector3(length*0.43,0.032,0.04),steel)
			_box(tool,Vector3(-0.05,-0.10,0),Vector3(0.065,0.15,0.055),dark)
			if id != "shotgun": _box(tool,Vector3(0.075,-0.10,0),Vector3(0.065,0.15,0.07),dark)
			if id in ["sniper", "dmr"]: _box(tool,Vector3(0,0.13,0),Vector3(0.20 if id == "sniper" else 0.16,0.06,0.065),dark)
			if id == "heavy": _box(tool,Vector3(0.04,-0.115,0),Vector3(0.2,0.16,0.14),Color("927A38"))
	var mesh := tool.commit()
	_meshes[id] = mesh
	return mesh


static func _box(tool: SurfaceTool, at: Vector3, size: Vector3, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	_append(tool, box, Transform3D(Basis.IDENTITY,at), color)


static func _cylinder(tool: SurfaceTool, at: Vector3, radius: float, height: float, color: Color, top := -1.0) -> void:
	var cylinder := CylinderMesh.new()
	cylinder.bottom_radius = radius
	cylinder.top_radius = radius if top < 0 else top
	cylinder.height = height
	cylinder.radial_segments = 10
	cylinder.rings = 1
	_append(tool,cylinder,Transform3D(Basis.IDENTITY,at),color)


static func _sphere(tool: SurfaceTool, at: Vector3, size: Vector3, color: Color) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1
	sphere.height = 2
	sphere.radial_segments = 10
	sphere.rings = 4
	_append(tool,sphere,Transform3D(Basis.IDENTITY.scaled(size),at),color)


static func _append(tool: SurfaceTool, mesh: Mesh, transform: Transform3D, color: Color) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for triangle in range(0, indices.size(), 3):
		var a := transform*vertices[indices[triangle]]
		var b := transform*vertices[indices[triangle+1]]
		var c := transform*vertices[indices[triangle+2]]
		# Cylinder cones and sphere poles contain collapsed primitive faces;
		# drop them before combining the shared mesh, never duplicate them.
		if (b-a).cross(c-a).length_squared() < 1.0e-18: continue
		for index in [indices[triangle], indices[triangle+1], indices[triangle+2]]:
			tool.set_color(color)
			tool.set_normal((transform.basis.inverse().transposed()*normals[index]).normalized())
			tool.add_vertex(transform*vertices[index])


# Clockwise front faces, matching Godot primitive meshes; normals describe
# the real exterior. These helpers generate shared meshes only on first use.
static func _face(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color, normal := Vector3.ZERO) -> void:
	var facing := (b-a).cross(c-a).normalized() if normal == Vector3.ZERO else normal
	for point in [a, c, b]:
		tool.set_color(color)
		tool.set_normal(facing)
		tool.add_vertex(point)


static func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_face(tool, a, b, c, color)
	_face(tool, a, c, d, color)


static func _lathe_profile(tool: SurfaceTool, profile: Array, colors: Array) -> void:
	const SEGMENTS := 10
	for ring in range(profile.size()-1):
		var lower: Vector2 = profile[ring]
		var upper: Vector2 = profile[ring+1]
		var delta := upper-lower
		for segment in SEGMENTS:
			var angles := [TAU*segment/SEGMENTS+PI*0.5, TAU*(segment+1)/SEGMENTS+PI*0.5]
			var points: Array[Vector3] = []
			var normals: Array[Vector3] = []
			for point in [lower, upper]:
				for angle in angles:
					points.append(Vector3(cos(angle)*point.x, point.y, sin(angle)*point.x))
					normals.append(Vector3(delta.y*cos(angle), -delta.x, delta.y*sin(angle)).normalized())
			for index in [0, 3, 2, 0, 1, 3]:
				tool.set_color(colors[ring])
				tool.set_normal(normals[index])
				tool.add_vertex(points[index])
	for end in [0, profile.size()-1]:
		var point: Vector2 = profile[end]
		var center := Vector3(0, point.y, 0)
		for segment in SEGMENTS:
			var a := Vector3(cos(TAU*segment/SEGMENTS+PI*0.5)*point.x, point.y, sin(TAU*segment/SEGMENTS+PI*0.5)*point.x)
			var b := Vector3(cos(TAU*(segment+1)/SEGMENTS+PI*0.5)*point.x, point.y, sin(TAU*(segment+1)/SEGMENTS+PI*0.5)*point.x)
			if end == 0: _face(tool, center, a, b, colors[0])
			else: _face(tool, center, b, a, colors[-1])


static func _medkit_basin(tool: SurfaceTool, body: Color, base: Color) -> void:
	var profile := [Vector3(0.185, 0.020, 0.115), Vector3(0.185, 0.044, 0.115),
		Vector3(0.18, 0.044, 0.11), Vector3(0.18, 0.208, 0.11),
		Vector3(0.162, 0.208, 0.092), Vector3(0.162, 0.056, 0.092)]
	var rings: Array = []
	for point in profile:
		rings.append([Vector3(point.x, point.y, point.z), Vector3(-point.x, point.y, point.z),
			Vector3(-point.x, point.y, -point.z), Vector3(point.x, point.y, -point.z)])
	for ring in range(rings.size()-1):
		for corner in 4:
			var next := (corner+1)%4
			_quad(tool, rings[ring][corner], rings[ring+1][corner], rings[ring+1][next], rings[ring][next], base if ring < 2 else body)
	_quad(tool, rings[0][0], rings[0][1], rings[0][2], rings[0][3], base)
	_quad(tool, rings[-1][3], rings[-1][2], rings[-1][1], rings[-1][0], body)


static func _cross(tool: SurfaceTool, pose: Transform3D, size: Vector2, stroke: Vector2, depth: float, color: Color) -> void:
	var half := size*0.5
	var width := stroke*0.5
	var outline := PackedVector2Array([Vector2(-half.x, -width.y), Vector2(-width.x, -width.y),
		Vector2(-width.x, -half.y), Vector2(width.x, -half.y), Vector2(width.x, -width.y),
		Vector2(half.x, -width.y), Vector2(half.x, width.y), Vector2(width.x, width.y),
		Vector2(width.x, half.y), Vector2(-width.x, half.y), Vector2(-width.x, width.y), Vector2(-half.x, width.y)])
	var triangles := Geometry2D.triangulate_polygon(outline)
	for index in range(0, triangles.size(), 3):
		var a := outline[triangles[index]]
		var b := outline[triangles[index+1]]
		var c := outline[triangles[index+2]]
		_face(tool, pose*Vector3(a.x, a.y, depth*0.5), pose*Vector3(b.x, b.y, depth*0.5), pose*Vector3(c.x, c.y, depth*0.5), color)
		_face(tool, pose*Vector3(c.x, c.y, -depth*0.5), pose*Vector3(b.x, b.y, -depth*0.5), pose*Vector3(a.x, a.y, -depth*0.5), color)
	for index in outline.size():
		var a := outline[index]
		var b := outline[(index+1)%outline.size()]
		_quad(tool, pose*Vector3(a.x, a.y, -depth*0.5), pose*Vector3(b.x, b.y, -depth*0.5),
			pose*Vector3(b.x, b.y, depth*0.5), pose*Vector3(a.x, a.y, depth*0.5), color)
