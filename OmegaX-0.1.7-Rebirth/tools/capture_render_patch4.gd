extends SceneTree
## Comparação GL pelo jogo real; poses de câmera são uma bancada de reprodução.
const OUTPUT := "res://docs/validacao-patch4-012/render"
const Profile=preload("res://scripts/profile_009.gd")
var world: Node3D
var lens: Camera3D
func _initialize()->void:call_deferred("run")
func frames(n:int=8)->void:
 for i in n:await process_frame
 await RenderingServer.frame_post_draw
func capture(name:String)->void:
 await frames()
 var code:=root.get_texture().get_image().save_png(OUTPUT+"/"+name+".png")
 print("PATCH4_RENDER_GL ",name," result=",code," far=",lens.far)
 assert(code==OK)
func hide_ui(node:Node)->void:
 if node is CanvasLayer:node.visible=false
 for child in node.get_children():hide_ui(child)
func run()->void:
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
 root.size=Vector2i(1280,720);root.content_scale_size=root.size
 DisplayServer.window_set_size(root.size)
 DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
 set_meta("graphics_quality","economy");set_meta("grass_quality",0);set_meta("view_distance",120.0)
 if not Profile.has_nick():Profile.create_nick("RenderPatch4")
 root.get_node("Session").set_game_mode("battle_royale")
 world=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
 await frames(3)
 if not is_instance_valid(world.battle):
  quit(1)
  return
 Engine.max_fps=0;root.scaling_3d_scale=1.0
 world.battle.set_process(false);world.player.set_physics_process(false)
 world.flight.set_process(false);world.flight.set_physics_process(false)
 world.flight.hide();world.player.hide();hide_ui(world)
 world.camera_rig.set_process(false);world.camera_rig.set_physics_process(false)
 world.player.set_flight_state("ground",world.player.global_position)
 world.camera_rig.set_transport_target(null,false)
 lens=world.camera_rig.camera
 # A mola física reposiciona filhos mesmo quando o script do rig está parado.
 # Isolar somente a transformação de reprodução, preservando a lente real.
 lens.reparent(world)
 world.online_world.set_process(false)
 lens.make_current()
 world.atmosphere.set_process(false);world.atmosphere.set_cycle_enabled(false)
 world.atmosphere.set_time_of_day(12)
 world.storm_presentation.hide()
 lens.global_position=Vector3(0,85,0)
 var cloud:=Transform3D(Basis.IDENTITY,Vector3(-225.0,113.0,-225.0)) # 0.2.1: sem nuvens 3D; mesmo alvo alto
 lens.look_at(cloud.origin)
 print("CLIP_PROBE ",lens.global_position," cloud=",cloud.origin," dir=",-lens.global_basis.z," cloudsvisible=",world.atmosphere.is_visible_in_tree())
 lens.far=120
 await capture("01-nuvem-cortada-plano-antigo")
 world.camera_rig.ensure_world_clip()
 await capture("02-nuvem-frontal-corrigida")
 world.atmosphere.set_time_of_day(21)
 world.storm_presentation.apply_snapshot({"active":true,"state":"WARNING","center":[0,0],"current_radius":405.0})
 # Piso/casas não interferem na comprovação da parede distante.
 for node in [world.terrain,world.forest,world.grass,world.settlements,world.world_props,world.world_environment]:node.hide()
 lens.global_position=Vector3(0,25,0)
 lens.look_at(Vector3(0,55,-405))
 lens.far=120
 await capture("03-tempestade-cortada-plano-antigo")
 world.camera_rig.ensure_world_clip()
 await capture("04-tempestade-frontal-corrigida")
 lens.look_at(Vector3(405,55,0))
 await capture("05-tempestade-lateral-corrigida")
 lens.look_at(Vector3(0,55,405))
 await capture("06-tempestade-oposta-corrigida")
 print("PATCH4_RENDER_DRIVER ",RenderingServer.get_video_adapter_name())
 world.queue_free();await frames(3);await create_timer(.2).timeout
 quit()
