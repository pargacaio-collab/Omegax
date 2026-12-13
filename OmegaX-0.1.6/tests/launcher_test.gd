extends SceneTree
## Lobby 0.0.9: migração gráfica, toque/rolagem e transições reais com carregamento.

var checks := 0
var failures := 0
var presses := 0
const META_KEYS := ["graphics_quality", "view_distance", "grass_quality", "day_night_enabled", "time_of_day", "graphics_from_launcher", "game_mode"]
const Profile = preload("res://scripts/profile_009.gd")


func _initialize() -> void:
	call_deferred("run")


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func frames(count: int = 2) -> void:
	for index in count:
		await process_frame


func touch(id: int, point: Vector2, pressed: bool, canceled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = point
	event.pressed = pressed
	event.canceled = canceled
	root.push_input(event, true)


func reveal(menu: Control, control: Control) -> void:
	var in_settings: bool = menu._menu_scroll.is_ancestor_of(control)
	var page := "settings" if in_settings else "play"
	if str(menu._current_page) != page:
		var tab: Button = menu._tabs[page]
		var point := tab.get_global_rect().get_center()
		touch(900, point, true)
		touch(900, point, false)
		await frames()
	if in_settings:
		menu._menu_scroll.ensure_control_visible(control)
	await frames()


func tap(menu: Control, id: int, button: Button) -> void:
	await reveal(menu, button)
	var center := button.get_global_rect().get_center()
	touch(id, center, true)
	touch(id, center, false)


func wait_scene(path: String, timeout: int = 12000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path and root.get_node_or_null("LoadingOverlay010") == null:
			await frames()
			return true
	return false


func clear_meta() -> void:
	for key in META_KEYS:
		if has_meta(key):
			remove_meta(key)


func forbidden_text(node: Node) -> bool:
	if node is Label or node is Button:
		var label := str(node.text).to_lower()
		if label.contains("vulkan") or label.contains("opengl") or label.contains("renderizador"):
			return true
	for child in node.get_children():
		if forbidden_text(child):
			return true
	return false


func run() -> void:
	var profile_backup: Variant = FileAccess.get_file_as_bytes(Profile.PATH) if FileAccess.file_exists(Profile.PATH) else null
	Profile.reload()
	if not Profile.has_nick():
		check(bool(Profile.create_nick("LauncherTester009").ok), "O teste cria um perfil temporário antes de abrir o lobby, preservando a exigência de nick.")
	Input.emulate_mouse_from_touch = false
	Input.emulate_touch_from_mouse = false
	var had_settings := FileAccess.file_exists("user://graphics.cfg")
	var previous := FileAccess.get_file_as_bytes("user://graphics.cfg") if had_settings else PackedByteArray()
	var metadata: Dictionary = {}
	for key in META_KEYS:
		if has_meta(key):
			metadata[key] = get_meta(key)
	clear_meta()
	var legacy := ConfigFile.new()
	legacy.set_value("graphics", "renderer", "mobile")
	legacy.set_value("graphics", "quality", "balanced")
	legacy.set_value("graphics", "view_distance", 360)
	legacy.set_value("graphics", "grass_quality", 3)
	legacy.set_value("other", "preserved", "kept")
	legacy.save("user://graphics.cfg")
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(960, 540)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	var menu = load("res://scenes/launcher.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await frames(3)
	check(root.content_scale_size == Vector2i(1280, 720) and root.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS,
			"O menu deve restaurar a resolução da interface ao voltar do modo econômico.")
	check(menu.find_child("GameTitle", true, false).text == "OMEGA X" and str(menu.find_child("GameVersion", true, false).text).begins_with("0.1.5")
			and not str(menu.find_child("GameVersion", true, false).text).contains(preload("res://scripts/project_x_about_013.gd").CREATOR),
			"O lobby identifica a versão atual sem nome do criador no rodapé.")
	check(not forbidden_text(menu), "O menu não deve mostrar escolhas nem informações de renderizador.")
	check(not menu.has_method("build_restart_args") and not menu.has_method("launch_plan") and not menu.has_method("should_auto_start"),
			"O menu não deve reiniciar o engine nem avançar automaticamente por um seletor antigo.")
	check(menu.quality_option.get_item_count() == 4 and menu.distance_option.get_item_count() == 4 and menu.grass_option.get_item_count() == 6,
			"As opções devem oferecer quatro perfis, quatro alcances do mundo e seis alcances de grama.")
	check(menu.cycle_option.get_item_count() == 2 and menu.time_option.get_item_count() == 6,
			"O menu preserva o ciclo e oferece seis períodos para o modo Zumbi offline.")
	check(menu.quality_option.selected == 1 and menu.distance_option.selected == 2 and menu.grass_option.selected == 3,
			"As preferências gráficas da versão anterior devem migrar sem a escolha de driver.")
	for index in 4:
		await tap(menu, 10 + index, menu.quality_option.buttons[index])
		check(menu.quality_option.selected == index and get_meta("graphics_quality") == ["economy", "balanced", "high", "ultra"][index],
				"Cada perfil selecionado por toque deve chegar às preferências do mundo.")
	await tap(menu, 20, menu.distance_option.buttons[3])
	await tap(menu, 21, menu.grass_option.buttons[5])
	menu._select_mode("zombies")
	await tap(menu, 22, menu.cycle_option.buttons[1])
	await tap(menu, 23, menu.time_option.buttons[4])
	check(get_meta("view_distance") == 480 and get_meta("grass_quality") == 5, "O alcance máximo deve ser publicado antes de abrir o mapa.")
	check(not get_meta("day_night_enabled") and is_equal_approx(float(get_meta("time_of_day")), 22.0),
			"Pausar e iniciar à noite devem ser escolhas independentes da qualidade gráfica.")
	var saved := ConfigFile.new()
	saved.load("user://graphics.cfg")
	check(not saved.has_section_key("graphics", "renderer") and saved.get_value("other", "preserved", "") == "kept",
			"Salvar deve remover o driver antigo e preservar configurações não relacionadas.")
	check(saved.get_value("graphics", "quality") == "ultra" and saved.get_value("graphics", "grass_quality") == 5,
			"Qualidade e grama mais altas devem persistir no arquivo.")
	clear_meta()
	menu._load_preferences()
	check(menu.quality_option.selected == 3 and menu.distance_option.selected == 3 and menu.grass_option.selected == 5,
			"Reabrir as preferências deve restaurar todas as escolhas mais altas.")
	check(menu.cycle_option.selected == 1 and menu.time_option.selected == 4, "As escolhas de ciclo e hora devem persistir.")
	check(menu._nearest_time(NAN) == 1 and menu._nearest_time(-2.0) == 4,
			"Valores de hora inválidos devem ser tratados e horários negativos envolver24horas.")

	# A UI preserva sua base lógica de 720p no aparelho físico 960×540.
	root.size = Vector2i(960, 540)
	await reveal(menu, menu.quality_option.buttons[0])
	await frames(3)
	var before_scroll: int = menu._menu_scroll.scroll_vertical
	var selected := int(menu.quality_option.selected)
	var center: Vector2 = menu.quality_option.buttons[0].get_global_rect().get_center()
	touch(51, center, true)
	touch(52, center, false)
	check(menu._active_touch == 51, "Outro dedo não pode concluir o toque capturado.")
	var drag := InputEventScreenDrag.new()
	drag.index = 51
	drag.position = center + Vector2(0, -42)
	drag.relative = Vector2(0, -42)
	root.push_input(drag, true)
	check(menu._touch_scrolling and menu._menu_scroll.scroll_vertical > before_scroll, "Arrastar deve rolar as configurações em telas menores.")
	touch(51, drag.position, false)
	check(menu.quality_option.selected == selected and menu._active_touch == -99,
			"Soltar uma rolagem não deve alterar o perfil nem deixar o dedo preso.")
	menu._menu_scroll.scroll_vertical = roundi(menu._menu_scroll.get_v_scroll_bar().max_value)
	await frames()
	var hidden: Button = menu.quality_option.buttons[0]
	check(not menu._menu_scroll.get_global_rect().has_point(hidden.get_global_rect().get_center())
			and menu._control_at(hidden.get_global_rect().get_center()) != hidden,
			"Botões fora da área recortada não podem capturar toques.")
	await reveal(menu, menu.quality_option.buttons[0])
	center = menu.quality_option.buttons[0].get_global_rect().get_center()
	touch(53, center, true)
	menu.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	touch(53, center, false)
	check(menu.quality_option.selected == selected and menu._active_touch == -99,
			"Perder foco deve cancelar o toque sem ativar a opção.")
	await tap(menu, 54, menu.quality_option.buttons[0])
	check(menu.quality_option.selected == 0, "Um toque novo deve funcionar após o cancelamento por foco.")
	# Isola a contagem de ativação; o fluxo de cena real é exercitado logo abaixo.
	for connection in menu.start_button.get_signal_connection_list("pressed"):
		menu.start_button.disconnect("pressed", connection.callable)
	menu.start_button.pressed.connect(func(): presses += 1)
	await tap(menu, 55, menu.start_button)
	check(presses == 1, "Um toque no botão Jogar deve executar uma única ação.")
	await reveal(menu, menu.start_button)
	center = menu.start_button.get_global_rect().get_center()
	touch(56, center, true)
	touch(56, center, false, true)
	check(presses == 1, "Um toque cancelado não deve iniciar o jogo.")

	menu.quality_option.select(0)
	menu.distance_option.select(0)
	menu.grass_option.select(0)
	menu.cycle_option.select(1)
	menu.time_option.select(1)
	menu.start_current_game()
	var reached_game := await wait_scene("res://scenes/main.tscn")
	check(reached_game and current_scene.has_node("Terrain"), "Jogar passa pelo carregador e abre a cena principal real.")
	check(get_meta("graphics_quality") == "economy" and get_meta("view_distance") == 120,
			"Iniciar aplica a configuração antes dos nós do mapa.")
	check(not quit_on_go_back and not auto_accept_quit, "O jogo intercepta Voltar e o pedido de fechar.")
	if reached_game:
		var game: Node = current_scene
		game.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await frames()
		check(current_scene == game and is_instance_valid(game._pause_menu) and paused,
				"Voltar abre o menu rápido mantendo a partida, sem sair diretamente.")
		var back: Button
		for button in game._pause_menu.find_children("*", "Button", true, false):
			if button.text in ["VOLTAR AO LOBBY", "RETURN TO LOBBY"]:
				back = button
		if is_instance_valid(back):
			game._pause_menu._scroll.ensure_control_visible(back)
			await frames()
			var point := back.get_global_rect().get_center()
			touch(60, point, true)
			touch(60, point, false)
		var returned := await wait_scene("res://scenes/launcher.tscn")
		check(returned and not paused and not quit_on_go_back,
				"Voltar ao lobby no menu rápido carrega o lobby, sem restaurar saída automática.")
		if returned:
			check(current_scene.quality_option.selected == 0 and current_scene.cycle_option.selected == 1,
					"O lobby reaberto mantém as escolhas de qualidade e ciclo.")
			current_scene._next_game_mode = "zombies"
			current_scene.open_online_lobby()
			var network_lobby := await wait_scene("res://scenes/lobby.tscn")
			check(network_lobby, "Jogar com amigos passa pelo carregador e abre a sala de conexão.")
			check(root.get_node("Session").game_mode == "zombies", "A conexão preserva a escolha de modo zumbi.")
	root.get_node("Session").leave_room()
	root.get_node("Session").set_game_mode("explore")
	if current_scene != null:
		current_scene.queue_free()
		current_scene = null
	await frames()
	await create_timer(0.08).timeout
	clear_meta()
	for key in metadata:
		set_meta(key, metadata[key])
	if had_settings:
		var output := FileAccess.open("user://graphics.cfg", FileAccess.WRITE)
		output.store_buffer(previous)
		output.close()
	else:
		DirAccess.remove_absolute("user://graphics.cfg")
	if profile_backup == null:
		if FileAccess.file_exists(Profile.PATH):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(Profile.PATH))
	else:
		var profile_file := FileAccess.open(Profile.PATH, FileAccess.WRITE)
		profile_file.store_buffer(profile_backup)
	Profile.reload()
	print("Lobby/gráficos 0.0.9: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures else 0)
