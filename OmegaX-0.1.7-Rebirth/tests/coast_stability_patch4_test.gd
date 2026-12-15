extends SceneTree
const Coast=preload("res://scripts/coastline_012.gd")
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;push_error(label)
func run()->void:
 var terrain:=CartoonTerrain.new();root.add_child(terrain)
 var forest:=CartoonForest.new();root.add_child(forest);forest.setup(terrain)
 var houses:=preload("res://scripts/abandoned_settlements.gd").new();root.add_child(houses);houses.setup(terrain,forest)
 var props:=WorldProps009.new();root.add_child(props);props.setup(terrain,houses,forest)
 var counts:Dictionary=props.get_counts()
 var removed:Dictionary=props.get_coastal_removals()
 check(int(removed.rock)>0 and counts.rock<64,"Rochas impróprias da costa realmente retiradas")
 check(counts.bush>250 and counts.car>=15,"Objetos interiores permanecem numerosos e funcionais")
 check(props._bodies.size()==int(counts.car)+int(counts.rock),"Nenhum colisor órfão de objeto removido fica na praia")
 var footprint_valid:=true
 for record in props.get_prop_records():
  var mesh:Mesh=props._meshes["%s%d"%[record.type,record.variant]]
  var bound:AABB=mesh.get_aabb()
  var transform:=Transform3D(Basis(Vector3.UP,record.yaw).scaled(record.scale),record.position)
  for x in [bound.position.x,bound.end.x]:
   for z in [bound.position.z,bound.end.z]:
    var point:=transform*Vector3(x,0,z)
    if Coast.signed_distance(point.x,point.z)>-64.0:
     if not (Coast.signed_distance(point.x,point.z)<-Coast.INNER_BLEND-7.0 and not terrain.is_water(point.x,point.z)):print("COAST_BAD ",record.type," at=",record.position," point=",point," distance=",Coast.signed_distance(point.x,point.z)," water=",terrain.is_water(point.x,point.z))
     footprint_valid=footprint_valid and Coast.signed_distance(point.x,point.z)<-Coast.INNER_BLEND-7.0 and not terrain.is_water(point.x,point.z)
 check(footprint_valid,"Toda a base visual dos objetos restantes fica longe da faixa esculpida da praia")
 var shared:=FileAccess.get_file_as_string("res://art/coastline_mask_014.gdshaderinc")
 # 0.1.9: o shader do chão é dividido em cabeçalho + corpo compartilhado com a variante leve.
 var terrain_shader:=FileAccess.get_file_as_string("res://art/grass_ground.gdshader")+FileAccess.get_file_as_string("res://art/grass_ground_body.gdshaderinc")
 var ocean_shader:=FileAccess.get_file_as_string("res://art/ocean_012.gdshader")
 check(not shared.contains("TIME*") and terrain_shader.contains("coastline_mask_014.gdshaderinc") and ocean_shader.contains("coastline_mask_014.gdshaderinc"),"Praia e mar usam a mesma fronteira estável sem animação da posição")
 check(terrain_shader.contains("omega_coast_distance(world_xz)>=0.0) discard") and ocean_shader.contains("if(coast<0.0)discard"),"Um único material possui cada pixel do litoral; sem disputa de profundidade")
 print("COAST_PATCH4_COUNTS ",JSON.stringify(counts)," removed=",JSON.stringify(removed))
 terrain.queue_free();forest.queue_free();houses.queue_free();props.queue_free();await process_frame
 print("Coast stability Patch4: ",checks-failures,"/",checks)
 quit(1 if failures else 0)
