class_name LootLayout012
extends RefCounted
## Candidatos físicos validados e pontos permanentes compartilhados pela autoridade.
const Controlled=preload("res://scripts/controlled_layout_012.gd")
const REGION_MIN:=2
const REGION_MAX:=2
# 0.1.9: 9 casas + 19 externos + baús fixos dos 6 locais novos.
const TOTAL_MAX:=40
const MIN_DISTANCE:=10.0
const FIXED_CHEST_DISTANCE:=24.0
const OUTDOOR_ACTIVATION:=0.78
const HOUSE_ACTIVATION:=0.68
const FOOTPRINT:=.87 # Baú de 1,3 m e margem de 22 cm em cada lado.
const BODY_RADIUS:=.32
const WALK_STEP:=.55
const ISLAND_REGIONS := ["2_1","2_2","1_2","0_2","0_1","0_0","1_0","2_0"]
const CENTRAL_REGION_RADIUS := 90.0
const OUTDOOR_PER_REGION := 8
const CENTRAL_OUTDOOR_TARGET := 12
# The map has nine houses and nineteen outdoor chest locations. These anchors
# select the same validated surface in every match, independently of loot RNG.
const FIXED_ANCHORS := {
	"1_1": [Vector2(-30,-18),Vector2(38,-12),Vector2(0,70)],
	"2_1": [Vector2(150,-12),Vector2(224,25)],
	"2_2": [Vector2(135,105),Vector2(190,175)],
	"1_2": [Vector2(12,216),Vector2(-26,145)],
	"0_2": [Vector2(-138,112),Vector2(-194,178)],
	"0_1": [Vector2(-150,8),Vector2(-224,-22)],
	"0_0": [Vector2(-144,-118),Vector2(-194,-180)],
	"1_0": [Vector2(-15,-148),Vector2(25,-222)],
	"2_0": [Vector2(143,-118),Vector2(191,-182)]
}

