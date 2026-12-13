extends SceneTree
const Storm = preload("res://network/storm_rules_012.gd")
const Coast = preload("res://scripts/coastline_012.gd")
var checks := 0
var failures := 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)
func _initialize() -> void:
	for seed_value in 64:
		var storm := Storm.new()
		storm.configure(seed_value,func(_x,_z):return 2.0,func(x,z):return Coast.contains(x,z,10))
		check(storm.current_radius==300.0,"Initial buffer encloses island without excessive sea")
		for phase_index in 8:
			storm._warn(float(phase_index))
			check(storm.next_center.distance_to(storm.center)+storm.next_radius<=storm.current_radius+.001,"Nested disk")
			check(storm._circle_valid(storm.next_center,storm.next_radius),"Accessible disk")
			for index in 720:
				var point: Vector2=storm.next_center+Vector2.from_angle(TAU*float(index)/720.0)*storm.next_radius
				check(Coast.contains(point.x,point.y,8),"Whole circumference inside island")
			storm.center=storm.next_center
			storm.current_radius=storm.next_radius
	# Same fixture is asserted in Node; both authorities use the same uint32 RNG.
	var reference := Storm.new()
	reference.configure(72,func(_x,_z):return 2.0,func(_x,_z):return true)
	var expected := [Vector2(-10.1375644819,2.2678751719),Vector2(28.3326313819,-10.8121846916),Vector2(14.5090747908,-5.9596639829),Vector2(12.0537901048,-31.6515538185),Vector2(26.9728669192,-45.2986958734),Vector2(25.9269499138,-40.3450823684),Vector2(22.4311537728,-45.6354456823),Vector2(21.2217019605,-45.3655263947)]
	for index in 8:
		reference._warn(float(index))
		check(reference.next_center.distance_to(expected[index])<.0001,"Godot/Node deterministic zone equivalence")
		reference.center=reference.next_center
		reference.current_radius=reference.next_radius
	print("Storm geometry Patch6: ",checks-failures,"/",checks)
	quit(1 if failures else 0)
