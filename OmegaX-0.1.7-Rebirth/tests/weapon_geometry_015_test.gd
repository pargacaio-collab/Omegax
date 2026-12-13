extends SceneTree
## Validate welded solid edges, clockwise normals, playable sight axis and loot reuse.
const Gun = preload("res://scripts/simple_gun.gd")
const Loot = preload("res://scripts/weapon_models_015.gd")
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)
func point_key(point: Vector3) -> String:
	return "%d,%d,%d" % [roundi(point.x*100000), roundi(point.y*100000), roundi(point.z*100000)]
func solid(mesh: Mesh, label: String) -> void:
	var edges := {}
	var degenerate := 0
	var inward := 0
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if indices.is_empty():
			for index in points.size(): indices.append(index)
		for n in range(0, indices.size(), 3):
			var a := indices[n]
			var b := indices[n+1]
			var c := indices[n+2]
			var normal := (points[c]-points[a]).cross(points[b]-points[a])
			if normal.length_squared() < 1e-15: degenerate += 1
			if normal.normalized().dot((normals[a]+normals[b]+normals[c]).normalized()) < 0.1: inward += 1
			for pair in [[a,b],[b,c],[c,a]]:
				var ka := point_key(points[pair[0]])
				var kb := point_key(points[pair[1]])
				var key := ka+":"+kb if ka<kb else kb+":"+ka
				edges[key] = int(edges.get(key,0))+1
	var open := 0
	for count in edges.values():
		if int(count)%2 != 0: open += 1
	check(degenerate == 0, label+": no zero-area triangles (%d)" % degenerate)
	check(inward == 0, label+": normals agree with clockwise faces (%d)" % inward)
	check(open == 0, label+": every welded edge closed (%d)" % open)
func run() -> void:
	Gun._prepare_resources()
	for id in Gun.WEAPON_IDS:
		var triangles := 0
		for part in Gun._shared_meshes[id]:
			solid(part[1], id+"/"+str(part[0]))
			triangles += part[1].get_faces().size()/3
		check(triangles < 3000, id+": mobile triangle budget (%d)" % triangles)
		var a := Loot.create_weapon(id)
		var b := Loot.create_weapon(id)
		check(a.get_child_count() == 1 and a.get_child(0).mesh == b.get_child(0).mesh, id+": world loot is one shared mesh instance")
		a.free();b.free()
	for skin in ["circuit", "solstice"]:
		var expected := 0
		for part in Gun._shared_meshes.melee + Gun._melee_cosmetic_parts(skin):
			solid(part[1], "melee/"+skin+"/"+str(part[0]))
			expected += part[1].get_faces().size()
		var loot := Loot.create_weapon("melee", "classic", skin)
		check(loot.get_child(0).mesh.get_faces().size() == expected, skin+": loot keeps the complete equipped knife variant")
		loot.free()
	var wrapped := Loot.create_weapon("rifle", "nebula")
	var wrapped_again := Loot.create_weapon("rifle", "nebula")
	check(wrapped.get_child(0).material_override == wrapped_again.get_child(0).material_override, "Identical loot wraps reuse a cached immutable material")
	var uv2: PackedVector2Array = wrapped.get_child(0).mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	var wrap_mask := 0
	for point in uv2:
		if point.y > .5: wrap_mask += 1
	check(wrap_mask > 0 and wrap_mask < uv2.size(), "Baked wrap masks preserve receiver patterns without recoloring grips and hardware")
	wrapped.free();wrapped_again.free()
	var view := Gun.new()
	view.audio_enabled = false
	view.set_viewmodel(true)
	root.add_child(view)
	for id in ["rifle","smg","shotgun","sniper","heavy"]:
		view.set_weapon(id)
		view.set_aiming(true)
		for frame in 100: view._process(1.0/60.0)
		var clear := true
		for part in view._model.get_children():
			if not part is MeshInstance3D or part.name in ["FrontSight","MuzzleFlash"]: continue
			var faces: PackedVector3Array = part.mesh.get_faces()
			for n in range(0,faces.size(),3):
				if Geometry3D.ray_intersects_triangle(Vector3.ZERO,Vector3.FORWARD,part.to_global(faces[n]),part.to_global(faces[n+1]),part.to_global(faces[n+2])) != null:
					clear = false
		check(clear,id+": real ADS ray stays clear through sights/bore")
	view.free()
	print("Weapon geometry 0.1.5: ",checks-failures,"/",checks)
	quit(1 if failures else 0)
