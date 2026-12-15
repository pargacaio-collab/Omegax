extends SceneTree
const Gun = preload("res://scripts/simple_gun.gd")
const OUTPUT = "res://docs/validacao-patch6-012/hands"
func _initialize() -> void: call_deferred("run")
func run() -> void:
 root.size = Vector2i(1280,720); root.content_scale_size = root.size
 DisplayServer.window_set_size(root.size)
 DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
 var world := Node3D.new(); root.add_child(world)
 var environment := WorldEnvironment.new(); world.add_child(environment)
 environment.environment = Environment.new()
 environment.environment.background_mode = Environment.BG_COLOR
 environment.environment.background_color = Color(.32,.45,.56)
 environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
 environment.environment.ambient_light_color = Color(.85,.9,1)
 environment.environment.ambient_light_energy = .65
 var light := DirectionalLight3D.new(); light.rotation_degrees = Vector3(-35,-25,0); light.light_energy = 1.6; world.add_child(light)
 var camera := Camera3D.new(); camera.near=.025; camera.fov=75; world.add_child(camera); camera.make_current()
 var gun := Gun.new(); camera.add_child(gun); gun.set_viewmodel(true); gun.audio_enabled=false
 var reticle := Label.new(); reticle.text="+"; reticle.position=Vector2(635,347); reticle.add_theme_color_override("font_color",Color.WHITE); root.add_child(reticle)
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
 for skin in Gun.HAND_PALETTES:
  gun.set_skin(skin)
  for weapon in ["rifle", "shotgun"]:
   gun.set_weapon(weapon)
   for i in 3: await process_frame
   await RenderingServer.frame_post_draw
   var file: String = OUTPUT+"/"+skin+"-"+weapon+".png"
   assert(root.get_texture().get_image().save_png(file) == OK)
   print("PATCH6_HANDS_GL ", skin," ",weapon," ",RenderingServer.get_video_adapter_name())
 gun.set_skin("maino")
 for weapon in ["melee","smg","sniper","heavy"]:
  gun.set_weapon(weapon)
  for i in 3: await process_frame
  await RenderingServer.frame_post_draw
  root.get_texture().get_image().save_png(OUTPUT+"/maino-"+weapon+".png")
 gun.set_weapon("rifle"); gun.set_aiming(true)
 for i in 60: gun._process(1.0/60.0)
 for i in 3: await process_frame
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(OUTPUT+"/maino-rifle-ads.png")
 world.queue_free(); await process_frame; quit()
