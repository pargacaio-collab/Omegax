extends SceneTree
## Inventário adquirido, navegação por toque e descarte real do palco do lobby.

const Profile = preload("res://scripts/profile_009.gd")
const Settings = preload("res://scripts/user_settings.gd")
const Launcher = preload("res://scripts/launcher.gd")
const Loader = preload("res://scripts/scene_loader.gd")
var _checks := 0
var _failures := 0
var _finger := 1200
var _lobby: Control
var _backups: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _check(value: bool, message: String) -> void:
	_checks += 1
	if not value:
		_failures += 1
		push_error(message)


func _frames(count: int = 3) -> void:
	for _index in count:
		await process_frame


func _tap(control: Control) -> void:
	_check(is_instance_valid(control), "O controle de inventário está disponível.")
	if not is_instance_valid(control):
		return
	var ancestor := control.get_parent()
	while ancestor != null:
		if ancestor is ScrollContainer:
			ancestor.ensure_control_visible(control)
			await _frames()
			break
		ancestor = ancestor.get_parent()
	_finger += 1
	var point := control.get_global_rect().get_center()
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = _finger
		event.position = point
		event.pressed = pressed
		root.push_input(event, true)
	await _frames()


func _run() -> void:
	for path in [Profile.PATH, Settings.PATH, "user://graphics.cfg"]:
		_backups[path] = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null
	var legacy := ConfigFile.new()
	legacy.set_value("profile", "profile_id", "local_lobby_010_test")
	legacy.set_value("profile", "nick", "Lobby_010")
	legacy.set_value("profile", "xp", 650)
	legacy.set_value("profile", "emote", "victory_wave")
	legacy.save(Profile.PATH)
	Profile.reload()
	Settings.set_value("language", "pt")
	_check(Profile.get_nick() == "Lobby_010" and Profile.get_level() == 2 and Profile.get_xp() == 650,
			"Migrar o perfil conserva nick, XP e nível.")
	_check(Profile.get_selected("emote") == "sync_011" and Profile.get_owned("emote").size() == 8,
			"O perfil antigo migra a saudação retirada e concede a nova coleção de oito danças.")
	var owned := Profile.get_owned("skin")
	var owned_count := owned.size()
	owned.clear()
	var snapshot := Profile.data()
	snapshot.inventory.skin.clear()
	snapshot.nick = "Alterado"
	_check(owned_count >= 5 and Profile.get_owned("skin").size() == owned_count and Profile.get_nick() == "Lobby_010",
			"Consultas públicas não expõem o inventário ou o perfil para mutação externa.")
	_check(Profile.set_selected("emote", "nao_adquirido") == ERR_INVALID_PARAMETER,
			"Cosméticos ausentes do inventário não podem ser equipados.")
	Input.emulate_mouse_from_touch = false
	Input.emulate_touch_from_mouse = false
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	_lobby = Launcher.new()
	root.add_child(_lobby)
	current_scene = _lobby
	await _frames()
	_check(_lobby._previews.size() == 1 and _lobby.find_children("*", "SubViewport", true, false).size() == 1,
			"Jogar e Armário compartilham somente um mundo 3D de prévia.")
	var preview: Control = _lobby._shared_preview
	var viewport: SubViewport = preview.viewport
	var viewport_id := viewport.get_instance_id()
	var labels := ""
	for label in _lobby.find_children("*", "Label", true, false):
		labels += label.text + "\n"
	for button in _lobby.find_children("*", "BaseButton", true, false):
		labels += str(button.get("text")) + "\n"
	_check(not labels.contains("PRIMEIROS LEGADOS") and not labels.contains("SEU ESTILO") \
			and not labels.contains("EMOTE  ·  PRÉVIA") and not labels.contains("CRÉDITOS"),
			"O lobby não contém slogans, seção de créditos ou o botão antigo de Emote Prévia.")
	await _tap(_lobby._tabs.locker)
	# 0.1.6+ acrescentou a aba de cor do planador.
	_check(_lobby._locker_tabs.size() == 6 and _lobby._locker_pages.size() == 6 and _lobby._locker_tabs.has("glider_color"),
			"O armário possui abas de personagens, ferramentas, envelopes, emotes e músicas.")
	_check(_lobby._cosmetic_buttons.skin.size() == Profile.get_owned("skin").size(),
			"As cinco skins são entradas do inventário adquirido.")
	await _tap(_lobby._skin_buttons.martin)
	await _tap(_lobby._equip_button)
	_check(Profile.get_selected("skin") == "martin" and _lobby._skin_buttons.martin.button_pressed,
			"Uma skin é equipada e permanece destacada após o toque.")
	await _tap(_lobby._locker_tabs.wrap)
	await _tap(_lobby._cosmetic_buttons.wrap.nebula)
	await _tap(_lobby._equip_button)
	_check(Profile.get_selected("wrap") == "nebula" and _lobby._cosmetic_buttons.wrap.nebula.button_pressed \
			and not _lobby._cosmetic_buttons.wrap.classic.button_pressed,
			"O envelope selecionado recebe o mesmo estado visual destacado das skins.")
	await _tap(_lobby._locker_tabs.melee)
	await _tap(_lobby._cosmetic_buttons.melee.circuit)
	await _tap(_lobby._equip_button)
	_check(Profile.get_selected("melee") == "circuit" and _lobby._cosmetic_buttons.melee.circuit.button_pressed,
			"A ferramenta selecionada fica equipada e destacada.")
	await _tap(_lobby._tabs.play)
	var emotes_button := _lobby.find_child("OpenEmotes", true, false) as Button
	await _tap(emotes_button)
	# 0.1.6+: EMOTES abre a roda de emotes no próprio lobby; a escolha
	# permanente continua na aba Emotes do armário.
	_check(is_instance_valid(_lobby._emote_selector) and _lobby._emote_selector.visible and _lobby._lobby_emote_wheel.is_visible_in_tree(),
			"O botão próprio EMOTES abre a aba com todos os itens adquiridos.")
	_lobby._emote_selector.hide()
	await _frames()
	await _tap(_lobby._tabs.locker)
	await _tap(_lobby._locker_tabs.emote)
	for id in Profile.get_owned("emote"):
		await _tap(_lobby._cosmetic_buttons.emote[id])
		if Profile.get_selected("emote") != id:
			await _tap(_lobby._equip_button)
		_check(Profile.get_selected("emote") == id and _lobby._cosmetic_buttons.emote[id].button_pressed,
				"É possível alternar livremente para o emote %s." % id)
	await _tap(_lobby._stop_emote_button)
	_check(str(preview.avatar.emote_id).is_empty(), "Parar emote devolve o personagem ao repouso.")
	await _tap(_lobby._tabs.settings)
	_check(viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED,
			"O mundo 3D oculto não produz quadros enquanto Configurações está aberta.")
	var position_before: float = preview.avatar.animation_player.current_animation_position
	await create_timer(0.12).timeout
	_check(is_equal_approx(preview.avatar.animation_player.current_animation_position, position_before),
			"A animação do palco oculto não continua consumindo atualizações.")
	await _tap(_lobby._tabs.play)
	_check(preview.viewport.get_instance_id() == viewport_id and _lobby._previews.size() == 1,
			"Alternar as abas reutiliza o mesmo viewport em vez de reconstruir mundos 3D.")
	var service := root.get_node_or_null("AccountService")
	_check(service != null and not service.is_processing(), "O serviço de contas local sem tarefas permanece inativo.")
	# Somente uma autorização pendente precisa de relógio; sair cancela esse trabalho.
	service._session_id = "test_pending_authorization"
	service._expires_at = Time.get_ticks_msec() + 60000
	service._update_processing()
	_check(service.is_processing(), "Uma autorização pendente habilita o relógio somente enquanto necessário.")
	var weak_preview: WeakRef = weakref(preview)
	_lobby._suspend_lobby()
	_check(service._session_id.is_empty() and not service.is_processing(),
			"Sair do lobby cancela a autorização pendente e desliga o poller.")
	var result := Loader.go(self, "res://tests/fixtures/lobby_cleanup_target_010.tscn", "Carregando…")
	_check(result == OK, "A transição usa a tela de carregamento real.")
	for _attempt in 90:
		await process_frame
		if current_scene != null and str(current_scene.name) == "AfterLobby":
			break
	_check(weak_preview.get_ref() == null and root.find_children("*", "SubViewport", true, false).is_empty(),
			"Depois da transição não ficam viewports, avatares ou câmeras do lobby na árvore.")
	_check(service != null and not service.is_processing(), "Não há poller HTTP do lobby atualizando após a transição.")
	await create_timer(0.16).timeout
	if current_scene != null:
		current_scene.queue_free()
	await _frames()
	for path in _backups:
		if _backups[path] == null:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		else:
			var file := FileAccess.open(path, FileAccess.WRITE)
			file.store_buffer(_backups[path])
	Profile.reload()
	print("Lobby e inventário 0.1.0: ", _checks - _failures, "/", _checks, " verificações aprovadas.")
	quit(1 if _failures else 0)
