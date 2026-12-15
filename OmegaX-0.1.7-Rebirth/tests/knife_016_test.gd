extends SceneTree
const Motion=preload("res://scripts/knife_motion_016.gd")
const Avatar=preload("res://scripts/skin_avatar.gd")
const Gun=preload("res://scripts/simple_gun.gd")
var count:=0
var failures:=0
var worst_wrist:=0.0
var contact_events:=0
func _initialize():call_deferred("run")
func check(value:bool,label:String):
 count+=1
 if not value:
  failures+=1
  if failures<12:push_error(label)
func run():
 var scene:=Node3D.new();root.add_child(scene)
 for variant in 3:
  check(Motion.sample(0,variant,true).is_equal_approx(Transform3D.IDENTITY),"Each authored cut starts at its own idle")
  check(Motion.sample(Motion.DURATION,variant,true).is_equal_approx(Transform3D.IDENTITY),"Each authored cut recovers completely")
  check(not Motion.sample(Motion.IMPACT,variant,true).is_equal_approx(Motion.sample(Motion.IMPACT,(variant+1)%3,true)),"Forehand/backhand/thrust are distinct at contact")
 for skin in ["tuneco","mr_shadow","martin","maino","kuro"]:
  var avatar=Avatar.new();avatar.set_skin(skin);scene.add_child(avatar)
  avatar.set_process(false);avatar.animation_player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
  var gun=Gun.new();gun.audio_enabled=false;avatar.add_child(gun);gun.set_weapon("melee");gun.set_skin(skin);gun.set_process(false)
  var model:Node3D=gun.get_node("Model")
  var wrist:Node3D=avatar.get_node("Body/RightShoulder/Elbow/Hand")
  for cosmetic in ["classic","circuit","solstice"]:
   gun.set_cosmetics("classic",cosmetic)
   for stance in ["idle","walk","sprint","crouch_idle","crouch_walk","jump"]:
    avatar.animation_player.play(stance,0)
    avatar.animation_player.seek(.25,true)
    for variant in 3:
     gun.play_melee(false,0,variant)
     for frame in 29:
      gun._process(Motion.DURATION/28.0);avatar._process(0)
      var grip:=model.to_global(gun.get_grip_local_position("Right"))
      var error:=wrist.global_position.distance_to(grip)
      worst_wrist=maxf(worst_wrist,error)
      check(error<.008,skin+" "+stance+" knife wrist remains on handle: "+str(error))
      check(model.transform.basis.is_finite() and model.transform.origin.is_finite() and absf(model.basis.determinant()-1)<.001,"Knife transform stays rigid/finite")
      var actual:=avatar.get_hand_transform("Right").origin
      check(actual.distance_to(wrist.global_position)<.018,"Final skin wrist agrees with weapon IK; no second Spine rotation")
     check(gun._melee_left<=0 and (not is_instance_valid(gun._knife_trail) or not gun._knife_trail.visible),"Strike ends and trail goes idle")
  avatar.free()
 var fp=Gun.new();fp.set_viewmodel(true);fp.audio_enabled=false;scene.add_child(fp);fp.set_weapon("melee");fp.set_process(false)
 var tp=Gun.new();tp.audio_enabled=false;scene.add_child(tp);tp.set_weapon("melee");tp.set_process(false)
 fp.play_melee(false,.11,2);var left:float=fp._melee_left
 fp.set_enabled(false);tp.sync_locomotion_from(fp);tp.set_enabled(true)
 check(is_equal_approx(tp._melee_left,left) and tp._melee_variant==2,"FP→TP camera switch preserves strike phase and variant")
 tp._process(.03);left=tp._melee_left;tp.set_enabled(false);fp.sync_locomotion_from(tp);fp.set_enabled(true)
 check(is_equal_approx(fp._melee_left,left),"TP→FP camera switch preserves current strike, no restart")
 fp.stop_sounds();check(is_zero_approx(fp._melee_left),"Real death/equipment cleanup cancels stored knife pose")
 fp.free();tp.free()
 var player=load("res://scenes/player.tscn").instantiate();scene.add_child(player);player.set_physics_process(false)
 var camera=load("res://scenes/camera_rig.tscn").instantiate();scene.add_child(camera);camera.set_process(false)
 var controls=MobileControls.new();scene.add_child(controls);controls.set_process(false)
 var Combat=load("res://scripts/online_world.gd")
 var combat=Combat.new();scene.add_child(combat);combat.set_process(false);combat.set_physics_process(false)
 combat._player=player;combat._camera=camera;combat._controls=controls;combat._weapon_id="melee";combat._generation=4
 combat.local_attack.connect(func(_weapon,_origin,_direction,_seq,_range,_melee):contact_events+=1)
 for hz in [30,60,120,360]:
  var prior:=contact_events
  combat._knife_contact_generation=4;combat._knife_contact_left=Motion.IMPACT
  var elapsed:=0.0
  while elapsed+1.0/hz < Motion.IMPACT-.00001:
   combat._tick_knife_contact(1.0/hz);elapsed+=1.0/hz
  check(contact_events==prior,"No damage request during knife windup at "+str(hz)+"Hz")
  while contact_events==prior and elapsed<.2:
   combat._tick_knife_contact(1.0/hz);elapsed+=1.0/hz
  check(contact_events==prior+1 and elapsed<=Motion.IMPACT+1.0/hz+.00001,"Exactly one contact request at physical strike time")
  combat._tick_knife_contact(.2);check(contact_events==prior+1,"No duplicate contact after cut")
 for reason in ["dead","switch","flight","generation","result","input"]:
  combat._alive=true;combat._weapon_id="melee";combat._generation=4;combat._terminal_result={};controls.input_blocked=false;player.flight_state="ground"
  combat._knife_contact_generation=4;combat._knife_contact_left=.08
  match reason:
   "dead":combat._alive=false
   "switch":combat._weapon_id="rifle"
   "flight":player.flight_state="fall"
   "generation":combat._generation=5
   "result":combat._terminal_result={"winner":2}
   "input":controls.input_blocked=true
  var prior:=contact_events;combat._tick_knife_contact(.1)
  check(contact_events==prior and combat._knife_contact_left<0,"Interrupted cut never damages after "+reason)
 # Exercise the actual confirmed event → pooled VFX/audio path, including
 # serialized zombie contacts. Air and ordinary bullet hits must stay silent.
 var effects=WeaponEffects.new();scene.add_child(effects);combat._effects=effects
 var audio=load("res://scripts/event_audio_014.gd").get_service(effects)
 var before:int=audio.played.get(&"knife_hit",0)
 effects.play_melee(Vector3.ZERO,Vector3(0,0,-1),false)
 check(int(audio.played.get(&"knife_hit",0))==before,"Air cut has no false enemy-impact sound")
 var hit_event={"shooter":1,"weapon_id":"melee","melee":true,"damage":40,"hits":[],"zombie_hits":[{"damage":40,"position":[0,1,-1]}],"origin":Vector3(0,1,0),"end":Vector3(0,1,-2.25),"seq":41}
 combat._on_shot(hit_event)
 check(int(audio.played.get(&"knife_hit",0))==before+1,"Actual confirmed melee dispatch reaches a real positional contact stream")
 combat._on_shot(hit_event)
 check(int(audio.played.get(&"knife_hit",0))==before+1,"Repeated confirmation cannot duplicate contact audio")
 hit_event.melee=false;hit_event.weapon_id="rifle";hit_event.seq=42
 combat._on_shot(hit_event)
 check(int(audio.played.get(&"knife_hit",0))==before+1,"Rifle confirmation does not erroneously trigger knife contact")
 check(audio._spatial.size()==12,"Confirmed knife contact reuses bounded existing 3D audio voices")
 var rules=RoomRegistry.new();rules.configure(func(_x,_z):return 0.0)
 rules.create_room(2,0);rules.join_room(3,rules.get_room_code(2),0)
 rules.equip(2,"melee",2);rules.get_state(2).position=Vector3.ZERO;rules.get_state(3).position=Vector3(0,0,-1.5);rules.get_state(3).yaw=PI
 var result:Dictionary=rules.melee(2,Vector3.FORWARD,1,2)
 check(result.ok and result.damage==40 and rules.get_state(3).health==60,"Authority preserves actual melee damage/range validation")
 check(not rules.melee(2,Vector3.FORWARD,2,2.1).ok,"Authority rejects cut spam during cooldown")
 rules.configure(func(_x,_z):return 0.0,func(_a,_b):return .4)
 result=rules.melee(2,Vector3.FORWARD,3,3)
 check(result.ok and result.damage==0,"Knife never damages through a blocking wall")
 audio.clear();audio.queue_free()
 await create_timer(.25).timeout
 scene.free();await process_frame
 print("KNIFE_016 ",count-failures,"/",count," max_wrist_error=",worst_wrist," contact_events=",contact_events)
 quit(1 if failures else 0)
