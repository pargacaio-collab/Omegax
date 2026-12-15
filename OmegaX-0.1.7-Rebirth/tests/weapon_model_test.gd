extends SceneTree
## Poses, empunhadura, alinhamento, recursos compartilhados e áudio de seis armas.
var failures := 0
var checks := 0
var sounds: Array[StringName] = []

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func settle(gun: SimpleGun) -> void:
	for frame in range(100):
		gun._process(1.0 / 60.0)

func run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var avatar := WhiteMannequin.new()
	stage.add_child(avatar)
	var world := SimpleGun.new()
	avatar.add_child(world)
	var camera := Camera3D.new()
	stage.add_child(camera)
	var view := SimpleGun.new()
	view.set_viewmodel(true)
	camera.add_child(view)
	view.weapon_sound.connect(func(kind: StringName) -> void: sounds.append(kind))
	check(view.shot_volume_db >= -12 and view.shot_volume_db <= -6,
			"Volume do tiro deve ter mais impacto sem saturar o PCM.")
	check(view.get_node("ShotAudio").max_polyphony == 3,
			"Rajadas devem preservar caudas com três vozes locais limitadas.")
	for id in SimpleGun.WEAPON_IDS:
		world.set_weapon(id)
		view.set_weapon(id)
		view.set_aiming(false)
		settle(view)
		world._process(0)
		var wm: Node3D = world.get_node("Model")
		var vm: Node3D = view.get_node("Model")
		check(wm.get_child_count() <= 24 and vm.get_child_count() <= 24, id + ": geometria deve ser simples e limitada.")
		# A faca (0.1.6) tem pose, empunhadura e animação próprias (KnifeMotion) e não recarrega.
		var knife: bool = id == "melee"
		check(vm.position.distance_to(Vector3(.225, -.215, -.46)) < 0.005 if knife else vm.position.is_equal_approx(SimpleGun.VIEW_HIP_POSITION), id + ": pose FP deve ficar abaixo e à direita.")
		check(vm.get_node("FirstPersonHands").visible and not wm.get_node("FirstPersonHands").visible,
				id + ": mãos locais devem aparecer somente na primeira pessoa.")
		check(view.get_muzzle_global_position().is_equal_approx(vm.get_node("Muzzle").global_position),
				id + ": origem de efeito deve vir do marcador real da boca do cano.")
		check(vm.get_node("MuzzleFlash").global_position.is_equal_approx(view.get_muzzle_global_position()),
				id + ": clarão deve acompanhar o cano.")
		var model_piece := "Blade" if id == "melee" else "Receiver"
		var piece: MeshInstance3D = vm.get_node(model_piece)
		check(piece.mesh == wm.get_node(model_piece).mesh, id + ": FP e TP compartilham malhas.")
		check(not piece.material_override.no_depth_test, id + ": profundidade interna das peças deve permanecer correta.")
		var body: Node3D = avatar.get_node("Body")
		var hand: Node3D = body.get_node("RightShoulder/Elbow/Hand")
		check(knife or hand.global_position.distance_to(wm.to_global(Vector3(0, -0.055, 0.02))) < 0.012,
				id + ": mão direita deve segurar a empunhadura sem flutuar.")
		if id != "melee":
			var support_hand: Node3D = body.get_node("LeftShoulder/Elbow/Hand")
			check(support_hand.global_position.distance_to(wm.to_global(world.get_grip_local_position("Left"))) < 0.012,
					id + ": mão esquerda deve apoiar a arma.")
			view.set_aiming(true)
			view._process(1.0 / 60.0)
			check(vm.position != SimpleGun.VIEW_HIP_POSITION, id + ": ADS deve começar suavemente.")
			settle(view)
			check(absf(vm.position.x) < 0.001 and not view.is_processing(), id + ": ADS centralizado deve parar processamento ocioso FP.")
			if id != "sniper":
				# 0.1.9: DMR (luneta) e escopeta tática (red dot) não têm massa de mira; a lente
				# fica no eixo x=0 do modelo e é fundida às peças "Detail", então o eixo é medido direto.
				var sight_local: Vector3 = vm.get_node("FrontSight").position if vm.has_node("FrontSight") else Vector3(0, 0.22, -0.25)
				check(absf(vm.to_global(sight_local).x) < 0.001,
						id + ": mira frontal deve ficar no eixo da câmera.")
			else:
				check(vm.find_children("ScopeRing*", "MeshInstance3D", false, false).size() == 2,
						"Sniper deve ter luneta vazada que não bloqueie o centro no ADS.")
		view.set_reload_progress(0.5)
		check(knife or vm.rotation.z > 0.3, id + ": recarga deve inclinar a arma no próprio grip.")
		view.set_reload_progress(1.0)
		check(knife or vm.rotation.is_zero_approx(), id + ": recarga finaliza sem acumular rotação.")
		view.set_reload_progress(NAN)
		check(vm.position.is_finite(), id + ": entradas inválidas não corrompem a pose.")
		view.flash_shot()
		if id == "melee":
			check(not vm.get_node("MuzzleFlash").visible and view._melee_left > 0,
					"Melee deve usar balanço próprio sem clarão de arma de fogo.")
		else:
			check(vm.get_node("MuzzleFlash").visible, id + ": disparo deve mostrar clarão visível.")
		# O mixer recebe um bloco real antes de trocar o stream nesta mesma voz.
		await create_timer(0.035).timeout
		settle(view)
		# A faca mantém o processamento para o balanço/rastro contínuo da lâmina.
		check(not vm.get_node("MuzzleFlash").visible and (knife or not view.is_processing()), id + ": efeitos devem terminar sem processo FP ocioso.")
		view.play_reload_sound()
		await create_timer(0.035).timeout
		view.play_empty_sound()
		await create_timer(0.035).timeout
		check(view.get_node("ActionAudio").stream == load("res://audio/weapons/" + id + "_empty.wav"),
				id + ": clique deve usar o sample específico da arma.")
		check(view.get_node("ShotAudio").stream == load("res://audio/weapons/" + id + "_shot.wav"),
				id + ": tiro deve usar o sample específico da arma.")
		var before := sounds.size()
		view.audio_enabled = false
		view.flash_shot()
		view.play_reload_sound()
		check(sounds.size() == before, id + ": armas remotas não podem emitir sons locais.")
		view.audio_enabled = true
		view.set_enabled(false)
		check(not vm.get_node("MuzzleFlash").visible, id + ": ocultar arma remove efeitos transitórios.")
		view.stop_sounds()
		check(not view.get_node("ShotAudio").playing and not view.get_node("ActionAudio").playing,
				id + ": morte/saída interrompe ambas as vozes.")
		view.set_enabled(true)
		check(view.find_children("*", "Light3D").is_empty() and view.find_children("*", "GPUParticles3D").is_empty(),
				id + ": efeitos não criam luzes ou partículas GPU por arma.")
	world.set_weapon("rifle")
	world.set_aim_pitch(0.5)
	check((-world.get_muzzle_global_transform().basis.z).y > 0.3,
			"Arma mundial deve acompanhar a inclinação vertical da mira.")
	world.set_enabled(false)
	var player: AnimationPlayer = avatar.animation_player
	var animation := player.get_animation("run")
	for track in animation.get_track_count():
		if "Shoulder" in str(animation.track_get_path(track)):
			check(animation.track_is_enabled(track), "Desativar arma deve devolver os braços às animações.")
	world.set_enabled(true)
	check(world._arms_owned, "Voltar à terceira pessoa deve recuperar a empunhadura.")
	stage.queue_free()
	await process_frame
	# AudioServer desfaz playbacks na thread do mixer, após a liberação dos nós.
	await create_timer(0.20).timeout
	check(SimpleGun._live_count == 0 and SimpleGun._shared_meshes.is_empty() and SimpleGun._shared_sounds.is_empty(),
			"A última arma liberada deve soltar malhas e streams compartilhados.")
	print("Modelos 0.0.5: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures > 0 else 0)
