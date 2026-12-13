extends SceneTree
const Profile=preload("res://scripts/profile_009.gd")
var session:Node
var checks:=0
var failures:=0
func _initialize():call_deferred("run")
func check(ok:bool,label:String):
 checks+=1
 if not ok:failures+=1
 print("PASS " if ok else "FAIL ",label)
func until(predicate:Callable,seconds:float=20.0)->bool:
 var deadline:=Time.get_ticks_msec()+int(seconds*1000)
 while Time.get_ticks_msec()<deadline:
  if predicate.call():return true
  await process_frame
 return false
func run():
 var guest:=OS.get_cmdline_user_args().has("--guest")
 var leave:=OS.get_cmdline_user_args().has("--leave")
 session=root.get_node("Session")
 Profile.create_nick("ReadyGuest3" if guest else "ReadyHost3")
 session.set_local_profile(Profile.data())
 if guest:
  await create_timer(.3).timeout
  check(session.connect_direct("127.0.0.1",17619)==OK,"Real guest connects")
  check(await until(func():return session.match_running),"Guest receives confirmed loading start")
  check(session.is_loading_match(),"Guest has loading token")
  await create_timer(1.2).timeout
  if leave:session.leave_room()
  else:
   session.notify_world_ready()
   check(await until(func():return not session.is_loading_match()),"Guest receives all-ready confirmation")
   await create_timer(.5).timeout
 else:
  session.set_game_mode("battle_royale")
  session.set_battle_options({"bot_count":25,"max_players":32,"difficulty":"normal"})
  check(session.host_direct(17619)==OK,"Real host binds ENet")
  if not await until(func():return session.get_player_profiles().size()==2):
   check(false,"Guest joins");quit(1);return
  var scene=load("res://scenes/main.tscn").instantiate()
  root.add_child(scene)
  session.start_match()
  check(await until(func():return session.is_loading_match()),"Host receives loading barrier")
  session.notify_world_ready()
  await create_timer(.3).timeout
  check(session._direct._battle==null and session.is_loading_match(),"No bots, clock advance or match result while guest is loading")
  check(session.get_match_result().is_empty(),"No early victory")
  if leave:
   check(await until(func():return not session.is_in_room()),"Disconnect during load cancels room")
   check(session.get_match_result().is_empty() and scene._result.is_empty(),"Cancellation awards no victory")
  else:
   check(await until(func():return not session.is_loading_match()),"Host receives all-ready confirmation")
   check(session._direct._battle!=null and session._direct._battle.actors.size()==27,"Both humans and 25 bots start together")
  scene.queue_free()
 session.leave_room()
 await create_timer(.2).timeout
 print("HOTFIX3_READY ",checks-failures,"/",checks)
 quit(1 if failures else 0)
