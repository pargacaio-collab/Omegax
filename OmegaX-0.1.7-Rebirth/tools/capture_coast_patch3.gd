extends SceneTree
## Captura a cena principal real; posições de câmera servem só à revisão visual.
const Profile=preload("res://scripts/profile_009.gd")
const Coast=preload("res://scripts/coastline_012.gd")
const OUT="res://docs/validacao-patch3-012/coast"
var world:Node3D
var camera:Camera3D
func _initialize()->void:call_deferred("run")
func frames(n:int=8)->void:
 for i in n:await process_frame
 await RenderingServer.frame_post_draw
func hide_ui(node:Node)->void:
 if node is CanvasLayer:node.visible=false
 for child in node.get_children():hide_ui(child)
func photo(name:String,at:Vector3,target:Vector3)->void:
 camera.global_position=at;camera.look_at(target)
 await frames(12)
 var result:=root.get_texture().get_image().save_png(OUT+"/"+name+".png")
 print("COAST_PATCH3_GL ",name," result=",result)
 assert(result==OK)
func run()->void:
 root.size=Vector2i(1280,720)
 set_meta("graphics_quality","balanced");set_meta("grass_quality",0);set_meta("view_distance",220.0)
 if not Profile.has_nick():Profile.create_nick("CoastPatch3")
 root.get_node("Session").set_game_mode("explore")
 world=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
 await frames(3)
 Engine.max_fps=0
 DisplayServer.window_set_size(Vector2i(1280,720));root.size=Vector2i(1280,720);root.content_scale_size=root.size
 world.player.set_physics_process(false)
 world.atmosphere.set_time_of_day(12.0);world.atmosphere.set_process(false);world.atmosphere.cycle_enabled=false
 hide_ui(world)
 world.camera_rig.set_process(false);world.camera_rig.set_physics_process(false)
 world.grass.enabled=false
 world.forest.set_aerial_view(true);world.settlements.set_aerial_view(true);world.world_props.set_aerial_view(true)
 camera=Camera3D.new();camera.far=2500;camera.fov=64;world.add_child(camera);camera.make_current()
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
 await photo("01-ilha-contorno-irregular",Vector3(420,420,520),Vector3(0,4,0))
 var edge:=Vector2.from_angle(-.42)*Coast.radius(-.42)
 var outward:=edge.normalized()
 await photo("02-enseada-natural",Vector3(edge.x+outward.x*100,55,edge.y+outward.y*100),Vector3(edge.x*.86,3,edge.y*.86))
 for i in 2048:
  if world.match_ui.minimap.is_map_ready():break
  world.match_ui.minimap._build_rows(16)
 assert(world.match_ui.minimap.is_map_ready())
 world.match_ui.minimap._texture.get_image().save_png(OUT+"/03-minimapa-costa.png")
 print("COAST_PATCH3_RENDERER ",RenderingServer.get_video_adapter_name())
 world.queue_free();await frames(2);quit()
