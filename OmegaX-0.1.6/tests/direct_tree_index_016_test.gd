extends SceneTree
const Direct=preload("res://network/direct_peer.gd")
const Rules=preload("res://network/room_registry.gd")
var failures:=0
func _initialize()->void:call_deferred("run")
func run()->void:
 var direct:Node=Direct.new()
 var world:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://server_backend/world.json"))
 for tree in world.trees:
  direct._tree_positions.append(Vector3(tree[0],tree[1],tree[2]));direct._tree_scales.append(float(tree[3]))
 direct._index_tree_colliders()
 var rng:=RandomNumberGenerator.new();rng.seed=160016
 var rays:Array=[]
 for i in 800:
  var origin:=Vector3(rng.randf_range(-270,270),rng.randf_range(0,25),rng.randf_range(-270,270))
  var endpoint:=origin+Vector3(rng.randf_range(-100,100),rng.randf_range(-10,10),rng.randf_range(-100,100))
  rays.append([origin,endpoint])
 # Include vertical/boundary/tangent rays through every original trunk.
 for tree in world.trees:
  var p:=Vector3(tree[0],tree[1]+1,tree[2]);rays.append([p-Vector3.RIGHT*3,p+Vector3.RIGHT*3])
 var before:Array=[];var start:=Time.get_ticks_usec()
 for ray in rays:
  var distance:float=ray[0].distance_to(ray[1]);var direction:Vector3=(ray[1]-ray[0]).normalized()
  for index in direct._tree_positions.size():
   var size:float=direct._tree_scales[index]
   var at:float=Rules.ray_capsule(ray[0],direction,direct._tree_positions[index],.46*size,3.4*size)
   if at>=0:distance=minf(distance,at)
  before.append(distance)
 var old_ms:float=(Time.get_ticks_usec()-start)/1000.0
 start=Time.get_ticks_usec()
 for i in rays.size():
  var actual:float=direct._blocked_distance(rays[i][0],rays[i][1])
  if not is_equal_approx(actual,float(before[i])):failures+=1;push_error("Treecollision mismatchray%d"%i)
 var new_ms:float=(Time.get_ticks_usec()-start)/1000.0
 print("TREE016 ",JSON.stringify({"exact_rays":rays.size(),"mismatches":failures,"old_capsules":rays.size()*direct._tree_positions.size(),"new_capsules":direct.tree_capsule_tests,"before_ms":old_ms,"after_ms":new_ms}))
 direct.free();quit(1 if failures else 0)
