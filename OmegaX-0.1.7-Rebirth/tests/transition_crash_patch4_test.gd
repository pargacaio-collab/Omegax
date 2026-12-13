extends SceneTree
## Reproduz os callbacks de toque que retiram a cena do viewport.
const Spectator = preload("res://scripts/spectator_overlay_012.gd")
const Results = preload("res://scripts/match_results_012.gd")
const Profile = preload("res://scripts/profile_009.gd")
var checks := 0
var failures := 0
var actions := 0
var events: Array[Dictionary] = []
var observed_atomic := true
var session: Node
func _initialize() -> void: call_deferred("run")
func check(ok: bool, caption: String) -> void:
 checks += 1
 if not ok: failures += 1; push_error(caption)
func frames(count: int = 3) -> void:
 for index in count: await process_frame
func touch(at: Vector2, down: bool) -> void:
 var event := InputEventScreenTouch.new()
 event.index = 16; event.position = at; event.pressed = down
 root.push_input(event,true)
func destination() -> void:
 actions += 1
 var node := Control.new(); node.name = "AfterTransition"
 var packed := PackedScene.new(); var packed_ok := packed.pack(node)
 node.free()
 if packed_ok == OK: change_scene_to_packed(packed)
func overlay_action(spectating: bool, replay: bool) -> void:
 var scene := Control.new(); scene.name = "BeforeTransition"
 scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 root.add_child(scene); current_scene = scene
 var ui: Control = Spectator.new() if spectating else Results.new()
 scene.add_child(ui)
 ui.lobby_requested.connect(destination)
 ui.replay_requested.connect(destination)
 if spectating:
  ui.set_state({"active":true,"phase":"spectating","nick":"Test","can_replay":true})
 else:
  ui.present({"match_id":"qa_"+str(actions),"mode":"battle_royale","won":false,"can_replay":true,"placement":2,"xp":50,"receipt":{"before_xp":0,"after_xp":50,"before_level":1,"after_level":1}})
 await frames(4)
 var button: Button = ui._replay if replay else ui._lobby
 var point := button.get_global_rect().get_center()
 var before := actions
 touch(point,true); touch(point,false)
 check(actions == before and current_scene == scene,"A transição aguarda o fim do despacho de input")
 check(ui._transition_pending and ui._lobby.disabled and ui._replay.disabled,"Uma ação bloqueia as duas opções e evita toque duplicado")
 button.pressed.emit()
 await frames(4)
 check(actions == before+1 and current_scene != null and current_scene.name == "AfterTransition","Uma única troca real de cena por toque: "+str([spectating,replay]))
 current_scene.queue_free(); await frames(3)
func marker(point: Vector3, id: int) -> Dictionary:
 return {"peer_id":id,"position":[point.x,point.y,point.z],"nick":"Player"+str(id)}
func record(data: Dictionary) -> void:
 events.append(data.duplicate(true))
 observed_atomic = observed_atomic and session.get_active_markers().size() == 2
func leave_on_marker(data: Dictionary) -> void:
 events.append(data.duplicate(true))
 session.leave_room()
func replace_room_on_marker(data: Dictionary) -> void:
 events.append(data.duplicate(true))
 if int(data.peer_id) == 11:
  session.leave_room(); session.room_code = "SAME"; session.peer_id = 2
  session._receive_marker(marker(Vector3(88,0,1),88))
func update_nested(data: Dictionary) -> void:
 events.append(data.duplicate(true))
 if int(data.peer_id) == 11: session._receive_marker(marker(Vector3(100,0,100),22))
func leave_on_joined(_code: String) -> void:
 session.leave_room()
func marker_checks() -> void:
 session.room_code = "QA"; session.peer_id = 2
 session._active_markers.clear(); events.clear()
 session.marker_received.connect(record)
 session._handle_message({"type":"marker_state","data":[marker(Vector3(1,0,1),11),marker(Vector3(2,0,2),22)]})
 check(events.size()==2 and observed_atomic,"O estado completo é aplicado antes de sinais de marcadores")
 session.marker_received.disconnect(record)
 events.clear()
 session._handle_message({"type":"marker_state","data":[marker(Vector3(2,0,2),22)]})
 check(session.get_active_markers().size()==1 and int(session.get_active_markers()[0].peer_id)==22,"Remover marcador não invalida iteração da coleção")
 session._active_markers.clear(); events.clear(); session.marker_received.connect(leave_on_marker)
 session._handle_message({"type":"marker_state","data":[marker(Vector3(1,0,1),11),marker(Vector3(2,0,2),22)]})
 check(events.size()==1 and not session.is_in_room() and session.get_active_markers().is_empty(),"Sair durante sinal não recria marcadores nem emite eventos da antiga sala")
 session.marker_received.disconnect(leave_on_marker)
 session.room_code="SAME";session.peer_id=2;events.clear();session.marker_received.connect(replace_room_on_marker)
 session._handle_message({"type":"marker_state","data":[marker(Vector3(1,0,1),11),marker(Vector3(2,0,2),22)]})
 check(events.size()==2 and session.get_active_markers().size()==1 and int(session.get_active_markers()[0].peer_id)==88,"Reentrar com o mesmo código muda a geração e invalida o lote anterior")
 session.marker_received.disconnect(replace_room_on_marker)
 session._active_markers.clear();events.clear();session.marker_received.connect(update_nested)
 session._handle_message({"type":"marker_state","data":[marker(Vector3(1,0,1),11),marker(Vector3(2,0,2),22)]})
 check(events.size()==2 and events[1].position==Vector3(100,0,100),"Sinal aninhado mais recente não é substituído por evento antigo do lote")
 session.marker_received.disconnect(update_nested)
 session.leave_room()
 session._receive_marker_state([marker(Vector3(1,0,1),11)])
 check(session.get_active_markers().is_empty(),"Lote tardio fora de uma sala não recria marcação")
 session.room_joined.connect(leave_on_joined)
 session._handle_message({"type":"joined","room_code":"QA","peer_id":2,"markers":[marker(Vector3(1,0,1),11)],"match_started":true})
 check(not session.is_in_room() and not session.match_running and session.get_active_markers().is_empty(),"Sair no sinal joined cancela restante da mensagem e não reabre partida")
 session.room_joined.disconnect(leave_on_joined)
func run() -> void:
 root.size=Vector2i(1280,720); root.content_scale_size=root.size
 Input.emulate_mouse_from_touch=false
 if not Profile.has_nick(): Profile.create_nick("CrashQA")
 session = root.get_node("Session")
 await overlay_action(true,false)
 await overlay_action(true,true)
 await overlay_action(false,false)
 await overlay_action(false,true)
 marker_checks()
 await frames(4)
 print("TransitionCrashPatch4: ",checks-failures,"/",checks)
 quit(1 if failures else 0)
