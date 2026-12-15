extends SceneTree
## Exercita a lente real da cena; não confunde plano de corte com LOD de objetos.
const Profile = preload("res://scripts/profile_009.gd")
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool,label: String) -> void:
 checks += 1
 if not ok: failures += 1; push_error(label)
func run() -> void:
 root.size = Vector2i(1280,720)
 set_meta("graphics_quality","economy");set_meta("grass_quality",0);set_meta("view_distance",120.0)
 if not Profile.has_nick(): Profile.create_nick("RenderClip")
 root.get_node("Session").set_game_mode("battle_royale")
 var world: Node3D = load("res://scenes/main.tscn").instantiate()
 root.add_child(world);current_scene=world
 await process_frame
 world.battle.set_process(false);world.player.set_physics_process(false)
 world.flight.set_process(false);world.flight.set_physics_process(false)
 world.camera_rig.set_process(false);world.camera_rig.set_physics_process(false)
 world.player.set_flight_state("ground",world.player.global_position)
 world.camera_rig.set_transport_target(null,false)
 var camera: Camera3D = world.camera_rig.camera
 check(camera.far >= 2400.0,"Lente da cena pronta não usa o limite de120m dos objetos")
 check(is_equal_approx(world.forest.far_distance,120.0),"Orçamento de distância dos objetos foi preservado em120m")
 var old_clipped := 0
 var cloud_checks := 0
 for first_person in [false,true]:
  world.camera_rig.set_first_person(first_person)
  camera.global_position=Vector3(0,2,0)
  # 0.2.1: sem nuvens 3D; os mesmos alvos altos e distantes (onde ficavam) continuam no frustum.
  var far_targets: Array[Transform3D] = []
  for index in 8:
   var angle := float(index)*TAU/8.0+0.35
   far_targets.append(Transform3D(Basis.IDENTITY,Vector3(cos(angle)*290.0,117.0,sin(angle)*290.0)))
  for transform: Transform3D in far_targets:
   camera.look_at(transform.origin)
   camera.far=120.0
   if not camera.is_position_in_frustum(transform.origin):old_clipped+=1
   world.camera_rig.ensure_world_clip()
   check(camera.is_position_in_frustum(transform.origin),"Alvo alto e distante à frente permanece no frustum em primeira/terceira pessoa")
   cloud_checks+=1
  for yaw in 12:
   for height in [30.0,150.0,400.0]:
    var at:=Vector3(cos(float(yaw)*TAU/12.0)*405.0,height,sin(float(yaw)*TAU/12.0)*405.0)
    camera.look_at(at)
    check(camera.is_position_in_frustum(at),"Parede da tempestade permanece no frustum em toda direção/inclinação")
 check(old_clipped==cloud_checks,"Reprodução: a antiga lente120m cortava os alvos distantes testados")
 check(FileAccess.get_file_as_string("res://shaders/storm_wall_012.gdshader").contains("depth_draw_never"),"Parede translúcida não cria uma barreira de profundidade")
 world.queue_free();await process_frame;await create_timer(.2).timeout
 print("RenderClipPatch4: ",checks-failures,"/",checks," old_clipped=",old_clipped)
 quit(1 if failures else 0)
