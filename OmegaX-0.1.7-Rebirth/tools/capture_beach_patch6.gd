extends SceneTree
const Profile=preload("res://scripts/profile_009.gd")
const Coast=preload("res://scripts/coastline_012.gd")
func _initialize()->void:call_deferred("run")
func frames(n:int)->void:
 for _i in n:await process_frame
 await RenderingServer.frame_post_draw
func run()->void:
 root.size=Vector2i(1280,720);root.content_scale_size=root.size
 set_meta("graphics_quality","balanced");set_meta("grass_quality",3)
 if not Profile.has_nick():Profile.create_nick("BeachPatch6")
 root.get_node("Session").set_game_mode("explore")
 var world:Node3D=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
 await frames(3);Engine.max_fps=0
 DisplayServer.window_set_size(Vector2i(1280,720));root.size=Vector2i(1280,720);root.content_scale_size=root.size
 world.player.set_physics_process(false);world.zombie_world.set_process(false)
 world.atmosphere.set_process(false);world.atmosphere.cycle_enabled=false;world.atmosphere.set_time_of_day(12.0)
 world.camera_rig.set_process(false);world.camera_rig.set_physics_process(false)
 world.player.hide();world.get_node("HUD").visible=false
 var camera:=Camera3D.new();camera.far=2400;camera.fov=64;world.add_child(camera);camera.make_current()
 var output:="res://docs/validacao-patch6-012/beach";DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
 for angle in [0.0,1.28]:
  var direction:=Vector2.from_angle(angle)
  var at:=direction*(Coast.radius(angle)-28.0)
  var point:=Vector3(at.x,world.terrain.get_height(at.x,at.y),at.y)
  world.player.global_position=point
  world.grass.set_aerial_view(false);world.grass._refresh()
  while world.grass.get_pending_chunk_count()>0:world.grass._refresh()
  world.grass.set_physics_process(false)
  var tangent:=Vector3(-direction.y,0,direction.x)
  camera.global_position=point+tangent*15.0+Vector3(direction.x,0,direction.y)*10.0+Vector3.UP*13.0
  camera.look_at(point-Vector3(direction.x,0,direction.y)*18.0)
  await frames(15)
  var filename:="01-praia-sem-grama" if angle==0.0 else "02-enseada-sem-grama"
  assert(root.get_texture().get_image().save_png(output+"/"+filename+".png")==OK)
  print("BEACH_PATCH6_GL ",filename)
 world.queue_free();await create_timer(.2).timeout;await frames(3);quit()
