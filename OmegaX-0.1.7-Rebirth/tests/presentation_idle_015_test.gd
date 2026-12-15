extends SceneTree
## Personal menu poses retain rig/feet while breathing and yielding to actions.
const Avatar = preload("res://scripts/skin_avatar.gd")
const Catalog = preload("res://scripts/cosmetic_catalog.gd")
const Gliders = preload("res://scripts/flight_models_012.gd")
var checks := 0
var failures := 0
var identities := {}
func _initialize() -> void: call_deferred("run")
func check(ok: bool,label: String) -> void:
 checks+=1
 if not ok:failures+=1;push_error(label)
func rigid(actor: SkinAvatar) -> bool:
 for pose in actor._last_poses:
  if not pose.is_finite() or pose.basis.get_scale().distance_to(Vector3.ONE)>.001:return false
 for side in ["Left","Right"]:
  for pair in [["UpperArm","LowerArm"],["LowerArm","Hand"],["UpperLeg","LowerLeg"],["LowerLeg","Foot"]]:
   var a:int=actor._bone_ids[side+pair[0]];var b:int=actor._bone_ids[side+pair[1]]
   if absf(actor._last_poses[a].origin.distance_to(actor._last_poses[b].origin)-actor._bone_rests[a].origin.distance_to(actor._bone_rests[b].origin))>.004:return false
 return true
func tick(actor: SkinAvatar, delta: float) -> void:
 actor.animation_player.advance(delta);actor._process(delta)
func run() -> void:
 var shared:AnimationLibrary
 for skin in Catalog.SKINS:
  var actor:=Avatar.new();actor.set_skin(str(skin.id));root.add_child(actor);actor.set_process(false)
  actor.animation_player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
  actor.set_preview_pose(true);actor.set_motion(0.0)
  var clip:="presentation_idle_"+str(skin.id)
  check(actor.animation_player.current_animation==clip,str(skin.id)+": selects own menu choreography")
  var library:=actor.animation_player.get_animation_library("")
  if shared==null:shared=library
  check(shared==library,str(skin.id)+": immutable clip library remains shared")
  check(actor._model.find_children("*Card*","",true,false).is_empty(),str(skin.id)+": no Shadow card")
  actor.animation_player.play(clip,0.0);actor.animation_player.seek(0,true);actor._process(0)
  var root_pose:=actor.transform;var start_chest:Vector3=actor.get_node("Body/Torso").rotation
  var stable:=true
  for frame in 145:
   actor.animation_player.seek(float(frame)*.05,true);actor._process(0)
   stable=stable and rigid(actor) and actor.transform.is_equal_approx(root_pose)
  check(stable,str(skin.id)+": complete idle cycle keeps root and rigid skeleton stable")
  actor.animation_player.seek(.9,true);actor._process(0)
  check(start_chest.distance_to(actor.get_node("Body/Torso").rotation)>.008,str(skin.id)+": authored chest breathing moves")
  identities[str(actor.get_node("Body").transform)+str(actor.get_node("Body/LeftShoulder/Elbow").rotation)+str(actor.get_node("Body/RightShoulder/Elbow").rotation)]=true
  actor.set_preview_pose(false);check(actor.animation_player.current_animation=="idle",str(skin.id)+": gameplay idle remains separate")
  actor.set_preview_pose(true);actor.play_emote("robot_011");actor.set_motion(0)
  check(actor.animation_player.current_animation=="emote_enter_robot_011",str(skin.id)+": selected emote owns menu preview")
  actor.stop_emote(true);actor.set_air_pose("glide");actor.set_motion(0,true)
  var glider:=Gliders.glider();actor.add_child(glider);glider.position.y=2.3
  for frame in 90:tick(actor,1.0/60.0)
  check(actor.animation_player.current_animation=="air_neutral" and rigid(actor),str(skin.id)+": glide uses neutral base and connected limb chain")
  for side in ["Left","Right"]:
   var grip:Node3D=glider.get_node("GliderCore/Grip"+side)
   check(actor.get_hand_transform(side).origin.distance_to(grip.global_position)<.025,str(skin.id)+": actual hand holds "+side+" glider handle")
  actor.free()
 check(identities.size()==Catalog.SKINS.size(),"Every skin has a distinct authored menu pose")
 print("Personal presentation and glide P2: ",checks-failures,"/",checks)
 quit(1 if failures else 0)
