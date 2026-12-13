extends SceneTree
## Real canonical mesh regression: same-facing coplanar triangles are depth ties,
## even when differently tessellated. Geometry checks complement native renders.
const Models = preload("res://scripts/item_models_011.gd")
const ITEMS := ["mini_shield", "big_shield", "medkit", "grenade", "ammo_light", "ammo_medium", "ammo_shells", "ammo_heavy", "ammo_belt"]
var checks := 0
var failures := 0
func _initialize(): call_deferred("run")
func check(value: bool, label: String):
 checks += 1
 if not value: failures += 1; push_error(label)
func collect(node: Node3D, frame: Transform3D, out: Array):
 if not node.visible: return
 if node is MeshInstance3D and node.mesh != null:
  for surface in node.mesh.get_surface_count():
   var arrays = node.mesh.surface_get_arrays(surface)
   var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
   var indices = arrays[Mesh.ARRAY_INDEX]
   var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
   var count: int = vertices.size() if indices == null or indices.is_empty() else indices.size()
   for start in range(0, count, 3):
    var triangle: Array[Vector3] = []
    for j in 3:
     var index: int = start+j if indices == null or indices.is_empty() else indices[start+j]
     triangle.append(frame * vertices[index])
    var normal: Vector3 = -(triangle[1]-triangle[0]).cross(triangle[2]-triangle[0]).normalized()
    var shading := Vector3.ZERO
    for j in 3:
     var index: int = start+j if indices == null or indices.is_empty() else indices[start+j]
     shading += (frame.basis.inverse().transposed()*normals[index]).normalized()
    check(normal.length_squared() > 0.99, node.name+": nondegenerate triangle")
    check(normal.dot(shading.normalized()) > 0.98, node.name+": clockwise exterior and shading normal agree")
    out.append({"points": triangle, "normal": normal, "plane": normal.dot(triangle[0])})
 for child in node.get_children():
  if child is Node3D: collect(child, frame * child.transform, out)
func project(point: Vector3, normal: Vector3) -> Vector2:
 var axis := normal.abs().max_axis_index()
 if axis == 0: return Vector2(point.y, point.z)
 if axis == 1: return Vector2(point.x, point.z)
 return Vector2(point.x, point.y)
func area(poly: PackedVector2Array) -> float:
 var value := 0.0
 for i in poly.size(): value += poly[i].cross(poly[(i+1)%poly.size()])
 return absf(value)*0.5
func depth_ties(triangles: Array) -> int:
 var count := 0
 for i in triangles.size():
  var a: Dictionary = triangles[i]
  for j in range(i+1, triangles.size()):
   var b: Dictionary = triangles[j]
   if a.normal.dot(b.normal) < 0.99999 or absf(a.plane-b.plane) > 0.0000001: continue
   var aa := PackedVector2Array(); var bb := PackedVector2Array()
   for point in a.points: aa.append(project(point,a.normal))
   for point in b.points: bb.append(project(point,a.normal))
   for overlap in Geometry2D.intersect_polygons(aa,bb):
    if area(overlap) > 0.00000001: count += 1; break
 return count
func bottom_depth_ties(triangles: Array, point: Vector3) -> int:
 var distances: Array[float] = []
 for tri in triangles:
  if tri.normal.dot(Vector3.UP) > -0.5: continue
  var hit = Geometry3D.ray_intersects_triangle(point, Vector3.UP, tri.points[0],tri.points[1],tri.points[2])
  if hit != null: distances.append(point.distance_to(hit))
 distances.sort()
 var count := 0
 for index in range(1,distances.size()):
  if absf(distances[index]-distances[index-1]) < 0.0000001: count += 1
 return count
func key(point: Vector3) -> String:
 return "%d,%d,%d" % [roundi(point.x*1000000),roundi(point.y*1000000),roundi(point.z*1000000)]
func closed_shell(triangles: Array, count: int, id: String):
 var edges := {}
 for index in count:
  var tri: Array = triangles[index].points
  for side in 3:
   var a := key(tri[side]); var b := key(tri[(side+1)%3])
   var edge := a+"|"+b if a < b else b+"|"+a
   edges[edge] = int(edges.get(edge,0))+1
 for edge in edges: check(edges[edge] == 2,id+": solid shell manifold edge "+edge)
func run():
 for id in ITEMS:
  var node := Models.create_item(id)
  var triangles: Array = []
  collect(node,Transform3D.IDENTITY,triangles)
  var measured := AABB(triangles[0].points[0],Vector3.ZERO)
  for tri in triangles:
   for point in tri.points: measured = measured.expand(point)
  var entry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/loot_ground_bounds_015.json")).items[id]
  var expected := AABB(Vector3(entry.min[0],entry.min[1],entry.min[2]),Vector3(entry.size[0],entry.size[1],entry.size[2]))
  check(measured.position.distance_to(expected.position) < 0.000001 and measured.size.distance_to(expected.size) < 0.000001,id+": exact existing authority footprint preserved")
  if id in ["mini_shield","big_shield","medkit"]: closed_shell(triangles,44 if id == "medkit" else 400,id)
  var ties := depth_ties(triangles)
  print("SURFACE_GEOMETRY ",id," triangles=",triangles.size()," coplanar_overlaps=",ties)
  check(ties == 0,id+": no overlapping, same-facing coplanar surfaces anywhere in closed prop")
  check(triangles.size() < 1100,id+": mobile triangle budget")
  if id in ["mini_shield","big_shield","medkit"]:
   var size := 0.72 if id == "mini_shield" else 1.0
   # Off-axis samples avoid tessellation edges; each bottom location must
   # have exactly one front-facing exterior owner, at every view distance.
   for x in 9:
    for z in 7:
     var point := Vector3((x-3.87)*0.014,-1.0,(z-2.83)*0.014)*size
     check(bottom_depth_ties(triangles,point)==0,id+": unique underside at "+str(point))
  node.free()
 print("ITEM_SURFACE_STABILITY ",checks-failures,"/",checks)
 quit(1 if failures else 0)
