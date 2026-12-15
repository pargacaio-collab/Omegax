extends SceneTree
## 0.1.9: partículas de vento leves, desligadas no preset Mínimo.

var checks := 0
var failures := 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL: ", message)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.global_position = Vector3(5, 3, 5)
	var economy := WindParticles019.new()
	root.add_child(economy)
	economy.configure(camera, 0)
	check(economy.get_particle_count() == 0 and not economy.visible, "Mínimo: sem partículas")
	var counts := []
	for level in [1, 2, 3]:
		var wind := WindParticles019.new()
		root.add_child(wind)
		wind.configure(camera, level)
		await process_frame
		counts.append(wind.get_particle_count())
		check(wind.get_particle_count() <= 60, "poucas partículas no nível %d" % level)
		for emitter in wind.get_children():
			check((emitter as CPUParticles3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "sem sombra")
		check(wind.global_position.distance_to(camera.global_position) < 12.0, "acompanha a câmera")
		camera.global_position.y = 300.0
		await process_frame
		check(not wind.visible, "escondido no alto (nave)")
		camera.global_position.y = 3.0
		await process_frame
		check(wind.visible, "visível no chão")
		wind.queue_free()
	check(counts[0] < counts[1] and counts[1] < counts[2], "mais partículas em qualidades maiores")
	print("wind_particles_019: %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
