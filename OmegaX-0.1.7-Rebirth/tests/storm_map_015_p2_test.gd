extends SceneTree
## Real shader pixels, first-zone timing and actual camera/transport bearings.
const Map = preload("res://scripts/minimap_009.gd")
const Compass = preload("res://scripts/navigation_compass_011.gd")
const Presentation = preload("res://scripts/storm_presentation_012.gd")
const Storm = preload("res://network/storm_rules_012.gd")
const OUT := "res://docs/validacao-015-p2/tempestade-mapa"
class FlightFixture extends Node3D:
 var ship: Node3D
class WorldFixture extends Node3D:
 var flight: Node3D
 var player: Node3D
var checks := 0
var failures := 0
var world: WorldFixture
var camera: Camera3D
var player: Node3D
var maps: Array[Control] = []
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
 checks += 1
 if not ok:
  failures += 1
  push_error(label)
func frames() -> void:
 for _frame in 4: await process_frame
 await RenderingServer.frame_post_draw
func snapshot(state: String, radius: float, center: Vector2, next_radius := 44.0) -> Dictionary:
 return {"active":true,"state":state,"phase":1,"center":[center.x,center.y],"current_radius":radius,"next_center":[-10,5],"next_radius":next_radius,"reveal_progress":1.0 if state != "WAITING" else 0.0,"zone_visible":state != "WAITING"}
func make_map(at: Vector2, extent: Vector2, expanded: bool) -> Control:
 var map := Map.new()
 root.add_child(map)
 map.position = at
 map.size = extent
 map.expanded = expanded
 map._player = player
 map._world = world
 map._half_extent = 288.0
 var image := Image.create(8,8,false,Image.FORMAT_RGBA8)
 image.fill(Color.WHITE)
 map._texture = ImageTexture.create_from_image(image)
 map._raster_size = 8
 maps.append(map)
 return map
