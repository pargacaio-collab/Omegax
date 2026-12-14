extends SceneTree
## 0.2.1: bots com mapeamento dos locais novos. Nenhum trecho atravessa paredes (nos dois
## sentidos), há caminho de fora até o baú dentro de cada prédio, e um trecho em que o bot
## fica preso sai do mapa.
const Profile=preload("res://scripts/profile_009.gd")
const NavCache=preload("res://scripts/navigation_cache_015.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1;push_error(label);print("FAIL ",label)
func _initialize()->void:call_deferred("run")
func run()->void:
	set_meta("graphics_quality","economy");set_meta("grass_quality",0);set_meta("view_distance",120.0)
	if not Profile.has_nick():Profile.create_nick("NavTest021")
	root.get_node("Session").set_game_mode("battle_royale")
	var world=load("res://scenes/main.tscn").instantiate();root.add_child(world);current_scene=world
	for i in 90:await physics_frame
	world.battle.set_process(false)
	var rules=world.battle.rules
	check(rules.navigation_loaded_from_cache and NavCache.MAP_ID=="omega_island_021","Mapa de navegação 0.2.1 carregado do arquivo")
	var poi=world.world_props.poi_sites
	var inside:=0
	for i in rules._navigation_points.size():
		var p:Vector3=rules._navigation_points[i]
		if poi.blocks(p.x,p.z,0.0):inside+=1
	check(inside==poi.get_entrances().size()*2,"Só pontos de porta (dentro) e chegada de baú ficam dentro dos prédios (%d)"%inside)
	var poi_points:Array=world.get_poi_navigation_points()
	check(poi_points.size()>=40,"Pontos em volta dos locais novos (%d)"%poi_points.size())
	var bad:=0;var edges:=0
	for i in rules._navigation_points.size():
		for o in rules._navigation.get_point_connections(i):
			if o<=i:continue
			edges+=1
			var a:Vector3=rules._navigation_points[i];var b:Vector3=rules._navigation_points[o]
			if not rules._walking_clear(a,b) or not rules._walking_clear(b,a):bad+=1
	check(edges>5000 and bad==0,"Nenhum trecho do mapa atravessa parede em nenhum sentido (%d de %d)"%[bad,edges])
	# Caminho de fora até o baú interno de cada prédio.
	for point in poi.get_loot_points():
		if not bool(point.get("indoor",false)):continue
		var goal:Vector3=point.approach
		goal.y=world.settlements.get_walkable_height(goal.x,goal.z)+0.05
		var start:=Vector3.INF
		for entrance in poi.get_entrances():
			var outside:Vector3=entrance.outside
			if outside.distance_to(goal)<25.0:start=outside+(outside-goal).normalized()*6.0
		start.y=world.settlements.get_walkable_height(start.x,start.z)+0.05
		var path:PackedVector3Array=rules._find_navigation_path(start,goal)
		var ok:=not path.is_empty() and path[path.size()-1].distance_to(goal)<0.6
		var previous:=start
		for step in path:
			ok=ok and rules._navigation_segment(previous,step)
			previous=step
		check(ok,"Bot acha caminho válido de fora até o baú dentro do prédio em %s (%d pontos)"%[str(goal),path.size()])
	# Trecho travado sai do mapa.
	var a_id:=-1;var b_id:=-1
	for i in rules._navigation_points.size():
		var links:PackedInt64Array=rules._navigation.get_point_connections(i)
		if links.size()>0:a_id=i;b_id=int(links[0]);break
	var before:=int(rules.blocked_navigation_edges)
	rules._block_navigation_edge(rules._navigation_points[a_id],rules._navigation_points[b_id])
	check(rules._navigation.are_points_connected(a_id,b_id) and int(rules.blocked_navigation_edges)==before,"Trecho livre não é removido por engano")
	world.queue_free();await process_frame;await process_frame
	print("Navegação dos bots 0.2.1: ",checks-failures,"/",checks)
	quit(1 if failures else 0)
