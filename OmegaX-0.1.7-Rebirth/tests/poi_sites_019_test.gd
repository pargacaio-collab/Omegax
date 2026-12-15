extends SceneTree
## 0.1.9: locais novos do mapa (laboratório, bunker, armazéns, usina, posto, floresta corrompida).
const Layout = preload("res://scripts/world_layout.gd")
const Loot = preload("res://scripts/loot_layout_012.gd")
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1; push_error(label); print("FAIL ", label)

func run() -> void:
	var world := Node3D.new(); root.add_child(world)
	var terrain := CartoonTerrain.new(); terrain.name = "Terrain"; world.add_child(terrain)
	terrain.get_height(0, 0)
	var forest := CartoonForest.new(); forest.name = "Forest"; forest.trunk_collisions = false
	world.add_child(forest); forest.setup(terrain)
	var houses: Node3D = load("res://scripts/abandoned_settlements.gd").new()
	houses.name = "AbandonedSettlements"; world.add_child(houses); houses.setup(terrain, forest)
	var props: Node3D = load("res://scripts/world_props_009.gd").new()
	props.name = "WorldProps009"; world.add_child(props); props.setup(terrain, houses, forest)
	for i in 3: await physics_frame
	var poi: Node3D = props.poi_sites
	check(is_instance_valid(poi), "WorldProps cria os locais novos")
	var sites: Array = poi.get_sites()
	check(sites.size() == 6 and Layout.POI_SITES.size() == 6, "Seis locais nomeados existem")
	var names := {}
	for site in Layout.POI_SITES:
		names[site.id] = true
		check(str(site.name) != "" and str(site.name_en) != "", "Local %s tem nome em português e inglês" % site.id)
	for id in ["lab", "bunker", "warehouses", "power_plant", "outpost", "corrupted_forest"]:
		check(names.has(id), "Local %s está no layout" % id)
	# Nenhuma árvore, arbusto ou pedra ficou dentro das construções.
	var tree_inside := 0
	for tree in forest.get_tree_positions():
		if poi.blocks(tree.x, tree.z, 0.3): tree_inside += 1
	check(tree_inside == 0, "Nenhuma árvore atravessa as construções novas (%d)" % tree_inside)
	var prop_inside := 0
	for record in props.get_prop_records():
		if record.get("position") is Vector3 and poi.blocks(record.position.x, record.position.z, 0.2): prop_inside += 1
	check(prop_inside == 0, "Nenhum prop antigo ficou dentro dos locais novos (%d)" % prop_inside)
	# Colisão real e obstáculos para o servidor/bots.
	var boxes: Array = poi.get_obstacle_boxes()
	check(boxes.size() >= 60, "Construções exportam caixas de colisão (%d)" % boxes.size())
	check(poi.get_convex_obstacles().size() >= 6, "Rampas/torre exportam peças inclinadas")
	check(poi.get_collision_shape_count() == boxes.size() + poi.get_convex_obstacles().size(), "Toda caixa exportada tem colisão física igual")
	# A malha visível fica onde está a colisão (não no centro do mundo).
	for child in poi.get_children():
		if child is MeshInstance3D:
			var bounds: AABB = child.transform * child.get_aabb()
			var site_id := str(child.name).trim_prefix("PoiMesh_").rsplit("_", true, 1)[0]
			var site: Dictionary = Layout.POI_SITES.filter(func(s): return s.id == site_id)[0]
			var center := Vector2(bounds.get_center().x, bounds.get_center().z)
			check(center.distance_to(site.at) < float(site.radius) + 6.0, "Malha %s desenhada no próprio local (%.0f m)" % [child.name, center.distance_to(site.at)])
	# Orçamento para celular fraco: poucas chamadas de desenho e triângulos.
	check(poi.get_draw_instance_count() <= 18, "No máximo 3 malhas por local (%d)" % poi.get_draw_instance_count())
	check(poi.get_triangle_count() <= 30000, "Triângulos dos seis locais dentro do orçamento (%d)" % poi.get_triangle_count())
	poi.configure_quality("economy")
	var shadows := 0
	for child in poi.get_children():
		if child is GeometryInstance3D and child.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: shadows += 1
	check(shadows == 0, "No Mínimo/Economia os locais não projetam sombra")
	poi.configure_quality("balanced")
	# Baús: 11, cada um no chão, livre de paredes e alcançável a pé.
	var loot: Array = poi.get_loot_points()
	check(loot.size() == 11, "Onze baús nos locais novos (%d)" % loot.size())
	var all_boxes: Array = props.get_obstacle_boxes()
	var space := world.get_world_3d().direct_space_state
	var indoor_chests := 0
	for point in loot:
		var at: Vector3 = point.position
		check(Loot._clear_box(at, all_boxes, 0.55, 1.1), "Baú em %s não está dentro de parede" % str(at))
		check(Loot._segment_clear(point.approach, at, all_boxes), "Caminho até o baú em %s é livre" % str(at))
		var slab := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.0, at + Vector3.UP * 0.05))
		# 0.2.0: baú no terreno OU sobre o piso de um prédio com entrada aberta.
		var on_ground := absf(terrain.get_height(at.x, at.z) - at.y) < 0.05
		var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.05, at + Vector3.DOWN * 0.3))
		var on_floor: bool = not floor_hit.is_empty() and absf(float(floor_hit.position.y) - at.y) < 0.05
		check(slab.is_empty() and (on_ground or on_floor), "Baú em %s apoiado no chão, sem piso por cima" % str(at))
		if on_floor and not on_ground:
			indoor_chests += 1
			var roof := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.2, at + Vector3.UP * 12.0))
			check(not roof.is_empty(), "Baú interno em %s fica sob o teto do prédio" % str(at))
		var above := space.intersect_ray(PhysicsRayQueryParameters3D.create(point.approach + Vector3.UP * 0.4, point.approach + Vector3.UP * 1.9))
		check(above.is_empty(), "Jogador cabe em pé no ponto de chegada %s" % str(point.approach))
	check(indoor_chests == 3, "0.2.0: laboratório, bunker e usina têm um baú por dentro (%d)" % indoor_chests)
	# 0.2.0: as entradas são vãos abertos (sem porta): passa-se em pé pelo vão.
	var entrances: Array = poi.get_entrances()
	check(entrances.size() == 3, "Três prédios com entrada aberta (%d)" % entrances.size())
	for entrance in entrances:
		for height in [0.6, 1.7]:
			var from: Vector3 = entrance.outside + Vector3.UP * height
			var to: Vector3 = entrance.inside + Vector3.UP * height
			check(space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to)).is_empty(), "Vão da entrada livre a %.1f m em %s" % [height, str(entrance.inside)])
	# blocks(): dentro bloqueia, longe libera; spawn evita os locais.
	var inside_spawn := 0
	for footprint in poi._footprints:
		var origin: Vector3 = footprint.transform.origin
		if props.is_spawn_clear(origin.x, origin.z): inside_spawn += 1
	check(poi._footprints.size() >= 20 and inside_spawn == 0, "Ninguém nasce dentro das construções (%d)" % inside_spawn)
	for site in Layout.POI_SITES:
		var center := Vector2(site.at)
		check(not poi.blocks(center.x + 0.0, center.y + float(site.radius) + 30.0, 0.8), "Fora de %s não é bloqueado" % site.id)
		check(Layout.POI_SITES[Layout.poi_at(center, 0.0)].id == site.id, "poi_at encontra %s" % site.id)
	# Posto de observação: plataforma alta existe (vista de longe).
	var outpost: Dictionary = Layout.POI_SITES.filter(func(s): return s.id == "outpost")[0]
	var ground := terrain.get_height(outpost.at.x, outpost.at.y)
	var top := -INF
	for box in boxes:
		var aabb: AABB = box.aabb
		if Vector2(aabb.get_center().x, aabb.get_center().z).distance_to(outpost.at) < outpost.radius:
			top = maxf(top, aabb.end.y)
	check(top - ground > 4.5, "Posto de observação tem plataforma alta (%.1f m)" % (top - ground))
	# Seleção de baús: os 11 dos locais sempre entram.
	var candidates: Array = Loot.build(terrain, houses, forest, props)
	var chosen: Array = Loot.select_fixed(candidates)
	check(chosen.filter(func(c): return str(c.get("kind", "")) == "poi").size() == 11, "Os 11 baús dos locais entram na partida")
	check(chosen.size() == 39, "Total de baús fixos 28 + 11 (%d)" % chosen.size())
	print("POI Sites 0.1.9: %d/%d" % [checks - failures, checks])
	world.queue_free(); await process_frame
	quit(1 if failures > 0 else 0)
