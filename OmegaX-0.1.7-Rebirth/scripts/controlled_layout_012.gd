class_name ControlledLayout012
extends RefCounted
## Layout estático validado uma vez; a autoridade distribui a seleção por partida.
## Nenhuma posição depende do renderer, do FPS ou de um sorteio em cada cliente.
const Layout = preload("res://scripts/world_layout.gd")
const FIG_ANCHORS := [Vector2(-48,83),Vector2(90,67),Vector2(-181,-141),Vector2(171,156),Vector2(32,-160),Vector2(-131,183)]
const DEFAULTS := {"count":6,"edge_margin":54.0,"min_normal_y":0.94,"max_height":24.0,"max_ring_height_range":2.2,
	"heal_radius":8.0,"fig_crown_radius":5.8,"tree_crown_margin":0.8,"object_margin":1.0,"fig_spacing":52.0,"grid_step":6,"forest_margin":18.0,"forest_neighbor_radius":42.0,"forest_min_neighbors":6}
static var _cached: Dictionary = {}
static var _reserved: Dictionary = {}


static func build_figs(terrain: Node, settlements: Node = null, forest: Node = null, props: Node = null, overrides: Dictionary = {}) -> Array:
	var policy: Dictionary = DEFAULTS.duplicate()
	policy.merge(overrides,true)
	var cache_key := str([terrain.get_instance_id(),settlements.get_instance_id() if settlements != null else 0,
		forest.get_instance_id() if forest != null else 0,props.get_instance_id() if props != null else 0,policy])
	if _cached.has(cache_key): return (_cached[cache_key] as Array).duplicate(true)
	var trees: PackedVector3Array = forest.get_tree_positions() if forest != null else PackedVector3Array()
	var scales: PackedFloat32Array = forest.get("_scales") if forest != null else PackedFloat32Array()
	var varieties: PackedInt32Array = forest.get("_varieties") if forest != null else PackedInt32Array()
	var obstacles: Array = settlements.get_obstacle_boxes() if settlements != null else []
	if props != null: obstacles.append_array(props.get_obstacle_boxes())
	var half: float = terrain.get_map_half_extent() if terrain.has_method("get_map_half_extent") else 288.0
	var limit: float = half - float(policy.edge_margin)
	var candidates: Array = []
	var preferred: Array = reserved_fig_sites(terrain)
	var step: int = clampi(int(policy.grid_step),6,16)
	var scan_points: Array=preferred.duplicate()
	for x in range(-floori(limit),floori(limit)+1,step):
		for z in range(-floori(limit),floori(limit)+1,step):scan_points.append(Vector2(x,z))
	for point: Vector2 in scan_points:
		var x:=point.x
		var z:=point.y
		var height: float = terrain.get_height(x,z)
		if not _valid_ground(terrain,point,policy):continue
		if Layout.forest_region(point,float(policy.forest_margin))<0:continue
		if not clear_circle(point,float(policy.heal_radius)+float(policy.object_margin),obstacles):continue
		if props != null and not _clear_props(point,float(policy.heal_radius)+float(policy.object_margin),props):continue
		var nearest := INF
		var canopy_clear := true
		var neighbors := 0
		var sectors: Dictionary = {}
		for index in trees.size():
			var tree: Vector3 = trees[index]
			var distance := point.distance_to(Vector2(tree.x,tree.z))
			nearest = minf(nearest,distance)
			if distance <= float(policy.forest_neighbor_radius):
				neighbors += 1
				sectors[int(floorf(fposmod(atan2(tree.z-z,tree.x-x),TAU)/(TAU/4.0)))]=true
			var scale: float = scales[index] if index < scales.size() else 1.3
			var variety: int = varieties[index] if index < varieties.size() else 0
			var crown: float = (2.7 if variety == 1 else (3.0 if variety == 2 else 4.0))*scale
			if distance < float(policy.fig_crown_radius)+crown+float(policy.tree_crown_margin):canopy_clear=false;break
		if not canopy_clear or neighbors < int(policy.forest_min_neighbors) or sectors.size()<3:continue
		# Bioma é obrigatório; a clareira também precisa de árvores em três direções.
		candidates.append({"position":Vector3(x,height,z),"forest_distance":nearest})
	var result: Array = []
	for index in mini(int(policy.count),FIG_ANCHORS.size()):
		var best := -1
		var best_score := INF
		for candidate_index in candidates.size():
			var candidate: Dictionary = candidates[candidate_index]
			var at: Vector3 = candidate.position
			var spaced := true
			for chosen in result:
				if (chosen.position as Vector3).distance_to(at)<float(policy.fig_spacing):spaced=false;break
			if not spaced:continue
			var point := Vector2(at.x,at.z)
			var forest_distance := float(candidate.forest_distance)
			var score: float = point.distance_squared_to(preferred[index] if index < preferred.size() else FIG_ANCHORS[index])+pow(maxf(0,forest_distance-34.0),2)*2.0
			if score < best_score:best_score=score;best=candidate_index
		if best >= 0:
			result.append({"id":index+1,"position":candidates[best].position,"clearance_radius":float(policy.heal_radius)})
	# Não inventar um fallback inseguro se o mapa for alterado posteriormente.
	if _cached.size()>8:_cached.clear()
	_cached[cache_key]=result.duplicate(true)
	return result


