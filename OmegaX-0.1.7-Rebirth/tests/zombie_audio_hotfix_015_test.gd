extends SceneTree
## Real legacy waveforms, one-shot playback and authoritative event reconciliation.
const Voice = preload("res://scripts/zombie_audio.gd")
const Settings = preload("res://scripts/user_settings.gd")
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, caption: String) -> void:
 checks += 1
 if not ok: failures += 1; push_error(caption)
func enemy(id: int, hp := 60) -> Dictionary:
 return {"id":id,"hp":hp,"alive":hp>0,"position":[float(id%4),0.0,-4.0]}
func hit(id: int, hp: int) -> Dictionary:
 return {"id":id,"hp":hp,"damage":25,"position":[0.0,1.2,-4.0],"killed":false}
func run() -> void:
 Settings.apply_audio()
 var stage:=Node3D.new();root.add_child(stage)
 var camera:=Camera3D.new();stage.add_child(camera);camera.make_current()
 var audio:=Voice.new();stage.add_child(audio);audio.set_process(false)
 for stream in Voice.IDLE+Voice.HURT+Voice.DEATH:
  check(stream is AudioStreamWAV and stream.loop_mode==AudioStreamWAV.LOOP_DISABLED,"Restored zombie asset is a one-shot")
 var poisoned:=Voice.HURT[0].duplicate() as AudioStreamWAV
 poisoned.loop_mode=AudioStreamWAV.LOOP_FORWARD
 var safe:=Voice._one_shot(poisoned) as AudioStreamWAV
 check(safe.loop_mode==AudioStreamWAV.LOOP_DISABLED and poisoned.loop_mode==AudioStreamWAV.LOOP_FORWARD,"A bad local import cannot make the shared voice loop")
 for repeat in 30:audio.play_event(hit(77,35))
 check(audio.get_sound_count(&"hurt")==1,"Repeated reliable hit before first snapshot plays once")
 audio.apply_snapshot([enemy(77,35)])
 for repeat in 30:audio.play_event(hit(77,35));audio.apply_snapshot([enemy(77,35)])
 check(audio.get_sound_count(&"hurt")==1,"Proximity and identical HP snapshots cannot retrigger pain")
 var capture:=AudioEffectCapture.new();var bus:=AudioServer.get_bus_index(&"SFX")
 AudioServer.add_bus_effect(bus,capture)
 var effect_index:=AudioServer.get_bus_effect_count(bus)-1
 audio._process(.3);audio.play_event(hit(77,10))
 await create_timer(.8).timeout
 var frames:=capture.get_buffer(capture.get_frames_available());var energy:=0.0
 for sample in frames:energy+=sample.length_squared()
 check(frames.size()>512 and energy>0.0001,"Restored hurt voice reaches the actual native mixer")
 var playing:=false
 for voice in audio._voices:playing=playing or voice.playing
 check(not playing,"Restored short hurt voice stops naturally without looping")
 AudioServer.remove_bus_effect(bus,effect_index)
 audio.clear();audio.set_process(false)
 var horde:Array=[]
 for id in range(1,19):horde.append(enemy(id))
 audio.apply_snapshot(horde);audio.set_process(false)
 var hurt_before:=audio.get_sound_count(&"hurt")
 var idle_before:=audio.get_sound_count(&"idle")
 var starts:Array[float]=[]
 for tick in 240:
  var previous:=audio.get_sound_count(&"idle")
  audio._process(.25)
  if audio.get_sound_count(&"idle")>previous:starts.append(audio._clock)
  audio._stop_voices()
  audio.apply_snapshot(horde)
  audio.set_process(false)
 check(audio.get_sound_count(&"hurt")==hurt_before,"Sixty seconds beside eighteen zombies causes no hurt event")
 check(starts.size()>0 and starts.size()<=8,"A nearby horde does not produce a continuous ambient chorus")
 var separated:=true
 for index in range(1,starts.size()):separated=separated and starts[index]-starts[index-1]>=8.0
 check(separated,"Ambient zombie calls have a shared quiet gap of at least eight seconds")
 check(audio.get_voice_count()==6 and audio._event_health.size()<=128,"Voice and receipt pools remain bounded")
 # Exact provenance for all six files is stored in the shipped bank manifest.
 var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://audio/SFX_018.json"))
 var restored:=0
 for entry in manifest.files:
  if not str(entry.file).begins_with("audio/zombies/"):continue
  var context:=HashingContext.new();context.start(HashingContext.HASH_SHA256)
  context.update(FileAccess.get_file_as_bytes("res://"+str(entry.file)))
  # 0.1.8: the six voices were re-synthesised; provenance is the 0.1.8 bank manifest.
  check(str(entry.get("category",""))=="zombie voice" and context.finish().hex_encode()==str(entry.sha256),"Zombie voice bytes match their recorded 0.1.8 hash")
  restored+=1
 check(restored==6,"All six zombie voices are in the 0.1.8 bank")
 print("ZOMBIE_AMBIENT_SCHEDULE ",starts)
 audio.clear();stage.queue_free();await process_frame;await create_timer(.2).timeout
 print("ZOMBIE_AUDIO_HOTFIX ",checks-failures,"/",checks)
 quit(1 if failures else 0)
