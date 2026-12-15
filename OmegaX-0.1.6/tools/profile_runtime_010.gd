extends SceneTree
## Mede a cena real em viewport/caminho iguais, sem gravar preferências do jogo.
## Números do computador de desenvolvimento não são uma promessa de FPS Android.

var _world: Node3D
var _profile := "ultra"
var _output := ""
var _warmup := 45
var _frames := 90
var _ready_usec := 0
var _case_names := "idle,travel,vfx"
var _via_lobby := false
var _before_match_tree: Dictionary = {}
var _minimap_bake_ms := 0.0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--profile="): _profile = arg.trim_prefix("--profile=")
		elif arg.begins_with("--output="): _output = arg.trim_prefix("--output=")
		elif arg.begins_with("--warmup="): _warmup = maxi(1, int(arg.trim_prefix("--warmup=")))
		elif arg.begins_with("--frames="): _frames = maxi(10, int(arg.trim_prefix("--frames=")))
		elif arg.begins_with("--cases="): _case_names = arg.trim_prefix("--cases=")
		elif arg == "--via-lobby": _via_lobby = true
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	set_meta("graphics_quality", _profile)
	set_meta("grass_quality", 5 if _profile == "ultra" else 1)
	set_meta("view_distance", 480 if _profile == "ultra" else 220)
	set_meta("time_of_day", 9.0)
	set_meta("day_night_enabled", false)
	var session := root.get_node_or_null("Session")
	if session != null and session.has_method("set_game_mode"): session.set_game_mode("explore")
	var start := Time.get_ticks_usec()
	if _via_lobby:
		if ResourceLoader.exists("res://scripts/profile_009.gd"):
			var profile: Script = load("res://scripts/profile_009.gd")
			if not profile.has_nick(): profile.create_nick("Performance_Test")
		change_scene_to_file("res://scenes/launcher.tscn")
		await _frame()
		await _frame()
		var menu := current_scene
		_before_match_tree = _tree_counts(false)
		menu.start_current_game()
		var limit := Time.get_ticks_msec() + 30000
		while Time.get_ticks_msec() < limit:
			await _frame()
			if current_scene != null and current_scene.has_node("Player") \
					and root.get_node_or_null("LoadingOverlay010") == null:
				_world = current_scene
				break
		if _world == null:
			push_error("Benchmark did not reach the game from the lobby within30s.")
			quit(2)
			return
	else:
		_world = load("res://scenes/main.tscn").instantiate()
		root.add_child(_world)
	_ready_usec = Time.get_ticks_usec() - start
	_world.player.set_physics_process(false)
	Engine.max_fps = 0
	# Compare the same completed minimap in steady-state cases. Record its real
	# CPU construction time separately instead of mistaking a blank map for an
	# optimization. The product's normal incremental scheduling is unchanged.
	var map := _world.get_node_or_null("HUD/MatchUI009/OmegaMinimap")
	if map != null and map.has_method("is_map_ready"):
		var bake_start := Time.get_ticks_usec()
		var attempts := 0
		while not map.is_map_ready() and attempts < 8192:
			map._build_rows(8)
			attempts += 1
		_minimap_bake_ms = float(Time.get_ticks_usec() - bake_start) / 1000.0
		if not map.is_map_ready():
			push_error("Benchmark minimap failed to finish.")
			quit(2)
			return
	var warm_times: Array = []
	var last_warm := Time.get_ticks_usec()
	for index in _warmup:
		await _frame()
		_keep_running()
		var now := Time.get_ticks_usec()
		warm_times.append(float(now - last_warm) / 1000.0)
		last_warm = now
	var cases: Array = []
	for label in _case_names.split(","):
		if label == "vfx" and _find_feedback() == null:
			continue
		cases.append(await _measure(label, label == "travel"))
	var data := {"version": str(ProjectSettings.get_setting("application/config/version", "")),
		"profile": _profile, "viewport": [root.size.x, root.size.y],
		"view_distance": get_meta("view_distance"), "grass_quality": get_meta("grass_quality"),
		"daytime": 9.0, "vsync": "disabled", "frame_cap": 0,
		"renderer": str(RenderingServer.get_current_rendering_method()),
		"adapter": RenderingServer.get_video_adapter_name(), "godot": Engine.get_version_info().string,
		"warmup_frames": _warmup, "sample_frames_per_case": _frames,
		"entered_via_lobby": _via_lobby, "tree_before_match": _before_match_tree,
		"minimap_bake_ms": _minimap_bake_ms, "minimap_bake_scheduling": "Development harness completes map before warmup; normal game remains incremental.",
		"scene_ready_ms": float(_ready_usec) / 1000.0, "startup_frame_ms": _stats(warm_times),
		"cases": cases, "tree": _tree_counts(),
		"limits": "Linux development PC/software renderer; not Android FPS. Actual scene and current effects are retained."}
	var encoded := JSON.stringify(data, "\t")
	if not _output.is_empty():
		var file := FileAccess.open(_output, FileAccess.WRITE)
		if file != null: file.store_string(encoded)
	print("OMEGA_BENCHMARK ", encoded)
	_world.queue_free()
	await create_timer(0.2, true).timeout
	quit()


