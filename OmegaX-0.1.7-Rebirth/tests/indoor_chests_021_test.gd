extends SceneTree
## 0.2.1: baús dentro do laboratório, bunker e usina nascem sobre o piso (não enterrados),
## no solo/LAN (autoridade GDScript) e no servidor (chest_points_012.json), e o loot cai no piso.
const Authority = preload("res://scripts/stage_authority_011.gd")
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
	var floors: Array = poi.get_floors()
	var rooms := floors.filter(func(f): return not f.has("y_end"))
	check(rooms.size() == 3, "Laboratório, bunker e usina registram o piso interno (%d)" % rooms.size())
	check(floors.size() > rooms.size(), "Rampas também contam como piso")
	var indoor: Array = []
	for point in poi.get_loot_points():
		if bool(point.get("indoor", false)): indoor.append(point)
	check(indoor.size() == 3, "Três baús internos (%d)" % indoor.size())
	for point in indoor:
		var at: Vector3 = point.position
		var floor_y: float = poi.get_floor_height(at.x, at.z)
		check(is_finite(floor_y) and absf(floor_y - at.y) < 0.01, "Baú interno está na altura do piso (%.2f x %.2f)" % [at.y, floor_y])
		check(at.y > float(terrain.get_height(at.x, at.z)) + 0.05, "O piso do prédio fica acima do terreno embaixo dele")
		check(absf(houses.get_walkable_height(at.x, at.z) - at.y) < 0.01, "A altura onde se pisa considera o piso do prédio")
	# Fora dos prédios nada muda.
	check(is_nan(poi.get_floor_height(0.0, 0.0)), "Fora dos prédios não há piso interno")
	# Autoridade do solo/LAN com a mesma altura usada pelo jogo.
	var candidates: Array = []
	for point in indoor:
		candidates.append({"position": point.position, "approach": point.approach, "yaw": point.yaw, "kind": "poi", "indoor": true})
	var stage := Authority.new()
	stage.configure(7, "battle_royale", candidates, houses.get_walkable_height)
	var found := 0
	for chest in stage.chests.values():
		if not bool(chest.get("indoor", false)): continue
		found += 1
		var at: Vector3 = chest.position
		check(absf(at.y - poi.get_floor_height(at.x, at.z)) < 0.01, "Autoridade mantém o baú interno sobre o piso (y %.2f)" % at.y)
	check(found == 3, "A autoridade recebe os três baús internos (%d)" % found)
	# Mesmo sem a marca "indoor" (dados antigos), a altura onde se pisa já leva ao piso.
	var legacy := Authority.new()
	var plain: Array = []
	for point in indoor: plain.append({"position": point.position, "approach": point.approach, "yaw": point.yaw, "kind": "poi"})
	legacy.configure(7, "battle_royale", plain, houses.get_walkable_height)
	for chest in legacy.chests.values():
		var at: Vector3 = chest.position
		check(absf(at.y - poi.get_floor_height(at.x, at.z)) < 0.01, "Sem a marca, o baú ainda fica no piso")
	# Abrir: o loot cai no piso do prédio, não no terreno embaixo.
	for chest in stage.chests.values():
		if not bool(chest.get("indoor", false)): continue
		var at: Vector3 = chest.position
		stage.ensure_player(1, {"alive": true, "health": 100, "shield": 0, "position": chest.approach})
		var opened: Dictionary = stage.action(1, {"type": "open_chest", "id": int(chest.id)}, 0.0)
		check(bool(opened.get("ok", false)), "Baú interno abre a partir da chegada")
		var on_floor := true
		for drop in stage.drops.values():
			var p: Vector3 = drop.position
			if p.distance_to(at) > 4.0: continue
			on_floor = on_floor and p.y > at.y - 0.3
		check(on_floor, "Itens do baú interno ficam sobre o piso")
		break
	# Servidor: os pontos exportados do baú interno estão no piso.
	var exported: Array = JSON.parse_string(FileAccess.get_file_as_string("res://server_backend/chest_points_012.json"))
	var server_indoor := 0
	for item in exported:
		if not bool(item.get("indoor", false)): continue
		server_indoor += 1
		var p := Vector3(float(item.position[0]), float(item.position[1]), float(item.position[2]))
		check(absf(p.y - poi.get_floor_height(p.x, p.z)) < 0.02, "Servidor: baú interno no piso (%.2f)" % p.y)
	check(server_indoor == 3, "Servidor exporta três baús internos (%d)" % server_indoor)
	world.queue_free()
	await process_frame
	print("Baús internos 0.2.1: ", checks - failures, "/", checks)
	quit(1 if failures else 0)
