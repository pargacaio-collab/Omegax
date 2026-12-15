extends SceneTree
## Verify actual attachment under ship motion, not merely effect labels.
const Models = preload("res://scripts/flight_models_012.gd")
const Presentation = preload("res://scripts/flight_presentation_012.gd")
var checks := 0
var failures := 0

func _initialize() -> void: call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var flight := Presentation.new()
	world.add_child(flight)
	flight.set_process(false)
	flight.set_physics_process(false)
	flight._world = world
	flight.ship = Models.ship()
	flight.add_child(flight.ship)
	var second := Models.ship()
	world.add_child(second)
	check(flight.ship.get_node("AngularTitaniumHull").mesh == second.get_node("AngularTitaniumHull").mesh, "Ship hull geometry remains shared")
	var local_poses := {}
	var particle_count := 0
	for label in Models.ENGINE_SOCKETS:
		var socket: Node3D = flight.ship.get_node("PurpleThrusters/" + label)
		local_poses[label] = socket.transform
		check(socket.position.is_equal_approx(socket.get_meta("nozzle_local_position")), label + ": fixed outlet is placed in local coordinates")
		var energy: MeshInstance3D = socket.get_node("EnergyFlow")
		check(energy.material_override is ShaderMaterial and energy.mesh.get_faces().size() == 12, label + ": additive crossed ribbons replace solid cone geometry")
		var sparks: CPUParticles3D = socket.get_node("EnergySparks")
		check(sparks.local_coords and sparks.gravity == Vector3.ZERO, label + ": native particles move within the attached engine coordinate system")
		particle_count += sparks.amount
		check(sparks.color_ramp.get_color(sparks.color_ramp.get_point_count() - 1).a < 0.001, label + ": sparks fade fully instead of ending as white orbs")
		check(not socket.get_node("NozzleLight").shadow_enabled and socket.get_node("NozzleLight").omni_range <= 9.0, label + ": local energy light is bounded and shadowless")
	check(Models.ENGINE_SOCKETS.size() == 5 and particle_count <= 50, "All five transport engines stay within a 50-particle budget")
	flight._ship_target = Vector3(12, 90, -55)
	flight._route_start = flight._ship_target
	flight._route_end = Vector3(-200, 90, -200)
	flight._route_moving = true
	flight._route_speed = 14.0
	flight._clock_ready = true
	flight._ship_yaw = atan2(-(flight._route_end-flight._route_start).x, -(flight._route_end-flight._route_start).z)
	flight.ship.rotation = Vector3(0.12, 0.7, -0.08)
	var attached := true
	var level := true
	for frame in 120:
		flight._process(1.0 / 60.0)
		level = level and is_zero_approx(flight.ship.rotation.x) and is_zero_approx(flight.ship.rotation.z)
		for label in local_poses:
			var socket: Node3D = flight.ship.get_node("PurpleThrusters/" + str(label))
			attached = attached and socket.transform.is_equal_approx(local_poses[label])
			attached = attached and socket.global_position.is_equal_approx(flight.ship.to_global(local_poses[label].origin))
	check(attached, "All nozzle origins remain connected through 120 rendered trajectory updates")
	check(level and is_equal_approx(flight.ship.rotation.y, flight._ship_yaw), "Actual trajectory clears pitch/roll and aligns the ship nose to flight yaw")
	check(flight.ship.get_node("PurpleThrusters").scale == Vector3.ONE, "Shared energy geometry is never origin-scaled")
	var glider := Models.glider()
	world.add_child(glider)
	var left: Marker3D = glider.get_node("GliderCore/GripLeft")
	var right: Marker3D = glider.get_node("GliderCore/GripRight")
	var left_before := left.transform
	var right_before := right.transform
	for bank in [-1.0, 0.0, 1.0]:
		for deployment in [0.0, 0.5, 1.0]:
			Models.animate_glider(glider, deployment, bank, 0.1, true)
			check(left.transform.is_equal_approx(left_before) and right.transform.is_equal_approx(right_before), "Folding and banking preserve the actual rigid grip anchors")
	check(left.position.is_equal_approx(Vector3(-0.32,-0.27,-0.02)) and right.position.is_equal_approx(Vector3(0.32,-0.27,-0.02)), "Glider handle positions preserve the compatible shared rig target")
	world.free()
	print("ShipEnergyPatch2 0.1.5: ", checks - failures, "/", checks)
	quit(1 if failures else 0)
