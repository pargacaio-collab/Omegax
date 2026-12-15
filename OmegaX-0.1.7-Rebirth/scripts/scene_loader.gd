class_name OmegaSceneLoader
extends Control
## Carregamento por thread. A tela é desenhada antes de instanciar o mundo.

const COPYRIGHT := "© 2026 Project X. Todos os direitos reservados."
const Settings = preload("res://scripts/user_settings.gd")
const LoadingOverlay = preload("res://scripts/loading_overlay_010.gd")
const InstallScreen = preload("res://scripts/install_screen_021.gd")
const Prepare = preload("res://scripts/game_prepare_020.gd")
const LobbyWarmup = preload("res://scripts/lobby_warmup_021.gd")
const LoadingX = preload("res://scripts/loading_x_022.gd")
const LAUNCHER := "res://scenes/launcher.tscn"
var _target := "res://scenes/launcher.tscn"
var _bar: ProgressBar
var _status: Label
var _elapsed := 0.0
var _loaded: PackedScene
var _failed := false
var _requested := false
var _install: Control # 0.2.1: tela própria da instalação de conteúdo
var _warm_lobby := false # 0.2.1: pré-carrega modelos e itens do lobby


static func go(tree: SceneTree, path: String, caption: String = "") -> Error:
	if not ResourceLoader.exists(path, "PackedScene"):
		return ERR_FILE_NOT_FOUND
	tree.set_meta("omega_load_target", path)
	tree.set_meta("omega_load_caption", caption)
	return tree.change_scene_to_file("res://scenes/loading.tscn")


func _ready() -> void:
	Settings.apply_display()
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = false
	get_tree().quit_on_go_back = false
	get_tree().auto_accept_quit = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_target = str(get_tree().get_meta("omega_load_target", _target))
	_warm_lobby = _target == LAUNCHER and LobbyWarmup.needed()
	if bool(get_tree().get_meta(Prepare.META, false)):
		await _build_install_screen()
		return
	var background := ColorRect.new()
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.color = Color(0.022, 0.012, 0.063)
	add_child(background)
	# 0.2.2: X decorativo do Omega X atrás do texto (também nas partidas).
	add_child(LoadingX.new())
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 50)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	var title := Label.new()
	title.text = "OMEGA X"
	title.add_theme_font_size_override("font_size", 46)
	column.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "PROJECT X  /  " + str(ProjectSettings.get_setting("application/config/version", "0.1.0"))
	subtitle.modulate = Color(0.72, 0.61, 0.95)
	column.add_child(subtitle)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	_status = Label.new()
	_status.name = "LoadingStatus"
	_status.text = str(get_tree().get_meta("omega_load_caption", Settings.tr_text("Carregando…", "Loading…")))
	if _status.text.is_empty():
		_status.text = Settings.tr_text("Carregando…", "Loading…")
	_status.add_theme_font_size_override("font_size", 24)
	column.add_child(_status)
	_bar = ProgressBar.new()
	_bar.name = "LoadingProgress"
	_bar.show_percentage = false
	_bar.custom_minimum_size.y = 8
	_bar.modulate = Color(0.82, 0.56, 1.0)
	column.add_child(_bar)
	var tip := Label.new()
	tip.name = "LoadingTip"
	tip.text = str(get_tree().get_meta("omega_load_tip", Settings.tr_text("Dica: personalize seus controles em EDITAR HUD.", "Tip: customize your controls with EDIT HUD.")))
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if get_tree().has_meta("omega_load_tip"): get_tree().remove_meta("omega_load_tip")
	tip.modulate.a = 0.65
	column.add_child(tip)
	var rights := Label.new()
	rights.text = Settings.tr_text(COPYRIGHT, "© 2026 Project X. All rights reserved.")
	rights.add_theme_font_size_override("font_size", 12)
	rights.modulate.a = 0.45
	column.add_child(rights)
	# Ao menos dois quadros garantem que a tela apareça antes de qualquer trabalho.
	await get_tree().process_frame
	await get_tree().process_frame
	var error := ResourceLoader.load_threaded_request(_target, "PackedScene")
	if error != OK:
		_fail(error)
	else:
		_requested = true


