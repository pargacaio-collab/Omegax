extends SceneTree
## 0.2.1: o baú novo (Cofre Omega) passa pelas mesmas verificações de geometria do baú 0.1.5.
## Reproduces the missing-interior defect against real triangles and front-face winding.
## Also checks thickness, open mouth, a closed lid lining and the shared mobile budget.
const Model=preload("res://scripts/chest_model_021.gd")
var checks:=0
var failures:=0
func _initialize():call_deferred("run")
func check(ok:bool,label:String):
 checks+=1
 if not ok:failures+=1;push_error(label)
func vertices(mesh:Mesh)->PackedVector3Array:
 var data=mesh.surface_get_arrays(0);var v:PackedVector3Array=data[Mesh.ARRAY_VERTEX];var idx=data[Mesh.ARRAY_INDEX]
 if idx==null or idx.size()==0:return v
 var result=PackedVector3Array()
 for i in idx:result.append(v[i])
 return result
func key(v:Vector3)->String:return "%d,%d,%d"%[roundi(v.x*1000000),roundi(v.y*1000000),roundi(v.z*1000000)]
func ray(v:PackedVector3Array,origin:Vector3,direction:Vector3)->Dictionary:
 var best={"distance":INF}
 for i in range(0,v.size(),3):
  var a=v[i];var b=v[i+1];var c=v[i+2]
  var normal=-(b-a).cross(c-a).normalized()
  # Godot front-face winding, independent of assigned lighting normals.
  if normal.dot(direction)>=-0.000001:continue
  var hit=Geometry3D.ray_intersects_triangle(origin,direction,a,b,c)
  if hit==null:continue
  var d=origin.distance_to(hit)
  if d<best.distance:best={"distance":d,"point":hit,"normal":normal}
 return best
func run():
 var base=Model.base_mesh();var lid=Model.lid_mesh();var v=vertices(base);var lv=vertices(lid)
 var count=int(base.get_meta("basin_triangle_count"))
 var edges={}
 for i in range(0,count*3,3):
  for j in 3:
   var a=key(v[i+j]);var b=key(v[i+(j+1)%3]);var edge=a+"|"+b if a<b else b+"|"+a
   edges[edge]=int(edges.get(edge,0))+1
 for edge in edges:check(edges[edge]==2,"Thick basin manifold edge appears exactly twice: "+edge)
 for mesh in [base,lid]:
  var data=mesh.surface_get_arrays(0);var vv=vertices(mesh);var nn:PackedVector3Array=data[Mesh.ARRAY_NORMAL]
  check(mesh.get_surface_count()==1,"One shared draw surface per moving part")
  check(vv.size()/3<1800,"Mobile triangle budget per part")
  for i in range(0,vv.size(),3):
   var geometric=-(vv[i+1]-vv[i]).cross(vv[i+2]-vv[i]).normalized()
   # With indexed meshes, ask the indexed normals separately.
   var indices=data[Mesh.ARRAY_INDEX];var index=i if indices==null or indices.size()==0 else indices[i]
   check(geometric.dot(nn[index])>.999,"Front winding and actual face normal agree")
 var inside=Vector3(0,.34,0)
 for direction in [Vector3.DOWN,Vector3.LEFT,Vector3.RIGHT,Vector3.FORWARD,Vector3.BACK]:
  var hit=ray(v,inside,direction)
  check(is_finite(hit.distance) and hit.distance<.5,"Real front-facing interior surface present: "+str(direction))
 check(not is_finite(ray(v,inside,Vector3.UP).distance),"Basin mouth is genuinely open")
 var floor_hit=ray(v,inside,Vector3.DOWN);var bottom_hit=ray(v,Vector3(0,-.5,0),Vector3.UP)
 check(floor_hit.point.y-bottom_hit.point.y>.08,"Bottom has actual thickness, no single plane")
 var right_inner=ray(v,inside,Vector3.RIGHT);var right_outer=ray(v,Vector3(1,.34,0),Vector3.LEFT)
 check(right_outer.point.x-right_inner.point.x>.06,"Side has actual material thickness")
 for angle in [0.0,.6,1.1,1.9]:
  var transform=Transform3D(Basis(Vector3.RIGHT,angle),Model.HINGE)
  var vv=PackedVector3Array()
  for point in lv:vv.append(transform*point)
  var target=transform*Vector3(0,-.013,-.31)
  var facing=transform.basis*Vector3.DOWN
  var hit=ray(vv,target+facing*.6,-facing)
  check(is_finite(hit.distance) and hit.distance<.65,"Front-facing real lid underside at angle "+str(angle))
 print("CHEST_MODEL_021 ",checks-failures,"/",checks," basin_core_triangles=",count," total_triangles=",(v.size()+lv.size())/3)
 quit(1 if failures else 0)
