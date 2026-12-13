extends SceneTree
## 0.1.7 REBIRTH: o personagem encostado em paredes (corredor estreito, canto de
## casa) nunca pode sumir nem virar uma "primeira pessoa" involuntária.

var checks := 0
var failures := 0


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func _initialize() -> void:
	call_deferred("run")


func _wall(world: Node3D, center: Vector3, extents: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = extents
	shape.shape = box
	body.add_child(shape)
	world.add_child(body)
	body.global_position = center
	return body


func _lens_report(world: Node3D) -> Dictionary:
	var player: Node3D = world.player
	var camera: Camera3D = world.get_viewport().get_camera_3d()
	var head: Vector3 = player.global_position + Vector3.UP * 1.62
	var lens := camera.global_position
	var horizontal := Vector2(lens.x - player.global_position.x, lens.z - player.global_position.z).length()
	# Dentro do volume do corpo = cápsula de ~0.36 m de raio até 1.9 m de altura.
	var inside_body := horizontal < 0.36 and lens.y < player.global_position.y + 1.92
	var forward := -camera.global_transform.basis.z
	return {"head_distance": lens.distance_to(head), "inside_body": inside_body,
		"sees_player": forward.dot((head - lens).normalized()) > 0.2 or lens.distance_to(head) > 0.5}


func _settle(frames: int) -> void:
	for i in frames:
		await physics_frame
		await process_frame


func run() -> void:
	root.size = Vector2i(960, 540)
	set_meta("graphics_quality", "economy")
	root.get_node("Session").set_game_mode("explore")
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	await _settle(30)
	var player: CharacterBody3D = world.player
	var rig: Node3D = world.camera_rig
	var base := player.global_position
	var yaw: float = rig.get("_yaw")
	var back := Basis(Vector3.UP, yaw).z
	var right := Basis(Vector3.UP, yaw).x
	var cases := {
		"parede atrás": [[back * 0.55, Vector3(6, 4, 0.3), yaw]],
		"canto": [[back * 0.55, Vector3(6, 4, 0.3), yaw], [right * 0.55, Vector3(0.3, 4, 6), yaw]],
		"corredor estreito": [[back * 0.55, Vector3(6, 4, 0.3), yaw], [right * 0.55, Vector3(0.3, 4, 6), yaw], [-right * 0.55, Vector3(0.3, 4, 6), yaw]],
	}
	for label in cases:
		var walls: Array[StaticBody3D] = []
		for spec in cases[label]:
			var offset: Vector3 = spec[0]
			var extents: Vector3 = spec[1]
			# Paredes rotacionadas no mesmo yaw da câmera.
			var wall := _wall(world, base + offset + Vector3.UP * 2.0, extents)
			wall.rotation.y = yaw
			walls.append(wall)
		player.global_position = base
		player.velocity = Vector3.ZERO
		await _settle(50)
		var report := _lens_report(world)
		check(not bool(report.inside_body), "%s: a lente não pode ficar dentro do corpo (%.2f m da cabeça)." % [label, report.head_distance])
		check(float(report.head_distance) > 0.45, "%s: a lente mantém distância da cabeça (%.2f m)." % [label, report.head_distance])
		check(not world.camera_rig.is_first_person(), "%s: a perspectiva continua em terceira pessoa." % label)
		if OS.get_cmdline_user_args().size() > 0:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0] + "/wall_%s.png" % label.replace(" ", "_"))
		print("%s: cabeça %.2f m, dentro do corpo %s" % [label, report.head_distance, report.inside_body])
		for wall in walls:
			wall.queue_free()
		await _settle(5)
	print("Câmera/paredes 0.1.7: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures else 0)
