extends SceneTree
## Benchmark do Battle Royale offline com 25 bots: a partida real, do voo da nave à queda e ao chão.
## Mede tempo de frame (média, p95, p99, máx., frames acima de 33/50 ms), tempo de script e física,
## draw calls e primitivas. Sem gravar preferências do jogador. Números de PC (llvmpipe ou GPU de
## desenvolvimento) servem para COMPARAR versões, não preveem FPS no Android.
## Uso: xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 \
##        --script res://tools/rebirth/bench_br_019.gd -- --profile=economy --frames=600

var _profile := "economy"
var _frames := 600
var _warmup := 30
var _bots := 25
var _world: Node
var _headless := false
var _breakdown := false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--profile="): _profile = arg.trim_prefix("--profile=")
		elif arg.begins_with("--frames="): _frames = maxi(30, int(arg.trim_prefix("--frames=")))
		elif arg.begins_with("--warmup="): _warmup = maxi(0, int(arg.trim_prefix("--warmup=")))
		elif arg.begins_with("--bots="): _bots = clampi(int(arg.trim_prefix("--bots=")), 0, 25)
		elif arg == "--breakdown": _breakdown = true
	_headless = DisplayServer.get_name() == "headless"
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	set_meta("graphics_quality", _profile)
	set_meta("time_of_day", 9.0)
	set_meta("day_night_enabled", false)
	var session := root.get_node_or_null("Session")
	session.set_game_mode("battle_royale")
	session.set_battle_options({"difficulty": "normal", "bot_count": _bots, "max_players": 32})
	var start := Time.get_ticks_usec()
	_world = load("res://scenes/main.tscn").instantiate()
	root.add_child(_world)
	var ready_ms := float(Time.get_ticks_usec() - start) / 1000.0
	for _i in _warmup:
		await _frame()
		_keep_running()
	var phases := {"voo_e_queda": [], "chao": []}
	var keys := ["frame_ms", "process_ms", "physics_ms", "draw_calls", "primitives", "objects"]
	var samples := {}
	for phase in phases.keys():
		samples[phase] = {}
		for key in keys: samples[phase][key] = []
	var previous := Time.get_ticks_usec()
	for index in _frames:
		var phase := "voo_e_queda" if index < _frames / 2 else "chao"
		if index == _frames / 2:
			_land_local_player()
		await _frame()
		_keep_running()
		var now := Time.get_ticks_usec()
		var bucket: Dictionary = samples[phase]
		bucket.frame_ms.append(float(now - previous) / 1000.0)
		previous = now
		bucket.process_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		bucket.physics_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		bucket.draw_calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		bucket.primitives.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		bucket.objects.append(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	var result := {"version": str(ProjectSettings.get_setting("application/config/version", "")),
		"profile": _profile, "bots": _bots, "scene_ready_ms": ready_ms,
		"adapter": RenderingServer.get_video_adapter_name(), "phases": {}}
	for phase in samples.keys():
		var out := {}
		for key in keys: out[key] = _stats(samples[phase][key])
		var frames: Array = samples[phase].frame_ms
		out["frames_over_33ms"] = frames.filter(func(v): return v > 33.4).size()
		out["frames_over_50ms"] = frames.filter(func(v): return v > 50.0).size()
		result.phases[phase] = out
	if _breakdown: result["breakdown_ms"] = await _measure_breakdown()
	print("OMEGA_BR_BENCH ", JSON.stringify(result))
	quit()


## Quanto o quadro médio cai ao pausar cada filho direto da cena principal (60 quadros cada).
func _measure_breakdown() -> Dictionary:
	var base := await _mean_frame(60)
	var out := {"_base": snappedf(base, 0.01)}
	for child in _world.get_children():
		if not child is Node or child.name == "Player": continue
		var before: int = child.process_mode
		child.process_mode = Node.PROCESS_MODE_DISABLED
		var without := await _mean_frame(60)
		child.process_mode = before
		var gain := base - without
		if gain > 0.3: out[str(child.name)] = snappedf(gain, 0.01)
	return out


func _mean_frame(count: int) -> float:
	await _frame()
	var start := Time.get_ticks_usec()
	for _i in count:
		await _frame()
		_keep_running()
	return float(Time.get_ticks_usec() - start) / 1000.0 / count


func _land_local_player() -> void:
	# Pula a espera da queda: põe o jogador no chão entre os bots, como depois de pousar.
	var player: Node3D = _world.get("player")
	if player == null: return
	var flight = _world.get("flight")
	if flight != null and flight.has_method("force_land"): flight.force_land()
	var terrain = _world.get("terrain")
	var x := 30.0
	var z := 30.0
	var y: float = terrain.get_height(x, z) + 1.0 if terrain != null else 2.0
	player.global_position = Vector3(x, y, z)
	if player.has_method("reset_physics_interpolation"): player.reset_physics_interpolation()


func _keep_running() -> void:
	if _world.has_method("_close_pause") and is_instance_valid(_world.get("_pause_menu")): _world._close_pause()
	paused = false


func _frame() -> void:
	await process_frame
	# Sem renderizador (headless) o sinal de quadro desenhado não chega: mede só CPU.
	if not _headless: await RenderingServer.frame_post_draw


func _stats(values: Array) -> Dictionary:
	if values.is_empty(): return {}
	var sorted := values.duplicate()
	sorted.sort()
	var total := 0.0
	for v in sorted: total += float(v)
	var pick := func(q: float) -> float: return float(sorted[mini(sorted.size() - 1, int(q * sorted.size()))])
	return {"mean": snappedf(total / sorted.size(), 0.01), "p50": snappedf(pick.call(0.5), 0.01),
		"p95": snappedf(pick.call(0.95), 0.01), "p99": snappedf(pick.call(0.99), 0.01), "max": snappedf(float(sorted[-1]), 0.01)}
