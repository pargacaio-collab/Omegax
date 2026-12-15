extends SceneTree
## Parede entre o jogador e um cano comprido: câmera e boca podem ver além dela.

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func run() -> void:
	set_meta("graphics_quality", "economy")
	set_meta("grass_quality", 0)
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.player.set_physics_process(false)
	game.camera_rig.set_process(false)
	game.online_world.set_process(false)
	game.zombie_world.set_process(false)
	game.online_world.select_weapon("sniper")
	game.online_world._gun.audio_enabled = false
	game.online_world._view_gun.audio_enabled = false
	game.camera_rig.rotation.x = 0
	for first_person in [false, true]:
		game.camera_rig.set_first_person(first_person)
		game.online_world._update_viewmodels()
		var camera: Camera3D = game.camera_rig.camera
		var camera_transform := Transform3D(Basis.IDENTITY,
				game.player.global_position + Vector3(0, 1.75 if first_person else 2.8, 0 if first_person else 2.0))
		camera.global_transform = camera_transform
		game.online_world._gun.set_aim_pitch(0)
		game.online_world._view_gun.set_aim_pitch(0)
		var muzzle: Vector3 = game.online_world._active_gun().get_muzzle_global_position()
		var eye: Vector3 = game.player.global_position + Vector3.UP * game.online_world._authoritative_eye_height()
		var cover := StaticBody3D.new()
		cover.collision_layer = 1
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.8, 0.14, 0.06)
		shape.shape = box
		cover.add_child(shape)
		game.add_child(cover)
		cover.global_position = eye.lerp(muzzle, 0.5)
		await physics_frame
		await physics_frame
		camera.global_transform = camera_transform
		var space: PhysicsDirectSpaceState3D = game.player.get_world_3d().direct_space_state
		# Confere a cobertura próxima, sem incluir as colinas/casas ao longe.
		var target: Vector3 = camera.global_position + Vector3.FORWARD * 4
		check(space.intersect_ray(PhysicsRayQueryParameters3D.create(camera.global_position, target, 1)).is_empty(), "A câmera deve enxergar além da cobertura neste cenário.")
		check(space.intersect_ray(PhysicsRayQueryParameters3D.create(muzzle, target, 1)).is_empty(), "O cano já ultrapassou a parede fina neste cenário.")
		var effects: WeaponEffects = game.online_world._effects
		var cursor: int = effects._impact_cursor
		game.online_world._ammo = 5
		game.online_world._reloading = false
		check(game.online_world._try_fire() and game.online_world._ammo == 4, "O disparo na cobertura consome uma bala em ambas as perspectivas.")
		var impact: MeshInstance3D = effects._impacts[cursor]
		check(effects._impact_cursor != cursor and absf(impact.global_position.z - cover.global_position.z) < 0.09,
				"O impacto deve ficar na parede entre os olhos e a boca, sem atravessá-la.")
		cover.queue_free()
		await process_frame
		await physics_frame
	game.queue_free()
	await process_frame
	print("Cobertura das armas 0.0.8: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures else 0)
