extends SceneTree
## Integrated rendering fixtures. Uses the actual 0.1.2 main scene and authority.
const Profile=preload("res://scripts/profile_009.gd")
var world:Node3D
var session:Node
func _initialize():call_deferred("run")
func frame():
	await process_frame
	await RenderingServer.frame_post_draw
func capture(name:String):
	for _i in 4:await frame()
	var path="res://docs/previas/"+name+".png"
	print("MAIN012_CAPTURE ",name," ",root.get_texture().get_image().save_png(path))
func spawn(mode:String):
	session.set_game_mode(mode)
	world=load("res://scenes/main.tscn").instantiate()
	root.add_child(world);current_scene=world
	await frame()
	root.content_scale_size=Vector2i(1280,720)
	for _i in 3:await frame()
	for _i in 512:
		if world.match_ui.minimap.is_map_ready():break
		world.match_ui.minimap._build_rows(8)
func run():
	root.size=Vector2i(1280,720);root.content_scale_size=root.size
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	set_meta("graphics_quality","economy");set_meta("grass_quality",0);set_meta("view_distance",120)
	if not Profile.has_nick():Profile.create_nick("Capture012")
	Profile.set_selected("skin","kuro")
	session=root.get_node("Session")
	await spawn("battle_royale")
	var battle:Node=world.battle
	battle.set_process(false)
	# Advance the existing authority; no synthetic airborne state is injected.
	for _i in 35:battle._process(0.1)
	await capture("main-br-ship-012")
	var landed:=false
	var glider_captured:=false
	for step in 850:
		if battle.rules.route.jump_enabled and str(battle.rules.actors[2].flight_state)=="ship":battle.send_battle_action({"type":"jump"})
		if battle.rules.is_airborne(2):
			var position:Vector3=battle.registry.get_state(2).position
			var steering:=Vector2(-position.x,-position.z).limit_length()
			battle.send_battle_action({"type":"steer","direction":[steering.x,steering.y]})
		battle._process(0.1)
		if str(battle.rules.actors[2].flight_state)=="glide" and not glider_captured:
			glider_captured=true
			await capture("main-br-glider-012")
		if str(battle.rules.actors[2].flight_state)=="ground":landed=true;break
		if step%50==0:await physics_frame
	print("MAIN012_LANDED ",landed," state=",world.player.flight_state," at=",world.player.global_position)
	await capture("main-br-landed-012")
	# Explicit end-state fixture through the authority; real result/receipt/UI path.
	for id in battle.rules.actors:
		if int(id)!=2:battle.eliminate(int(id),"render_fixture",2)
	battle._process(0.1)
	print("MAIN012_RESULT ",JSON.stringify(world._result))
	await capture("main-victory-012")
	world.queue_free();await process_frame
	await spawn("explore")
	world.online_world._solo_protection=0
	world.online_world.apply_enemy_damage(200)
	for _i in 3:await process_frame
	await capture("main-explore-death-012")
	world.queue_free();await process_frame
	quit()
