extends SceneTree
## Alcance real, geração escalonada e preferências migradas para o lobby 0.0.9.

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	call_deferred("run")


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func settle(field: GrassField) -> void:
	while field.get_pending_chunk_count() > 0:
		field._physics_process(1.0 / 60.0)


func touch(id: int, point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = point
	event.pressed = pressed
	root.push_input(event, true)


func frames() -> void:
	await process_frame
	await process_frame


func run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var player := Node3D.new()
	holder.add_child(player)
	for quality in 6:
		var field := GrassField.new()
		field.distance_quality = quality
		holder.add_child(field)
		field.configure(player)
		field.set_physics_process(false)
		check(is_equal_approx(field.get_render_distance(), [16.0, 32.0, 48.0, 64.0, 96.0, 128.0][quality]), "Cada preset deve ampliar o raio real.")
		var pool_count: int = field.get_child_count()
		check(pool_count == [25, 81, 169, 289, 169, 289][quality], "O pool deve ter limite conhecido por preset.")
		check(is_equal_approx(float(field._material.get_shader_parameter("fade_end")), field.get_render_distance()), "O shader deve usar a distância escolhida.")
		if quality > 0:
			var pending: int = field.get_pending_chunk_count()
			check(pending > 0, "A geração distante deve ser distribuída entre ticks.")
			field._physics_process(1.0 / 60.0)
			check(pending - field.get_pending_chunk_count() == 4, "Um tick deve preencher somente quatro chunks distantes.")
		settle(field)
		var max_radius: float = 0.0
		for cell in field._chunk_cells:
			max_radius = maxf(max_radius, float(maxi(absi(cell.x), absi(cell.y))) * field.get_chunk_size())
		check(max_radius >= field.get_render_distance(), "O pool deve cobrir todo o raio, inclusive a borda das células.")
		check(field.get_total_instance_count() <= 6000, "LOD distante deve limitar tufos a 6000 no perfil equilibrado.")
		var nodes_before: Array[int] = []
		for chunk in field._chunks:
			nodes_before.append(chunk.get_instance_id())
		player.position = Vector3(97.0, 0.0, -43.0)
		field._physics_process(1.0 / 60.0)
		settle(field)
		var reused: bool = pool_count == field.get_child_count()
		for index in field._chunks.size():
			reused = reused and nodes_before[index] == field._chunks[index].get_instance_id()
		check(reused, "Mover o jogador deve reciclar os mesmos nós.")
		check(field.get_total_instance_count() <= 6000, "Mover o centro não pode acumular densidade alta nos anéis distantes.")
		var center_slot: int = field._slot_for(field._last_cell)
		check(field._chunks[center_slot].multimesh.instance_count == (64 if quality < 4 else 256), "O centro deve manter a densidade próxima após mudar de célula.")
		field.enabled = false
		check(field.get_total_instance_count() == 0 and not field.is_physics_processing(), "Desativar continua suspendendo grama e atualização.")
		field.queue_free()
		player.position = Vector3.ZERO
		await process_frame
	holder.queue_free()
	await process_frame

	# O lobby 0.0.9 exige nick e abre gráficos em uma aba própria.
	var profile: Script = load("res://scripts/profile_009.gd")
	var backups := {}
	for path in ["user://graphics.cfg", profile.PATH]:
		backups[path] = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null
	profile.reload()
	if not profile.has_nick():
		check(bool(profile.create_nick("GrassTester009").ok), "A fixture cria um perfil temporário válido sem ignorar a exigência de nick.")
	var metadata := {}
	for key in ["graphics_quality", "view_distance", "grass_quality", "day_night_enabled", "time_of_day", "graphics_from_launcher", "game_mode"]:
		metadata[key] = {"present": has_meta(key), "value": get_meta(key) if has_meta(key) else null}
		if has_meta(key):
			remove_meta(key)
	root.size = Vector2i(960, 540)
	var menu = load("res://scenes/launcher.tscn").instantiate()
	root.add_child(menu)
	await frames()
	var tab: Button = menu._tabs.settings
	touch(90, tab.get_global_rect().get_center(), true)
	touch(90, tab.get_global_rect().get_center(), false)
	await frames()
	check(menu._current_page == "settings", "Um toque abre a aba de configurações do lobby 0.0.9.")
	var scroll: ScrollContainer = menu._menu_scroll
	var selected_quality: int = menu.quality_option.selected
	var option: Button = menu.quality_option.buttons[(selected_quality + 1) % 4]
	scroll.ensure_control_visible(option)
	await frames()
	var before_scroll := scroll.scroll_vertical
	var origin := option.get_global_rect().get_center()
	touch(91, origin, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 91
	drag.position = origin + Vector2(0, -70)
	drag.relative = Vector2(0, -70)
	root.push_input(drag, true)
	check(menu._touch_scrolling and scroll.scroll_vertical > before_scroll, "Arrastar uma opção deve rolar os ajustes na tela de 960×540.")
	touch(91, drag.position, false)
	await frames()
	check(menu.quality_option.selected == selected_quality, "Rolar sobre uma opção não altera a qualidade escolhida.")
	check(menu._active_touch == -99 and not menu._touch_scrolling, "Soltar a rolagem encerra a captura sem ativar botões.")
	scroll.scroll_vertical = roundi(scroll.get_v_scroll_bar().max_value)
	await frames()
	var hidden: Button = menu.quality_option.buttons[0]
	# O painel 0.1.7 é mais longo: a opção pode ficar só parcialmente recortada.
	# Vale o mesmo contrato para a parte que está fora do recorte.
	var clipped_point := Vector2(hidden.get_global_rect().get_center().x, hidden.get_global_rect().position.y + 4.0)
	check(not scroll.get_global_rect().has_point(clipped_point)
			and menu._control_at(clipped_point) != hidden,
			"Uma opção fora do recorte do painel não pode capturar toque.")
	check(menu.grass_option.get_item_count() == 6, "O lobby mantém os seis alcances de grama.")
	menu.grass_option.select(3)
	menu._save_preferences()
	menu._loading_preferences = true
	menu.grass_option.select(0)
	menu._loading_preferences = false
	menu._load_preferences()
	check(menu.grass_option.selected == 3, "O alcance persiste no arquivo e é restaurado sem reiniciar o jogo.")
	check(not menu.has_method("build_restart_args"), "As opções de grama não escolhem renderizador nem reiniciam o motor.")
	menu._apply_game_preferences()
	check(int(get_meta("grass_quality")) == 3, "As preferências publicam o alcance antes de alocar a grama.")
	# Verifica a aplicação na cena real, sem iniciar uma partida pela UI.
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	check(game.grass.distance_quality == 3 and is_equal_approx(game.grass.get_render_distance(), 64.0),
			"A cena principal aplica o alcance de 64 m selecionado no novo lobby.")
	game.queue_free()
	menu.queue_free()
	await frames()
	await create_timer(0.08).timeout
	for key in metadata:
		if bool(metadata[key].present):
			set_meta(key, metadata[key].value)
		elif has_meta(key):
			remove_meta(key)
	for path in backups:
		if backups[path] == null:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		else:
			var output := FileAccess.open(path, FileAccess.WRITE)
			output.store_buffer(backups[path])
	profile.reload()
	print("Alcance da grama 0.0.9: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures else 0)
