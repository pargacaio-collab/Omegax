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
var _render_breakdown := false
var _time_of_day := 9.0
var _grass_quality := 1
var _shot := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--profile="): _profile = arg.trim_prefix("--profile=")
		elif arg.begins_with("--frames="): _frames = maxi(30, int(arg.trim_prefix("--frames=")))
		elif arg.begins_with("--warmup="): _warmup = maxi(0, int(arg.trim_prefix("--warmup=")))
		elif arg.begins_with("--bots="): _bots = clampi(int(arg.trim_prefix("--bots=")), 0, 25)
		elif arg == "--breakdown": _breakdown = true
		elif arg.begins_with("--grass="): _grass_quality = clampi(int(arg.trim_prefix("--grass=")), 0, 5)
		elif arg.begins_with("--shot="): _shot = arg.trim_prefix("--shot=")
		elif arg == "--render-breakdown": _render_breakdown = true
		elif arg.begins_with("--time="): _time_of_day = float(arg.trim_prefix("--time="))
	_headless = DisplayServer.get_name() == "headless"
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	# Headless liga o modo de baixo consumo (dorme 6,9 ms por quadro): desligar para medir CPU.
	OS.low_processor_usage_mode = false
	OS.low_processor_usage_mode_sleep_usec = 0
	set_meta("graphics_quality", _profile)
	set_meta("time_of_day", _time_of_day)
	set_meta("grass_quality", _grass_quality)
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
	var grass = _world.get("grass")
	if grass != null and grass.has_method("get_preload_stats"):
		var visible_chunks := 0
		for chunk in grass.get_children(): if chunk is MultiMeshInstance3D and chunk.is_visible_in_tree(): visible_chunks += 1
		result["grass"] = {"distance_quality": grass.distance_quality, "visible_chunks": visible_chunks, "stats": grass.get_preload_stats()}
	for phase in samples.keys():
		var out := {}
		for key in keys: out[key] = _stats(samples[phase][key])
		var frames: Array = samples[phase].frame_ms
		out["frames_over_33ms"] = frames.filter(func(v): return v > 33.4).size()
		out["frames_over_50ms"] = frames.filter(func(v): return v > 50.0).size()
		result.phases[phase] = out
	if _breakdown:
		# Um tick por quadro e sem espera: o tempo de parede é o custo real do tick.
		Engine.physics_ticks_per_second = 1000
		Engine.max_physics_steps_per_frame = 1
		result["breakdown_ms"] = await _measure_breakdown()
	if _render_breakdown: result["render_breakdown_ms"] = await _measure_render_breakdown()
	if _shot != "" and not _headless:
		await _frame()
		root.get_texture().get_image().save_png(_shot)
	print("OMEGA_BR_BENCH ", JSON.stringify(result))
	quit()


## Quanto o quadro médio cai ao pausar cada filho direto da cena principal (60 quadros cada).
func _measure_breakdown() -> Dictionary:
	var base := await _mean_cpu(90)
	var out := {"_base": base}
	var targets: Array[Node] = []
	for child in _world.get_children():
		if child.name == "Player": continue
		targets.append(child)
		if child.name == "OnlineWorld":
			for sub in child.get_children(): targets.append(sub)
	for child in targets:
		var before: int = child.process_mode
		child.process_mode = Node.PROCESS_MODE_DISABLED
		var without := await _mean_cpu(90)
		child.process_mode = before
		var gain := {"process": snappedf(base.process - without.process, 0.01), "physics": snappedf(base.physics - without.physics, 0.01)}
		if gain.process > 0.15 or gain.physics > 0.15: out[str(_world.get_path_to(child))] = gain
	return out


## Tempo de parede por quadro com exatamente um tick de física por quadro
## (headless, sem GPU): os monitores do Godot só se atualizam ~1x por segundo.
func _mean_cpu(count: int) -> Dictionary:
	await _frame()
	var start := Time.get_ticks_usec()
	for _i in count:
		await physics_frame
		_keep_running()
	var per_tick := float(Time.get_ticks_usec() - start) / 1000.0 / count
	return {"process": 0.0, "physics": snappedf(per_tick, 0.01)}


## Quanto o quadro médio cai ao ESCONDER cada parte visual (custo de desenho, não de script).
func _measure_render_breakdown() -> Dictionary:
	var base := await _render_sample()
	var out := {"_base": base}
	var targets: Array[Node] = []
	for child in _world.get_children():
		if child.name == "Player": continue
		if child is Node3D or child is CanvasLayer: targets.append(child)
		if child.name == "OnlineWorld":
			for sub in child.get_children():
				if sub is Node3D: targets.append(sub)
	for node in targets:
		var was: bool = node.visible
		node.visible = false
		var without := await _render_sample()
		node.visible = was
		var gain := {"draw_calls": base.draw_calls - without.draw_calls, "primitives": base.primitives - without.primitives, "ms": snappedf(base.ms - without.ms, 0.1)}
		if gain.draw_calls > 2 or gain.primitives > 2000 or gain.ms > 1.0: out[str(_world.get_path_to(node))] = gain
	return out


## Primitivas e draw calls são determinísticos (não dependem do ruído do llvmpipe).
func _render_sample() -> Dictionary:
	for _i in 3:
		await _frame()
		_keep_running()
	var ms := await _mean_frame(40)
	return {"ms": snappedf(ms, 0.1), "draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))}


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
