extends SceneTree
## Capturas do mundo completo pelo renderer real, com dados e materiais da partida.
var world:Node3D
var camera:Camera3D
const OUTPUT="res://docs/validacao-patch012/world"
func _initialize():call_deferred("run")
func frames(count:int=16):
	for _i in count:await process_frame
	await RenderingServer.frame_post_draw
func hide_ui(node:Node):
	if node is CanvasLayer:node.visible=false
	for child in node.get_children():hide_ui(child)
func capture(filename:String,from:Vector3,to:Vector3,hours:float,aerial:bool):
	world.atmosphere.set_time_of_day(hours)
	world.world_environment.set_aerial_view(aerial)
	camera.position=from
	camera.look_at(to)
	await frames(25)
	var image:=root.get_texture().get_image()
	var result:=image.save_png(OUTPUT+"/"+filename+".png")
	print("WORLD_GL_CAPTURE ",filename," result=",result," camera=",from," target=",to," hours=",hours," aerial=",aerial)
func run():
	root.size=Vector2i(1280,720)
	set_meta("graphics_quality","economy")
	set_meta("grass_quality",0)
	set_meta("view_distance",120.0)
	var profile=load("res://scripts/profile_009.gd")
	if not profile.has_nick():profile.create_nick("WorldPatchProof")
	root.get_node("Session").set_game_mode("explore")
	world=load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	current_scene=world
	await frames(15)
	hide_ui(world)
	world.player.set_physics_process(false)
	world.player.hide()
	world.camera_rig.set_physics_process(false)
	world.camera_rig.set_process(false)
	world.atmosphere.cycle_enabled=false
	world.atmosphere.set_process(false)
	camera=Camera3D.new()
	camera.name="WorldValidationCamera"
	camera.far=1800
	camera.fov=68
	world.add_child(camera)
	camera.make_current()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	await capture("01-island-day",Vector3(510,340,510),Vector3(0,8,0),12,true)
	await capture("02-island-night",Vector3(510,340,510),Vector3(0,8,0),23,true)
	var fig:Vector3=world.world_rules.figs[1].position
	await capture("03-fig-clearing-day",fig+Vector3(21,12,25),fig+Vector3.UP*3.5,12,false)
	await capture("04-fig-clearing-night",fig+Vector3(21,12,25),fig+Vector3.UP*3.5,23,false)
	var route:PackedVector3Array=world.terrain.get_mountain_routes()[0]
	var at:Vector3=route[route.size()/2]
	await capture("05-mountain-footpath",at+Vector3(27,23,28),at,12,false)
	await capture("06-coast-horizon",Vector3(325,38,320),Vector3(250,5,245),12,false)
	print("WORLD_GL_RENDERER ",RenderingServer.get_video_adapter_name()," driver=",RenderingServer.get_current_rendering_driver_name()," aerial_triangles=",world.forest.get_aerial_triangle_count()+world.settlements.get_aerial_triangle_count()+world.world_props.get_aerial_triangle_count()," fig_count=",world.world_rules.figs.size())
	world.queue_free()
	await frames(2)
	await create_timer(.4).timeout
	quit()
