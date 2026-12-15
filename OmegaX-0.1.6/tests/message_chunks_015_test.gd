extends SceneTree
const SessionScript=preload("res://network/session.gd")
const Stage=preload("res://scripts/stage_authority_011.gd")
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;push_error(label)
func packets(value:Dictionary,id:int)->Array:
 var bytes:=JSON.stringify(value).to_utf8_buffer()
 var total:=ceili(bytes.size()/32768.0)
 var result:Array=[]
 for part in total:result.append({"type":"message_chunk","id":id,"part":part,"total":total,"payload":Marshalls.raw_to_base64(bytes.slice(part*32768,mini(bytes.size(),(part+1)*32768)))})
 return result
func run()->void:
 var session:=SessionScript.new();root.add_child(session);session.set_process(false)
 var stage:=Stage.new();stage.configure(1501,"pvp",[],func(_x,_z):return 0.0)
 for i in 352:
  stage._spawn_drop({"id":"rifle","count":1,"magazine":i%30,"rarity":"legendary"},Vector3(i%20,0,i/20),3.0,Vector3(i%20,1,i/20),true,true)
 var source:Dictionary={"type":"stage_state","data":stage.snapshot(1)}
 source.data.test_nick="ação 🐺 Kuro".repeat(3600)
 var encoded:=JSON.stringify(source).to_utf8_buffer()
 check(encoded.size()>65536,"A real352-drop snapshot exceeds the former single-packet limit")
 var chunks:=packets(source,1)
 var assembled:Dictionary={}
 for part in chunks:
  check(JSON.stringify(part).to_utf8_buffer().size()<49152,"Each actual logical fragment fits bounded WebSocket packet")
  assembled=session._receive_chunk(part)
  if int(part.part)<chunks.size()-1:check(assembled.is_empty(),"Partial snapshot is never published")
 check(assembled.get("type","")=="stage_state" and assembled.data.drops.size()==352,"Complete drop state is reconstructed atomically")
 check(assembled.data.test_nick==source.data.test_nick,"UTF8 byte boundaries preserve Brazilian text and emoji")
 check(assembled.data.drops[351].magazine==source.data.drops[351].magazine and session._chunk_data.is_empty(),"Last magazine is intact and assembly buffer released")
 var again:=packets({"type":"clock","data":{"daylight":.5}},2)
 check(not session._receive_chunk(again[0]).is_empty(),"Next logical message assembles independently")
 session._receive_chunk(chunks[0]);session._receive_chunk(chunks[0])
 check(session._chunk_id==0 and session._chunk_data.is_empty(),"Duplicate fragment rejects and clears partial inventory")
 var invalid:Dictionary=chunks[0].duplicate();invalid.total=65
 session._receive_chunk(invalid)
 check(session._chunk_id==0,"Part count is bounded")
 var nested:=packets({"type":"message_chunk","id":7},3)
 check(session._receive_chunk(nested[0]).is_empty(),"Nested envelopes never dispatch recursively")
 session._receive_chunk(chunks[0]);session._chunk_since=session._now()-6.0;session._process(.01)
 check(session._chunk_id==0,"Stalled assembly expires instead of retaining memory")
 var fixture_path:=OS.get_environment("OMEGA_CHUNK_FIXTURE")
 if not fixture_path.is_empty() and FileAccess.file_exists(fixture_path):
  var fixture:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(fixture_path))
  for packet in fixture.packets:assembled=session._receive_chunk(packet)
  check(assembled==fixture.expected,"Actual production Node chunks reconstruct the exact Godot inventory snapshot")
 print("Message chunks0.1.5: ",checks-failures,"/",checks," logical_bytes=",encoded.size()," fragments=",chunks.size())
 session.queue_free();await process_frame
 quit(1 if failures else 0)
