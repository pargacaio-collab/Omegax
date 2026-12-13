extends CanvasLayer
## Omega X 0.1.7 Rebirth — Central interna de diagnóstico (autoload "Diagnostics").
##
## Desligada por padrão (Configurações → "Central de diagnóstico"). Mostra FPS,
## tempo de quadro, ping/perda, estado da conexão, personagem, câmera, bots,
## memória, draw calls e os últimos erros. Gera relatórios de bug exportáveis em
## user://relatorios/ (sem senhas, tokens ou dados pessoais além do nick).
##
## API para outros sistemas: Diagnostics.event("texto") registra um evento.

const Settings = preload("res://scripts/user_settings.gd")
const MAX_EVENTS := 60
const MAX_ERRORS := 20
const REPORT_DIR := "user://relatorios"
const REFRESH_INTERVAL := 0.25

var _events: Array[String] = []
var _errors: Array[String] = []
var _panel: PanelContainer
var _label: Label
var _report_button: Button
var _clock := 0.0
var _settings_revision := -1
var _enabled := false
var _frame_times := PackedFloat32Array()
var _frame_index := 0
var _worst_frame_ms := 0.0
var _logger: Logger


class ErrorCapture:
	extends Logger
	var owner: Node
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtrace: Array[ScriptBacktrace]) -> void:
		if is_instance_valid(owner):
			var kind := "AVISO" if error_type == ERROR_TYPE_WARNING else "ERRO"
			var text := rationale if not rationale.is_empty() else code
			owner.call_deferred("_capture_error", "%s %s (%s:%d %s)" % [kind, text.left(160), file.get_file(), line, function])
	func _log_message(_message: String, _error: bool) -> void:
		pass


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_frame_times.resize(120)
	_logger = ErrorCapture.new()
	_logger.owner = self
	OS.add_logger(_logger)
	var session := get_node_or_null("/root/Session")
	if session != null:
		session.room_joined.connect(func(code): event("Entrou na sala " + str(code)))
		session.room_left.connect(func(reason): event("Saiu da sala: " + str(reason)))
		session.match_started.connect(func(): event("Partida iniciada"))
		if session.has_signal("position_corrected"):
			session.position_corrected.connect(func(at, _g): event("Correção de posição do anfitrião em %s" % str(at.snapped(Vector3.ONE * 0.1))))
	get_tree().node_added.connect(_on_node_added)
	event("Omega X %s iniciado" % str(ProjectSettings.get_setting("application/config/version", "")))
	_ensure_settings_watch()
	_apply_settings()


func _exit_tree() -> void:
	if _logger != null:
		OS.remove_logger(_logger)


func event(text: String) -> void:
	_events.append("[%s] %s" % [Time.get_time_string_from_system(), text.left(200)])
	while _events.size() > MAX_EVENTS:
		_events.pop_front()


func _capture_error(text: String) -> void:
	_errors.append("[%s] %s" % [Time.get_time_string_from_system(), text])
	while _errors.size() > MAX_ERRORS:
		_errors.pop_front()


func _on_node_added(node: Node) -> void:
	if node == get_tree().current_scene:
		event("Cena: " + str(node.scene_file_path if not node.scene_file_path.is_empty() else node.name))


func is_enabled() -> bool:
	return _enabled


func _apply_settings() -> void:
	_settings_revision = Settings.get_revision()
	_enabled = bool(Settings.get_value("diagnostics_overlay", false))
	# The overlay UI is built only when the player turns diagnostics on, so the
	# disabled hub costs no Control/theme work at startup.
	if _enabled and _panel == null:
		_build_ui()
	if _panel != null:
		_panel.visible = _enabled
	# Frame sampling only runs while the overlay is on; a cheap timer keeps
	# watching the settings revision so turning it on later still works.
	set_process(_enabled)


func _ensure_settings_watch() -> void:
	var timer := Timer.new()
	timer.name = "SettingsWatch"
	timer.wait_time = 0.5
	timer.autostart = true
	timer.process_callback = Timer.TIMER_PROCESS_IDLE
	timer.timeout.connect(func():
		if Settings.get_revision() != _settings_revision:
			_apply_settings())
	add_child(timer)


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.name = "DiagnosticsPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.position = Vector2(8, 120)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.02, 0.07, 0.78)
	style.border_color = Color(0.55, 0.32, 0.95, 0.9)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(8)
	_panel.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(column)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 12)
	_label.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_label)
	_report_button = Button.new()
	_report_button.text = "GERAR RELATÓRIO DE BUG"
	_report_button.custom_minimum_size = Vector2(220, 36)
	_report_button.pressed.connect(func():
		var path := export_report("manual")
		_report_button.text = "SALVO: " + path.get_file() if not path.is_empty() else "FALHA AO SALVAR")
	column.add_child(_report_button)
	add_child(_panel)


