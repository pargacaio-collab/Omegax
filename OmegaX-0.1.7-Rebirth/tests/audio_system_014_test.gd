extends SceneTree
## Real resource/event/voice tests. Dummy output verifies routing, not listening quality.
const Events = preload("res://scripts/event_audio_014.gd")
const Catalog = preload("res://scripts/audio_catalog_014.gd")
const Settings = preload("res://scripts/user_settings.gd")
var checks := 0
var failures := 0
class ListenerRig:
	extends Node3D
	var _listener: AudioListener3D
func _initialize() -> void: call_deferred("run")
func check(value: bool, label: String) -> void:
	checks += 1
	if not value: failures += 1; push_error(label)
func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.current = true
	await process_frame
	var service: Node = Events.get_service(world)
	var prior_sfx := float(Settings.get_value("sfx_volume",.8))
	var prior_music := float(Settings.get_value("music_volume",.55))
	Settings.set_value("sfx_volume",.8)
	Settings.set_value("music_volume",.33)
	for event in Catalog.EVENTS:
		var stream := Catalog.stream(StringName(event))
		check(stream is AudioStreamWAV and stream.get_length()>.05,"Actual WAV resolves: "+event)
		check(Events.play_ui(world,StringName(event),"catalog-"+event),"Actual event starts a pooled voice: "+event)
	for weapon in Catalog.WEAPONS:
		for kind in ["shot","reload","empty","equip"]:
			check(Catalog.weapon_stream(weapon,kind) is AudioStreamWAV,"Weapon resource "+weapon+" "+kind)
	check(service._spatial.size()==12 and service._interface.size()==6,"Fixed shared pools: twelve spatial and six interface")
	# 0.1.9: o prompt pede volumes independentes de música, efeitos, interface e ambiente.
	check(AudioServer.get_bus_send(AudioServer.get_bus_index("UI"))==&"Master","UI has its own volume (independent of SFX)")
	check(AudioServer.get_bus_index("Ambient")>=0 and AudioServer.get_bus_send(AudioServer.get_bus_index("Ambient"))==&"Master","Ambient has its own volume")
	check(not Events.play_ui(world,&"event_that_does_not_exist"),"Unregistered event is silent")
	check(Events.play_at(world,&"impact_stone",Vector3(0,0,-3),"one-impact"),"Nearby material impact plays spatially")
	var voice: AudioStreamPlayer3D = service._spatial[posmod(service._spatial_cursor-1,12)]
	check(voice.playing and voice.stream==Catalog.stream(&"impact_stone") and voice.global_position==Vector3(0,0,-3),"Actual impact stream at actual position")
	check(voice.bus==&"SFX" and voice.attenuation_model==AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE,"Spatial attenuation and settings bus")
	check(not Events.play_at(world,&"impact_stone",Vector3(0,0,-3),"one-impact"),"Repeated event key does not replay")
	check(not Events.play_at(world,&"impact_wood",Vector3(0,0,-300)),"Out-of-range event culled")
	check(not Events.play_at(world,&"impact_wood",Vector3.INF),"Invalid position rejected")
	var rig := ListenerRig.new()
	world.add_child(rig)
	var spring := Node3D.new()
	rig.add_child(spring)
	camera.reparent(spring)
	camera.global_position = Vector3(100,0,0)
	rig._listener = AudioListener3D.new()
	rig.add_child(rig._listener)
	rig._listener.make_current()
	check(Events.listener_position(world).is_equal_approx(Vector3.ZERO),"Explicit spectator ear found above spring arm")
	check(Events.play_at(world,&"impact_dirt",Vector3(0,0,-2),"spectator-head"),"Observed head governs spatial range despite distant orbit camera")
	rig._listener.clear_current()
	camera.global_position = Vector3.ZERO
	var children := service.get_child_count()
	for index in 320:
		service._emit_stream(&"stress",Catalog.stream(&"item_pickup"),Vector3(0,0,-2),index%2==0,-24.0,24.0,&"SFX")
	check(service.get_child_count()==children,"Repeated events create no extra voices")
	var music_gain := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music"))
	Settings.set_value("sfx_volume",0.0)
	check(not Events.play_ui(world,&"ui_confirm","muted") and not Events.play_at(world,&"impact_metal",Vector3(0,0,-2),"muted"),"SFX mute also suppresses UI and spatial starts")
	check(is_equal_approx(music_gain,AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music"))),"SFX actions preserve selected Music gain")
	Settings.set_value("sfx_volume",prior_sfx)
	Settings.set_value("music_volume",prior_music)
	service.clear()
	var stopped := true
	for spatial in service._spatial: stopped = stopped and not spatial.playing
	for ui in service._interface: stopped = stopped and not ui.playing
	check(stopped,"Scene/reset clear stops all shared voices")
	service.queue_free()
	world.queue_free()
	await process_frame
	await create_timer(.12).timeout
	print("Audio system 0.1.5: ",checks-failures,"/",checks)
	quit(1 if failures else 0)
