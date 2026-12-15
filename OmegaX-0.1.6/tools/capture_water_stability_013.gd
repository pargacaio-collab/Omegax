extends SceneTree
## Real GL game scene; camera/time fixtures plus 10 Hz authority samples.
const Profile=preload("res://scripts/profile_009.gd")
const Coast=preload("res://scripts/coastline_012.gd")
const OUT="res://docs/validacao-013/render-stability"
var world:Node3D
var camera:Camera3D
func _initialize()->void:call_deferred("run")
func frames(count:int)->void:
 for _i in count:await process_frame
 await RenderingServer.frame_post_draw
func hide_ui(node:Node)->void:
 if node is CanvasLayer:node.visible=false
 for child in node.get_children():hide_ui(child)
func run()->void:
 root.size=Vector2i(1280,720);root.content_scale_size=root.size
 DisplayServer.window_set_size(root.size)
 set_meta("graphics_quality","economy");set_meta("grass_quality",0)
 if not Profile.has_nick():Profile.create_nick("WaterStability013")
 root.get_node("Session").set_game_mode("battle_royale")
 world=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
 await frames(4);Engine.max_fps=60
 world.player.set_physics_process(false);world.player.hide();hide_ui(world)
 world.battle.set_process(false);world.online_world.set_process(false)
 world.flight.set_process(false);world.flight.set_physics_process(false);world.flight.hide()
 world.zombie_world.set_process(false)
 world.camera_rig.set_process(false);world.camera_rig.set_physics_process(false)
 world.atmosphere.set_process(false);world.atmosphere.set_cycle_enabled(false)
 camera=Camera3D.new();camera.near=0.04;camera.far=2400;camera.fov=64;world.add_child(camera);camera.make_current()
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
 var max_seam:=0.0
 var max_after:=0.0
 var worst_angle:=0.0
 var segment:=0
 var ocean:MeshInstance3D=world.world_environment.get_node("HorizonOcean")
 var vertices:PackedVector3Array=ocean.mesh.get_faces()
 for index in 4096:
  var angle:=float(index)*TAU/4096.0
  var edge:=Vector2.from_angle(angle)*Coast.radius(angle)
  var terrain_height:float=world.terrain.get_height(edge.x,edge.y)
  var old_gap:=absf(terrain_height-Coast.OCEAN_Y)
  if old_gap>max_seam:max_seam=old_gap;worst_angle=angle
  while segment+1<world.world_environment._ocean_boundary_angles.size() and world.world_environment._ocean_boundary_angles[segment+1]<=angle:segment+=1
  for offset in [0,3]:
   var at:int=segment*6+int(offset)
   var a:=Vector2(vertices[at].x,vertices[at].z)
   var b:=Vector2(vertices[at+1].x,vertices[at+1].z)
   var c:=Vector2(vertices[at+2].x,vertices[at+2].z)
   var denominator:=(b-a).cross(c-a)
   var u:=(edge-a).cross(c-a)/denominator
   var v:=(b-a).cross(edge-a)/denominator
   if u>=-0.0001 and v>=-0.0001 and u+v<=1.0001:
    var height:=vertices[at].y+(vertices[at+1].y-vertices[at].y)*u+(vertices[at+2].y-vertices[at].y)*v
    max_after=maxf(max_after,absf(terrain_height-height))
 print("SHORE_GAP_PROBE old=",max_seam," new=",max_after)
 assert(max_after<0.015,"Shore apron must meet triangulated ground within 1.5 centimetres")
 world.atmosphere.set_time_of_day(12)
 var worst_direction:=Vector2.from_angle(worst_angle)
 var worst_edge:=worst_direction*Coast.radius(worst_angle)
 camera.global_position=Vector3(worst_edge.x,worst_direction.length()*0.2,worst_edge.y)-Vector3(worst_direction.x,0,worst_direction.y)*4.0
 camera.look_at(Vector3(worst_edge.x,Coast.OCEAN_Y,worst_edge.y))
 var connected_mesh:Mesh=ocean.mesh
 var old_plane:=PlaneMesh.new();old_plane.size=Vector2(24000,24000)
 ocean.mesh=old_plane;ocean.position.y=Coast.OCEAN_Y
 await frames(2);root.get_texture().get_image().save_png(OUT+"/seam-before-flat-plane.png")
 ocean.mesh=connected_mesh;ocean.position.y=0
 await frames(2);root.get_texture().get_image().save_png(OUT+"/seam-after-connected-ocean.png")
 var transforms:Array=[]
 for hour in [12.0,23.0]:
  world.atmosphere.set_time_of_day(hour)
  world.storm_presentation.apply_snapshot({"active":false,"state":"FINISHED"})
  var caption:="day" if hour==12.0 else "night"
  for step in 36:
   var angle:=-0.42+float(step)*0.0015
   var direction:=Vector2.from_angle(angle)
   var edge:=direction*Coast.radius(angle)
   var tangent:=Vector2(-direction.y,direction.x)
   var location:=edge-direction*6.0+tangent*float(step)*0.025
   world.player.global_position=Vector3(location.x,world.terrain.get_height(location.x,location.y),location.y)
   camera.global_position=world.player.global_position+Vector3.UP*1.7
   var aim:=(direction*0.75+tangent*0.8).rotated(float(step)*0.006)
   camera.look_at(camera.global_position+Vector3(aim.x,-0.12,aim.y)*25)
   world.world_environment._process(.3)
   await frames(1)
   if true:
    root.get_texture().get_image().save_png(OUT+"/shore-"+caption+"-%02d.png"%step)
 world.atmosphere.set_time_of_day(21.0)
 camera.global_position=Vector3(360,10,0);world.player.global_position=camera.global_position
 world.storm_presentation.set_process(false)
 var previous:=Vector3.ZERO
 var maximum_step:=0.0
 for step in 72:
  if step%6==0:
   var sample:=float(step)/60.0
   world.storm_presentation.apply_snapshot({"active":true,"state":"SHRINKING","center":[sample*2.0,0],"current_radius":405.0-sample*8.0})
   world.storm_presentation.set_process(false)
  world.storm_presentation._process(1.0/60.0)
  camera.global_position.z=float(step)*0.05
  camera.look_at(Vector3(405,28,float(step)*0.3))
  await frames(1)
  var transform:=Vector3(world.storm_presentation._wall.position.x,world.storm_presentation._wall.scale.x,0)
  if step>0:maximum_step=maxf(maximum_step,transform.distance_to(previous))
  previous=transform
  transforms.append([step,transform.x,transform.y])
  if true:root.get_texture().get_image().save_png(OUT+"/wall-%02d.png"%step)
 var rain=world.get("storm_rain")
 if is_instance_valid(rain):
  var rain_state:={"enabled":true,"active":true,"state":"SHRINKING","center":[0,0],"current_radius":400.0}
  rain.apply_snapshot(rain_state);rain.set_process(false)
  world.player.global_position=Vector3(450,10,0);camera.global_position=world.player.global_position;camera.look_at(Vector3(405,18,0))
  rain._process(1.0);await frames(3)
  root.get_texture().get_image().save_png(OUT+"/rain-outside.png")
  assert(rain.visible and rain.exposure>0.99,"Outside storm shows purple rain")
  world.player.global_position=Vector3(360,10,0);camera.global_position=world.player.global_position;camera.look_at(Vector3(405,18,0))
  rain._process(1.0);await frames(3)
  root.get_texture().get_image().save_png(OUT+"/rain-safe.png")
  assert(not rain.visible and rain.exposure==0.0,"Safe circle clears rain")
 var report:={"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_video_adapter_name(),"fixture":"Real main.tscn, moving camera + yaw at day/night coast, 10 Hz shrinking-wall snapshots","baseline_max_analytic_coast_height_gap_m":max_seam,"connected_ocean_max_coast_height_gap_m":max_after,"max_wall_transform_step_m_per_60hz_frame":maximum_step,"wall_samples":transforms,"camera_near":camera.near,"camera_far":camera.far,"ocean_connected_mesh_triangles":world.world_environment.get_node("HorizonOcean").mesh.get_faces().size()/3}
 var file:=FileAccess.open(OUT+"/validation.json",FileAccess.WRITE);file.store_string(JSON.stringify(report,"  "));file.close()
 print("WATER_STABILITY_013 ",JSON.stringify(report))
 world.queue_free();await frames(3);quit()
