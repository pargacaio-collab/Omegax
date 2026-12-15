extends SceneTree
const Avatar=preload("res://scripts/skin_avatar.gd")
const Models=preload("res://scripts/item_models_011.gd")
var capsule_checks:=0
var capsule_hits:=0
var capsule_cases:Dictionary={}
var tested:=0
var hits:=0
var phase_hits:Dictionary={}
var samples:Array=[]
func _initialize():call_deferred("run")
func boxes(phase:float)->Array:
 var result=[]
 for spec in [[Vector3(0,.038,0),Vector3(.36,.036,.22)],[Vector3(0,.032,0),Vector3(.37,.024,.23)],[Vector3(0,.061,0),Vector3(.318,.012,.178)],[Vector3(0,.123,-.101),Vector3(.324,.17,.018)],[Vector3(0,.123,.101),Vector3(.324,.17,.018)],[Vector3(-.171,.123,0),Vector3(.018,.17,.22)],[Vector3(.171,.123,0),Vector3(.018,.17,.22)]]:
  result.append({"box":AABB(spec[0]-spec[1]*.5,spec[1]),"inverse":Transform3D.IDENTITY,"name":"body"})
 # Em terceira pessoa a maleta fica fechada (SkinAvatar.get_consumable_choreography -> closed_prop).
 var angle:float=0.0
 var hinge=Transform3D(Basis(Vector3.RIGHT,angle),Vector3(0,.20,.11))
 for spec in [[Vector3(0,.009,-.11),Vector3(.37,.03,.23)],[Vector3(0,-.009,-.11),Vector3(.332,.009,.192)]]:
  result.append({"box":AABB(spec[0]-spec[1]*.5,spec[1]),"inverse":hinge.affine_inverse(),"name":"lid"})
 return result
func inside(p:Vector3,box:AABB)->bool:
 var e=.001
 return p.x>box.position.x+e and p.x<box.end.x-e and p.y>box.position.y+e and p.y<box.end.y-e and p.z>box.position.z+e and p.z<box.end.z-e
func hand_data(a:Node)->Array:
 var all=[]
 for mi in a._model.find_children("*","MeshInstance3D",true,false):
  if mi.skin==null:continue
  var bind_map=[]
  for b in mi.skin.get_bind_count():
   var bone=mi.skin.get_bind_bone(b)
   if bone<0:bone=a._skeleton.find_bone(mi.skin.get_bind_name(b))
   bind_map.append(bone)
  for surf in mi.mesh.get_surface_count():
   var ar=mi.mesh.surface_get_arrays(surf);var verts=ar[Mesh.ARRAY_VERTEX];var ids=ar[Mesh.ARRAY_BONES];var weights=ar[Mesh.ARRAY_WEIGHTS]
   var n=int(weights.size()/verts.size())
   for i in verts.size():
    var hand_weight=0.0
    for j in n:
     var bone:int=bind_map[int(ids[i*n+j])]
     if "Hand" in str(a._skeleton.get_bone_name(bone)) or "Finger" in str(a._skeleton.get_bone_name(bone)):hand_weight+=weights[i*n+j]
    if hand_weight<.5:continue
    var influences=[]
    for j in n:
     var idx=int(ids[i*n+j]);var w:float=weights[i*n+j]
     if w>.0001:influences.append([bind_map[idx],mi.skin.get_bind_pose(idx),w])
    all.append({"v":verts[i],"influences":influences})
 return all
func box_distance_sq(point:Vector3, box:AABB)->float:
 return point.distance_squared_to(point.clamp(box.position,box.end))
func segment_box_distance(p:Vector3,q:Vector3,box:AABB)->float:
 var lo:=0.0;var hi:=1.0
 for step in 18:
  var a=(lo*2+hi)/3;var b=(lo+hi*2)/3
  if box_distance_sq(p.lerp(q,a),box)<box_distance_sq(p.lerp(q,b),box):hi=b
  else:lo=a
 return sqrt(minf(minf(box_distance_sq(p,box),box_distance_sq(q,box)),box_distance_sq(p.lerp(q,(lo+hi)*.5),box)))
func run():
 var scene=Node3D.new();root.add_child(scene)
 for skin in ["tuneco","mr_shadow","martin","maino","kuro"]:
  var a=Avatar.new();a.set_skin(skin);scene.add_child(a);a.set_process(false);a.animation_player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
  a.set_weapon_held(false)
  var verts=hand_data(a)
  for crouch in [false,true]:
   a.set_motion(0,false,crouch,false)
   for f in 24:a.animation_player.advance(.016);a._process(.016)
   for item in ["mini_shield","big_shield","medkit"]:
    for f in range(2,99,1):
     var phase=float(f)/100
     a.play_action("large_shield" if item=="big_shield" else item,8)
     a.set_consumable_visual_progress(item,phase);a._sync_skeleton()
     var inv:Transform3D=a.get_action_item_transform(item).affine_inverse()*a._skeleton.global_transform
     var solid=boxes(phase) if item=="medkit" else []
     if item=="medkit":
      for side in ["Left","Right"]:
       var from:Vector3=inv*a._last_poses[a._bone_ids[side+"LowerArm"]].origin
       var to:Vector3=inv*a._last_poses[a._bone_ids[side+"Hand"]].origin
       var radius=.03 if skin in ["maino","kuro"] else .045
       for shape in solid:
        capsule_checks+=1
        var d=segment_box_distance(shape.inverse*from,shape.inverse*to,shape.box)
        if d<radius-.001:
         capsule_hits+=1
         var key=skin+" "+str(crouch)+" "+str(phase)+" "+side+" "+str(shape.name)
         capsule_cases[key]=d

     for v in verts:
      var point=Vector3.ZERO
      for influence in v.influences:point+=(a._last_poses[influence[0]]*influence[1])*v.v*float(influence[2])
      point=inv*point;tested+=1
      var collision=""
      if item=="medkit":
       for shape in solid:
        if inside(shape.inverse*point,shape.box):collision=shape.name;break
      else:
       var scale=.72 if item=="mini_shield" else 1.0
       var r=.105*scale
       if point.y>.05*scale and point.y<.33*scale and Vector2(point.x,point.z).length()<r-.002:collision="bottle"
      if not collision.is_empty():
       hits+=1
       var key=skin+" "+str(crouch)+" "+item+" "+str(phase)+" "+collision
       phase_hits[key]=int(phase_hits.get(key,0))+1
       if samples.size()<12:samples.append([key,point])
  a.free()
 scene.free()
 print("REAR_ACTUAL_SKIN_VERTICES tested=",tested," penetrations=",hits," cases=",JSON.stringify(phase_hits)," samples=",samples)
 print("REAR_FOREARM_CAPSULES checks=",capsule_checks," hits=",capsule_hits," cases=",JSON.stringify(capsule_cases))
 quit(1 if hits or capsule_hits else 0)