func _process(delta: float) -> void:
	_frame_times[_frame_index] = delta * 1000.0
	_frame_index = (_frame_index + 1) % _frame_times.size()
	_worst_frame_ms = maxf(_worst_frame_ms * 0.995, delta * 1000.0)
	if Settings.get_revision() != _settings_revision:
		_apply_settings()
	if not _enabled:
		return
	_clock += delta
	if _clock < REFRESH_INTERVAL:
		return
	_clock = 0.0
	_label.text = "\n".join(_snapshot_lines())


func _snapshot_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	var average := 0.0
	for value in _frame_times: average += value
	average /= float(_frame_times.size())
	if average <= 0.0:
		# Overlay was off, so no per-frame samples exist: use the engine monitor.
		average = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	lines.append("FPS %d  ·  quadro %.1f ms (pior %.1f ms)" % [Engine.get_frames_per_second(), average, _worst_frame_ms])
	lines.append("CPU proc %.1f ms · física %.1f ms" % [Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
	lines.append("Draw calls %d · objetos %d · prim. %dk" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0)])
	lines.append("Memória %.0f MB · vídeo %.0f MB · nós %d" % [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	var session := get_node_or_null("/root/Session")
	if session != null:
		var mode := str(session.call("get_connection_mode")) if session.has_method("get_connection_mode") else "?"
		if session.call("is_in_room"):
			var quality: Dictionary = session.call("get_connection_quality") if session.has_method("get_connection_quality") else {}
			lines.append("Rede %s · %s · perda %.1f%% · jitter %d ms" % [mode, str(quality.get("label", "?")), float(quality.get("loss", 0.0)) * 100.0, int(quality.get("jitter_ms", 0))])
			lines.append("Sala %s · jogadores %d · modo %s" % [str(session.room_code), int(session.player_count), str(session.game_mode)])
		else:
			lines.append("Rede: fora de sala (%s) · modo %s" % [mode, str(session.game_mode)])
	var world := get_tree().current_scene
	if world != null and world.get("player") is Node3D:
		var player: Node3D = world.player
		var flight := str(player.get("flight_state")) if player.get("flight_state") != null else "?"
		lines.append("Jogador %s · voo %s · chão %s" % [str(player.global_position.snapped(Vector3.ONE * 0.1)), flight, str(player.call("is_on_floor")) if player.has_method("is_on_floor") else "?"])
		var rig: Node = world.get("camera_rig")
		if rig != null:
			lines.append("Câmera: %s" % ("1ª pessoa" if rig.has_method("is_first_person") and rig.call("is_first_person") else "3ª pessoa"))
		var battle: Node = world.get("battle")
		if battle != null and battle.has_method("get_bot_count"):
			lines.append("Bots ativos: %d" % int(battle.call("get_bot_count")))
	if not _errors.is_empty():
		lines.append("Últimos erros:")
		for index in range(maxi(0, _errors.size() - 3), _errors.size()):
			lines.append("  " + _errors[index].left(110))
	return lines


## Salva um relatório JSON e retorna o caminho (vazio em falha).
func export_report(reason: String = "manual") -> String:
	DirAccess.make_dir_recursive_absolute(REPORT_DIR)
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var path := "%s/relatorio_%s.json" % [REPORT_DIR, stamp]
	var session := get_node_or_null("/root/Session")
	var world := get_tree().current_scene
	var report := {
		"motivo": reason,
		"horario": Time.get_datetime_string_from_system(),
		"versao": str(ProjectSettings.get_setting("application/config/version", "")),
		"protocolo": DirectPeer.VERSION,
		"aparelho": {"modelo": OS.get_model_name(), "so": OS.get_name() + " " + OS.get_version(), "gpu": RenderingServer.get_video_adapter_name(), "driver": RenderingServer.get_current_rendering_driver_name(), "processadores": OS.get_processor_count()},
		"cena": str(world.scene_file_path) if world != null else "",
		"modo": str(session.game_mode) if session != null else "",
		"rede": session.call("get_connection_quality") if session != null and session.has_method("get_connection_quality") and session.call("is_in_room") else {},
		"estado": Array(_snapshot_lines()),
		"eventos": _events.duplicate(),
		"erros": _errors.duplicate(),
	}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(JSON.stringify(report, "  "))
	file.close()
	event("Relatório salvo: " + path)
	return path
