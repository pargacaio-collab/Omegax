extends SceneTree
const Authority = preload("res://scripts/stage_authority_011.gd")
const Presentation = preload("res://scripts/loot_world_011.gd")
const OUT := "res://docs/validacao-015-p2/chests"
var label: Label
var view: Node3D
var trace: Array = []
func _initialize() -> void: call_deferred("run")
func capture(file_name: String, caption: String) -> void:
 label.text = "Omega X 0.1.5 | Baú místico | " + caption
 for _i in 8: await process_frame
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(OUT+"/"+file_name+".png")
 var poses := []
 for id in view._drops:
  var at: Vector3 = view._drops[id].position
  poses.append({"id":id,"item":view._drop_data[id].item,"position":[at.x,at.y,at.z]})
 trace.append({"frame":file_name,"moving":view._moving_drops.size(),"models":poses})
 print("CHEST_CAPTURE ",file_name)
func run() -> void:
 DirAccess.make_dir_recursive_absolute(OUT)
 root.size=Vector2i(1280,720);root.content_scale_size=Vector2i.ZERO
 var world:=Node3D.new();root.add_child(world)
 var env:=Environment.new();env.background_mode=Environment.BG_COLOR;env.background_color=Color("15132b");env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color("c5bee6");env.ambient_light_energy=.55
 var environment:=WorldEnvironment.new();environment.environment=env;world.add_child(environment)
 var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-45,150,0);light.light_energy=1.5;world.add_child(light)
 var ground:=MeshInstance3D.new();var plane:=PlaneMesh.new();plane.size=Vector2(12,12);ground.mesh=plane
 var mat:=StandardMaterial3D.new();mat.albedo_color=Color("363847");mat.roughness=.9;ground.material_override=mat;world.add_child(ground)
 var camera:=Camera3D.new();camera.position=Vector3(3.3,2.9,-4.9);camera.fov=49;world.add_child(camera);camera.look_at(Vector3(0,.65,0));camera.make_current()
 var viewer:=Node3D.new();world.add_child(viewer)
 view=Presentation.new();world.add_child(view);view.configure(null,viewer);view.set_process(false)
 var stage:=Authority.new();stage.configure(1515,"battle_royale",[Vector3.ZERO],func(_x,_z):return 0.0);stage.ensure_player(1,{"alive":true,"health":100,"shield":0,"position":Vector3(0,0,-2)})
 var canvas:=Control.new();root.add_child(canvas);label=Label.new();label.position=Vector2(28,24);label.add_theme_font_size_override("font_size",24);canvas.add_child(label)
 view.apply_state(stage.snapshot(1));await capture("01-fechado","fechado")
 var opened:Dictionary=stage.action(1,{"type":"open_chest","id":1},0.0)
 view.play_event(opened.events[0]);view.apply_state(stage.snapshot(1));view._process(.34)
 await capture("02-energia-lancamento","0,34s — energia e lançamento")
 view._process(.25);await capture("03-arco","0,59s — ápice do arco")
 view._process(.65);await capture("04-repouso","1,24s — loot em repouso")
 var f:=FileAccess.open(OUT+"/native-render.json",FileAccess.WRITE);f.store_string(JSON.stringify({"engine":Engine.get_version_info().string,"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"frames":trace,"physics":"same authoritative ballistic fields as live game","mobile_fps_measured":false},"\t"));f.close()
 world.queue_free();canvas.queue_free();await process_frame;quit()
