extends SceneTree
## Revisão real do litoral; câmera e horário são fixtures, não uma partida completa.
const Profile=preload("res://scripts/profile_009.gd")
const Coast=preload("res://scripts/coastline_012.gd")
const OUT="res://docs/validacao-patch4-012/coast"
var world:Node3D
var camera:Camera3D
func _initialize()->void:call_deferred("run")
func frames(n:int=5)->void:
 for i in n:await process_frame
 await RenderingServer.frame_post_draw
func hide_ui(node:Node)->void:
 if node is CanvasLayer:node.visible=false
 for child in node.get_children():hide_ui(child)
func photo(name:String,at:Vector3,target:Vector3)->void:
 camera.global_position=at;camera.look_at(target)
 await frames(10)
 var result:=root.get_texture().get_image().save_png(OUT+"/"+name+".png")
 print("COAST_PATCH4_GL ",name," result=",result)
 assert(result==OK)
func run()->void:
 root.size=Vector2i(1280,720)
 set_meta("graphics_quality","balanced");set_meta("grass_quality",0);set_meta("view_distance",220.0)
 if not Profile.has_nick():Profile.create_nick("CoastPatch4")
 root.get_node("Session").set_game_mode("explore")
 world=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
 await frames(3)
 Engine.max_fps=0
 DisplayServer.window_set_size(Vector2i(1280,720));root.size=Vector2i(1280,720);root.content_scale_size=root.size
 world.player.set_physics_process(false)
 world.atmosphere.set_process(false);world.atmosphere.cycle_enabled=false
 hide_ui(world)
 world.camera_rig.set_process(false);world.camera_rig.set_physics_process(false)
 world.grass.enabled=false
 world.forest.set_aerial_view(true);world.settlements.set_aerial_view(true);world.world_props.set_aerial_view(true)
 camera=Camera3D.new();camera.far=2600;camera.fov=64;world.add_child(camera);camera.make_current()
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
 for time in [12.0,23.0]:
  world.atmosphere.set_time_of_day(time)
  await frames(3)
  world.world_environment._process(.3)
  var caption:="dia" if time==12.0 else "noite"
  var direction:=Vector2.from_angle(-.42)
  var edge:=direction*Coast.radius(-.42)
  await photo("01-enseada-"+caption,Vector3(edge.x+direction.x*70,38,edge.y+direction.y*70),Vector3(edge.x*.91,1,edge.y*.91))
  var inland:=edge-direction*8.0
  var height:float=world.terrain.get_height(inland.x,inland.y)
  var center:=Vector3(inland.x,height+1.7,inland.y)
  var tangent:=Vector2(-direction.y,direction.x)
  await photo("02-margem-frente-"+caption,center,center+Vector3(tangent.x,-.15,tangent.y)*30)
  var turned:=center+Vector3(tangent.x,0,tangent.y)*2.0
  await photo("03-margem-rotacao-"+caption,turned,turned+Vector3(direction.x,-.10,direction.y)*30)
 print("COAST_PATCH4_RENDERER ",RenderingServer.get_video_adapter_name())
 world.queue_free();await create_timer(.2).timeout;await frames(3);quit()
