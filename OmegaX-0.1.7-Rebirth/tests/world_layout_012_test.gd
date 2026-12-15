extends SceneTree
## Provas do layout físico, acesso dos baús e orçamento dos LODs aéreos.
const Terrain=preload("res://scripts/terrain.gd")
const Forest=preload("res://scripts/forest.gd")
const Houses=preload("res://scripts/abandoned_settlements.gd")
const Props=preload("res://scripts/world_props_009.gd")
const Controlled=preload("res://scripts/controlled_layout_012.gd")
const Layout=preload("res://scripts/world_layout.gd")
const Loot=preload("res://scripts/loot_layout_012.gd")
const Authority=preload("res://scripts/stage_authority_011.gd")
var failures:=0
var checks:=0
func _initialize():call_deferred("run")
func check(ok:bool,caption:String):
	checks+=1
	if not ok:failures+=1;push_error(caption)
func run():
	var terrain:=Terrain.new()
	root.add_child(terrain)
	var forest:=Forest.new()
	forest.configure_quality("economy")
	root.add_child(forest)
	forest.setup(terrain)
	var houses:=Houses.new()
	root.add_child(houses)
	houses.setup(terrain,forest)
	var props:=Props.new()
	root.add_child(props)
	props.setup(terrain,houses,forest)
	var figs:=Controlled.build_figs(terrain,houses,forest,props)
	check(figs.size()==6,"As seis figueiras continuam disponíveis.")
	var rules:=WorldRules012.new()
	rules.configure(terrain.get_height,Callable(),Callable(),[])
	check(rules.figs.is_empty(),"Layout validado vazio não recria árvores em âncoras inseguras.")
	rules.configure(terrain.get_height,Callable(),Callable(),figs)
	check(rules.figs.size()==figs.size(),"Autoridade utiliza exatamente as figueiras validadas da floresta.")
	var dry:=true
	var canopy:=true
	var clear:=true
	var in_forest:=true
	var surrounded:=true
	for fig in figs:
		var at:Vector3=fig.position
		in_forest=in_forest and Layout.forest_region(Vector2(at.x,at.z),18.0)>=0
		var neighbors:=0
		var directions:Dictionary={}
		for other:Vector3 in forest.get_tree_positions():
			var offset:=Vector2(other.x-at.x,other.z-at.z)
			if offset.length()<=42.0:
				neighbors+=1
				directions[int(floorf(fposmod(offset.angle(),TAU)/(TAU/4.0)))]=true
		surrounded=surrounded and neighbors>=6 and directions.size()>=3
		var low:=INF
		var high:=-INF
		for row in range(-16,17):
			for col in range(-16,17):
				var offset:=Vector2(col,row)*.5
				if offset.length()>8:continue
				var point:=Vector2(at.x,at.z)+offset
				var height:=terrain.get_height(point.x,point.y)
				low=minf(low,height);high=maxf(high,height)
				dry=dry and not terrain.is_water(point.x,point.y) and terrain.get_normal(point.x,point.y).y>.935
		clear=clear and high-low<=2.25 and at.y<=24 and terrain.is_inside_map(at.x,at.z,62)
		for index in forest.get_tree_count():
			var other:Vector3=forest._positions[index]
			var crown:float=[4.0,2.7,3.0][forest._varieties[index]]*forest._scales[index]
			canopy=canopy and Vector2(at.x-other.x,at.z-other.z).length()>=5.8+crown+.8
	check(dry and clear,"Todo o halo de 8 m é seco, suave, longe da borda e das montanhas.")
	check(in_forest,"Todas as figueiras estão no interior real dos três biomas de floresta, com margem de 18 metros.")
	check(surrounded,"Cada clareira tem pelo menos seis árvores próximas em três direções.")
	check(canopy,"Copas comuns não intersectam a copa da figueira.")
	var candidates:=Loot.build(terrain,houses,forest,props)
	# 0.1.9: aos 101 pontos somam-se os 11 baús fixos dos locais novos (POIs).
	check(candidates.size()==101+candidates.filter(func(c):return c.kind=="poi").size() and candidates.size()==112,"A nova costa realoca os candidatos inválidos e preserva os 101 pontos de loot.")
	var indoor:=0
	var groups:Dictionary={}
	var approaches:=true
	var spawn_clear:=true
	var house_counts:Dictionary={}
	for item in candidates:
		if item.kind=="house":
			indoor+=1
			house_counts[item.house_id]=int(house_counts.get(item.house_id,0))+1
		else:groups[item.region]=int(groups.get(item.region,0))+1
		spawn_clear=spawn_clear and Vector2(item.position.x,item.position.z).length()>4.0+Loot.FOOTPRINT
		approaches=approaches and item.approach.is_finite() and item.position.distance_to(item.approach)<3.0
	check(spawn_clear,"Surgimento central mantém pelo menos quatro metros livres de baús.")
	check(house_counts.size()==9 and house_counts.values().all(func(count):return count>=2),"Todas as nove casas mantêm candidatos alcançáveis.")
	check(indoor>=18,"Casas mantêm candidatos com rota a partir da porta principal.")
	check(groups.size()==9 and groups.values().all(func(count):return count>=3),"Nove setores mantêm pelo menos três candidatos exteriores válidos.")
	check(approaches,"Todos os baús publicam uma aproximação livre dentro do alcance real.")
	var selected_min:=100
	var selected_max:=0
	for seed in 30:
		var authority:=Authority.new()
		authority.configure(seed,"zombies",candidates,houses.get_walkable_height)
		selected_min=mini(selected_min,authority.chests.size())
		selected_max=maxi(selected_max,authority.chests.size())
		check(authority.chests.size()<=64 and authority.chests.size()>=27,"Seleção mantém limites e densidade de baús.")
	var physical_before:PackedVector3Array=forest.get_tree_positions().duplicate()
	forest.set_aerial_view(true)
	houses.set_aerial_view(true)
	props.set_aerial_view(true)
	# 0.2.0: LOD contínuo. Do céu, a floresta inteira aparece no LOD simples (até 1800 m);
	# o LOD próximo só desenha a até near_distance da câmera (lá do alto, nada).
	check(forest._batches.all(func(batch):return batch.visible and (batch.visibility_range_end<=forest.near_distance+0.01 if batch.name.ends_with("_0") else (batch.visibility_range_begin==forest.near_distance and batch.visibility_range_end>=1800.0))),"Voo: LOD simples para a ilha toda; detalhe só perto da câmera.")
	check(houses._visuals.all(func(visual):return visual.visible and visual.visibility_range_end==houses.VISUAL_DISTANCE) and houses._aerial_visuals.all(func(visual):return visual.visible and visual.visibility_range_begin==houses.VISUAL_DISTANCE),"Casas: silhueta de 36 triângulos de longe, casa real quando a câmera chega perto.")
	check(props._batches.all(func(batch):return not batch.visible) and props._aerial_batches.size()==3,"Props aéreos usam apenas três lotes simples.")
	var triangles:=forest.get_aerial_triangle_count()+houses.get_aerial_triangle_count()+props.get_aerial_triangle_count()
	check(triangles<110000,"Toda vegetação/casas/props aéreos ficam abaixo de 110 mil triângulos.")
	forest.set_aerial_view(false)
	houses.set_aerial_view(false)
	props.set_aerial_view(false)
	check(physical_before==forest.get_tree_positions() and houses._visuals.all(func(visual):return visual.visible),"Pouso restaura visuais e preserva todas as posições físicas.")
	check(forest._batches.all(func(batch):return batch.name.ends_with("_0") or batch.visibility_range_end==forest.far_distance),"No chão a floresta volta ao alcance normal.")
	print("WORLD_LAYOUT_012 checks=",checks," failures=",failures," figs=",figs.size()," candidates=",candidates.size()," indoor=",indoor," sectors=",groups," active=",selected_min,"..",selected_max," aerial_triangles=",triangles)
	quit(1 if failures else 0)
