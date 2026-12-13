extends SceneTree
## Prévia real pelo renderizador de compatibilidade, sem montagem de imagens.
const Terrain=preload("res://scripts/terrain.gd")
const WorldVisual=preload("res://scripts/world_environment_012.gd")
const Models=preload("res://scripts/flight_models_012.gd")
const Avatar=preload("res://scripts/skin_avatar.gd")
class Atmosphere extends Node:
 var daylight:=1.0
 func get_daylight() -> float:return daylight
 func get_sun_direction() -> Vector3:return Vector3(.3,.7,.4)
class World extends Node3D:
 var terrain:Node3D
 var player:Node3D
 var atmosphere:Node
var scene:World
var camera:Camera3D
var sun:DirectionalLight3D
var environment:WorldEnvironment
func _initialize() -> void:call_deferred("run")
func wait_render() -> void:
 for _i in 12:await process_frame
 await RenderingServer.frame_post_draw
func save(name:String) -> void:
 await wait_render()
 root.get_texture().get_image().save_png("/tmp/omega012-flight-render/"+name+".png")
 print("CAPTURE ",name)
func fresh() -> void:
 if is_instance_valid(scene):
  scene.queue_free();await process_frame
 scene=World.new();root.add_child(scene)
 scene.player=Node3D.new();scene.add_child(scene.player)
 scene.atmosphere=Atmosphere.new();scene.add_child(scene.atmosphere)
 environment=WorldEnvironment.new();scene.add_child(environment)
 var env:=Environment.new();env.background_mode=Environment.BG_SKY
 var sky:=Sky.new();var mat:=ProceduralSkyMaterial.new()
 mat.sky_top_color=Color("2C5F9A");mat.sky_horizon_color=Color("A8BED0")
 mat.ground_horizon_color=Color("A8BED0");mat.ground_bottom_color=Color("1B293F")
 sky.sky_material=mat;env.sky=sky
 env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
 env.ambient_light_color=Color("BCC6E2");env.ambient_light_energy=.65
 env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
 environment.environment=env
 sun=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-42,-30,0);sun.light_energy=1.4;sun.shadow_enabled=true;sun.directional_shadow_max_distance=180;scene.add_child(sun)
 camera=Camera3D.new();camera.far=1800;camera.fov=58;scene.add_child(camera);camera.make_current()
func label(at:Vector3,text:String) -> void:
 var node:=Label3D.new();node.text=text;node.position=at
 node.font_size=38;node.pixel_size=.006;node.billboard=BaseMaterial3D.BILLBOARD_ENABLED
 node.modulate=Color("FFD189");scene.add_child(node)
func run() -> void:
 root.size=Vector2i(1280,720)
 DirAccess.make_dir_recursive_absolute("/tmp/omega012-flight-render")
 await fresh()
 scene.terrain=Terrain.new();scene.add_child(scene.terrain)
 var grass:=StandardMaterial3D.new();grass.albedo_color=Color("547944");grass.roughness=1
 scene.terrain.setup(grass)
 scene.player.position=Vector3(276,26,276)
 var world:=WorldVisual.new();scene.add_child(world);world.configure(scene)
 world.apply_state([{"id":1,"position":[265,scene.terrain.get_height(265,257),257],"state":"healthy"},{"id":2,"position":[248,scene.terrain.get_height(248,276),276],"state":"burning"},{"id":3,"position":[247,scene.terrain.get_height(247,251),251],"state":"charred"}])
 var ship:=Models.ship();ship.position=Vector3(251,37,247);ship.rotation.y=-.3;scene.add_child(ship)
 var hero:=Avatar.new();hero.set_skin("kuro");hero.position=Vector3(277,23,276);hero.rotation.y=.6;scene.add_child(hero);hero.set_air_pose("glide")
 var glider:=Models.glider();hero.add_child(glider);glider.position.y=2.3
 camera.position=Vector3(335,65,339);camera.look_at(Vector3(270,18,267))
 await save("01-nave-planador-oceano-figueiras-dia")
 scene.atmosphere.daylight=.1;sun.light_energy=.12
 environment.environment.ambient_light_energy=.25
 environment.environment.ambient_light_color=Color("686CBA")
 await create_timer(.3).timeout
 await save("02-oceano-figueiras-noite")
 await fresh()
 var platform:=MeshInstance3D.new();var mesh:=BoxMesh.new();mesh.size=Vector3(23,.1,4)
 platform.mesh=mesh;platform.position.y=-.3
 var material:=StandardMaterial3D.new();material.albedo_color=Color("292A40");mesh.material=material;scene.add_child(platform)
 var avatars:Array=[]
 var names:=["Mr. Shadow","Tuneco","Martin","Kuro","Maino"]
 var ids:=["mr_shadow","tuneco","martin","kuro","maino"]
 for index in 5:
  var avatar:=Avatar.new();avatar.set_skin(ids[index]);avatar.position.x=(index-2)*3.4;scene.add_child(avatar);avatar.set_air_pose("fall")
  avatars.append(avatar);label(Vector3(avatar.position.x,-.12,.5),names[index])
 camera.position=Vector3(0,2.9,14.7);camera.look_at(Vector3(0,1.05,0))
 await create_timer(.65).timeout
 await save("03-cinco-skins-queda-livre")
 for avatar in avatars:
  avatar.set_air_pose("glide")
  var grav:=Models.glider();avatar.add_child(grav);grav.position.y=2.3
 await create_timer(.7).timeout
 await save("04-cinco-skins-planagem")
 scene.queue_free();await process_frame;await create_timer(.4).timeout
 quit()
