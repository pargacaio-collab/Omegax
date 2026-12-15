extends SceneTree
## Poses de arma, transições e hitbox remoto: nenhum socket ou GPU é necessário.
var checks := 0
var failures := 0
var stage: Node3D


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func advance(gun: SimpleGun, frames: int = 100) -> void:
	for tick in frames:
		gun._process(1.0 / 60.0)


func span(gun: SimpleGun, speed: float, sprinting: bool = false, crouching: bool = false,
		aiming: bool = false, reload_progress: float = 0.0) -> float:
	gun.reset_locomotion()
	gun.set_aiming(aiming)
	gun.set_reload_progress(reload_progress)
	gun.set_locomotion(speed, sprinting, crouching, true)
	advance(gun)
	var minimum := INF
	var maximum := -INF
	for tick in 120:
		gun._process(1.0 / 60.0)
		var point: float = gun.get_node("Model").position.x
		minimum = minf(minimum, point)
		maximum = maxf(maximum, point)
	return maximum - minimum


func run() -> void:
	stage = Node3D.new()
	root.add_child(stage)
	var view := SimpleGun.new()
	view.audio_enabled = false
	view.set_viewmodel(true)
	stage.add_child(view)
	var world := SimpleGun.new()
	world.audio_enabled = false
	stage.add_child(world)
	var view_model: Node3D = view.get_node("Model")
	check(view_model.position.is_equal_approx(SimpleGun.VIEW_HIP_POSITION), "Arma parada mantém a empunhadura original.")
	var walking: float = span(view, 2.2)
	var running: float = span(view, 5.2)
	var sprinting: float = span(view, 7.8, true)
	check(walking > 0.01 and walking < 0.03, "Caminhar produz balanço pequeno e perceptível na primeira pessoa.")
	check(running > walking * 1.3, "Correr aumenta o balanço em relação à caminhada.")
	check(sprinting > running * 1.25 and sprinting < 0.06, "Corrida rápida tem animação mais forte, com amplitude limitada.")
	check(span(view, 1.35, false, true) < walking, "Movimento agachado reduz o balanço.")
	check(span(view, 5.2, false, false, true) < running * 0.15, "ADS reduz fortemente o balanço sem deslocar a mira.")
	check(span(view, 5.2, false, false, false, 0.5) < running * 0.3,
			"Durante recarga, a animação de recarregar prevalece sobre os passos.")
	view.set_reload_progress(0.0)
	var world_running: float = span(world, 5.2)
	check(world_running > 0.004 and world_running < running * 0.5,
			"Terceira pessoa também anima a arma, com ganho menor para não duplicar o torso.")
	view.set_aiming(false)
	view.set_locomotion(0.0)
	advance(view, 120)
	check(view_model.position.is_equal_approx(SimpleGun.VIEW_HIP_POSITION) and view_model.rotation.is_equal_approx(SimpleGun.VIEW_HIP_ROTATION),
			"Parar recupera posição e rotação exatas, sem acumular deslocamento.")
	check(not view.is_processing(), "Viewmodel parado suspende o processamento de animação.")
	view.set_locomotion(7.8, true)
	advance(view, 40)
	var before: float = view._motion_phase
	view.set_enabled(false)
	for _frame in 15:
		await process_frame
	check(is_equal_approx(view._motion_phase, before), "Arma oculta conserva a fase sem calcular animações invisíveis.")
	check(not view.is_processing(), "A perspectiva oculta suspende seus callbacks de animação.")
	var retained: float = view._motion_phase
	view.set_enabled(true)
	check(is_equal_approx(view._motion_phase, retained), "Retornar à perspectiva preserva a fase, sem reiniciar o ciclo.")
	view.reset_locomotion()
	check(view_model.position.is_equal_approx(SimpleGun.VIEW_HIP_POSITION), "Morte ou respawn pode limpar o balanço imediatamente.")
	check(not view.is_processing(), "Após limpar o movimento, não há processamento ocioso da arma FP.")
	view.set_locomotion(5.2, false, false, false)
	advance(view)
	check(view_model.position.is_equal_approx(SimpleGun.VIEW_HIP_POSITION), "Sem contato com o chão não há passos artificiais no ar.")
	view.set_locomotion(NAN, true)
	advance(view)
	check(view_model.position.is_finite() and view_model.rotation.is_finite(), "Velocidade inválida não corrompe as transformações.")
	view.reset_locomotion()
	view.set_locomotion(7.8, true)
	advance(view, 30)
	var muzzle: Vector3 = view.get_muzzle_global_position()
	check(muzzle.is_equal_approx(view_model.get_node("Muzzle").global_position), "Efeitos continuam presos ao marcador real do cano em movimento.")
	for id in SimpleGun.WEAPON_IDS:
		view.set_weapon(id)
		advance(view, 20)
		check(view.get_muzzle_global_position().is_finite(), "Arma " + id + " suporta o balanço sem perder seu cano.")
	view.reset_locomotion()
	_test_remote()
	stage.queue_free()
	await process_frame
	await create_timer(0.2).timeout
	print("Balanço e postura 0.0.6: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures > 0 else 0)


func _test_remote() -> void:
	var first: RemotePlayer = load("res://scenes/remote_player.tscn").instantiate()
	var second: RemotePlayer = load("res://scenes/remote_player.tscn").instantiate()
	stage.add_child(first)
	stage.add_child(second)
	first.set_snapshot(Vector3.ZERO, 0.0, 5, 100, true, 0)
	second.set_snapshot(Vector3(3, 0, 0), 0.0, 2, 100, true, 0)
	var first_shape: CollisionShape3D = first.get_node("HitBody/CollisionShape3D")
	var second_shape: CollisionShape3D = second.get_node("HitBody/CollisionShape3D")
	check(first_shape.shape != second_shape.shape, "Os avatares não compartilham a cápsula de colisão que muda ao agachar.")
	check(is_equal_approx((first_shape.shape as CapsuleShape3D).height, 1.15)
			and is_equal_approx(first_shape.position.y, 0.575), "Agachar reduz o alvo remoto e mantém os pés no mesmo chão.")
	check(is_equal_approx((second_shape.shape as CapsuleShape3D).height, 1.8), "Agachar um amigo não reduz o alvo dos outros jogadores.")
	first.mannequin.animation_player.advance(0.35)
	first.gun._process(0.0)
	var crouch_animation: Animation = first.mannequin.animation_player.get_animation("crouch_walk")
	var shoulder_positions_owned_by_animation := true
	for track in crouch_animation.get_track_count():
		var path := str(crouch_animation.track_get_path(track))
		if "Shoulder" in path and path.ends_with(":position"):
			shoulder_positions_owned_by_animation = shoulder_positions_owned_by_animation and crouch_animation.track_is_enabled(track)
	check(shoulder_positions_owned_by_animation,
			"A empunhadura IK preserva os tracks de posição dos ombros usados para agachar.")
	var right_hand: Node3D = first.mannequin.get_node("Body/RightShoulder/Elbow/Hand")
	check(right_hand.global_position.distance_to(first.gun.get_node("Model").to_global(Vector3(0, -0.055, 0.02))) < 0.012,
			"A mão continua na empunhadura enquanto o corpo está agachado.")
	check(first.gun._locomotion_crouching and is_equal_approx(first.gun._locomotion_speed, 1.35),
			"Snapshot de caminhada agachada atualiza animação da arma remota.")
	first.set_snapshot(Vector3.ZERO, 0.0, 6, 100, true, 0)
	check(first.gun._locomotion_crouching and is_zero_approx(first.gun._locomotion_speed), "Agachado parado não balança como se estivesse andando.")
	first.set_snapshot(Vector3.ZERO, 0.0, 4, 100, true, 0)
	check(first.gun._locomotion_sprinting and is_equal_approx(first.gun._locomotion_speed, 7.8), "Corrida rápida recebida anima a arma do amigo.")
	check(is_equal_approx((first_shape.shape as CapsuleShape3D).height, 1.8), "Levantar restaura a cápsula remota.")
	advance(first.gun, 30)
	check(first.gun._motion_weight > 1.0, "Arma em terceira pessoa também alcança o ciclo de corrida rápida.")
	first.set_snapshot(Vector3.ZERO, 0.0, 0, 0, false, 0)
	check(is_zero_approx(first.gun._motion_weight) and first.gun._motion_offset.is_zero_approx(), "Morte remota limpa o balanço imediatamente.")
	check(not first.gun.audio_enabled and first.get_node("HitBody").collision_layer == 0,
			"Posturas não ativam sons remotos ou hitbox de personagens mortos.")
	first.set_snapshot(Vector3.ZERO, 0.0, 0, 100, true, 1)
	check(not first.gun._locomotion_crouching and not first.gun._locomotion_sprinting,
			"Respawn não retém corrida rápida ou agachamento da vida anterior.")
