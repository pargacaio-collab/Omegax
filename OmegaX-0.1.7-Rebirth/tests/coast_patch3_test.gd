extends SceneTree
const Coast=preload("res://scripts/coastline_012.gd")
const Terrain=preload("res://scripts/terrain.gd")
const Layout=preload("res://scripts/world_layout.gd")
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;push_error(label)
func run()->void:
	var terrain:=Terrain.new();root.add_child(terrain)
	terrain.setup(StandardMaterial3D.new())
	var min_radius:=INF
	var max_radius:=-INF
	var shore_valid:=true
	var bay_valid:=true
	var contacts_valid:=true
	for index in 144:
		var angle:=TAU*float(index)/144.0
		var radius:=Coast.radius(angle)
		min_radius=minf(min_radius,radius);max_radius=maxf(max_radius,radius)
		var point:=Vector2.from_angle(angle)*radius
		shore_valid=shore_valid and absf(terrain.get_height(point.x,point.y)+2.0)<0.45
		var inside:=Vector2.from_angle(angle)*(radius-8.0)
		var outside:=Vector2.from_angle(angle)*(radius+9.0)
		contacts_valid=contacts_valid and not Coast.is_ocean(Vector3(inside.x,-1.8,inside.y)) and Coast.is_ocean(Vector3(outside.x,-1.8,outside.y))
		contacts_valid=contacts_valid and not Coast.is_ocean(Vector3(outside.x,60.0,outside.y))
		bay_valid=bay_valid and terrain.is_inside_map(inside.x,inside.y) and not terrain.is_inside_map(outside.x,outside.y)
	check(max_radius-min_radius>18.0,"Contorno original irregular, com baías e enseadas em vez de quadrado.")
	check(shore_valid,"Costa da malha encontra o nível real do oceano em144 direções.")
	check(bay_valid,"Máscara jogável segue o litoral em144 direções.")
	check(contacts_valid,"Oceano elimina somente fora da costa/ao tocar água; voar e praia seca continuam válidos.")
	var buried_edges:=true
	for step in 129:
		var coordinate:float=step*4.5-288.0
		for point in [Vector2(-288,coordinate),Vector2(288,coordinate),Vector2(coordinate,-288),Vector2(coordinate,288)]:
			buried_edges=buried_edges and terrain.get_height(point.x,point.y)<-2.0
	check(buried_edges,"Todas as bordas da antiga malha quadrada estão submersas.")
	var unchanged:=true
	var verified:=0
	for row in Terrain.GRID_SAMPLES:
		for column in Terrain.GRID_SAMPLES:
			var x:float=column*Terrain.GRID_STEP-Terrain.HALF_EXTENT
			var z:float=row*Terrain.GRID_STEP-Terrain.HALF_EXTENT
			if Coast.signed_distance(x,z)>-Coast.INNER_BLEND:continue
			verified+=1
			unchanged=unchanged and absf(terrain.get_height(x,z)-terrain._landform(x,z))<.0001
	check(unchanged and verified>8000,"Mais de oito mil alturas interiores originais preservadas exatamente.")
	var houses_preserved:=true
	for site in Layout.SITES:houses_preserved=houses_preserved and Coast.signed_distance(site.at.x,site.at.y)<-Coast.INNER_BLEND
	check(houses_preserved,"As nove casas permanecem inteiras no terreno interior original.")
	check(terrain.get_mesh_triangle_count()==32768 and terrain.get_chunk_count()==64,"Sem aumentar a malha nem o orçamento de colisão mobile.")
	check(not WorldRules012.is_ocean(Vector3(0,0,0)) and WorldRules012.is_ocean(Vector3(284,-2,284)),"Regra global do oceano reutiliza a mesma costa.")
	terrain.queue_free();await process_frame
	print("Coast Patch3: ",checks-failures,"/",checks," interior_vertices=",verified," radius=",min_radius,"..",max_radius)
	quit(1 if failures else 0)