func _frame() -> void:
	await process_frame
	await RenderingServer.frame_post_draw


func _keep_running() -> void:
	if _world.has_method("_close_pause") and is_instance_valid(_world.get("_pause_menu")): _world._close_pause()
	paused = false
	Engine.max_fps = 0


func _measure(label: String, moving: bool) -> Dictionary:
	var samples := {"frame_ms": [], "process_ms": [], "physics_ms": [], "draw_calls": [],
		"render_objects": [], "primitives": [], "static_memory_mib": []}
	var previous := Time.get_ticks_usec()
	var player: Node3D = _world.player
	var terrain: Node3D = _world.terrain
	var origin := player.global_position
	for index in _frames:
		if label == "vfx" and index % 16 == 0:
			_burst()
		if moving:
			var phase := float(index) / maxf(_frames - 1, 1)
			var at := origin + Vector3(sin(phase * TAU) * 20, 0, -phase * 35)
			at.y = float(terrain.get_height(at.x, at.z)) + 0.05
			player.global_position = at
		await _frame()
		_keep_running()
		var current := Time.get_ticks_usec()
		samples.frame_ms.append(float(current - previous) / 1000.0)
		previous = current
		samples.process_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		samples.physics_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		samples.draw_calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		samples.render_objects.append(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
		samples.primitives.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		samples.static_memory_mib.append(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
	var result := {"case": label}
	for key in samples: result[key] = _stats(samples[key])
	return result


func _find_feedback() -> Node:
	# This pool was affected by the recursive shadow override in 0.0.9.
	return _world.get_node_or_null("ZombieWorld/ZombiePresentation/ZombieCombatFeedback")


func _burst() -> void:
	var feedback := _find_feedback()
	if feedback == null:
		return
	var at: Vector3 = _world.player.global_position
	for index in 6:
		var spot := at + Vector3((index % 3 - 1) * 1.5, 0, -2.0 - int(index / 3) * 1.5)
		spot.y = float(_world.terrain.get_height(spot.x, spot.z)) + 0.05
		feedback.emit_lifecycle(spot, "spawn" if index % 2 == 0 else "death")
	for index in 8:
		feedback.emit_damage(at + Vector3((index % 4 - 1.5) * 1.4, 1.8 + int(index / 4), -2), 20 + index, index % 3 == 0)


func _stats(values: Array) -> Dictionary:
	values.sort()
	var total := 0.0
	for value in values: total += float(value)
	return {"mean": total / maxf(values.size(), 1), "p50": values[int(values.size() / 2)],
		"p95": values[mini(values.size() - 1, int(ceil(values.size() * 0.95)) - 1)], "max": values.back()}


func _tree_counts(include_avatar := true) -> Dictionary:
	var counts := {"nodes": 0, "processing_nodes": 0, "physics_nodes": 0, "mesh_instances": 0,
		"internal_processing_nodes": 0,
		"mesh_surfaces": 0, "shadow_meshes": 0, "subviewports": 0, "active_subviewports": 0,
		"lobby_nodes": [], "audio_players": 0,
		"orphan_nodes": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)}
	_visit(root, counts)
	if not include_avatar:
		return counts
	var avatar := {"nodes": 0, "processing_nodes": 0, "physics_nodes": 0, "mesh_instances": 0,
		"internal_processing_nodes": 0,
		"mesh_surfaces": 0, "shadow_meshes": 0, "subviewports": 0, "active_subviewports": 0,
		"lobby_nodes": [], "audio_players": 0}
	_visit(_world.player.mannequin, avatar)
	counts["local_avatar_including_weapon"] = avatar
	return counts


func _visit(node: Node, counts: Dictionary) -> void:
	counts.nodes += 1
	if node.is_processing(): counts.processing_nodes += 1
	if node.is_physics_processing(): counts.physics_nodes += 1
	if node.is_processing_internal(): counts.internal_processing_nodes += 1
	if node is MeshInstance3D:
		counts.mesh_instances += 1
		if node.mesh != null: counts.mesh_surfaces += node.mesh.get_surface_count()
		if node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: counts.shadow_meshes += 1
	if node is SubViewport:
		counts.subviewports += 1
		if node.render_target_update_mode != SubViewport.UPDATE_DISABLED: counts.active_subviewports += 1
	if node is AudioStreamPlayer or node is AudioStreamPlayer3D: counts.audio_players += 1
	var source: Script = node.get_script()
	if str(node.name) in ["Launcher", "SkinPreviewViewport", "PreviewAvatar", "LobbyAudio"] \
			or (source != null and source.resource_path in ["res://scripts/launcher.gd", "res://scripts/skin_preview.gd", "res://scripts/lobby_audio.gd"]):
		counts.lobby_nodes.append(str(node.get_path()))
	for child in node.get_children(): _visit(child, counts)
