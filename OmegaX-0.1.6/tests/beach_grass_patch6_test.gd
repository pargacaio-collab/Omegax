extends SceneTree
const Terrain=preload("res://scripts/terrain.gd")
const Grass=preload("res://scripts/grass_field.gd")
const Coast=preload("res://scripts/coastline_012.gd")
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;push_error(label)
func run()->void:
 var terrain:=Terrain.new();root.add_child(terrain)
 var field:=Grass.new();field.configure_quality("balanced");root.add_child(field)
 var player:=Node3D.new();root.add_child(player);field.configure(player,terrain);field.set_physics_process(false)
 var valid:=true
 var beaches:=0
 var visible_beach:=0
 var inland:=0
 for index in 48:
  var angle:=float(index)*TAU/48.0
  var direction:=Vector2.from_angle(angle)
  for depth in [4.0,16.0,30.0,42.0]:
   var point: Vector2=direction*(Coast.radius(angle)-float(depth))
   var coordinate:=Vector2i(floori(point.x/8.0),floori(point.y/8.0))
   var data:Dictionary=field._build_cell_data(coordinate,8)
   var buffer:PackedFloat32Array=data.buffer
   for instance in 64:
    var offset:=instance*16
    var x:=coordinate.x*8.0+buffer[offset+3]
    var z:=coordinate.y*8.0+buffer[offset+11]
    var size:=absf(buffer[offset])+absf(buffer[offset+1])+absf(buffer[offset+2])+absf(buffer[offset+4])+absf(buffer[offset+5])+absf(buffer[offset+6])+absf(buffer[offset+8])+absf(buffer[offset+9])+absf(buffer[offset+10])
    if terrain.is_sandy_surface(x,z):
     beaches+=1
     if size>.0001:visible_beach+=1;valid=false
    elif size>.0001:inland+=1
 check(valid and beaches>5000,"Praias e areia excluem tufos reais ao redor de toda a ilha")
 check(visible_beach==0,"Nenhuma transformação visível foi gerada sobre areia")
 check(inland>100,"Vegetação continua no interior da ilha")
 var center:Dictionary=field._build_cell_data(Vector2i.ZERO,8)
 var alive:=0
 for index in 64:
  if absf(center.buffer[index*16])+absf(center.buffer[index*16+4])+absf(center.buffer[index*16+8])>.0001:alive+=1
 check(alive>40,"Clareira central não é confundida com praia")
 check(not terrain.is_sandy_surface(0,0),"Critério de areia não modifica terreno interior")
 print("BEACH_GRASS_PATCH6 ",JSON.stringify({"sandy_hidden":beaches,"sandy_visible":visible_beach,"inland_visible":inland,"center_visible":alive}))
 field.queue_free();terrain.queue_free();player.queue_free();await process_frame
 print("BeachGrassPatch6: ",checks-failures,"/",checks)
 quit(1 if failures else 0)
