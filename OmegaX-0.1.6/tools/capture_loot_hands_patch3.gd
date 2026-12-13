extends SceneTree
## Fixtures de apresentação na cena real. Não representam combate humano.
const Profile=preload("res://scripts/profile_009.gd")
const OUTPUT="res://docs/validacao-patch3-012/loot"
var world:Node3D
func _initialize()->void:call_deferred("run")
func frames(n:int=12)->void:
 for _i in n:await process_frame
 await RenderingServer.frame_post_draw
func capture(name:String)->void:
 await frames()
 var saved:=root.get_texture().get_image().save_png(OUTPUT+"/"+name+".png")
 assert(saved==OK)
 print("LOOT_PATCH3_GL ",name," firstperson=",world.camera_rig.is_first_person()," skin=",world.online_world._view_gun.get_cosmetics().skin)
func run()->void:
 root.size=Vector2i(1280,720);root.content_scale_size=root.size
 DisplayServer.window_set_size(root.size)
 DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
 set_meta("graphics_quality","economy");set_meta("grass_quality",0);set_meta("view_distance",200.0)
 if not Profile.has_nick():Profile.create_nick("LootPatch3")
 root.get_node("Session").set_game_mode("zombies")
 world=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
 await frames(4)
 DisplayServer.window_set_size(Vector2i(1280,720));root.size=Vector2i(1280,720);root.content_scale_size=root.size
 world.atmosphere.set_time_of_day(12);world.atmosphere.set_process(false)
 world.zombie_world.set_process(false)
 if is_instance_valid(world.zombie_world._presentation):world.zombie_world._presentation.hide()
 world.player.set_physics_process(false);world.controls.set_input_blocked(true)
 world.camera_rig.set_first_person(true)
 world.camera_rig._target_yaw=0
 world.camera_rig._target_pitch=-.40
 world.online_world.select_weapon("rifle")
 var stage:Node=world.stage_one
 var origin:Vector3=world.player.global_position+Vector3(0,2,-3)
 for index in 12:
  var point:=origin+Vector3(float(index%4)*.5-.75,0,float(index/4)*.5)
  stage.authority.on_zombie_killed({"id":index+100,"position":[point.x,point.y,point.z]},"rifle")
 stage.publish_external_state()
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
 for skin in ["kuro","tuneco"]:
  world.online_world.set_cosmetics({"skin":skin,"wrap":"classic","melee":"classic"})
  await create_timer(.8).timeout
  for _i in 300:
   if world.match_ui.minimap.is_map_ready():break
   world.match_ui.minimap._build_rows(8)
  await capture("01-maos-e-loot-"+skin)
 # Mesmo widget de feed usado por BR; o resto do mundo permanece parado.
 root.get_node("Session").set_game_mode("battle_royale")
 world.match_ui._place()
 for pair in [["ViniX","Dark7"],["GhostBR","LuanFPS"],["Kuro99","WolfX"]]:
  world.match_ui._on_feed({"kind":"kill","killer":pair[0],"victim":pair[1]})
 await capture("02-feed-br-discreto")
 print("LOOT_PATCH3_GL_RENDERER ",RenderingServer.get_video_adapter_name()," drops=",stage.authority.drops.size())
 world.queue_free();await frames(2);quit()