static func build(terrain:Node,settlements:Node,forest:Node=null,props:Node=null)->Array:
	var result:Array=[]
	var obstacles:Array=settlements.get_obstacle_boxes()
	if props!=null:obstacles.append_array(props.get_obstacle_boxes())
	var trees:PackedVector3Array=forest.get_tree_positions() if forest!=null else PackedVector3Array()
	var figs:Array=Controlled.build_figs(terrain,settlements,forest,props)
	var house_id:=0
	for building in settlements.get("_buildings"):
		house_id+=1
		var transform:Transform3D=building.transform
		var size:Vector2=building.size
		var routes:=_indoor_routes(building,obstacles)
		var candidates:Array=[Vector3(-size.x*.30,0,-size.y*.34),Vector3(size.x*.30,0,-size.y*.34),Vector3(0,0,size.y*.33)]
		for z in range(-floori(size.y*.5-1),floori(size.y*.5-1)+1):
			for x in range(-floori(size.x*.5-1),floori(size.x*.5-1)+1):candidates.append(Vector3(x,0,z))
		var accepted:Array=[]
		for local:Vector3 in candidates:
			var at:Vector3=transform*local
			if absf(local.x)+FOOTPRINT>size.x*.5-.12 or absf(local.z)+FOOTPRINT>size.y*.5-.12 or not _clear_box(at,obstacles):continue
			if absf(local.x)<1.5 and local.z<-size.y*.5+2.2:continue
			var spaced:=true
			for other:Vector3 in accepted:
				if at.distance_to(other)<2.4:spaced=false;break
			if not spaced:continue
			var approach:=_approach(at,routes,obstacles)
			if not approach.is_finite():continue
			accepted.append(at)
			# Hotfix 0.2.1: a frente decorada olha para o lado de onde se chega (eixo da
			# casa mais próximo da chegada); as costas ficam paralelas a uma parede.
			var house_yaw:=transform.basis.get_euler().y
			var toward:=transform.basis.inverse()*Vector3(approach.x-at.x,0,approach.z-at.z)
			var quarter:=0.0
			if absf(toward.x)>absf(toward.z):quarter=-PI*0.5 if toward.x>0.0 else PI*0.5
			else:quarter=PI if toward.z>0.0 else 0.0
			var yaw:=house_yaw+quarter
			result.append({"position":at,"region":_region(at),"kind":"house","house_id":house_id,"approach":approach,"yaw":yaw})
			if accepted.size()>=3:break
	for x in range(-240,241,48):
		for z in range(-240,241,48):
			for offset in [Vector2.ZERO,Vector2(12,0),Vector2(-12,9),Vector2(7,-14),Vector2(-16,-12),Vector2(18,17),Vector2(-20,18)]:
				var point:Vector2=Vector2(x,z)+offset
				if not _flat_footprint(terrain,point) or not settlements.is_spawn_clear(point.x,point.y):continue
				var at:=Vector3(point.x,terrain.get_height(point.x,point.y),point.y)
				if not _clear_box(at,obstacles) or not _clear_scenery(point,props,figs):continue
				var nearest:=INF
				for tree in trees:nearest=minf(nearest,Vector2(tree.x,tree.z).distance_to(point))
				if nearest<3.3:continue
				var approach:=Vector3.INF
				for spoke in 12:
					var walk:=point+Vector2.from_angle(spoke*TAU/12.0)*2.0
					if not _flat_footprint(terrain,walk,.4):continue
					var from:=Vector3(walk.x,terrain.get_height(walk.x,walk.y),walk.y)
					if absf(from.y-at.y)<.65 and _segment_clear(from,at,obstacles):approach=from;break
				if not approach.is_finite():continue
				result.append({"position":at,"region":_region(at),"kind":"forest" if nearest<22 else ("mountain" if at.y>30 else "clearing"),"approach":approach})
				break
	# A ilha arredondada não tem os quatro cantos quadrados antigos. Distribuir
	# por centro + oito direções conserva nove regiões com terra acessível,
	# em vez de perder loot ou forçar baús sobre montanhas/água dos cantos.
	var counts:Dictionary={}
	var bounded:Array=[]
	for item in result:
		if item.kind!="house":
			if int(counts.get(item.region,0))>=_region_target(item.region):continue
			counts[item.region]=int(counts.get(item.region,0))+1
		bounded.append(item)
	result=bounded
	for grid_step in [6,3]:
		for x in range(-264,265,grid_step):
			for z in range(-264,265,grid_step):
				var point:=Vector2(x,z)
				var at:=Vector3(x,terrain.get_height(x,z),z)
				var region:=_region(at)
				if int(counts.get(region,0))>=_region_target(region) or not _flat_footprint(terrain,point) or not settlements.is_spawn_clear(x,z):continue
				var clear:=true
				for item in result:
					if at.distance_to(item.position)<MIN_DISTANCE:clear=false;break
				if not clear or not _clear_box(at,obstacles) or not _clear_scenery(point,props,figs):continue
				var nearest:=INF
				for tree in trees:nearest=minf(nearest,Vector2(tree.x,tree.z).distance_to(point))
				if nearest<3.3:continue
				var approach:=Vector3.INF
				for spoke in 12:
					var walk:=point+Vector2.from_angle(spoke*TAU/12.0)*2.0
					if not _flat_footprint(terrain,walk,.4):continue
					var from:=Vector3(walk.x,terrain.get_height(walk.x,walk.y),walk.y)
					if absf(from.y-at.y)<.65 and _segment_clear(from,at,obstacles):approach=from;break
				if not approach.is_finite():continue
				result.append({"position":at,"region":region,"kind":"forest" if nearest<22 else ("mountain" if at.y>30 else "clearing"),"approach":approach})
				counts[region]=int(counts.get(region,0))+1
	# 0.1.9: baús dos locais novos entram no fim (não mudam a contagem por região).
	if props!=null and props.has_method("get_poi_loot_points"):
		for point in props.get_poi_loot_points():
			var at:Vector3=point.position
			var entry:={"position":at,"region":_region(at),"kind":"poi","approach":point.approach,"yaw":float(point.yaw)}
			# 0.2.0: baú dentro de prédio fica sobre o piso, não no terreno embaixo dele.
			if bool(point.get("indoor",false)):entry["indoor"]=true
			result.append(entry)
	return result

static func select_fixed(candidates: Array) -> Array:
	var selected: Array = []
	var houses: Dictionary = {}
	for candidate in candidates:
		if str(candidate.get("kind", "")) in ["custom", "poi"]:
			selected.append(candidate)
			continue
		if str(candidate.get("kind", "")) != "house": continue
		var house_id := int(candidate.get("house_id", 0))
		if houses.has(house_id): continue
		houses[house_id] = true
		selected.append(candidate)
	for region in FIXED_ANCHORS:
		for anchor: Vector2 in FIXED_ANCHORS[region]:
			var best: Dictionary = {}
			var nearest := INF
			for candidate in candidates:
				if str(candidate.get("kind", "")) in ["house", "custom", "poi"] or str(candidate.get("region", "")) != region: continue
				var at: Vector3 = candidate.position
				var separated := true
				for existing in selected:
					if at.distance_squared_to(existing.position) < FIXED_CHEST_DISTANCE * FIXED_CHEST_DISTANCE: separated = false; break
				if not separated: continue
				var score := Vector2(at.x, at.z).distance_squared_to(anchor)
				if score < nearest:
					nearest = score
					best = candidate
			if not best.is_empty(): selected.append(best)
	# Custom/server fixtures with a smaller set still receive their actual points.
	if selected.is_empty():
		for candidate in candidates:
			if selected.size() >= TOTAL_MAX: break
			selected.append(candidate)
	return selected.slice(0, TOTAL_MAX)

