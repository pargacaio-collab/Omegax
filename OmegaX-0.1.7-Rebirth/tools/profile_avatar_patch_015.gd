extends SceneTree
var Avatar = preload("res://scripts/skin_avatar.gd")
const Catalog = preload("res://scripts/cosmetic_catalog.gd")
var actors: Array = []
var output := "res://docs/validacao-patch-015/avatars/current"
func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output = arg.trim_prefix("--output=")
		elif arg.begins_with("--avatar-script="): Avatar = load(arg.trim_prefix("--avatar-script="))
	call_deferred("run")
func run() -> void:
	DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	var scene := Node3D.new(); root.add_child(scene)
	root.size = Vector2i(1600, 740)
	root.content_scale_size = Vector2i.ZERO
	var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color("182331")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color("C6D8EB"); env.ambient_light_energy = 0.65
	var world := WorldEnvironment.new(); world.environment = env; scene.add_child(world)
	for spec in [[Vector3(-35,145,0),Color(1,.97,.94),1.1],[Vector3(-20,-30,0),Color(.70,.77,1),.65],[Vector3(-15,10,0),Color(.70,.45,1),.35]]:
		var light := DirectionalLight3D.new(); light.rotation_degrees = spec[0]; light.light_color = spec[1]; light.light_energy = spec[2]; scene.add_child(light)
	var camera := Camera3D.new(); camera.projection = Camera3D.PROJECTION_ORTHOGONAL; camera.size = 2.7
	camera.position = Vector3(0,1.24,-8); scene.add_child(camera); camera.look_at(Vector3(0,1.1,0)); camera.make_current()
	var started := Time.get_ticks_usec()
	for index in 25:
		var actor: Node3D = Avatar.new(); actor.set_skin(str(Catalog.SKINS[index%5].id)); scene.add_child(actor)
		actor.position = Vector3((index%5-2)*1.2,0,(index/5)*4)
		actor.set_process(false); actor.animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		actors.append(actor)
	var create_ms := float(Time.get_ticks_usec()-started)/1000.0
	var cases := {}
	for label in ["idle","run","consume","glide"]:
		var times: Array = []
		for actor in actors:
			actor.set_air_pose(""); actor.play_action("",0); actor.set_weapon_held(false)
			actor.set_motion(5.2 if label=="run" else 0,false,label=="consume")
			if label=="consume": actor.play_action("large_shield",100)
			if label=="glide": actor.set_air_pose("glide")
		for frame in 160:
			started = Time.get_ticks_usec()
			for actor in actors:
				actor.animation_player.advance(1.0/60.0); actor._process(1.0/60.0)
			var elapsed := float(Time.get_ticks_usec()-started)/1000.0
			if frame>=40: times.append(elapsed)
		times.sort(); var sum_ms := 0.0
		for value in times: sum_ms += value
		cases[label] = {"mean_ms":sum_ms/times.size(),"p95_ms":times[int(times.size()*.95)],"max_ms":times.back()}
	for index in actors.size():
		actors[index].visible = index<5
		actors[index].set_air_pose(""); actors[index].play_action("",0); actors[index].set_motion(0)
		if actors[index].has_method("set_preview_pose"): actors[index].set_preview_pose(true)
		for frame in 80: actors[index].animation_player.advance(1.0/60.0); actors[index]._process(1.0/60.0)
	for frame in 3: await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output+".png")
	var result := {"avatars":25,"all_five_skins":true,"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),"creation_ms":create_ms,"cpu_manual_25_actors":cases}
	result["limits"] = "Direct CPU animation/compositor timings for25 actual weighted actors, all5skins; not full-game frame times or AndroidFPS. Native captures use same previewlight setup; host contention affects results."
	var file := FileAccess.open(output+".json",FileAccess.WRITE); file.store_string(JSON.stringify(result,"\t"))
	print(JSON.stringify(result))
	if DisplayServer.get_name() != "headless" and actors[0].has_method("set_ground_motion"):
		for actor in actors: actor.hide()
		var shadow: Node3D = actors[0]; shadow.show(); shadow.position = Vector3.ZERO
		root.size = Vector2i(640,900); camera.size = 2.55; camera.position = Vector3(0,1.22,-8); camera.look_at(Vector3(0,1.17,0))
		for frame in 3: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output+"-shadow.png")
		root.size = Vector2i(1600,740); camera.size = 2.7; camera.position = Vector3(0,1.24,-8); camera.look_at(Vector3(0,1.1,0))
		for index in 5:
			var actor: Node3D = actors[index]; actor.show(); actor.position = Vector3((index-2)*1.2,0,0)
			actor.set_preview_pose(false); actor.set_ground_motion(true,0,0); actor.set_motion(0)
			for frame in 30: actor.animation_player.advance(1.0/60.0); actor._process(1.0/60.0)
			actor.prepare_ground_jump(); actor.set_ground_motion(false,6.8,0); actor.set_motion(3,true)
		for spec in [["takeoff",4],["tuck",10],["apex",8],["fall",16],["contact",0],["recovery",7]]:
			for index in 5:
				var actor: Node3D = actors[index]
				if spec[0] == "contact": actor.set_ground_motion(true,0,0); actor.set_motion(0)
				for frame in maxi(1,int(spec[1])):
					if spec[0] not in ["contact","recovery"]:
						var t: float = actor._air_clock
						actor.set_ground_motion(false,6.8-18.0*t,maxf(0,6.8*t-9.0*t*t)); actor.set_motion(3,true)
					actor.animation_player.advance(1.0/60.0); actor._process(1.0/60.0)
			for frame in 3: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(output+"-jump-"+str(spec[0])+".png")
	scene.free(); quit()
