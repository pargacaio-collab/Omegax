extends SceneTree
## Colisão real, distribuição replicável e surgimento seguro no mapa expandido.
const Terrain = preload("res://scripts/terrain.gd")
const Houses = preload("res://scripts/abandoned_settlements.gd")
const Props = preload("res://scripts/world_props_009.gd")
var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(message)


func _run() -> void:
	var terrain := Terrain.new()
	root.add_child(terrain)
	terrain.setup(StandardMaterial3D.new())
	_check(is_equal_approx(terrain.get_map_half_extent(), 288.0), "O mapa mede 576 m e preserva a escala de metros do personagem.")
	_check(terrain.get_chunk_count() == 64 and terrain.get_mesh_triangle_count() == 32768, "O mapa maior mantém o custo de geometria/física do terreno anterior.")
	# Desde 0.1.2 o mapa é uma ilha (coastline_012): os cantos do quadrado são oceano.
	_check(terrain.is_inside_map(0, 0) and terrain.is_inside_map(150, 0) and not terrain.is_inside_map(280, -280) and not terrain.is_inside_map(290, 0), "Os limites correspondem à área ampliada.")
	var houses := Houses.new()
	root.add_child(houses)
	houses.setup(terrain)
	_check(houses.get_building_count() == 9, "As nove casas permanecem acessíveis no terreno ampliado.")
	for building in houses._buildings:
		var at: Vector3 = building.transform.origin
		_check(not houses.is_spawn_clear(at.x, at.z), "O centro da casa é recusado como ponto de surgimento.")
		var safe: Vector3 = houses.get_safe_spawn_position(at)
		_check(houses.is_spawn_clear(safe.x, safe.z) and safe.distance_to(at) >= 3.0, "Uma tentativa dentro da casa é transferida para terreno externo seguro.")
	_check(houses.get_zombie_spawn_points().all(func(point): return houses.is_spawn_clear(point.x, point.z)), "Todos os pontos publicados para zumbis passam pela validação final das construções.")
	var props := Props.new()
	root.add_child(props)
	props.configure_quality("high")
	props.setup(terrain, houses)
	var counts: Dictionary = props.get_counts()
	# O sorteio continua com 360 arbustos, 64 afloramentos e 18 carros; a ilha
	# remove só o que cairia na praia esculpida, sem mover os demais.
	# 0.1.9: os locais novos (POIs) também retiram o que cairia dentro deles e
	# acrescentam colisões próprias, contadas à parte.
	var removed: Dictionary = props.get_coastal_removals()
	var poi_removed: Dictionary = props.get_poi_removals()
	var sites: Node3D = props.poi_sites
	_check(counts.bush + int(removed.get("bush", 0)) + int(poi_removed.get("bush", 0)) == 360 and counts.rock + int(removed.get("rock", 0)) + int(poi_removed.get("rock", 0)) == 64 and counts.car + int(poi_removed.get("car", 0)) == 18 and counts.bush > 250 and counts.rock > 40, "O mapa contém 360 arbustos, 64 afloramentos e 18 carros abandonados.")
	_check(props._bodies.size() == counts.car + counts.rock and props.get_obstacle_boxes().size() - sites.get_obstacle_boxes().size() == counts.car * 2 and props.get_convex_obstacles().size() - sites.get_convex_obstacles().size() == counts.rock, "Carros e rochas usam corpos estáticos e colisões simplificadas compartilhadas com a autoridade.")
	_check(props.get_exclusion_regions().size() - sites.get_exclusion_regions().size() == counts.car + counts.rock, "Grama pode excluir carrocerias e afloramentos sem remover folhagem dos arbustos.")
	_check(not props.is_processing() and not props.is_physics_processing(), "Cenário não reconstrói geometria nem física por quadro.")
	var valid := true
	var outer := 0
	var rocks := 0
	var car_variants := {}
	for record in props.get_prop_records():
		var at: Vector3 = record.position
		valid = valid and terrain.is_inside_map(at.x, at.z, 8.0) and not terrain.is_water(at.x, at.z) and houses.is_spawn_clear(at.x, at.z)
		if Vector2(at.x, at.z).length() > 200.0:
			outer += 1
		if record.type == "rock":
			rocks += int(terrain.is_rocky_surface(at.x, at.z))
		if record.type == "car":
			car_variants[record.variant] = true
	_check(valid, "Props ficam em terreno seco, fora das entradas, casas e limites.")
	_check(outer > 10, "A faixa nova do mapa possui cenário, em vez de ser uma borda vazia.")
	_check(rocks * 8 >= counts.rock and car_variants.size() == 4, "Montanhas recebem afloramentos e os carros possuem quatro paletas.")
	var records: Array = props.get_prop_records()
	var bodies_before := props._bodies.size()
	props.configure_quality("economy")
	_check(props.get_prop_records() == records and props._bodies.size() == bodies_before, "Alterar gráficos preserva posição e física de todos os objetos.")
	_check(props._batches.all(func(batch): return batch.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF), "O perfil econômico remove as sombras extras dos props.")
	var second := Props.new()
	root.add_child(second)
	second.setup(terrain, houses)
	_check(second.get_prop_records() == records, "Clientes constroem a mesma distribuição a partir da semente fixa.")
	second.queue_free()
	await physics_frame
	await physics_frame
	await process_frame
	var space: PhysicsDirectSpaceState3D = root.world_3d.direct_space_state
	var rays_clear := true
	var car_hit := true
	var rock_hit := true
	for record in records:
		if record.type == "bush":
			continue
		var at: Vector3 = record.position
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 12.0, at + Vector3.UP * 0.25, 1))
		var kind := str(hit.collider.get_meta(&"surface_type", &"")) if not hit.is_empty() else ""
		if record.type == "car":
			car_hit = car_hit and kind == "metal"
		else:
			rock_hit = rock_hit and kind == "rock"
		_check(not props.is_spawn_clear(at.x, at.z), "Surgimento de personagem não ocupa um prop sólido.")
	for at in [Vector2(-281, -140), Vector2(280, 145), Vector2(144, -281), Vector2(-140, 279)]:
		var height: float = terrain.get_height(at.x, at.y)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x, 130, at.y), Vector3(at.x, -20, at.y), 1))
		rays_clear = rays_clear and not hit.is_empty() and absf(float(hit.position.y) - height) < 0.03
	_check(car_hit and rock_hit, "Raios acertam a carroceria dos carros e a superfície sólida das rochas.")
	_check(rays_clear, "A faixa adicionada possui chão físico que coincide com a amostragem de altura.")
	var rocky_slope := false
	for z in range(-220, -100, 8):
		for x in range(-150, 150, 8):
			rocky_slope = rocky_slope or (terrain.is_rocky_surface(x, z) and terrain.get_normal(x, z).y < 0.82)
	_check(rocky_slope, "Existe encosta rochosa identificável para a física de deslizamento do personagem.")
	props.queue_free()
	houses.queue_free()
	terrain.queue_free()
	await process_frame
	print("Mundo 0.0.9: ", _checks - _failures, "/", _checks, " verificações aprovadas.")
	quit(1 if _failures > 0 else 0)