## 0.2.1: na instalação de conteúdo a tela é outra (X ao fundo, barra com porcentagem).
func _build_install_screen() -> void:
	if get_tree().has_meta("omega_load_tip"): get_tree().remove_meta("omega_load_tip")
	_install = InstallScreen.new()
	add_child(_install)
	# Barra e texto internos (o texto só aparece se o carregamento falhar).
	_bar = ProgressBar.new()
	_bar.name = "LoadingProgress"
	_bar.visible = false
	add_child(_bar)
	_status = Label.new()
	_status.name = "LoadingStatus"
	_status.visible = false
	_status.position = Vector2(50, 120)
	add_child(_status)
	await get_tree().process_frame
	await get_tree().process_frame
	var error := ResourceLoader.load_threaded_request(_target, "PackedScene")
	if error != OK:
		_fail(error)
	else:
		_requested = true


func _process(delta: float) -> void:
	_elapsed += minf(delta, 0.1)
	if _failed or _bar == null or not _requested:
		return
	var progress: Array = []
	var state := ResourceLoader.load_threaded_get_status(_target, progress)
	if state == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		var share := 60.0 if _warm_lobby else 95.0
		_bar.value = lerpf(_bar.value, float(progress[0]) * share if not progress.is_empty() else 15.0, 0.12)
		if _install != null: _install.set_phase("load", _bar.value / 100.0, Settings.tr_text("Carregando o mapa do Battle Royale", "Loading the Battle Royale map"))
	elif state == ResourceLoader.THREAD_LOAD_LOADED:
		_bar.value = 60 if _warm_lobby else 100
		if _install != null: _install.set_phase("load", 1.0)
		if _elapsed > 0.5:
			set_process(false)
			_loaded = ResourceLoader.load_threaded_get(_target) as PackedScene
			if _loaded == null:
				_fail(ERR_FILE_CORRUPT)
			elif _warm_lobby:
				_prepare_lobby()
			else:
				_finish.call_deferred()
	elif state == ResourceLoader.THREAD_LOAD_FAILED:
		_fail(ERR_CANT_OPEN)


## 0.2.1: monta escondido cada skin, arma, faca, envelope, emote e asa-delta antes
## de abrir o lobby (a barra vai de 60% a 100%).
func _prepare_lobby() -> void:
	var warmup := LobbyWarmup.new()
	warmup.name = "LobbyWarmup021"
	add_child(warmup)
	if _status != null and _install == null:
		_status.text = Settings.tr_text("Preparando skins, armas e itens do lobby…", "Preparing lobby skins, weapons and items…")
	warmup.progressed.connect(func(value: float):
		if _bar != null: _bar.value = lerpf(60.0, 100.0, value))
	await warmup.run()
	warmup.queue_free()
	_finish.call_deferred()


func _finish() -> void:
	var tree := get_tree()
	var overlay := LoadingOverlay.new()
	tree.root.add_child(overlay)
	var surface := Control.new()
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(surface)
	# A cena antiga pode ser liberada normalmente; só a interface sobrevive aos
	# primeiros quadros do mundo, sem manter o lobby ou seu viewport na memória.
	for child in get_children():
		child.reparent(surface)
	tree.set_meta("omega_prepare_world", _target == "res://scenes/main.tscn")
	var result := tree.change_scene_to_packed(_loaded)
	if result != OK:
		for child in surface.get_children():
			child.reparent(self)
		overlay.queue_free()
		_fail(result)
	else:
		overlay.finish_after_scene.call_deferred()


func _fail(error: int) -> void:
	_failed = true
	_status.visible = true
	_status.text = "Não foi possível carregar a cena (%d). Volte ao lobby." % error
	var back := Button.new()
	back.text = "VOLTAR AO LOBBY"
	back.custom_minimum_size = Vector2(260, 48)
	back.position = Vector2(50, 200)
	back.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/launcher.tscn"))
	add_child(back)
