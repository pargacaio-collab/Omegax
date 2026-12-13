extends SceneTree
const Avatar=preload("res://scripts/skin_avatar.gd")
const Catalog=preload("res://scripts/cosmetic_catalog.gd")
const Models=preload("res://scripts/flight_models_012.gd")
const Items=preload("res://scripts/item_models_011.gd")
const OUT="res://docs/validacao-015-p2/rig/"
var scene:Node3D
var camera:Camera3D
var actors:Array[SkinAvatar]=[]
var mode_label:Label
func _initialize()->void:call_deferred("run")
func tick(a:SkinAvatar,seconds:float)->void:
 for f in maxi(1,ceili(seconds*60)):
  a.animation_player.advance(1./60);a._process(1./60)
func make_actors(spacing:float=1.2)->void:
 for a in actors:a.free()
 actors.clear()
 for i in 5:
  var a:=Avatar.new();a.set_skin(str(Catalog.SKINS[i].id));scene.add_child(a);a.position.x=(i-2)*spacing;a.rotation.y=-.16;a.set_process(false);a.animation_player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL;actors.append(a)
func save(file:String,text:String)->void:
 mode_label.text="Omega X 0.1.5 | "+text
 for f in 4:await process_frame
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(OUT+file+".png")
 print("RIG_CAPTURE ",file)
func run()->void:
 DirAccess.make_dir_recursive_absolute(OUT)
 root.size=Vector2i(1600,800);root.content_scale_size=Vector2i.ZERO
 scene=Node3D.new();root.add_child(scene)
 var env:=Environment.new();env.background_mode=Environment.BG_COLOR;env.background_color=Color("182331");env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color("C6D8EB");env.ambient_light_energy=.8
 var we:=WorldEnvironment.new();we.environment=env;scene.add_child(we)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-35,145,0);sun.light_energy=1.25;scene.add_child(sun)
 camera=Camera3D.new();camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.size=3.;camera.position=Vector3(0,1.3,-8);scene.add_child(camera);camera.look_at(Vector3(0,1.3,0));camera.make_current()
 mode_label=Label.new();mode_label.position=Vector2(20,15);mode_label.add_theme_font_size_override("font_size",23);root.add_child(mode_label)
 make_actors()
 for a in actors:a.set_preview_pose(true);tick(a,1.5)
 await save("01-poses-personais","Poses pessoais e respiração")
 for a in actors:tick(a,1.8)
 await save("02-idle-segunda-fase","Mudança suave de postura")
 make_actors()
 for a in actors:a.set_ground_motion(true,0,0);a.set_motion(0);a.prepare_ground_jump(.085);tick(a,.05)
 await save("03-pulo-preparacao","Preparação do novo salto")
 for a in actors:a.set_ground_motion(false,5.04,.735);a.set_motion(3,true);tick(a,.12)
 await save("04-pulo-subida","Impulso e subida")
 for a in actors:a.set_ground_motion(false,0,1.44);a.set_motion(3,true);tick(a,.28)
 await save("05-pulo-apice","Ápice físico e recolhimento das pernas")
 for a in actors:a.set_ground_motion(true,0,0);a.set_motion(0);tick(a,.08)
 await save("06-pulo-contato","Contato e amortecimento")
 make_actors()
 for a in actors:a.set_air_pose("glide");a.set_motion(0,true);tick(a,1.5)
 await save("07-planagem-ombros","Costura e articulação contínua dos ombros")
 make_actors(2.6);camera.size=6.0
 for a in actors:
  var g:=Models.glider();a.add_child(g);g.position.y=2.3;a.set_air_pose("glide");a.set_motion(0,true);tick(a,1.5)
 await save("08-planadores","Mãos nos punhos dos cinco planadores")
 camera.size=3.0
 for action in ["mini_shield","large_shield","medkit"]:
  make_actors()
  for a in actors:
   a.set_motion(0,false,true);a.play_action(action,2.0);tick(a,1.05)
   var item:=Items.create_item("big_shield" if action=="large_shield" else action);scene.add_child(item);item.global_transform=a.get_action_item_transform(action);item.set_meta("capture_prop",true);Items.set_consumption_progress(item,"big_shield" if action=="large_shield" else action,.525)
  await save("09-consumo-"+action,"Consumo agachado: "+action)
  for child in scene.get_children():
   if child.has_meta("capture_prop"):child.free()
 scene.free();mode_label.free();quit()
