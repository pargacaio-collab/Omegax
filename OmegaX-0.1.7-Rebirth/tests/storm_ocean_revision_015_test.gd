extends SceneTree
## GPU pixels at the real map boundary plus actor/phase exposure regression.
const Map = preload("res://scripts/minimap_009.gd")
const UI = preload("res://scripts/match_ui_009.gd")
const Storm = preload("res://network/storm_rules_012.gd")
const Rain = preload("res://scripts/storm_rain_013.gd")
const Wall = preload("res://scripts/storm_presentation_012.gd")
class Actor extends Node3D:
 var flight_state := "ground"
class World extends Node3D:
 var player: Node3D
 var camera_rig: Node
var checks := 0
var failures := 0
var proof := {"ocean_pixel_samples":0,"phase_cases":0}
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
 checks += 1
 if not ok:
  failures += 1
  push_error(label)
func frames() -> void:
 for _i in 3: await process_frame
 await RenderingServer.frame_post_draw
func run() -> void:
 if DisplayServer.get_name() == "headless":
  # Este teste lê pixels reais da GPU; sem renderizador o quadro nunca é desenhado.
  printerr("Requer renderizador: xvfb-run godot --rendering-driver opengl3 --script " + get_script().resource_path)
  quit(2)
  return
 DirAccess.make_dir_recursive_absolute("/tmp/omega-revision-proof")
 root.size = Vector2i(1280,720)
 root.content_scale_size = Vector2i.ZERO
 var session := root.get_node("Session")
 session.game_mode = "battle_royale"
 var world := World.new();root.add_child(world)
 var player := Actor.new();world.add_child(player);world.player=player
 var map := Map.new();root.add_child(map)
 map.position=Vector2(20,20);map.size=Vector2(620,660)
 map._player=player;map._half_extent=288.0
 map._texture=load("res://art/minimap_012.png");map._raster_size=512
 map._foreground.hide()
 var texture_image: Image=map._texture.get_image()
 var expected: Color=texture_image.get_pixel(0,0)
 check(expected.is_equal_approx(Map.WATER_COLOR),"Underfill uses the exact installed ocean color")
 for edge in [Vector2i(0,0),Vector2i(511,0),Vector2i(0,511),Vector2i(511,511),Vector2i(256,0),Vector2i(0,256)]:
  check(texture_image.get_pixelv(edge).is_equal_approx(expected),"Existing ocean edge palette is uniform: "+str(edge))
 for extent in [28.0,84.0,200.0,700.0]:
  map.local_half_extent=extent
  for corner in [1.0,-1.0]:
   player.position=Vector3(corner*288,0,corner*288)
   map.queue_redraw();await frames()
   var image:=root.get_texture().get_image()
   for offset in [-extent*.4,-extent*.15,extent*.15,extent*.4]:
    # Both sides of each real texture boundary stay in the ocean corner.
    var coordinate: float=maxf(250.0,288+offset)
    var at:=Vector3(corner*coordinate,0,corner*coordinate)
    var point:Vector2=map.position+map.world_to_map(at)
    var pixel:=image.get_pixelv(Vector2i(point))
    check(pixel.is_equal_approx(expected),"GPU ocean continuation extent=%s corner=%s offset=%s actual=%s"%[extent,corner,offset,pixel])
    proof.ocean_pixel_samples+=1
  player.position=Vector3(900,0,900);map.queue_redraw();await frames()
  var outside_image:=root.get_texture().get_image()
  var outside_point:Vector2=map.position+map._map_rect().get_center()+Vector2(20,20)
  check(outside_image.get_pixelv(Vector2i(outside_point)).is_equal_approx(expected),"Transport beyond all terrain retains ocean at zoom "+str(extent))
  proof.ocean_pixel_samples+=1
 map.expanded=true;map.queue_redraw();await frames()
 var full_image:=root.get_texture().get_image()
 for corner in [Vector3(255,0,255),Vector3(-255,0,-255),Vector3(-255,0,255),Vector3(255,0,-255)]:
  var pixel:=full_image.get_pixelv(Vector2i(map.position+map.world_to_map(corner)))
  check(pixel.is_equal_approx(expected),"Expanded map shares the ocean palette "+str(corner))
  proof.ocean_pixel_samples+=1
 full_image.save_png("/tmp/omega-revision-proof/ocean-all-zoom.png")
 map._texture=null;map.queue_redraw();await frames()
 var loading_image:=root.get_texture().get_image()
 var loading_point:Vector2=map.position+map._map_rect().position+Vector2(30,40)
 check(loading_image.get_pixelv(Vector2i(loading_point)).is_equal_approx(expected),"Loading the map also keeps the ocean outside the terrain")
 map.hide()
 var ui:=UI.new();root.add_child(ui)
 ui._session=session;ui._player=player;ui.minimap._player=player
 var rain:=Rain.new();world.add_child(rain);rain.configure(world)
 var wall:=Wall.new();world.add_child(wall);wall.configure(world)
 var storm:=Storm.new();storm.configure(72);storm.start(0.0)
 player.position=Vector3(600,110,0)
 for phase_case in ["WAITING","WARNING","SHRINKING","PAUSED","FINAL_PHASE"]:
  storm.state=phase_case;storm.phase=0 if phase_case=="WAITING" else 1
  storm.current_radius=420.0
  var snapshot:=storm.snapshot()
  for flight in ["ship","ground","fall","glide"]:
   player.flight_state=flight
   ui.set_storm_state(snapshot);rain.apply_snapshot(snapshot);rain._process(1.0);wall.apply_snapshot(snapshot)
   var exposed: bool=phase_case!="WAITING" and flight!="ship"
   check(ui._storm_label.text.contains("VOCÊ ESTÁ NA TEMPESTADE")==exposed,"Warning gates phase+flight: "+phase_case+"/"+flight)
   check((rain.visible and rain.exposure>.99)==exposed,"Rain gates phase+flight: "+phase_case+"/"+flight)
   check(wall.visible==exposed and wall._audio.playing==exposed,"Wall/audio gate phase+flight: "+phase_case+"/"+flight)
   proof.phase_cases+=1
 player.flight_state="ground";player.position=Vector3.ZERO
 var active:=storm.snapshot()
 ui.set_storm_state(active);rain.apply_snapshot(active);rain._process(1.0)
 check(not ui._storm_label.text.contains("VOCÊ ESTÁ NA TEMPESTADE") and rain.exposure==0.0,"Inside the formed zone stays safe")
 ui._stats={"kills":7,"zombie_kills":12,"participants_alive":26}
 ui._update_stats_text()
 check(ui._stats_label.text=="7" and ui._living_label.text.contains("26") and ui._stats_skull.name=="EliminationCounterSkull","BR count reuses a vector skull and real kills")
 await frames()
 var skull_rect: Rect2=ui._stats_skull.get_global_rect()
 var count_rect: Rect2=ui._stats_label.get_global_rect()
 check(count_rect.size.x>=ui._stats_label.get_combined_minimum_size().x and ui._widgets.match_stats.get_global_rect().encloses(count_rect),"The complete count stays visible inside the compact HUD panel")
 var counter_image:=root.get_texture().get_image()
 var skull_pixels:=0
 for y in range(int(skull_rect.position.y),int(skull_rect.end.y)):
  for x in range(int(skull_rect.position.x),int(skull_rect.end.x)):
   var pixel:=counter_image.get_pixel(x,y)
   if pixel.r>.45 and pixel.b>.65 and pixel.g<.65: skull_pixels+=1
 check(skull_pixels>8,"GPU renders the shared vector skull beside the real count")
 var count_pixels:=0
 for y in range(int(count_rect.position.y),int(count_rect.end.y)):
  for x in range(int(count_rect.position.x),int(count_rect.end.x)):
   var pixel:=counter_image.get_pixel(x,y)
   if pixel.r>.75 and pixel.g>.75 and pixel.b>.75: count_pixels+=1
 check(count_pixels>3,"GPU renders the numeric count beside the skull without clipping")
 counter_image.save_png("/tmp/omega-revision-proof/contador-cranio.png")
 var observer:=Actor.new();world.add_child(observer);observer.position=Vector3(600,0,0);observer.flight_state="ship"
 player.position=Vector3(600,0,0);rain._process(1.0)
 check(rain.exposure==1.0,"Fixture starts with real rain exposure before switching targets")
 rain.set_observer_target(observer);rain._process(.016)
 check(not rain.visible and rain.exposure==0.0,"Switching to a passenger clears rain on the first frame")
 wall.set_observer_target(observer)
 check(not wall.visible and not wall._audio.playing,"Switching to a passenger stops storm audio immediately")
 ui.minimap.set_observer_target(observer)
 ui.set_spectator_state({"active":true,"peer_id":100001,"kills":9})
 ui.set_storm_state(active)
 check(ui._stats_label.text=="9" and not ui._storm_label.text.contains("VOCÊ ESTÁ NA TEMPESTADE"),"Observer uses watched actor kills and transport immunity")
 observer.flight_state="ground";ui.set_storm_state(active)
 check(ui._storm_label.text.contains("VOCÊ ESTÁ NA TEMPESTADE"),"Observer sees genuine storm exposure outside the formed zone")
 ui.set_spectator_state({"active":false})
 for mode in ["pvp","explore","zombies"]:
  session.game_mode=mode;ui._update_stats_text()
  check(ui._stats_label.text==("12" if mode in ["explore","zombies"] else "7"),"Actual elimination count in "+mode)
 var out:=FileAccess.open("/tmp/omega-revision-proof/ocean-storm-results.json",FileAccess.WRITE)
 proof.merge({"passed":checks-failures,"checks":checks,"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"exact_water_rgb":[61,158,208]})
 out.store_string(JSON.stringify(proof,"\t"));out.close()
 ui.free();map.free();world.free()
 print("StormOceanRevision015:",checks-failures,"/",checks," GPU samples=",proof.ocean_pixel_samples," phase+flight=",proof.phase_cases)
 quit(1 if failures else 0)
