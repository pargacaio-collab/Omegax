extends RefCounted
## Graph baked against registered island colliders, never rebuilt on a death frame.
## 0.2.1: refeito com os locais novos (o de 0.1.5 tinha trechos atravessando paredes).
const PATH := "res://art/navigation_021.json"
const MAP_ID := "omega_island_021"
static var _data: Dictionary = {}
static func install(graph: AStar3D, points: Array[Vector3]) -> bool:
 if _data.is_empty() and FileAccess.file_exists(PATH):
  var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
  if parsed is Dictionary: _data = parsed
 if str(_data.get("map_id","")) != MAP_ID: return false
 var saved: Array = _data.get("points",[])
 if saved.size() != points.size(): return false
 for i in points.size():
  var raw: Array = saved[i]
  if raw.size()!=3 or points[i].distance_squared_to(Vector3(float(raw[0]),float(raw[1]),float(raw[2]))) > 0.0004: return false
 var edges: Array = _data.get("edges",[])
 for edge in edges:
  if not edge is Array or edge.size()!=2 or int(edge[0])<0 or int(edge[1])<0 or int(edge[0])>=points.size() or int(edge[1])>=points.size(): return false
 for edge in edges: graph.connect_points(int(edge[0]),int(edge[1]))
 return true
