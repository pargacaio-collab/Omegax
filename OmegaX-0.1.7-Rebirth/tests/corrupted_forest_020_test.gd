extends SceneTree
## 0.2.0: Floresta Corrompida maior, árvores místicas do Blender e zumbis corrompidos.
const Layout = preload("res://scripts/world_layout.gd")
const Rules = preload("res://network/zombie_rules.gd")
const Authority = preload("res://scripts/stage_authority_011.gd")
const Items = preload("res://scripts/item_catalog_011.gd")
const Avatar = preload("res://scripts/zombie_avatar.gd")
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func run_rules(rules: RefCounted, players: Dictionary, seconds: float, start: float) -> Dictionary:
	var now := start
	var attacks: Array = []
	for i in int(ceil(seconds * 10.0)):
		now += 0.1
		attacks.append_array(rules.step(0.1, players, now))
	return {"now": now, "attacks": attacks}

func run() -> void:
	var center := Layout.corrupted_center()
	check(center == Vector2(-55, 134), "Centro da floresta corrompida continua no mesmo lugar.")
	check(Layout.in_corrupted_zone(center + Vector2(30, 0)) and not Layout.in_corrupted_zone(center + Vector2(60, 0)),
		"A região corrompida tem cerca de 42 m de raio (era 22).")
	var minimum := INF
	var maximum := 0.0
	for i in 72:
		var r := Layout.corrupted_radius_at(TAU * float(i) / 72.0)
		minimum = minf(minimum, r)
		maximum = maxf(maximum, r)
	check(maximum - minimum > 6.0 and minimum > 32.0, "A borda é irregular (orgânica), não um círculo perfeito.")
	for path in ["res://art/models/trees/corrupted_tree_hi.glb", "res://art/models/trees/corrupted_tree_near.glb", "res://art/models/trees/corrupted_tree_far.glb",
			"res://art/models/trees/corrupted_mother_hi.glb", "res://art/models/trees/corrupted_mother_near.glb", "res://art/models/trees/corrupted_mother_far.glb"]:
		var mesh := CartoonForest.load_glb_mesh(path)
		check(mesh != null and mesh.get_surface_count() == 1, "Modelo do Blender carrega: " + path)
		if mesh != null:
			var uv: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
			var glow := 0
			var leaf := 0
			for value in uv:
				if value.x > 0.25 and value.x < 0.75: glow += 1
				elif value.x >= 0.75: leaf += 1
			# O modelo distante é só silhueta (o brilho vem da copa no shader).
			check(leaf > 0 and (glow > 0 or path.ends_with("_far.glb")), "Modelo tem madeira, folhas e partes que brilham: " + path)
			if path.ends_with("_far.glb"): check(uv.size() > 0 and mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() / 3 <= 200, "Modelo distante é leve (vista aérea): " + path)
	var mother := CartoonForest.load_glb_mesh("res://art/models/trees/corrupted_mother_near.glb")
	var tree := CartoonForest.load_glb_mesh("res://art/models/trees/corrupted_tree_near.glb")
	if mother != null and tree != null:
		check(mother.get_aabb().size.y > 20.0 and mother.get_aabb().size.y > tree.get_aabb().size.y * 1.8,
			"A árvore-mãe é gigante (mais de 20 m) e bem maior que as outras.")

	# Mundo real: floresta, props e locais.
	var world := Node3D.new()
	root.add_child(world)
	var terrain := CartoonTerrain.new()
	world.add_child(terrain)
	var forest := CartoonForest.new()
	world.add_child(forest)
	forest.setup(terrain)
	var corrupted := forest.get_corrupted_tree_count()
	check(corrupted >= 60 and corrupted < forest.get_tree_count() / 4, "Dezenas de árvores viram árvores corrompidas (%d)." % corrupted)
	var batches := get_nodes_in_group(&"corrupted_trees")
	var corrupted_batches := 0
	for node in batches:
		if node is MultiMeshInstance3D:
			corrupted_batches += 1
			check((node as MultiMeshInstance3D).material_override.shader.resource_path.ends_with("corrupted_tree_020.gdshader"), "Lote corrompido usa o shader roxo.")
	check(corrupted_batches >= 2, "Há lotes próximos e distantes das árvores corrompidas.")
	var positions := forest.get_tree_positions()
	var outside_ok := true
	for index in positions.size():
		var at: Vector3 = positions[index]
		var inside := Layout.in_corrupted_zone(Vector2(at.x, at.z))
		if inside != (forest.visual_kind(index) == CartoonForest.CORRUPTED_VISUAL): outside_ok = false
	check(outside_ok, "Só as árvores dentro da região mudam de modelo (as posições e colisões são as mesmas).")
	var houses: Node3D = load("res://scripts/abandoned_settlements.gd").new()
	world.add_child(houses)
	houses.setup(terrain, forest)
	var props: Node3D = load("res://scripts/world_props_009.gd").new()
	world.add_child(props)
	props.setup(terrain, houses, forest)
	var fx := props.find_child("CorruptedForest020", true, false)
	check(fx != null, "O local tem o nó visual da floresta corrompida.")
	if fx != null:
		var tree_node := fx.get_node_or_null("MotherTree") as MeshInstance3D
		check(tree_node != null and tree_node.mesh != null, "A árvore-mãe gigante está no centro.")
		check(fx.get_mote_amount() > 0, "Faíscas roxas místicas sobem na floresta.")
		props.configure_quality("economy")
		var low: int = fx.get_mote_amount()
		props.configure_quality("ultra")
		check(fx.get_mote_amount() > low, "Menos partículas no gráfico Mínimo, mais no Ultra.")
		props.set_aerial_view(true)
		check(props.poi_sites._instances.all(func(i): return i.visibility_range_end >= 1800.0), "Do céu (queda) os locais do mapa aparecem na ilha inteira.")
		check(not (fx.get_node("CorruptionMotes") as CPUParticles3D).emitting, "Na vista aérea as partículas param (economia).")
		props.set_aerial_view(false)
		check(props.poi_sites._instances.all(func(i): return i.visibility_range_end < 1000.0), "No chão os locais voltam ao alcance normal.")
	# A árvore-mãe bloqueia o tronco (cilindro exportado para o servidor).
	var trunk_found := false
	for convex in props.get_convex_obstacles():
		var bounds := AABB((convex.transform as Transform3D) * (convex.points as PackedVector3Array)[0], Vector3.ZERO)
		for point in convex.points: bounds = bounds.expand((convex.transform as Transform3D) * point)
		if Vector2(bounds.get_center().x, bounds.get_center().z).distance_to(center) < 0.5 and bounds.size.x > 1.5: trunk_found = true
	check(trunk_found, "O tronco da árvore-mãe tem colisão.")

	# Regras: horda corrompida no Battle Royale.
	var rules: RefCounted = Rules.new()
	rules.configure(func(_x: float, _z: float): return 0.0)
	rules.set_mode("battle_royale")
	var far := {1: {"position": Vector3(150, 0, -150), "alive": true}}
	rules.step(0.1, far, 0.1)
	var snap: Dictionary = rules.snapshot()
	check(snap.enemies.size() == Rules.CORRUPTED_ALIVE, "Nasce a horda corrompida no Battle Royale (%d)." % snap.enemies.size())
	var all_inside := true
	for enemy in snap.enemies:
		var at := Rules._vector(enemy.position)
		if not bool(enemy.get("corrupted", false)) or not Layout.in_corrupted_zone(Vector2(at.x, at.z)) or int(enemy.max_hp) != Rules.CORRUPTED_HP: all_inside = false
	check(all_inside, "Todos são corrompidos, com vida própria, dentro da floresta.")
	var result := run_rules(rules, far, 8.0, 0.1)
	check((result.attacks as Array).is_empty(), "Quem está longe não é atacado.")
	var near := Vector3(center.x + 3, 0, center.y + 3)
	result = run_rules(rules, {1: {"position": near + Vector3.UP * 60.0, "alive": true}}, 6.0, result.now)
	check((result.attacks as Array).is_empty(), "Quem passa no alto (avião/planando) não vira alvo.")
	result = run_rules(rules, {1: {"position": near, "alive": true}}, 20.0, result.now)
	var bites := (result.attacks as Array).size()
	check(bites > 0, "Quem entra na floresta é perseguido e mordido.")
	if bites > 0:
		check(bool(result.attacks[0].corrupted) and int(result.attacks[0].damage) == Rules.CORRUPTED_DAMAGE, "A mordida usa o dano corrompido.")
	var away := Vector3(center.x + Layout.CORRUPTED_ZONE_RADIUS + Rules.CORRUPTED_LEASH_MARGIN + 30.0, 0, center.y)
	result = run_rules(rules, {1: {"position": away, "alive": true}}, 40.0, result.now)
	var leashed := true
	for enemy in rules.snapshot().enemies:
		var at := Rules._vector(enemy.position)
		if bool(enemy.alive) and not Layout.in_corrupted_zone(Vector2(at.x, at.z)): leashed = false
	check(leashed, "A horda não sai da floresta atrás de quem foge.")
	var first: Dictionary = rules.snapshot().enemies[0]
	var hits: Array = rules.radial_damage(Rules._vector(first.position) + Vector3.UP * 0.8, 1.0, 999, result.now)
	check(not hits.is_empty() and bool(hits[0].killed) and bool(hits[0].corrupted), "O abate informa que era corrompido.")
	var explore: RefCounted = Rules.new()
	explore.configure(func(_x: float, _z: float): return 0.0)
	explore.set_mode("explore")
	explore.step(0.1, far, 0.1)
	var plain := 0
	var horde := 0
	for enemy in explore.snapshot().enemies:
		if bool(enemy.get("corrupted", false)):
			horde += 1
			if Vector2(float(enemy.position[0]), float(enemy.position[2])).distance_to(Layout.corrupted_center()) > Layout.CORRUPTED_ZONE_RADIUS: horde = -99
		else: plain += 1
	check(plain == 8 and horde == explore.CORRUPTED_ALIVE, "0.2.1: no modo livre a horda corrompida mora na floresta e os zumbis comuns não mudam.")
	var waves: RefCounted = Rules.new()
	waves.configure(func(_x: float, _z: float): return 0.0)
	waves.set_mode("zombies")
	for i in 40: waves.step(0.1, far, 0.1 * float(i + 1))
	var corrupted_in_waves := false
	for enemy in waves.snapshot().enemies:
		if bool(enemy.get("corrupted", false)): corrupted_in_waves = true
	check(not corrupted_in_waves, "No modo de ondas a horda corrompida não entra (não trava o fim das ondas).")

	# Munição ao morrer.
	var drops := 0
	var trials := 300
	for seed in trials:
		var stage := Authority.new()
		stage.configure(5000 + seed, "battle_royale", [], func(_x: float, _z: float): return 0.0)
		stage.ensure_player(1, {"position": Vector3.ZERO, "health": 100, "shield": 0, "alive": true})
		var events := stage.on_zombie_killed({"match_id": "c", "id": 1, "killed": true, "corrupted": true, "position": [center.x, 2.0, center.y]}, "rifle", 1)
		if not events.is_empty():
			drops += 1
			if seed < 5: check(str(events[0].item).begins_with("ammo_"), "O drop é munição.")
		check(stage.on_zombie_killed({"match_id": "c", "id": 2, "killed": true, "position": [0, 0, 0]}, "rifle", 1).is_empty(), "Zumbi comum continua sem drop no Battle Royale.") if seed < 5 else null
	check(absf(float(drops) / float(trials) - Items.CORRUPTED_AMMO_DROP_CHANCE) < 0.08, "Chance de munição do corrompido ≈ %.2f (%d/%d)." % [Items.CORRUPTED_AMMO_DROP_CHANCE, drops, trials])

	# Visual do zumbi corrompido: mesmo modelo, pele roxa e aura.
	var avatar: Node3D = Avatar.new()
	world.add_child(avatar)
	avatar.set_snapshot({"id": 9, "position": [0, 0, 0], "yaw": 0.0, "hp": 110, "alive": true, "state": 1, "corrupted": true})
	var head := avatar.find_child("Head", true, false) as MeshInstance3D
	var skin := (head.material_override as StandardMaterial3D).albedo_color
	check(avatar.corrupted and skin.b > skin.g and skin.r > skin.g, "O zumbi corrompido tem pele roxa.")
	check(avatar.find_child("CorruptedAura", true, false) != null, "O zumbi corrompido solta faíscas roxas.")
	avatar.set_snapshot({"id": 10, "position": [0, 0, 0], "yaw": 0.0, "hp": 60, "alive": true, "state": 1})
	skin = (head.material_override as StandardMaterial3D).albedo_color
	check(not avatar.corrupted and skin.g > skin.b, "Reaproveitado como zumbi comum, volta ao verde.")
	world.queue_free()
	await process_frame
	print("Corrupted Forest 0.2.0: %d/%d" % [checks - failures, checks])
	quit(1 if failures else 0)
