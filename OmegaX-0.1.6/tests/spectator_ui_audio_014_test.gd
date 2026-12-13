extends SceneTree
const Audio = preload("res://scripts/event_audio_014.gd")
const Results = preload("res://scripts/match_results_012.gd")
const Overlay = preload("res://scripts/spectator_overlay_012.gd")
const Loot = preload("res://scripts/loot_world_011.gd")
const LobbyAudio = preload("res://scripts/lobby_audio.gd")
var checks := 0
var failures := 0
var transitions := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; push_error(label)
func count(service: Node, cue: StringName) -> int: return int(service.played.get(cue,0))
func run() -> void:
	root.size = Vector2i(1280,720)
	var scene := Node3D.new(); root.add_child(scene); current_scene = scene
	var camera := Camera3D.new(); scene.add_child(camera); camera.make_current()
	var service: Node = Audio.get_service(scene)
	var results := Results.new(); scene.add_child(results)
	var overlay := Overlay.new(); scene.add_child(overlay)
	var loot := Loot.new(); scene.add_child(loot); loot.configure(null,camera)
	await process_frame
	var result := {"match_id":"audio014","won":true,"xp":600,"receipt":{"xp":600,"before_level":1,"after_level":2,"before_xp":0,"after_xp":600}}
	results.present(result)
	check(count(service,&"victory") == 1 and count(service,&"level_up") == 1,"Confirmed victory starts the victory signature and receipt level cue")
	results.present(result)
	check(count(service,&"victory") == 1 and count(service,&"level_up") == 1,"Repeated final result never repeats signature or XP audio")
	results.lobby_requested.connect(func(): transitions += 1)
	results._lobby.pressed.emit(); results._lobby.pressed.emit()
	check(transitions == 0,"Result transition stays deferred through input handler")
	await process_frame
	check(transitions == 1 and count(service,&"ui_back") == 1,"Result button gives one audio cue and one deferred scene request")
	results.hide()
	overlay.set_state({"active":true,"phase":"spectating","nick":"Authority","health":83,"shield":47,"kills":7,"weapon_id":"smg","alive":9,"can_replay":true})
	check(overlay._detail.text.contains("7 ELIMS"),"Spectator overlay includes authoritative kills beside vitals and weapon")
	overlay.replay_requested.connect(func(): transitions += 1)
	await process_frame
	for pressed in [true,false]:
		var touch := InputEventScreenTouch.new(); touch.index = 4; touch.pressed = pressed; touch.position = overlay._replay.get_global_rect().get_center()
		overlay._input(touch)
	check(transitions == 1,"Spectator touch consumes input before deferring transition")
	overlay._replay.pressed.emit()
	await process_frame
	check(transitions == 2 and count(service,&"ui_confirm") == 1,"Touch plus duplicate callback still emits one replay and one UI cue")
	var cues := {"chest_opened":&"chest_open","pickup":&"item_pickup","drop":&"item_drop","consume_started":&"heal_start","consume_completed":&"heal_complete"}
	for kind in cues:
		loot.play_event({"kind":kind,"item":"medkit","position":[0,0,0],"event_id":"hook:"+kind})
		check(count(service,cues[kind]) == 1,"Real loot event starts mapped audio: "+kind)
	loot.play_event({"kind":"consume_started","item":"mini_shield","position":[0,0,0]})
	loot.play_event({"kind":"consume_completed","item":"mini_shield","position":[0,0,0]})
	check(count(service,&"shield_start") == 1 and count(service,&"shield_complete") == 1,"Shield use has distinct start and completion cues")
	loot.play_event({"kind":"pickup","position":[0,0,0],"event_id":"hook:pickup"})
	check(count(service,&"item_pickup") == 1,"Duplicate authoritative pickup event is silent")
	loot.play_event({"kind":"drop","position":[900,0,0],"event_id":"far"})
	check(count(service,&"item_drop") == 1,"Distant item events never become global UI sounds")
	var lobby := LobbyAudio.new(); scene.add_child(lobby); lobby.play("select")
	check(count(service,&"ui_select") == 1,"Actual lobby sound entry point uses the shared UI audio path")
	scene.queue_free(); await process_frame
	service.queue_free(); await process_frame
	print("Spectator UI/audio0.1.5: ",checks-failures,"/",checks)
	quit(1 if failures else 0)
