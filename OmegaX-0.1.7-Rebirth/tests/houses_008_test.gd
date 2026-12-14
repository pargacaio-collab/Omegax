extends SceneTree
## Novos modelos, nove lotes, qualidade visual, interiores e áudio das casas.
const Buildings = preload("res://scripts/abandoned_settlements.gd")
const Terrain = preload("res://scripts/terrain.gd")
const Layout = preload("res://scripts/world_layout.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	var terrain := Terrain.new()
	root.add_child(terrain)
	terrain.setup(StandardMaterial3D.new())
	var houses := Buildings.new()
	root.add_child(houses)
	houses.configure_quality("high")
	houses.setup(terrain)
	await physics_frame
	await physics_frame
	check(houses.get_building_count() == 9, "Todos os nove lotes precisam conter uma casa nova.")
	# 0.1.9: além dos 9 lotes, cada local novo (POI) também reserva sua clareira.
	check(Layout.get_building_clearings().size() == 9 + Layout.POI_SITES.size(), "Os lotes são reservados antes da floresta.")
	var styles: Dictionary = {}
	var names_are_new := true
	var clearings := true
	var decorated := true
	var textured := true
	for key in ["facade", "roof", "stone", "wood"]:
		var material: StandardMaterial3D = houses._materials[key]
		textured = textured and material.albedo_texture != null and material.normal_enabled and material.normal_texture != null
	for building in houses._buildings:
		styles[building.style] = true
		names_are_new = names_are_new and not str(building.node.name).contains("Abandoned")
		var at: Vector3 = building.transform.origin
		var in_clearing := false
		for region in Layout.get_building_clearings():
			in_clearing = in_clearing or region.has_point(Vector2(at.x, at.z))
		clearings = clearings and in_clearing
		var body: Node = building.node.get_node("WallsAndRoof")
		# 0.1.9: o vidro quebrado é só visual; a janela é reconhecida pelo peitoril físico.
		for prefix in ["BrickChimney", "PorchColumn", "RoomPartition", "SofaSeat", "BedFrame", "KitchenCabinet", "OpenDoor", "WindowSpandrel"]:
			var found := false
			for child in body.get_children():
				found = found or str(child.name).begins_with(prefix)
			decorated = decorated and found
		check(houses.find_interior(at + Vector3.UP * 0.08) >= 0, "Cada nova casa possui interior identificável e piso navegável.")
	check(styles.size() == 3 and names_are_new, "Os nove modelos usam três arquiteturas novas e nenhuma cabana anterior.")
	check(clearings, "A busca dos lotes não invade os bosques reservados.")
	check(decorated, "Cada casa possui varanda, chaminé, janelas, porta aberta e dois cômodos mobiliados.")
	check(textured, "Perfil alto utiliza texturas e mapas normais de fachada/telha/tijolo/madeira.")
	check(houses._visuals.all(func(v): return v.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON), "As novas casas projetam sombras nos perfis altos.")
	check(houses._lamps.all(func(l): return not l.visible), "Lâmpadas internas ficam apagadas durante o dia.")
	houses.set_daylight(0.0)
	check(houses._lamps.all(func(l): return l.visible and not l.shadow_enabled), "Iluminação interna quente é limitada a luzes locais sem sombras extras.")
	check(houses._materials["glass"].emission_enabled, "Janelas recebem o brilho quente da iluminação noturna.")
	houses.set_daylight(1.0)
	check(houses._lamps.all(func(l): return not l.visible) and not houses._materials["glass"].emission_enabled,
			"Voltar ao dia desliga a iluminação noturna sem recriar casas.")
	var convex_valid: bool = houses.get_convex_obstacles().size() == 21
	for obstacle in houses.get_convex_obstacles():
		convex_valid = convex_valid and obstacle.points.size() == 6 and absf(obstacle.transform.basis.determinant() - 1.0) < 0.001
	check(convex_valid, "Os 21 frontões triangulares fornecem prismas convexos exatos à autoridade de rede.")
	var obstacles := houses.get_obstacle_boxes().size()
	var positions: Array = houses.get_building_positions()
	houses.configure_quality("economy")
	check(houses._visuals.all(func(v): return v.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF), "Perfil econômico elimina sombras de construção.")
	check(houses.get_obstacle_boxes().size() == obstacles and houses.get_building_positions() == positions, "Alterar gráficos nunca muda física ou posições do mapa.")
	check(houses.get_exclusion_regions().size() == 9, "A grama pode excluir pisos, varandas e rampas de todas as casas.")
	for building in houses._buildings:
		await _walk_entry(building, terrain)
	var player := Node3D.new()
	root.add_child(player)
	player.position = houses._buildings[0].transform.origin + Vector3.UP * 0.08
	houses.configure_player(player)
	var audio: Node3D = houses._audio
	audio.set_process(false)
	audio._process(0.3)
	# Desde a 0.1.6 a porta já fica aberta: cruzar o vão não range. O rangido
	# é ambiente e só toca depois de 13 s ou mais dentro da casa.
	check(audio._play_count == 0 and audio._voices.size() == 2, "Entrar não dispara rangido; o pool fixo tem duas vozes.")
	for tick in 64:
		audio._process(0.25)
	check(audio._play_count == 1, "Permanecer dentro reproduz um único rangido ambiente no pool.")
	for tick in 20:
		audio._process(0.25)
	check(audio._play_count == 1, "Permanecer andando dentro não repete rangidos por frame.")
	player.position = Vector3.ZERO
	audio._process(0.3)
	check(audio._last_interior == -1, "Sair da casa encerra o estado de ambiente interno.")
	audio.stop()
	await create_timer(0.10).timeout
	player.queue_free()
	houses.queue_free()
	terrain.queue_free()
	await process_frame
	print("Casas novas 0.0.8: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures else 0)


func _walk_entry(building: Dictionary, terrain: Node3D) -> void:
	var transform: Transform3D = building.transform
	var region: AABB = building.steps[0].region
	var start: Vector3 = transform * Vector3(0, 0, region.position.z - 0.50)
	start.y = float(terrain.get_height(start.x, start.z)) + 0.06
	var walker := CharacterBody3D.new()
	walker.collision_layer = 2
	walker.collision_mask = 1
	walker.floor_snap_length = 0.55
	walker.floor_max_angle = deg_to_rad(46.0)
	walker.floor_constant_speed = true
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.30
	capsule.height = 1.78
	var collider := CollisionShape3D.new()
	collider.shape = capsule
	collider.position.y = 0.90
	walker.add_child(collider)
	root.add_child(walker)
	walker.global_position = start
	await physics_frame
	var forward: Vector3 = transform.basis.z.normalized()
	for tick in 120:
		walker.velocity.x = forward.x * 3.0
		walker.velocity.z = forward.z * 3.0
		walker.velocity.y = -0.1 if walker.is_on_floor() else walker.velocity.y - 9.8 / 60.0
		walker.move_and_slide()
		await physics_frame
	var local: Vector3 = transform.affine_inverse() * walker.global_position
	check(local.z > -float(building.size.y) * 0.5 + 0.5,
			"A entrada de %s permite subir e cruzar a porta sem saltar." % building.node.name)
	check(walker.is_on_floor() and absf(local.y) < 0.12,
			"O piso de %s mantém os pés apoiados depois da rampa." % building.node.name)
	walker.queue_free()
	await process_frame