static func _flat_footprint(terrain:Node,point:Vector2,radius:float=FOOTPRINT)->bool:
	var spawn:Vector3=terrain.get_spawn_position()
	if point.distance_to(Vector2(spawn.x,spawn.z))<4.0+radius:return false
	if not terrain.is_inside_map(point.x,point.y,20+radius):return false
	var low:=INF
	var high:=-INF
	for row in [-1.0,-.5,0.0,.5,1.0]:
		for column in [-1.0,-.5,0.0,.5,1.0]:
			var at:=point+Vector2(column,row)*radius
			if terrain.is_water(at.x,at.y) or terrain.get_normal(at.x,at.y).y<.98:return false
			var height:float=terrain.get_height(at.x,at.y)
			low=minf(low,height);high=maxf(high,height)
	return high-low<.18

static func _indoor_routes(building:Dictionary,obstacles:Array)->Array:
	var transform:Transform3D=building.transform
	var size:Vector2=building.size
	var start:=Vector3(0,0,-size.y*.5+.65)
	if not _segment_clear(transform*Vector3(0,0,-size.y*.5-1),transform*start,obstacles):return []
	var nearby:Array=[]
	var region:=AABB(transform.origin-Vector3(16,2,16),Vector3(32,7,32))
	for obstacle in obstacles:
		if obstacle.get("aabb") is AABB and region.intersects(obstacle.aabb):nearby.append(obstacle)
	var queue:Array[Vector2i]=[Vector2i.ZERO]
	var visited:Dictionary={Vector2i.ZERO:true}
	var result:Array=[]
	var cursor:=0
	while cursor<queue.size():
		var cell:Vector2i=queue[cursor]
		cursor+=1
		var at:Vector3=transform*(start+Vector3(cell.x*WALK_STEP,0,cell.y*WALK_STEP))
		result.append(at)
		for direction in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var next:Vector2i=cell+direction
			if visited.has(next):continue
			visited[next]=true
			var candidate:=start+Vector3(next.x*WALK_STEP,0,next.y*WALK_STEP)
			if absf(candidate.x)>size.x*.5-BODY_RADIUS-.1 or absf(candidate.z)>size.y*.5-BODY_RADIUS-.1:continue
			if _segment_clear(at,transform*candidate,nearby):queue.append(next)
	return result

static func _approach(at:Vector3,routes:Array,obstacles:Array)->Vector3:
	for from:Vector3 in routes:
		var distance:=Vector2(from.x-at.x,from.z-at.z).length()
		if distance>=1.2 and distance<=2.2 and _segment_clear(from,at,obstacles):return from
	return Vector3.INF

static func _segment_clear(from:Vector3,to:Vector3,obstacles:Array)->bool:
	var count:=maxi(1,ceili(from.distance_to(to)/.25))
	for index in count+1:
		if not _clear_box(from.lerp(to,float(index)/count),obstacles,BODY_RADIUS,1.8):return false
	return true

static func _clear_scenery(point:Vector2,props:Node,figs:Array)->bool:
	for fig in figs:
		var at:Vector3=fig.position
		if point.distance_to(Vector2(at.x,at.z))<9.65:return false
	if props==null:return true
	for prop in props.get_prop_records():
		var at:Vector3=prop.position
		var size:Vector3=prop.scale
		var radius:float=2.9 if prop.type=="car" else (1.6 if prop.type=="bush" else 1.3)*maxf(size.x,size.z)
		if point.distance_to(Vector2(at.x,at.z))<radius+FOOTPRINT:return false
	return true

static func _region(at:Vector3)->String:
	var point:=Vector2(at.x,at.z)
	if point.length()<CENTRAL_REGION_RADIUS:return "1_1"
	var wedge:=floori(fposmod(point.angle()+PI/8.0,TAU)/(PI/4.0))
	return ISLAND_REGIONS[clampi(wedge,0,7)]

static func _region_target(region:String)->int:
	return CENTRAL_OUTDOOR_TARGET if region=="1_1" else OUTDOOR_PER_REGION

static func _clear_box(at:Vector3,obstacles:Array,radius:float=FOOTPRINT,height:float=1.25)->bool:
	var box:=AABB(at+Vector3(-radius,.06,-radius),Vector3(radius*2,height,radius*2))
	for obstacle in obstacles:
		if not obstacle.get("aabb") is AABB or not box.intersects(obstacle.aabb):continue
		if obstacle.get("transform") is Transform3D and obstacle.get("size") is Vector3:
			var transform:Transform3D=obstacle.transform
			var size:Vector3=obstacle.size
			if not (transform.affine_inverse()*box).intersects(AABB(-size*.5,size)):continue
		return false
	return true
