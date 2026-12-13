extends SceneTree
## Captura dos recursos reais no renderizador Compatibility; não altera o jogo.
const Models=preload("res://scripts/flight_models_012.gd")
const Avatar=preload("res://scripts/skin_avatar.gd")
var scene:Node3D
var camera:Camera3D
func _initialize()->void:call_deferred("run")
func capture(file:String)->void:
 for i in 16:await process_frame
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png("/tmp/omega014-models/"+file+".png")
 print("MODEL_CAPTURE ",file)
func run()->void:
 root.size=Vector2i(1280,720)
 DirAccess.make_dir_recursive_absolute("/tmp/omega014-models")
 scene=Node3D.new();root.add_child(scene)
 var world:=WorldEnvironment.new();var env:=Environment.new()
 env.background_mode=Environment.BG_COLOR;env.background_color=Color("101927")
 env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
 env.ambient_light_color=Color("BAC8E0");env.ambient_light_energy=.8
 env.tonemap_mode=Environment.TONE_MAPPER_FILMIC;world.environment=env;scene.add_child(world)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-38,-30,0);sun.light_energy=1.6;scene.add_child(sun)
 camera=Camera3D.new();camera.far=200;camera.fov=48;scene.add_child(camera);camera.make_current()
 var ship:=Models.ship();scene.add_child(ship)
 camera.position=Vector3(23,15,-28);camera.look_at(Vector3(0,0,-1))
 await capture("01-nave-frente")
 camera.position=Vector3(-23,12,29);camera.look_at(Vector3(0,0,-1))
 await capture("02-nave-motores")
 ship.queue_free();await process_frame
 for index in 5:
  var avatar:=Avatar.new();avatar.set_skin(["mr_shadow","tuneco","martin","kuro","maino"][index]);avatar.position.x=(index-2)*4.0
  scene.add_child(avatar);avatar.set_air_pose("glide")
  var glider:=Models.glider();avatar.add_child(glider);glider.position.y=2.3
 camera.position=Vector3(0,3.4,19.2);camera.look_at(Vector3(0,1.55,0))
 await create_timer(.8).timeout
 await capture("03-cinco-skins-planador")
 scene.queue_free();await process_frame
 quit()
