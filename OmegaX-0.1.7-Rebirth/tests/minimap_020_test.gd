extends SceneTree
## 0.2.0: minimapa com o formato real dos locais e nomes também no mapa pequeno.
const Map = preload("res://scripts/minimap_009.gd")
const Layout = preload("res://scripts/world_layout.gd")
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	var world := Node3D.new(); root.add_child(world)
	var terrain := CartoonTerrain.new(); terrain.name = "Terrain"; world.add_child(terrain)
	var forest := CartoonForest.new(); forest.name = "Forest"; forest.trunk_collisions = false; world.add_child(forest); forest.setup(terrain)
	var houses: Node3D = load("res://scripts/abandoned_settlements.gd").new(); houses.name = "AbandonedSettlements"; world.add_child(houses); houses.setup(terrain, forest)
	var props: Node3D = load("res://scripts/world_props_009.gd").new(); props.name = "WorldProps009"; world.add_child(props); props.setup(terrain, houses, forest)
	var player := Node3D.new(); world.add_child(player)
	var lab: Vector2 = Layout.POI_SITES[0].at
	player.position = Vector3(lab.x + 25, terrain.get_height(lab.x + 25, lab.y), lab.y)
	var layer := CanvasLayer.new(); root.add_child(layer)
	var map := Map.new(); layer.add_child(map); map.position = Vector2(20, 20); map.size = Vector2(184, 208)
	map.configure(player, terrain, null, null, true)
	check(map._poi_footprints.size() >= 20, "O minimapa recebe as construções reais dos locais (%d)." % map._poi_footprints.size())
	var metadata: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Map.INSTALLED_METADATA))
	check(map._layout_signature == metadata.layout_signature and map._map_source == "installed", "O mapa instalado já traz o formato real (assinatura confere).")
	# Pixels: o centro de uma construção do laboratório é cinza-claro; o centro da floresta, roxo.
	var image: Image = map._texture.get_image(); image.decompress(); image.convert(Image.FORMAT_RGB8)
	var fp: Dictionary = map._poi_footprints[0]
	var p: Vector2 = map._texture_point((fp.transform as Transform3D).origin)
	var c := image.get_pixel(roundi(p.x), roundi(p.y))
	check(absf(c.r - c.b) < 0.12 and c.r > 0.55, "Construção do local aparece com o seu retângulo real (cor %s)." % c)
	var center := Layout.corrupted_center()
	var q: Vector2 = map._texture_point(Vector3(center.x + 20, 0, center.y + 6))
	var purple := image.get_pixel(roundi(q.x), roundi(q.y))
	check(purple.b > purple.g and purple.r > purple.g, "A Floresta Corrompida aparece em roxo no mapa (%s)." % purple)
	var edge: Vector2 = map._texture_point(Vector3(center.x + 70, 0, center.y))
	var outside := image.get_pixel(roundi(edge.x), roundi(edge.y))
	check(outside.g > outside.b, "Fora da floresta o mapa continua verde (não é um quadrado genérico).")
	for i in 8: await process_frame
	map._foreground.queue_redraw()
	for i in 4: await process_frame
	check(not map.expanded and map.get_location_labels_drawn() >= 1, "Perto do laboratório o nome aparece no minimapa pequeno.")
	player.position = Vector3(150, terrain.get_height(150, 150), 150)
	map._foreground.queue_redraw()
	for i in 4: await process_frame
	check(map.get_location_labels_drawn() == 0, "Longe dos locais o minimapa pequeno não mostra nomes soltos.")
	map.set_expanded(true)
	map._foreground.queue_redraw()
	for i in 4: await process_frame
	check(map.get_location_labels_drawn() == Layout.POI_SITES.size(), "No mapa grande aparecem os seis nomes.")
	print("Minimapa 0.2.0: %d/%d" % [checks - failures, checks])
	quit(1 if failures else 0)
