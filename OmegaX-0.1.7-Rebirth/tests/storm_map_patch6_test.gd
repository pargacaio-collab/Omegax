extends SceneTree
const Map = preload("res://scripts/minimap_009.gd")
const Presentation = preload("res://scripts/storm_presentation_012.gd")
class World extends Node3D:
	var player: Node3D
var failures := 0
var checks := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func run() -> void:
	var map := Map.new()
	root.add_child(map)
	map.expanded = true
	for dimensions in [Vector2(184,208),Vector2(800,600),Vector2(320,700)]:
		map.size = dimensions
		var origin := map.world_to_map(Vector3.ZERO)
		var east := map.world_to_map(Vector3(50,0,0))
		var north := map.world_to_map(Vector3(0,0,-50))
		check(east.x>origin.x and is_equal_approx(east.y,origin.y),"World +X maps east")
		check(north.y<origin.y and is_equal_approx(north.x,origin.x),"World -Z maps north")
		check(is_equal_approx(origin.distance_to(east),origin.distance_to(north)),"Square map preserves circle scale across HUD aspect ratios")
		for center in [Vector2.ZERO,Vector2(63,-47),Vector2(-130,120)]:
			var projected := map.world_to_map(Vector3(center.x,0,center.y))
			var expected := origin.distance_to(east)*.4
			for index in 96:
				var at := map.storm_perimeter_to_map(center,20,float(index)*TAU/96)
				check(absf(at.distance_to(projected)-expected)<.001,"All world-circle perimeter samples retain equal radius")
				var recovered := map.map_to_world(at)
				check(absf(Vector2(recovered.x,recovered.z).distance_to(center)-20)<.001,"Minimap perimeter roundtrip matches authoritative world circle")
	var world := World.new()
	root.add_child(world)
	var presentation := Presentation.new()
	world.add_child(presentation)
	presentation.configure(world)
	var session := root.get_node_or_null("Session")
	if session != null: session.set("game_mode","battle_royale")
	set_meta("game_mode","battle_royale")
	for radius in [245.0,38.0,5.0,0.0]:
		presentation.apply_snapshot({"state":"SHRINKING","active":true,"center":[63,-47],"current_radius":radius})
		presentation._process(Presentation.SNAPSHOT_BLEND_SECONDS)
		check(presentation._wall.position.x==63 and presentation._wall.position.z== -47,"World wall uses snapshot X/Z center")
		check(presentation._wall.scale.x==radius and presentation._wall.scale.z==radius,"World wall radius exactly matches snapshot including zero")
		check(presentation._wall.visible==(radius>0),"Closed final zone has no invented ring")
	presentation.apply_snapshot({"state":"WARNING","active":true,"center":[63,-47],"current_radius":245.0})
	presentation._process(Presentation.SNAPSHOT_BLEND_SECONDS)
	presentation.apply_snapshot({"state":"SHRINKING","active":true,"center":[65,-43],"current_radius":243.0})
	check(is_equal_approx(presentation._wall.scale.x,245.0),"New network sample does not jump the rendered wall")
	presentation._process(Presentation.SNAPSHOT_BLEND_SECONDS*.5)
	check(is_equal_approx(presentation._wall.scale.x,244.0) and is_equal_approx(presentation._wall.position.x,64.0),"Wall bridges authority samples continuously")
	presentation._process(Presentation.SNAPSHOT_BLEND_SECONDS*.5)
	check(is_equal_approx(presentation._wall.scale.x,243.0) and is_equal_approx(presentation._wall.position.z,-43.0),"Settled display matches authority center/radius")
	map.free()
	world.free()
	print("Storm map Patch6: ",checks-failures,"/",checks)
	quit(1 if failures else 0)
