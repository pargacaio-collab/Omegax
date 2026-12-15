extends SceneTree
## 0.2.1: nomes no minimapa ficam presos ao lugar enquanto o mapa rola com o jogador
## (antes o nome do local deslizava pela borda e o rótulo "Casas" pulava de casa).
const Map = preload("res://scripts/minimap_009.gd")
const Layout = preload("res://scripts/world_layout.gd")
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
	var forest := CartoonForest.new(); forest.name = "Forest"; forest.trunk_collisions = false; world.add_child(forest); forest.setup(terrain)
	var houses: Node3D = load("res://scripts/abandoned_settlements.gd").new(); houses.name = "AbandonedSettlements"; world.add_child(houses); houses.setup(terrain, forest)
	var props: Node3D = load("res://scripts/world_props_009.gd").new(); props.name = "WorldProps009"; world.add_child(props); props.setup(terrain, houses, forest)
	var player := Node3D.new(); world.add_child(player)
	var layer := CanvasLayer.new(); root.add_child(layer)
	var map := Map.new(); layer.add_child(map); map.position = Vector2(20, 20); map.size = Vector2(184, 208)
	map.configure(player, terrain, null, null, true)
	for i in 6: await process_frame
	var rect: Rect2 = map._map_rect()
	for site in Layout.POI_SITES:
		var lab: Vector2 = site.at
		var name := str(site.name)
		var offsets: Array = []
		var outside := 0
		var seen := 0
		# Anda 160 m passando pelo local: ele entra, cruza e sai do minimapa.
		for step in 33:
			var x := lab.x - 80.0 + step * 5.0
			player.position = Vector3(x, terrain.get_height(x, lab.y + 30.0), lab.y + 30.0)
			map._foreground.queue_redraw()
			await process_frame
			await process_frame
			if not map.drawn_location_labels.has(name): continue
			seen += 1
			var data: Dictionary = map.drawn_location_labels[name]
			offsets.append((data.label as Vector2) - (data.point as Vector2))
			if not rect.encloses(Rect2(data.label as Vector2 - Vector2(0, 10), Vector2(4, 12))): outside += 1
		var steady := true
		for o in offsets:
			if (o as Vector2).distance_to(offsets[0]) > 0.01: steady = false
		check(seen >= 3, "%s: nome aparece ao passar perto (%d quadros)" % [name, seen])
		check(steady, "%s: nome não desliza; fica preso ao local" % name)
		check(outside == 0, "%s: nome nunca sai do minimapa" % name)
	# Rótulo "Casas": casas escolhidas não mudam ao andar 4 m (longe da borda).
	var village: Vector3 = Vector3.ZERO
	for b in map._buildings:
		var at: Variant = b.get("position", Vector3.ZERO) if b is Dictionary else b
		if b is Dictionary and b.get("transform") is Transform3D: at = b.transform.origin
		if at is Vector3: village = at; break
	var chosen: Array = []
	var stable := true
	for step in 4:
		player.position = village + Vector3(step * 4.0, 0, 6.0)
		map._foreground.queue_redraw()
		await process_frame
		await process_frame
		var inner: Array = []
		for at in map.drawn_house_labels:
			if rect.grow(-40).has_point(map.world_to_map(at)): inner.append(at)
		if step == 0: chosen = inner
		else:
			for at in inner:
				if not chosen.has(at) and rect.grow(-60).has_point(map.world_to_map(at)): stable = false
	check(not chosen.is_empty(), "Há rótulos de casas perto da vila (%d)" % chosen.size())
	check(stable, "Rótulo de casas não pula para outra casa enquanto o mapa rola")
	map.set_expanded(true)
	map._foreground.queue_redraw()
	for i in 4: await process_frame
	check(map.get_location_labels_drawn() == Layout.POI_SITES.size(), "No mapa grande aparecem todos os nomes (%d)" % map.get_location_labels_drawn())
	print("MINIMAP_LABELS_021 %d/%d" % [checks - failures, checks])
	quit(1 if failures else 0)
