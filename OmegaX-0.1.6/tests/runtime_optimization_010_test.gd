extends SceneTree
## Testa a cena real e os contratos preservados das configurações/efeitos.

const Settings = preload("res://scripts/user_settings.gd")
const Profile = preload("res://scripts/profile_009.gd")
var _checks := 0
var _failures := 0
var _world: Node3D


func _initialize() -> void:
	call_deferred("_run")


func _check(value: bool, message: String) -> void:
	_checks += 1
	if not value:
		_failures += 1
		push_error(message)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	Settings.set_value("camera_sensitivity", 1.25)
	var revision := Settings.get_revision()
	var consistent := true
	for _index in 300:
		consistent = consistent and is_equal_approx(float(Settings.get_value("camera_sensitivity")), 1.25)
	_check(consistent, "Leituras repetidas preservam o valor da preferência carregada.")
	_check(Settings.get_revision() == revision, "Leituras não alteram preferências ou sua revisão.")
	var snapshot := Settings.load_settings()
	snapshot.camera_sensitivity = 2.8
	_check(is_equal_approx(float(Settings.get_value("camera_sensitivity")), 1.25), "A cópia pública de configurações não permite alterar o cache.")
	_check(Settings.set_value("camera_sensitivity", 1.25) == OK and Settings.get_revision() == revision,
			"Reaplicar o mesmo valor preserva a revisão.")
	Settings.set_value("camera_sensitivity", 1.7)
	_check(Settings.get_revision() > revision, "Uma mudança real de preferência é identificada.")
	if not Profile.has_nick():
		Profile.create_nick("Runtime_010")
	var inventory := Profile.get_owned("emote")
	_check(inventory.size() >= 3, "A migração local preserva os emotes da primeira coleção.")
	inventory.clear()
	_check(Profile.get_owned("emote").size() >= 3, "A lista pública do inventário não expõe o cache mutável.")
	set_meta("graphics_quality", "economy")
	set_meta("grass_quality", 0)
	_world = load("res://scenes/main.tscn").instantiate()
	root.add_child(_world)
	await process_frame
	await process_frame
	_world._set_geometry_shadows(_world.zombie_world, true)
	var protected_count := _verify_effect_shadows(_world.zombie_world)
	_check(protected_count > 0, "A cena real contém os efeitos visuais preservados.")
	var feedback: Node3D = _world.online_world.get_node("CombatFeedback009")
	_world._set_geometry_shadows(feedback, true)
	_check(_verify_effect_shadows(feedback) > 0, "Efeitos locais também preservam a exclusão das sombras.")
	feedback.emit_lifecycle(_world.player.global_position, "spawn")
	_check(feedback.is_processing(), "A otimização mantém a animação de materialização funcional.")
	_check(_count_viewports(_world) == 0,
			"A partida não cria SubViewports extras do lobby.")
	_world.queue_free()
	await process_frame
	await create_timer(0.18, true).timeout
	print("Runtime 0.1.0: ", _checks - _failures, "/", _checks, " verificações aprovadas.")
	quit(1 if _failures else 0)


func _verify_effect_shadows(parent: Node, under_effect := false) -> int:
	under_effect = under_effect or parent is CombatFeedback009
	var count := 0
	if under_effect and parent is GeometryInstance3D:
		count += 1
		_check(parent.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				"Partículas e números de dano não voltam a desenhar sombras: " + str(parent.name))
	for child in parent.get_children():
		count += _verify_effect_shadows(child, under_effect)
	return count


func _count_viewports(parent: Node) -> int:
	var count := 1 if parent is SubViewport else 0
	for child in parent.get_children():
		count += _count_viewports(child)
	return count
