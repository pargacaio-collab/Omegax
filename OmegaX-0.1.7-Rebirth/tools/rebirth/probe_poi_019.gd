extends SceneTree
## Ferramenta de conferência: procura lotes planos e livres para os locais 0.1.9.
const Layout = preload("res://scripts/world_layout.gd")
const Loot = preload("res://scripts/loot_layout_012.gd")
const Controlled = preload("res://scripts/controlled_layout_012.gd")
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var terrain := CartoonTerrain.new(); root.add_child(terrain)
	var forest := CartoonForest.new(); forest.trunk_collisions = false; root.add_child(forest); forest.setup(terrain)
	var houses: Node3D = load("res://scripts/abandoned_settlements.gd").new(); root.add_child(houses); houses.setup(terrain, forest)
	var trees: PackedVector3Array = forest.get_tree_positions()
	var homes: Array = houses.get_building_positions()
	var anchors: Array = []
	for region in Loot.FIXED_ANCHORS: anchors.append_array(Loot.FIXED_ANCHORS[region])
	for radius in [14.0, 18.0, 22.0]:
		var found: Array = []
		for x in range(-230, 231, 6):
			for z in range(-230, 231, 6):
				var p := Vector2(x, z)
				if not terrain.is_inside_map(x, z, radius + 18.0): continue
				var low := INF; var high := -INF; var ok := true
				for a in 12:
					for r in [0.0, radius * 0.5, radius]:
						var q: Vector2 = p + Vector2(cos(a * TAU / 12.0), sin(a * TAU / 12.0)) * r
						if terrain.is_water(q.x, q.y) or terrain.get_normal(q.x, q.y).y < 0.93: ok = false
						var h: float = terrain.get_height(q.x, q.y); low = minf(low, h); high = maxf(high, h)
				if not ok or high - low > 2.2: continue
				var near_tree := 0
				for t in trees: if Vector2(t.x, t.z).distance_to(p) < radius + 2.0: near_tree += 1
				var near_house := INF
				for h in homes: near_house = minf(near_house, Vector2(h.x, h.z).distance_to(p))
				var near_fig := INF
				for f in Controlled.FIG_ANCHORS: near_fig = minf(near_fig, f.distance_to(p))
				var near_anchor := INF
				for a in anchors: near_anchor = minf(near_anchor, (a as Vector2).distance_to(p))
				if near_house < radius + 30.0 or near_fig < radius + 16.0 or near_anchor < radius + 10.0: continue
				found.append([p, snappedf(high - low, 0.1), near_tree, snappedf(terrain.get_height(x, z), 0.1), Layout.forest_region(p)])
		print("RADIUS ", radius, " count ", found.size())
		var shown := 0
		for f in found:
			if shown < 2000: print(f); shown += 1
	quit()
