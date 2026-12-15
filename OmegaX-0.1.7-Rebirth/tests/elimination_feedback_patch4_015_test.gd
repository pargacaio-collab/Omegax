extends "res://tests/spectator_inventory_p2_test.gd"
## Real authority/bridge/wire/HUD/mixer regression; dummy output is not a phone audition.
const Match = preload("res://scripts/match_ui_009.gd")
const Events = preload("res://scripts/event_audio_014.gd")
const Settings = preload("res://scripts/user_settings.gd")
const Profile = preload("res://scripts/profile_009.gd")
class StageHost extends Node:
 func publish_external_state() -> void: pass
class Combat extends Node:
 var actor_id := 2
 func local_actor_id() -> int: return actor_id
class Wire extends Direct:
 var sent: Array = []
 func _send_to_peer(peer_id: int, message: Dictionary, reliable: bool) -> void:
  sent.append({"peer":peer_id,"message":message.duplicate(true),"reliable":reliable})
class WireSession extends Node:
 var peer_id := 222
 var game_mode := "pvp"
 func is_in_room() -> bool: return true
var timeline: Array = []
func run() -> void:
 root.size=Vector2i(1280,720);root.content_scale_size=root.size
 var prior_sfx: float=Settings.get_value("sfx_volume",.8)
 var prior_music: float=Settings.get_value("music_volume",.55)
 Settings.set_value("sfx_volume",.8);Settings.set_value("music_volume",0.0)
 root.get_node("Session").set_game_mode("battle_royale")
 var scene:=Node3D.new();root.add_child(scene);current_scene=scene
 var combat:=Combat.new();scene.add_child(combat)
 var ui:=Match.new();scene.add_child(ui);ui._session=root.get_node("Session");ui._online_world=combat
 var host:=StageHost.new();scene.add_child(host)
 var f:=fixture();var bridge:=Local.new();scene.add_child(bridge)
 bridge.set_process(false);bridge.set_physics_process(false)
 bridge.registry=f.registry;bridge.authority=f.stage;bridge.rules=f.battle;bridge._stage=host;bridge._configured=true;bridge.elapsed=10.0
 bridge.feed_event.connect(func(e):timeline.append("feed");ui._on_feed(e))
 bridge.match_finished.connect(func(e):timeline.append("result");ui.show_match_result(e))
 var service: Node=Events.get_service(ui)
 var bus:=AudioServer.get_bus_index(&"SFX")
 var capture:=AudioEffectCapture.new();capture.buffer_length=1.2;AudioServer.add_bus_effect(bus,capture)
 await create_timer(.07,true).timeout;capture.clear_buffer()
 check(f.battle.eliminate(3,"rifle",10,2),"Actual human elimination accepted by authority")
 bridge._publish()
 check(ui._elimination_notice.presentations==1 and ui._elimination_notice.last_event.victim_nick=="Human3","Authority lifecycle reaches real personal HUD with nickname")
 var voice: AudioStreamPlayer=ui._elimination_notice._voice
 check(voice!=null and voice.playing and voice.get_parent()==service and voice.bus==&"SFX","Confirmation plays from persistent SFX service")
 check(voice.stream.mix_rate==44100 and is_equal_approx(voice.stream.get_length(),.76),"Real new normal WAV imports at44.1kHz/.76s")
 await create_timer(.22,true).timeout
 var frames:=capture.get_buffer(capture.get_frames_available());var energy:=0.0;var peak:=0.0
 for sample in frames:energy+=sample.length_squared();peak=maxf(peak,maxf(absf(sample.x),absf(sample.y)))
 var rms:=sqrt(energy/maxf(1.0,frames.size()*2.0))
 check(frames.size()>1000 and rms>.012 and peak<.98,"Actual AudioServer mixes audible clean confirmation")
 print("ELIMINATION_MIX frames=",frames.size()," rms=",rms," peak=",peak)
 var starts:=int(service.played.get(&"elimination",0));bridge._publish()
 check(int(service.played.get(&"elimination",0))==starts,"Repeated snapshot cannot duplicate lifecycle sound")
 for id in [4,100002,100003]:f.registry.get_state(id).position=Vector3(20,0,float(id%10))
 var bot: Dictionary=f.registry.get_state(100001);bot.position=Vector3(0,0,-8);bot.health=1;bot.shield=0
 bridge.elapsed=10.2
 var shot: Dictionary=bridge.attack(Vector3(0,.25,-4).normalized(),7)
 check(bool(shot.get("ok",false)) and bool(shot.get("killed",false)),"Actual authoritative rifle shot eliminates bot")
 check(ui._elimination_notice.presentations==2 and ui._elimination_notice.last_event.headshot and ui._elimination_notice.last_event.sequence==2,"Bot headshot preserves actual confirmed streak metadata")
 voice=ui._elimination_notice._voice
 check(voice.stream==Events.ELIMINATION_HEADSHOT and is_equal_approx(voice.stream.get_length(),.82) and voice.pitch_scale>1,"Headshot uses new .82s cue and moderate streak lift")
 var identity: String=str(ui._elimination_notice.last_event.match_id)+":"+str(ui._elimination_notice.last_event.event_id)
 service.clear(true)
 check(voice.playing and Events.play_elimination(ui,true,2,identity)==null,"Scene audio cleanup preserves sting and its duplicate receipt")
 var first_voice:=voice
 for index in 30:Events.play_ui(ui,&"ui_hover","hover"+str(index))
 check(first_voice.playing and first_voice.stream==Events.ELIMINATION_HEADSHOT,"UI chatter cannot steal dedicated confirmation voice")
 var reject={"kind":"kill","confirmed":true,"killer_id":2,"victim_id":55,"victim_nick":"Other","event_id":"reject"}
 for kind in ["damage","shield","normal","downed","zombie_kill"]:
  reject.kind=kind;check(not ui.notify_elimination(reject),"No elimination cue for "+kind)
 reject.kind="kill";reject.confirmed=false;check(not ui.notify_elimination(reject),"Unconfirmed elimination rejected")
 reject.confirmed=true;reject.zombie=true;check(not ui.notify_elimination(reject),"Zombie flag never uses competitive notification")
 for id in [4,100002,100003]:f.battle.eliminate(id,"rifle",10.3,2)
 f.battle.step(.1,10.4)
 bridge.elapsed=10.4
 var before_final:=int(service.played.get(&"elimination",0));timeline.clear();bridge._publish()
 check(f.battle.phase=="finished" and timeline.back()=="result" and timeline[0]=="feed","Final winning elimination is dispatched before terminal screen")
 check(int(service.played.get(&"elimination",0))==before_final+3 and ui._terminal_result,"All confirmed final kills play once before result gating")
 voice=ui._elimination_notice._voice
 check(voice!=null and voice.playing,"Result cannot cut final kill sting")
 bridge.cleanup();bridge.queue_free();await process_frame
 # Real ENet adapter ordering and wire actor remapping, independent of transport.
 var wire_f:=fixture();var wire:=Wire.new();scene.add_child(wire)
 wire._rules=wire_f.registry;wire._stage=wire_f.stage;wire._battle=wire_f.battle
 wire._peer_to_actor={222:2,333:3,444:4};wire._actor_to_peer={2:222,3:333,4:444};wire._match_id=wire_f.battle.match_id
 for peer in [222,333,444]:wire._social.register(peer,{"nick":"Peer%d"%peer})
 for id in wire_f.battle.actors:
  if id!=2:wire_f.battle.eliminate(int(id),"rifle",11,2)
 wire_f.battle.step(.1,11.1)
 wire._finish_battle_results()
 var winner_packets: Array=wire.sent.filter(func(v):return v.peer==222)
 var feed_index: int=winner_packets.find_custom(func(v):return v.message.type=="feed" and v.message.data.kind=="kill")
 var result_index: int=winner_packets.find_custom(func(v):return v.message.type=="match_result")
 check(feed_index>=0 and result_index>feed_index,"ENet authority sends confirmed final feed before winner result")
 var packet: Dictionary=winner_packets[feed_index].message.data
 check(packet.killer_id==222 and packet.confirmed and not str(packet.match_id).is_empty(),"Wire identity and confirmation stay authority-owned")
 ui.clear_match_result();var session:=WireSession.new();scene.add_child(session);ui._session=session;combat.actor_id=222
 check(ui.notify_elimination(packet),"Actual remapped feed triggers PvP competitive confirmation")
 check(not ui.notify_elimination(packet),"Same remapped authority ID cannot replay")
 ui.set_spectator_state({"active":true,"phase":"spectating","peer_id":333,"nick":"Peer333","kills":2,"can_replay":true})
 var xp:=Profile.get_xp();var kills_before:int=ui._stats.kills
 packet=packet.duplicate(true);packet.event_id="watched";packet.killer_id=333;packet.victim_id=444;packet.victim="Peer444";packet.total_kills=3
 check(ui.notify_elimination(packet) and ui._elimination_notice.last_event.spectating,"Observed actor confirmed elimination uses same cue")
 check(Profile.get_xp()==xp and ui._stats.kills==kills_before,"Observation awards no spectator XP or kills")
 for dims in [Vector2i(640,360),Vector2i(960,540),Vector2i(1280,720),Vector2i(1600,720)]:
  root.size=dims;root.content_scale_size=dims;await process_frame;ui._spectator_overlay._place()
  var overlay: Control=ui._spectator_overlay
  check(absf(overlay._skull_rect.get_center().y-overlay._detail.get_rect().get_center().y)<.01 and is_zero_approx(overlay.rotation),"Straight skull is vertically centred at "+str(dims))
  check(overlay._detail.position.x-overlay._skull_rect.end.x>=5 and overlay._detail.get_rect().end.x<dims.x,"Responsive proportional skull/text gap at "+str(dims))
 Settings.set_value("sfx_volume",0.0)
 check(Events.play_elimination(ui,false,1,"muted")==null,"SFX mute remains respected")
 Settings.set_value("sfx_volume",prior_sfx);Settings.set_value("music_volume",prior_music)
 var voices:=service.get_child_count();ui.queue_free();await process_frame
 check(service.get_child_count()==voices and service._confirmations.size()==3,"Removing toast/UI keeps one bounded persistent confirmation pool")
 wire._battle=null;wire_f.battle.cleanup();wire.queue_free()
 current_scene=null;scene.queue_free();await process_frame
 service.queue_free();await create_timer(.2,true).timeout
 var music:=root.get_node_or_null("OmegaMusic015")
 if music!=null:music.queue_free()
 await create_timer(.2,true).timeout
 print("ELIMINATION_PATCH4 ",checks-failures,"/",checks)
 quit(1 if failures else 0)
