extends SceneTree
const Avatar=preload("res://scripts/skin_avatar.gd")
const Models=preload("res://scripts/item_models_011.gd")
const RemoteScene=preload("res://scenes/remote_player.tscn")
var count:=0
var failures:=0
func _initialize():call_deferred("run")
func check(ok:bool,label:String):
 count+=1
 if not ok:failures+=1;push_error(label)
func run():
 var scene:=Node3D.new();root.add_child(scene)
 for skin in ["tuneco","mr_shadow","martin","maino","kuro","void","zero","raven","vex"]:
  var a=Avatar.new();a.set_skin(skin);scene.add_child(a)
  a.set_process(false);a.animation_player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
  a.set_weapon_held(false)
  for mode in ["idle","crouch","walk"]:
   a.play_action("",0);a.set_motion(1.2 if mode=="walk" else 0,false,mode=="crouch",false)
   for frame in 20:a.animation_player.advance(.016);a._process(.016)
   a._sync_skeleton()
   var base:Array=a._last_poses.duplicate()
   for item in ["mini_shield","big_shield","medkit"]:
    var prop=Models.create_item(item);scene.add_child(prop)
    a.play_action("large_shield" if item=="big_shield" else item,8)
    for phase in [.0,.15,.4,.65,.95]:
     a.set_consumable_visual_progress(item,phase);a._sync_skeleton()
     # 0.2.2: em 3ª pessoa há animação simples (beber / enfaixar) só da cintura
     # para cima: pernas e quadril ficam iguais, e no começo o corpo está parado.
     var lower_same:=true
     for bone_name in ["Hips","LeftUpperLeg","RightUpperLeg","LeftLowerLeg","RightLowerLeg","LeftFoot","RightFoot"]:
      var bone:int=int(a._bone_ids.get(bone_name,-1))
      if bone>=0:lower_same=lower_same and (a._last_poses[bone] as Transform3D).is_equal_approx(base[bone])
     check(lower_same,skin+" "+mode+" "+item+": consumption animates the upper body only")
     if phase==0.0:
      var unchanged:=true
      for bone in base.size():unchanged=unchanged and (a._last_poses[bone] as Transform3D).is_equal_approx(base[bone])
      check(unchanged,skin+" "+mode+" "+item+": no pose before the use starts")
     var hand:Transform3D=a.get_hand_transform("Right")
     prop.global_transform=a.get_action_item_transform(item)
     # 0.1.8: o ponto de encaixe considera o volume real da mão de cada skin.
     var grip:Vector3=a.get_action_item_grip(item)
     check((prop.global_transform*grip).distance_to(hand.origin)<.0001,"Closed prop follows actual hand socket, not a scripted use path")
     Models.set_consumption_progress(prop,item,.6)
     Models.set_held_item_closed(prop,item)
     if item=="medkit":check(is_zero_approx(prop.get_node("MedkitLid").rotation.x) and not prop.get_node("TreatmentDressing").visible,"Held kit never opens or releases gauze")
     else:check(prop.get_node("ShieldCap").visible and is_zero_approx(prop.get_node("ShieldCap").rotation.y),"Held shield keeps cap closed")
    a.play_action("",0)
    check(a._action.is_empty() and is_zero_approx(a._action_remaining) and is_zero_approx(a._consumable_exit_left),"Cancellation has no leftover choreography")
    prop.free()
  a.free()
 var remote=RemoteScene.instantiate();scene.add_child(remote)
 remote.set_snapshot(Vector3.ZERO,0,0,100,true,1)
 for item in ["mini_shield","big_shield","medkit"]:
  remote.play_action(item,8)
  await process_frame
  remote._position_consumable_visual()
  check(is_instance_valid(remote._use_item) and remote._use_item_id==item,"Remote/bot shows correct held item")
  var model:Node3D=remote._use_item
  check(model.global_transform.is_equal_approx(remote.mannequin.get_action_item_transform(item)),"Remote attaches same hand socket")
  if item=="medkit":check(is_zero_approx(model.get_node("MedkitLid").rotation.x) and not model.get_node("TreatmentDressing").visible,"Remote kit closed")
  else:check(model.get_node("ShieldCap").visible,"Remote shield closed")
  remote.stop_action();await process_frame
  check(not is_instance_valid(remote._use_item) and not is_instance_valid(model),"Remote use cancellation removes its prop")
 scene.free();await process_frame
 print("HOTFIX_SIMPLE_CONSUMABLES ",count-failures,"/",count)
 quit(1 if failures else 0)
