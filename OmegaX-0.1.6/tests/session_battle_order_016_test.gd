extends SceneTree
var checks:=0
var failures:=0
var events:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;push_error(label)
func run()->void:
 var session:Node=root.get_node("Session");session.leave_room();session.set_game_mode("battle_royale")
 session.battle_state_received.connect(func(_data:Dictionary):events+=1)
 session._receive_battle_state({"match_id":"round016","server_time":10.0,"phase":"active","participants":[]})
 session._receive_battle_state({"match_id":"round016","server_time":9.0,"phase":"transport","participants":[]})
 check(events==1 and float(session.get_battle_state().server_time)==10.0,"Late flight packet cannot overwrite newer elimination state")
 session._receive_battle_state({"match_id":"another_round","server_time":12.0,"phase":"active","participants":[]})
 check(events==1,"Previous match cannot mutate current scene")
 session._receive_battle_state({"match_id":"round016","server_time":11.0,"phase":"finished","participants":[]})
 session._receive_battle_state({"match_id":"round016","server_time":12.0,"phase":"active","participants":[]})
 check(events==2 and str(session.get_battle_state().phase)=="finished","Terminal match cannot reopen")
 session._receive_match_result({"match_id":"round016","mode":"battle_royale","finished":true,"global_finished":true})
 session._receive_match_result({"match_id":"round016","mode":"battle_royale","finished":true,"global_finished":false})
 check(bool(session.get_match_result().global_finished),"Personal result cannot replace final result")
 session._receive_match_result({"match_id":"old_round","mode":"battle_royale","finished":true,"global_finished":true})
 check(str(session.get_match_result().match_id)=="round016","Previous result cannot close a new match")
 session.leave_room();print("SESSION ORDER016 ",checks-failures,"/",checks);quit(1 if failures else 0)
