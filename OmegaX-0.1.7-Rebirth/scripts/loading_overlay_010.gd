extends CanvasLayer
const Settings = preload("res://scripts/user_settings.gd")
const Prepare = preload("res://scripts/game_prepare_020.gd")
## Mantém a tela opaca durante a primeira compilação dos efeitos no renderizador.


func _init() -> void:
	name = "LoadingOverlay010"
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS


func finish_after_scene() -> void:
	var tree := get_tree()
	# change_scene_to_packed instala a nova cena no final do quadro.
	await tree.process_frame
	var scene := tree.current_scene
	if scene == null or not scene.has_method("warm_up_visuals"):
		queue_free()
		return
	var was_paused := tree.paused
	var session := tree.root.get_node_or_null("Session")
	var pause_allowed := session == null or preload("res://scripts/time_rules_011.gd").can_pause_simulation(str(session.get("game_mode")), bool(session.is_in_room()))
	if pause_allowed:
		tree.paused = true
	scene.set_meta("loading_visuals", true)
	var controls: Variant = scene.get("controls")
	if is_instance_valid(controls):
		controls.set_input_blocked(true)
	var ui: Variant = scene.get("match_ui")
	if is_instance_valid(ui) and ui.has_method("refresh_input_block"):
		ui.refresh_input_block()
	if scene.has_method("prepare_for_gameplay"):
		await scene.prepare_for_gameplay(_update_preparation)
	var effects: Node = scene.warm_up_visuals()
	# Os efeitos precisam ser desenhados dentro da câmera: ocultá-los não prepara
	# os shaders nem os glifos. A interface de carregamento cobre esses quadros.
	if DisplayServer.get_name() == "headless":
		for _frame in 2: await tree.process_frame
	else:
		# Subscribe before rendering and bound the wait: an unavailable Android
		# drawing surface must never acknowledge a loaded competitive player.
		var drawn := {"frames":0}
		var on_draw := func(): drawn.frames = int(drawn.frames) + 1
		RenderingServer.frame_post_draw.connect(on_draw)
		var draw_deadline := Time.get_ticks_msec() + 30000
		while int(drawn.frames) < 2 and Time.get_ticks_msec() < draw_deadline:
			await tree.process_frame
		if RenderingServer.frame_post_draw.is_connected(on_draw): RenderingServer.frame_post_draw.disconnect(on_draw)
		if int(drawn.frames) < 2:
			if is_instance_valid(effects): effects.queue_free()
			tree.paused = was_paused
			if is_instance_valid(session) and session.is_in_room():
				session.leave_room("O aparelho não concluiu a inicialização gráfica. A partida foi cancelada.")
			else:
				tree.change_scene_to_file("res://scenes/launcher.tscn")
			queue_free()
			return
	if is_instance_valid(effects):
		effects.queue_free()
	await tree.process_frame
	# 0.2.0: preparação geral (primeira abertura): passeia pelo mapa e volta ao lobby.
	if bool(tree.get_meta(Prepare.META, false)) and not (is_instance_valid(session) and session.is_in_room()):
		tree.set_meta(Prepare.META, false)
		await Prepare.sweep(scene, _update_install_sweep)
		_update_preparation(Settings.tr_text("Pronto", "Ready"), 1.0)
		var install := find_child("InstallScreen021", true, false)
		if install != null:
			install.complete()
			install.set_phase("sweep", 1.0, Settings.tr_text("Conteúdo instalado", "Content installed"))
			for i in 20: await tree.process_frame
		if is_instance_valid(session) and session.has_method("set_game_mode"):
			session.set_game_mode(str(tree.get_meta("omega_prepare_previous_mode", "explore")))
		tree.paused = was_paused
		# 0.2.1: o som do jogo volta só depois da instalação inteira.
		Prepare.restore_audio(tree)
		preload("res://scripts/scene_loader.gd").go(tree, "res://scenes/launcher.tscn", Settings.tr_text("Carregando lobby…", "Loading lobby…"))
		queue_free()
		return
	if is_instance_valid(session) and session.is_in_room() and session.has_method("notify_world_ready"):
		session.notify_world_ready()
		var deadline := Time.get_ticks_msec() + 190000
		while session.is_in_room() and session.is_loading_match() and Time.get_ticks_msec() < deadline:
			_update_preparation("Aguardando os outros jogadores", 1.0)
			await tree.process_frame
		if not session.is_in_room() or session.is_loading_match():
			if session.is_in_room(): session.leave_room("Tempo de carregamento esgotado.")
			tree.paused = was_paused
			queue_free()
			return
	tree.paused = was_paused
	if is_instance_valid(scene):
		scene.set_meta("loading_visuals", false)
		if scene.has_method("finish_preparing_gameplay"): scene.finish_preparing_gameplay()
		if is_instance_valid(ui) and ui.has_method("refresh_input_block"):
			ui.refresh_input_block()
	queue_free()


func _update_install_sweep(stage: String, value: float) -> void:
	var install := find_child("InstallScreen021", true, false)
	if install != null: install.set_phase("sweep", value, Settings.tr_text("Instalando mapa, efeitos e personagens", "Installing map, effects and characters"))
	_update_preparation(stage, value)


func _update_preparation(stage: String, value: float) -> void:
	var install := find_child("InstallScreen021", true, false)
	if install != null and bool(get_tree().get_meta(Prepare.META, false)):
		install.set_phase("world", value, Settings.tr_text("Preparando o mundo", "Preparing the world"))
	var status := find_child("LoadingStatus",true,false) as Label
	var bar := find_child("LoadingProgress",true,false) as ProgressBar
	if status != null: status.text = "%s — %d%%" % [stage,roundi(value*100.0)]
	if bar != null: bar.value = value*100.0
