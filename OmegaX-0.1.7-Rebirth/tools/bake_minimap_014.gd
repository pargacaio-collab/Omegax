extends SceneTree
## Ferramenta offline: a PNG instalada usa os mesmos dados e cores do mapa real.
const Map = preload("res://scripts/minimap_009.gd")
var world: Node3D
func _initialize() -> void: call_deferred("run")
func run() -> void:
	world = Node3D.new();root.add_child(world)
	var terrain := CartoonTerrain.new();terrain.name="Terrain";world.add_child(terrain)
	terrain.get_height(0,0)
	var forest := CartoonForest.new();forest.name="Forest";forest.trunk_collisions=false
	world.add_child(forest);forest.setup(terrain)
	var houses: Node3D=load("res://scripts/abandoned_settlements.gd").new()
	houses.name="AbandonedSettlements";world.add_child(houses);houses.setup(terrain,forest)
	var props: Node3D=load("res://scripts/world_props_009.gd").new()
	props.name="WorldProps009";world.add_child(props);props.setup(terrain,houses,forest)
	var player:=Node3D.new();world.add_child(player)
	var map:=Map.new();root.add_child(map);map.hide();map.size=Vector2(184,208);map.set_process(false)
	map.configure(player,terrain,null,null,false,Map.INSTALLED_SIZE)
	while not map.is_map_ready():
		map._build_rows(64)
		await process_frame
	var image:=map._texture.get_image()
	var error:=image.save_png(Map.INSTALLED_MAP)
	assert(error==OK)
	var metadata:Dictionary={"format":Map.MAP_FORMAT,"layout_signature":map._layout_signature,"texture_size":Map.INSTALLED_SIZE,
		"half_extent":map._half_extent,"terrain_heights":terrain._heights.size(),"trees":forest.get_tree_count(),
		"houses":houses._buildings.size(),"props":props.get_prop_records().size(),"pixel_sha256":""}
	# PackedByteArray lacks text hashing on some engine versions; hash raw pixels.
	var digest:=HashingContext.new();digest.start(HashingContext.HASH_SHA256);digest.update(image.get_data())
	metadata.pixel_sha256=digest.finish().hex_encode()
	var file:=FileAccess.open(Map.INSTALLED_METADATA,FileAccess.WRITE)
	file.store_string(JSON.stringify(metadata,"\t"));file.close()
	print("INSTALLED_MINIMAP ",JSON.stringify(metadata))
	world.queue_free();map.queue_free();await process_frame;await process_frame
	quit()
