extends SceneTree
## Seis armas em poses extremas: corpo, apoio, recarga, troca, sombras e profundidade.
var checks := 0
var failures := 0
var max_correction := 0.0
var max_right_error := 0.0
var max_left_error := 0.0

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		if failures < 20:
			push_error(message)

func run() -> void:
	set_meta("graphics_quality", "high")
	var stage := Node3D.new()
	root.add_child(stage)
	var avatar := WhiteMannequin.new()
	stage.add_child(avatar)
	var gun := SimpleGun.new()
	gun.audio_enabled = false
	avatar.add_child(gun)
	var view := SimpleGun.new()
	view.set_viewmodel(true)
	view.audio_enabled = false
	stage.add_child(view)
	var body: Node3D = avatar.get_node("Body")
	var model: Node3D = gun.get_node("Model")
	var worst_label := ""
	for id in SimpleGun.WEAPON_IDS:
		gun.set_weapon(id)
		view.set_weapon(id)
		var triangles := 0
		for part in model.get_children():
			if not part is MeshInstance3D or part.name == "MuzzleFlash":
				continue
			var arrays: Array = part.mesh.surface_get_arrays(0)
			var count: int = (arrays[Mesh.ARRAY_INDEX].size() if arrays[Mesh.ARRAY_INDEX] != null and not arrays[Mesh.ARRAY_INDEX].is_empty() else arrays[Mesh.ARRAY_VERTEX].size()) / 3
			triangles += count
			if str(part.name).begins_with("Details_"):
				check(count == int(part.mesh.get_meta("source_triangles")), id + ": merge mantém todos os triângulos, inclusive suporte das miras.")
		check(triangles < 3000 and model.get_child_count() <= 24, id + ": malhas detalhadas mantêm orçamento móvel limitado.")
		var material_node := "Blade" if id == "melee" else "Receiver"
		check(gun.get_node("Model/" + material_node).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, id + ": arma mundial acompanha sombra alta.")
		check(view.get_node("Model/" + material_node).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, id + ": viewmodel não projeta sombra na câmera.")
		var metal: StandardMaterial3D = gun.get_node("Model/" + ("Blade" if id == "melee" else "Barrel")).material_override
		check(metal.metallic > 0.7 and metal.roughness < 0.4 and not metal.no_depth_test, id + ": metal tem resposta à luz e profundidade normal.")
		if id != "melee":
			view.set_aiming(true)
			for frame in range(100):
				view._process(1.0 / 60.0)
			var sight_clear := true
			for part in view.get_node("Model").get_children():
				if not part is MeshInstance3D or not part.visible or part.name == "FrontSight":
					continue
				var faces: PackedVector3Array = part.mesh.get_faces()
				for triangle in range(0, faces.size(), 3):
					var hit = Geometry3D.ray_intersects_triangle(Vector3.ZERO, Vector3.FORWARD,
							part.to_global(faces[triangle]), part.to_global(faces[triangle + 1]), part.to_global(faces[triangle + 2]))
					sight_clear = sight_clear and hit == null
			check(sight_clear, id + ": canal ADS não é bloqueado por alças, peças reunidas ou luneta.")
		for state in ["idle", "walk", "run", "sprint", "crouch_idle", "crouch_walk", "jump"]:
			avatar.animation_player.play(state, 0.0)
			for phase in [0.0, 0.23, 0.61]:
				avatar.animation_player.seek(phase * avatar.animation_player.current_animation_length, true)
				gun.set_locomotion(7.8 if state == "sprint" else (1.35 if state == "crouch_walk" else 2.2), state == "sprint", state.begins_with("crouch"), state != "jump")
				gun._process(0.035)
				for pitch in [-1.2, -0.6, 0.0, 0.6, 1.2]:
					for reload_progress in [0.0, 0.25, 0.5, 0.75, 1.0]:
						gun.set_aim_pitch(pitch)
						gun.set_reload_progress(reload_progress)
						var label := "%s %s %.2f pitch %.1f reload %.2f" % [id, state, phase, pitch, reload_progress]
						check(gun.get_muzzle_global_position().is_finite() and gun.get_muzzle_global_transform().basis.is_finite(), label + ": boca finita.")
						var to_body := body.transform.affine_inverse() * model.transform
						var clear := true
						for bone in ["Torso", "Pelvis", "Neck", "Head"]:
							var piece: MeshInstance3D = body.get_node(bone)
							var body_box: AABB = piece.transform * piece.mesh.get_aabb()
							for weapon_box in gun.get_weapon_local_bounds():
								clear = clear and not (to_body * weapon_box).intersects(body_box)
						check(clear, label + ": nenhuma peça entra no torso/cabeça.")
						var right: Node3D = body.get_node("RightShoulder/Elbow/Hand")
						var error := right.global_position.distance_to(model.to_global(gun.get_grip_local_position("Right")))
						max_right_error = maxf(max_right_error, error)
						check(error < 0.014, label + ": mão direita segura empunhadura.")
						if id != "melee":
							var left: Node3D = body.get_node("LeftShoulder/Elbow/Hand")
							var left_error := left.global_position.distance_to(model.to_global(gun.get_grip_local_position("Left")))
							if left_error > max_left_error:
								max_left_error = left_error
								worst_label = label
							check(left_error < 0.014, label + ": apoio mantém alcance anatômico.")
						max_correction = maxf(max_correction, gun.get_body_clearance_offset())
		gun.set_reload_progress(0.5)
		gun.flash_shot(false)
		gun.set_weapon("rifle" if id != "rifle" else "smg")
		check(is_zero_approx(gun._reload_progress) and is_zero_approx(gun._flash_left) and gun.get_muzzle_global_position().is_finite(), id + ": troca cancela recarga/efeitos sem deixar peças antigas.")
		view.set_reload_progress(0.5)
		view._process(NAN)
		check(view.get_node("Model").transform.is_finite(), id + ": delta inválido não contamina pose.")
	check(max_correction < 0.15, "Correção mínima de contato mantém a arma junto ao corpo.")
	check(avatar.get_node("Body/Torso").cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "Manequim remoto também projeta sombra nos perfis altos.")
	print("Correção máxima: ", max_correction, ", erro direito: ", max_right_error, ", esquerdo: ", max_left_error, " ", worst_label)
	stage.queue_free()
	await process_frame
	await create_timer(0.20).timeout
	check(SimpleGun._live_count == 0 and SimpleGun._shared_meshes.is_empty(), "Sair da cena libera recursos de todas as armas.")
	print("Armas 0.0.8: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures > 0 else 0)