func run() -> void:
 if DisplayServer.get_name() == "headless":
  # Este teste lê pixels reais da GPU; sem renderizador o quadro nunca é desenhado.
  printerr("Requer renderizador: xvfb-run godot --rendering-driver opengl3 --script " + get_script().resource_path)
  quit(2)
  return
 DirAccess.make_dir_recursive_absolute(OUT)
 root.size = Vector2i(1280,720)
 root.content_scale_size = Vector2i.ZERO
 world = WorldFixture.new(); root.add_child(world)
 world.flight = FlightFixture.new(); world.add_child(world.flight)
 world.flight.ship = Node3D.new(); world.flight.add_child(world.flight.ship)
 player = Node3D.new(); world.add_child(player); world.player = player
 camera = Camera3D.new(); world.add_child(camera); camera.make_current()
 var map := make_map(Vector2(20,36),Vector2(608,650),true)
 var mini := make_map(Vector2(690,80),Vector2(260,290),false)
 var compass := Compass.new(); root.add_child(compass); compass.configure(player,mini)
 compass.position = Vector2(690,20); compass.size=Vector2(400,42)
 var storm := Storm.new(); storm.configure(72); storm.start(0)
 storm.step(0.1,64.9)
 check(storm.state=="WAITING" and not storm.snapshot().zone_visible and storm.snapshot().reveal_progress==0.0,"First circle remains unknown throughout the formation countdown")
 storm.step(0.1,65.0)
 check(storm.state=="WARNING" and storm.snapshot().zone_visible and storm.snapshot().reveal_progress==0.0,"First zone becomes visible exactly after65seconds")
 check(float(storm.snapshot(65.4).reveal_progress)>.49 and float(storm.snapshot(65.4).reveal_progress)<.51,"Authoritative reveal progress begins smoothly, not before the countdown")
 check(float(storm.snapshot(65.8).reveal_progress)>.999,"First reveal completes after0.8seconds")
 var total:float=Storm.DEFAULT_CONFIG.grace_seconds
 for key in ["warnings","shrinks","pauses"]:
  for value in Storm.DEFAULT_CONFIG[key]: total+=float(value)
 check(total<470.0 and total>400.0,"Eight phases now close in under7m50 instead of14minutes")
 for item in maps:
  item.set_storm_state(snapshot("WAITING",150.0,Vector2(-30,20)))
 await frames()
 check(not map._storm_layer.visible and not mini._storm_layer.visible,"No mask or circle appears early on either map")
 root.get_texture().get_image().save_png(OUT+"/01-formacao-sem-circulo.png")
 var wall := Presentation.new(); world.add_child(wall); wall.configure(world)
 var session := root.get_node_or_null("Session")
 if session != null:session.game_mode="battle_royale"
 set_meta("game_mode","battle_royale")
 wall.apply_snapshot(snapshot("WAITING",150.0,Vector2(-30,20)))
 check(not wall.visible,"Worldstormwall isalsohidden throughout initialformation")
 var revealing:=snapshot("WARNING",150.0,Vector2(-30,20));revealing.reveal_progress=0.0
 wall.apply_snapshot(revealing)
 map.set_storm_state(revealing)
 check(map._zone_reveal==0.0 and float(wall._material.get_shader_parameter("reveal"))==0.0,"Both mapandworld begin their reveal atzero opacity")
 map._process(.4);map._draw_storm(map._map_rect());wall._process(.4)
 check(absf(float(map._storm_material.get_shader_parameter("reveal"))-.5)<.001 and absf(float(wall._material.get_shader_parameter("reveal"))-.5)<.001,"Same smooth0.8second reveal reacheshalfopacityonmapandwall")
 for angle in [0.0,-PI*.5,PI,PI*.5]:
  camera.rotation.y=angle
  mini._process(1.0/60.0); compass._process(1.0/60.0)
  var forward:Vector3=-camera.global_basis.z
  var expected:=atan2(forward.x,-forward.z)
  check(absf(angle_difference(mini.get_view_yaw(),expected))<.00001,"Camera bearing iscorrect forbothaxes:"+str(angle))
  check(absf(angle_difference(deg_to_rad(compass._heading),mini.get_view_yaw()))<.00001,"Compassandarrowshareoneviewbearing:"+str(angle))
 camera.rotation=Vector3(-PI*.5,-PI*.5,0)
 check(absf(angle_difference(mini.get_view_yaw(),PI*.5))<.00001,"A verticalcamera retains yawbearing without atan2zero flicker")
 camera.rotation=Vector3(0,-PI*.5,0)
 player.position=Vector3(55,0,0)
 world.flight.ship.position=Vector3(20,120,20)
 world.flight.ship.rotation.y=-PI*.25
 check(mini._ship_node()==world.flight.ship and mini._ship_transform().origin==Vector3(20,120,20),"Actual transport marker follows the visible ship transform")
 var before:int=mini._live_signature
 camera.rotation.y=-PI*.25;mini._process(1.0/60.0)
 check(before!=mini._live_signature,"Stationary passenger camera turns invalidate arrow immediately")
 player.position=Vector3(72,0,-3);mini._process(1.0/60.0)
 check(mini._visible_world().get_center().distance_to(Vector2(72,-3))<.0001,"Local map follows currentpassenger/fall/glide position")
 player.position=Vector3.ZERO
 for item in maps:
  item.set_storm_state(snapshot("SHRINKING",150.0 if item==map else 72.0,Vector2(-30,20) if item==map else Vector2(12,6)))
  item._foreground.hide()
 await frames()
 var image:Image=root.get_texture().get_image()
 for item in maps:
  var rect:Rect2=item._map_rect()
  var center:Vector2=item._storm_material.get_shader_parameter("zone_center")
  var radius:float=item._storm_material.get_shader_parameter("zone_radius")
  var next:Vector2=item._storm_material.get_shader_parameter("next_center")
  var next_radius:float=item._storm_material.get_shader_parameter("next_radius")
  var aligned:=true;var samples:=0
  for y in range(5,int(rect.size.y)-5,9):
   for x in range(5,int(rect.size.x)-5,9):
    var point:=Vector2(x,y)
    var signed_distance:=point.distance_to(center)-radius
    if absf(signed_distance)<4.0 or absf(point.distance_to(next)-next_radius)<4.0:continue
    var pixel:Color=image.get_pixelv(Vector2i(item.position+rect.position+point))
    aligned=aligned and (pixel.g>.93 if signed_distance<0.0 else pixel.g<.86)
    samples+=1
  check(aligned and samples>200,"Actual GPU shade fills exactly outside the circle withoutcutouts:"+str(item.expanded))
  var boundary_good:=true
  var count:=0
  for index in 180:
   var direction:=Vector2.from_angle(TAU*float(index)/180.0)
   var point:=center+direction*radius
   if not Rect2(Vector2(5,5),rect.size-Vector2(10,10)).has_point(point):continue
   var found:=false
   for offset in [-1.0,0.0,1.0]:
    var pixel:Color=image.get_pixelv(Vector2i(item.position+rect.position+point+direction*offset))
    found=found or (pixel.b>.65 and pixel.r>.45 and pixel.g<.65)
   boundary_good=boundary_good and found
   count+=1
  check(boundary_good and count>30,"Actual GPU purple circumference iscontinuousandwithin1pixel atallangles:"+str(item.expanded))
 image.save_png(OUT+"/02-mascara-analitica-pixels.png")
 var at:=Vector2(240,110)
 var point:Vector2=map.nearest_safe_point(at)
 var center:=Vector2(-10,5)
 check(absf(point.distance_to(center)-44.0)<.0001 and absf((point-at).cross(center-at))<.01,"Guidance ends at the nearest point of the safe disk, in one straightline")
 check(map.nearest_safe_point(center)==center,"No directionline appears for anactoralreadyinside")
 map.set_storm_state(snapshot("FINAL_PHASE",0.0,Vector2.ZERO,0.0))
 check(map.nearest_safe_point(at)==at,"A closedzero-radius zone never advertisesanimpossible safepoint")
 map.set_storm_state(snapshot("SHRINKING",150.0,Vector2(-30,20)))
 for item in maps:
  item._texture=load("res://art/minimap_012.png");item._raster_size=512
  item._foreground.show();item.queue_redraw()
 player.position=Vector3(150,0,115)
 await frames()
 root.get_texture().get_image().save_png(OUT+"/03-mapa-minimapa-circulares.png")
 var file:=FileAccess.open(OUT+"/resultado.json",FileAccess.WRITE)
 file.store_string(JSON.stringify({"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"passed":checks-failures,"checks":checks,"max_storm_seconds":total,"actual_gpu_pixel_checks":true,"mobile_device":false},"\t"))
 for item in maps:item.free()
 compass.free();world.free()
 print("StormMap015P2:",checks-failures,"/",checks)
 quit(1 if failures else 0)
