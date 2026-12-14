extends SceneTree
## Integração com a cena real, sem servidor, com toques nativos do Android.

const Profile = preload("res://scripts/profile_009.gd")
const Settings = preload("res://scripts/user_settings.gd")
const Layout = preload("res://scripts/hud_layout.gd")
var _world: Node3D
var _checks := 0
var _failures := 0
var _finger := 900
var _saved: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _check(value: bool, caption: String) -> void:
	_checks += 1
	if not value:
		_failures += 1
		push_error(caption)


func _frames(count := 2) -> void:
	for _frame in count:
		await process_frame


func _touch(id: int, point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = point
	event.pressed = pressed
	root.push_input(event, true)


func _drag(id: int, point: Vector2, previous: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = id
	event.position = point
	event.relative = point - previous
	root.push_input(event, true)


func _tap(point: Vector2) -> void:
	_finger += 1
	_touch(_finger, point, true)
	_touch(_finger, point, false)
	await _frames()


func _swipe(start: Vector2, finish: Vector2) -> void:
	_finger += 1
	_touch(_finger, start, true)
	var previous := start
	for index in range(1, 7):
		var point := start.lerp(finish, float(index) / 6.0)
		_drag(_finger, point, previous)
		previous = point
	_touch(_finger, finish, false)
	await _frames()


func _button(node: Node, caption: String) -> BaseButton:
	for candidate in node.find_children("*", "BaseButton", true, false):
		# 0.1.6+: cartões da roda de emotes identificam o nome pela dica.
		if (str(candidate.get("text")) == caption or candidate.tooltip_text == caption) and candidate.is_visible_in_tree():
			return candidate
	return null


func _run() -> void:
	for path in [Profile.PATH, Settings.PATH, Layout.PATH, "user://omega_x_inventory.cfg", "user://graphics.cfg"]:
		_saved[path] = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Profile.reload()
	Settings._cache.clear()
	Profile.create_nick("Integracao009")
	Profile.set_selected("skin", "martin")
	Profile.set_selected("wrap", "nebula")
	Profile.set_selected("melee", "circuit")
	Settings.set_value("language", "pt")
	Settings.set_value("show_fps", true)
	Settings.set_value("camera_sensitivity", 1.72)
	Settings.set_value("aim_sensitivity", 0.41)
	Input.emulate_mouse_from_touch = false
	Input.emulate_touch_from_mouse = false
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	set_meta("graphics_quality", "economy")
	set_meta("grass_quality", 0)
	var session := root.get_node("Session")
	session.set_game_mode("pvp")
	_world = load("res://scenes/main.tscn").instantiate()
	root.add_child(_world)
	await _frames(30)
	for _wait in 240:
		if _world.match_ui.minimap.is_map_ready():
			break
		await process_frame
	var combat = _world.online_world
	var controls: MobileControls = _world.controls
	var hud: GameHUD = combat._hud
	var ui = _world.match_ui
	var player: FlatPlayer = _world.player
	_check(is_instance_valid(ui) and is_instance_valid(_world.world_props), "A cena real conecta interface e novos elementos do mapa.")
	_check(is_equal_approx(_world.terrain.get_map_half_extent(), 288), "A cena usa o terreno ampliado de 576 metros.")
	_check(player.mannequin.has_method("get_skin_id") and player.mannequin.get_skin_id() == "martin", "A skin equipada no perfil chega ao jogador real.")
	_check(str(player.get_cosmetics().wrap) == "nebula" and str(player.get_cosmetics().melee) == "circuit", "Envelope e lâmina do perfil chegam ao jogador.")
	_check(ui.minimap.is_map_ready(), "O minimapa termina de amostrar o terreno real em lotes.")
	_check(_world.zombie_world.get_snapshot().get("enemies", []).is_empty(), "PVP solo de treino não cria zumbis.")
	_check(ui._fps_label.is_visible_in_tree(), "Mostrar FPS aplica-se à interface da partida.")
	_check(is_equal_approx(_world.camera_rig.camera_sensitivity, 1.72) and is_equal_approx(_world.camera_rig.aim_sensitivity, 0.41), "Sensibilidades persistidas chegam à câmera e à mira.")
	_check(not paused and not controls.input_blocked, "A partida começa sem bloqueio ou pausa indevida.")
	var sfx_bus := AudioServer.get_bus_index("SFX")
	_check(sfx_bus >= 0 and AudioServer.get_bus_index("Music") >= 0, "A partida tem canais de música e efeitos separados.")
	Settings.set_value("sfx_volume", 0.0)
	Settings.apply_audio()
	_check(sfx_bus >= 0 and AudioServer.is_bus_mute(sfx_bus), "Silenciar efeitos nas configurações silencia o canal de áudio real.")
	var wrong_routes := PackedStringArray()
	var voice_count := 0
	for node in _world.find_children("*", "", true, false):
		if node is AudioStreamPlayer or node is AudioStreamPlayer3D:
			voice_count += 1
			# 0.1.9: vento, mar, fogo e rangidos das casas usam o canal "Ambient"
			# (volume do ambiente); os demais efeitos continuam no "SFX".
			if str(node.get("bus")) not in ["SFX", "Ambient"]:
				wrong_routes.append(str(node.get_path()))
	_check(voice_count >= 8 and wrong_routes.is_empty(), "As vozes reais de passos, armas, casas e combate obedecem ao volume de efeitos: %s" % ", ".join(wrong_routes))
	Settings.set_value("sfx_volume", 0.8)
	Settings.apply_audio()
	_check(not AudioServer.is_bus_mute(sfx_bus), "Restaurar o volume libera o canal de efeitos.")

	# O emote deve sair da interface e esconder as armas reais de ambas as perspectivas.
	await _tap(ui._widgets.emote_button.get_global_rect().get_center())
	_check(ui._emote_panel.visible and controls.input_blocked, "Toque abre o seletor de emotes e bloqueia as ações por baixo.")
	await _tap(_button(ui, "Meditação Flutuante").get_global_rect().get_center())
	_check(player.is_emoting() and str(combat._active_emote) == "fusion_011", "O emote escolhido chega ao jogador e ao estado de combate.")
	_check(not combat._gun.visible and not combat._view_gun.visible, "O emote esconde armas de primeira e terceira pessoa.")
	combat.stop_emote()
	await _frames()
	_check(not player.is_emoting() and combat._gun.visible, "Encerrar o emote restaura a arma equipada.")
	await _tap(ui._widgets.emote_button.get_global_rect().get_center())
	_world._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames()
	await _tap(_button(_world._pause_menu, "CONTINUAR").get_global_rect().get_center())
	_check(not ui._emote_panel.visible or controls.input_blocked,
			"Continuar uma pausa não deixa um seletor aberto com o combate liberado por baixo.")
	ui._emote_open = false
	ui._emote_panel.hide()
	ui._update_input_block()

	# Toque no mapa segue a mesma projeção até o marcador tridimensional.
	await _tap(ui.minimap.get_global_rect().get_center())
	var at := Vector3(-50, 0, -70)
	await _tap(ui.minimap.global_position + ui.minimap.world_to_map(at))
	_check(_world._marker_nodes.has(1), "Marcar no minimapa cria um marcador dentro do mundo 3D.")
	if _world._marker_nodes.has(1):
		var marker: Node3D = _world._marker_nodes[1]
		_check(Vector2(marker.global_position.x, marker.global_position.z).distance_to(Vector2(at.x, at.z)) < 0.01,
				"O marcador 3D conserva a posição geográfica exata.")
	await _tap(ui.minimap.global_position + ui.minimap.get_close_rect().get_center())
	_check(not ui.minimap.expanded and not controls.input_blocked, "Fechar o mapa devolve a entrada ao jogador.")

	# Modal que não pausa não pode aceitar ações de teclado ou toque do jogo.
	await _tap(ui._widgets.emote_button.get_global_rect().get_center())
	_check(ui._emote_panel.visible and controls.input_blocked, "Abrir os emotes no treino solo bloqueia o jogo por baixo.")
	_check(not ui._chat_toggle.is_visible_in_tree(), "O treino solo não oferece chat sem outros jogadores.")
	var ammo_before: int = combat._ammo
	var position_before := player.global_position
	Input.action_press("fire")
	Input.action_press("move_forward")
	await _frames(8)
	Input.action_release("fire")
	Input.action_release("move_forward")
	_check(combat._ammo == ammo_before, "Um seletor de emotes aberto não pode disparar a arma por teclado.")
	_check(player.global_position.distance_to(position_before) < 0.04, "Um seletor de emotes aberto não pode mover o jogador por teclado.")
	ui._emote_open = false
	ui._emote_panel.hide()
	ui.refresh_input_block()
	player.stop()
	await _frames()

	# Voltar mantém a cena e apresenta o menu de ajustes, que usa toque nativo.
	_world._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames()
	_check(is_instance_valid(_world._pause_menu) and paused and controls.input_blocked, "Voltar no Android abre a pausa sem sair da cena.")
	var pause_menu = _world._pause_menu
	var sliders: Array[Node] = pause_menu.find_children("*", "HSlider", true, false)
	# 0.1.9: 4 eixos + assistência de mira + música, efeitos, interface e ambiente.
	_check(sliders.size() == 9, "A mini tela oferece eixos separados de câmera/mira, assistência de mira e os quatro volumes.")
	var slider: HSlider = sliders[0]
	pause_menu._scroll.ensure_control_visible(slider)
	await _frames()
	var slider_rect := slider.get_global_rect()
	await _swipe(slider_rect.position + Vector2(slider_rect.size.x * 0.3, slider_rect.size.y * 0.5),
			slider_rect.position + Vector2(slider_rect.size.x * 0.8, slider_rect.size.y * 0.5))
	_check(float(Settings.get_value("camera_sensitivity_x", 1.0)) > 2, "Arrastar horizontalmente o ajuste da pausa salva a sensibilidade real.")
	var scroll_before: int = pause_menu._scroll.scroll_vertical
	var sensitivity_before: float = slider.value
	var slider_center := slider.get_global_rect().get_center()
	await _swipe(slider_center, slider_center + Vector2(0, -100))
	_check(pause_menu._scroll.scroll_vertical > scroll_before and is_equal_approx(slider.value, sensitivity_before),
			"Arrastar verticalmente sobre um ajuste rola a pausa sem modificar seu valor.")
	var continue_button := _button(pause_menu, "CONTINUAR")
	pause_menu._scroll.ensure_control_visible(continue_button)
	await _frames()
	await _tap(continue_button.get_global_rect().get_center())
	_check(not is_instance_valid(_world._pause_menu) and not paused, "Continuar fecha o menu por toque e devolve a partida.")
	_check(is_equal_approx(_world.camera_rig.camera_sensitivity_x, float(Settings.get_value("camera_sensitivity_x", 1.0))), "A câmera recebe o novo ajuste ao continuar.")
	_world._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames()
	_world._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await _frames()
	_check(is_instance_valid(_world._pause_menu) and paused, "Voltar de bloqueio ou suspensão mantém a mini tela aberta.")
	_world._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames()
	_check(not paused and not is_instance_valid(_world._pause_menu), "Voltar novamente fecha só a mini tela.")

	# O editor anterior continua sendo o dono do toque, incluindo novos widgets.
	var editor_ammo_before: int = combat._ammo
	hud.open_hud_editor()
	await _frames()
	var editor = hud._editor
	_check(is_instance_valid(editor) and not editor._panel.visible and paused, "Editar HUD abre no modo de arraste livre já corrigido.")
	_check(hud.hud_layout.has_element("minimap") and hud.hud_layout.has_element("emote_button"), "Os elementos novos entram no editor existente.")
	editor.select_element("damage")
	var start: Vector2 = hud.hud_layout.get_rect("joystick", hud.size).get_center()
	var finish := start + Vector2(55, -18)
	await _swipe(start, finish)
	_check(hud.hud_layout.get_rect("joystick", hud.size).get_center().distance_to(finish) < 1,
			"Arrastar o joystick funciona mesmo tendo selecionado o efeito de dano.")
	_check(combat._ammo == editor_ammo_before, "Arrastar no editor integrado não consome munição nem dispara a arma.")
	editor.select_element("look_hint")
	await _tap(editor._selected_visible.get_global_rect().get_center())
	_check(hud.hud_layout.is_visible("look_hint"), "Mostrar item recupera a informação vermelha no editor integrado.")
	await _tap(_button(editor, "Salvar e sair").get_global_rect().get_center())
	_check(not is_instance_valid(hud._editor) and not paused, "Salvar e sair fecha apenas o editor e retorna ao jogo.")

	# A morte exige um pedido após o tempo mínimo; esperar não renasce sozinho.
	combat._solo_protection = 0
	combat.apply_enemy_damage(100)
	await _frames()
	_check(not combat.is_local_alive() and ui._death_panel.visible, "Morte real abre Renascer sem espectador no treino solo.")
	combat.request_respawn()
	_check(not combat.is_local_alive(), "O clique antecipado não ignora o tempo mínimo de renascimento.")
	combat._tick_solo_health(4.0)
	ui.set_match_stats(combat.get_match_stats())
	_check(not combat.is_local_alive() and not ui._respawn_button.disabled, "Terminar a contagem só libera o botão; não renasce automaticamente.")
	await _tap(ui._respawn_button.get_global_rect().get_center())
	_check(combat.is_local_alive() and combat._solo_health == 100 and player.is_physics_processing(), "O toque em Renascer restaura a vida e a física do jogador.")
	await _frames(10)
	_check(not ui._death_panel.visible and not controls.input_blocked, "Depois de renascer a interface retira os bloqueios de morte.")

	paused = false
	_world.queue_free()
	await _frames()
	for action in ["fire", "move_forward"]:
		Input.action_release(action)
	for path in _saved:
		if _saved[path] == null:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		else:
			var file := FileAccess.open(path, FileAccess.WRITE)
			file.store_buffer(_saved[path])
	Profile.reload()
	Settings._cache.clear()
	print("Integração real 0.0.9: ", _checks - _failures, "/", _checks, " verificações aprovadas.")
	quit(1 if _failures > 0 else 0)