static func reserved_fig_sites(terrain: Node) -> Array:
	var key:=terrain.get_instance_id()
	if _reserved.has(key):return _reserved[key].duplicate()
	# Reservadas antes da floresta/props, sem alterar alturas ou colisões do chão.
	# A margem inclui a busca máxima dos lotes de casas e a copa da figueira.
	var candidates: Array = []
	for x in range(-228,229,6):
		for z in range(-228,229,6):
			var point := Vector2(x,z)
			if not _valid_ground(terrain,point,DEFAULTS):continue
			if Layout.forest_region(point,float(DEFAULTS.forest_margin))<0:continue
			var clear := true
			for site in Layout.SITES:
				if point.distance_to(site.at)<39.0:clear=false;break
			if clear:candidates.append(point)
	var result: Array = []
	for anchor in FIG_ANCHORS:
		var best := Vector2.INF
		var score := INF
		for point in candidates:
			var clear := true
			for chosen in result:
				if point.distance_to(chosen)<float(DEFAULTS.fig_spacing):clear=false;break
			if clear and point.distance_squared_to(anchor)<score:
				best=point;score=point.distance_squared_to(anchor)
		if best.is_finite():result.append(best)
	_reserved[key]=result.duplicate()
	return result


static func _clear_props(point: Vector2,radius: float,props: Node) -> bool:
	for record in props.get_prop_records():
		var at: Vector3=record.position
		var size: Vector3=record.scale
		var other_radius: float=2.7 if record.type=="car" else (1.5 if record.type=="bush" else 1.3)*maxf(size.x,size.z)
		if point.distance_to(Vector2(at.x,at.z))<radius+other_radius:return false
	return true


static func _valid_ground(terrain: Node, at: Vector2, policy: Dictionary) -> bool:
	var radius := float(policy.heal_radius)
	var center: float = terrain.get_height(at.x,at.y)
	if not is_finite(center) or center > float(policy.max_height) or not terrain.is_inside_map(at.x,at.y,radius+float(policy.edge_margin)):return false
	var lowest := center
	var highest := center
	# Todos os quadrados interiores e o contorno: o halo não atravessa rios finos.
	for x in range(-ceili(radius),ceili(radius)+1,2):
		for z in range(-ceili(radius),ceili(radius)+1,2):
			if Vector2(x,z).length()>radius:continue
			var point := at+Vector2(x,z)
			if terrain.is_water(point.x,point.y) or terrain.get_normal(point.x,point.y).y<float(policy.min_normal_y):return false
			var height: float=terrain.get_height(point.x,point.y)
			lowest=minf(lowest,height);highest=maxf(highest,height)
	for spoke in 32:
		var point := at+Vector2.from_angle(float(spoke)*TAU/32.0)*radius
		if terrain.is_water(point.x,point.y) or terrain.get_normal(point.x,point.y).y<float(policy.min_normal_y):return false
		var height: float=terrain.get_height(point.x,point.y)
		lowest=minf(lowest,height);highest=maxf(highest,height)
	return highest-lowest<=float(policy.max_ring_height_range)


static func clear_circle(point: Vector2,radius: float,obstacles: Array) -> bool:
	for obstacle in obstacles:
		if not obstacle.get("aabb") is AABB:continue
		var box: AABB = obstacle.aabb
		var nearest := Vector2(clampf(point.x,box.position.x,box.end.x),clampf(point.y,box.position.z,box.end.z))
		if point.distance_squared_to(nearest)<radius*radius:return false
	return true


static func serializable_figs(figs: Array) -> Array:
	var result: Array=[]
	for fig in figs:
		var copy: Dictionary=fig.duplicate(true)
		var at: Vector3=copy.position
		copy.position=[at.x,at.y,at.z]
		result.append(copy)
	return result
