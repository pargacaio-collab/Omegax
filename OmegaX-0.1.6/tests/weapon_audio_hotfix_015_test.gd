extends SceneTree
const Avatar = preload("res://scripts/skin_avatar.gd")
const Gun = preload("res://scripts/simple_gun.gd")
const Catalog = preload("res://scripts/audio_catalog_014.gd")
var checks := 0
var failures := 0
var emitted: Array = []
func _initialize() -> void: call_deferred("run")
func check(ok: bool, caption: String) -> void:
 checks+=1
 if not ok:failures+=1;push_error(caption)
func run() -> void:
 var scene:=Node3D.new();root.add_child(scene)
 var avatar:=Avatar.new();scene.add_child(avatar)
 var gun:=Gun.new();gun.audio_enabled=false;avatar.add_child(gun);gun.set_enabled(true)
 gun.weapon_sound.connect(func(kind):emitted.append(kind))
 AudioServer.add_bus()
 var index:=AudioServer.bus_count-1
 AudioServer.set_bus_name(index,&"HotfixGunCapture")
 AudioServer.set_bus_send(index,&"Master")
 var capture:=AudioEffectCapture.new();capture.buffer_length=.5
 AudioServer.add_bus_effect(index,capture)
 gun._voice.bus=&"HotfixGunCapture";gun._action_voice.bus=&"HotfixGunCapture"
 var min_rms:=1.0;var max_peak:=0.0
 for task in [["shotgun","shot",.65],["sniper","shot",.94],["melee","shot",.27501133786848],["melee","equip",.25501133786848],["rifle","equip",.26199546485261],["smg","equip",.26900226757370],["shotgun","equip",.27600907029478],["sniper","equip",.28299319727891],["heavy","equip",.29]]:
  gun.audio_enabled=false;gun.stop_sounds();gun.set_weapon(task[0]);gun.audio_enabled=true
  var stream: AudioStreamWAV=Catalog.weapon_stream(task[0],task[1])
  check(stream!=null and stream.mix_rate==44100 and not stream.stereo and stream.loop_mode==AudioStreamWAV.LOOP_DISABLED,str(task)+": actual routed PCM44k mono nonloop")
  check(absf(stream.get_length()-task[2])<.0001,str(task)+": exact authored duration")
  await create_timer(.06).timeout;capture.clear_buffer();emitted.clear()
  if task[1]=="shot":
   if task[0]=="melee":gun.play_melee()
   else:gun.flash_shot()
  else:
   Gun._equip_times.erase(task[0]);gun._play_weapon_sound("equip");gun._play_weapon_sound("equip")
  await create_timer(.22).timeout
  check(emitted.size()==1 and str(emitted[0])==task[1],str(task)+": one real weapon dispatch, duplicate swap suppressed")
  var frames:=capture.get_buffer(capture.get_frames_available());var energy:=0.0;var peak:=0.0
  for sample in frames:
   energy+=sample.length_squared();peak=maxf(peak,maxf(absf(sample.x),absf(sample.y)))
  var rms:=sqrt(energy/maxf(1,frames.size()*2));min_rms=minf(min_rms,rms);max_peak=maxf(max_peak,peak)
  check(frames.size()>1500 and rms>.004 and peak<.85,str(task)+": actual AudioServer output non-silent and unclipped")
  print("WEAPON_MIX ",task[0]," ",task[1]," frames=",frames.size()," rms=",rms," peak=",peak)
 gun.stop_sounds();scene.queue_free();await process_frame
 await create_timer(.12).timeout
 AudioServer.remove_bus(index)
 print("HOTFIX_WEAPON_RUNTIME ",checks-failures,"/",checks," minimumRMS=",min_rms," maxPeak=",max_peak)
 quit(1 if failures else 0)
