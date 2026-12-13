extends SceneTree
## Actual launcher/ENet/world integration. Run a second process with -- --guest
## to exercise a real party avatar; no fabricated room members or ready flags.
const Profile = preload("res://scripts/profile_009.gd")
const Settings = preload("res://scripts/user_settings.gd")
const Music = preload("res://scripts/music_director_015.gd")
var session: Node
var checks := 0
var failures := 0
var fixture := "/tmp/omega016-ui-flow"

func _initialize() -> void: call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print("PASS " if ok else "FAIL ", label)

func until(predicate: Callable, seconds: float = 30.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if predicate.call(): return true
		await process_frame
	return false

func mark(name: String) -> void:
	var file := FileAccess.open(fixture.path_join(name), FileAccess.WRITE)
	file.store_string("ready")

func marked(name: String) -> bool: return FileAccess.file_exists(fixture.path_join(name))

func ready_scene(path: String) -> bool:
	return current_scene != null and current_scene.scene_file_path == path and not bool(current_scene.get_meta("loading_visuals", false))

func run() -> void:
	session = root.get_node("Session")
	if not OS.get_environment("OMEGA016_WIRE_DIR").is_empty(): fixture = OS.get_environment("OMEGA016_WIRE_DIR")
	if OS.get_cmdline_user_args().has("--guest"):
		await run_guest()
	else:
		await run_launcher()
	if is_instance_valid(session): session.leave_room()
	if is_instance_valid(current_scene):
		current_scene.queue_free()
		current_scene = null
	await create_timer(0.5).timeout
	for service_name in ["OmegaMusic015", "EventAudio014"]:
		var service := root.get_node_or_null(service_name)
		if is_instance_valid(service): service.queue_free()
	await create_timer(0.25).timeout
	print("LAUNCHER_ONLINE_FLOW_016 ", checks - failures, "/", checks)
	quit(1 if failures else 0)

func run_guest() -> void:
	Profile.create_nick("LobbyGuest016")
	var supplied: Dictionary = Profile.data().duplicate(true)
	supplied.skin = "kuro"
	supplied.glider_color = "ice"
	session.set_local_profile(supplied)
	if not await until(func(): return marked("room-ready"), 90.0):
		check(false, "Native host opens room"); return
	check(session.connect_direct("127.0.0.1", 18716) == OK, "Party guest opens real connection")
	check(await until(func(): return session.is_in_room()), "Party guest receives real handshake")
	mark("guest-ready")
	check(await until(func(): return marked("guest-leave"), 90.0), "Native host finishes party navigation")
	session.leave_room()
	mark("guest-left")

func run_launcher() -> void:
	DirAccess.make_dir_recursive_absolute(fixture)
	# Marcadores de uma execução anterior liberariam o convidado antes da hora.
	for old in ["room-ready", "guest-ready", "guest-leave", "guest-left"]:
		if FileAccess.file_exists(fixture.path_join(old)): DirAccess.remove_absolute(fixture.path_join(old))
	Profile.create_nick("LobbyHost016")
	Settings.set_value("fps_limit", 0)
	Settings.set_value("vsync", false)
	set_meta("graphics_quality", "ultra")
	set_meta("grass_quality", 5)
	set_meta("view_distance", 480.0)
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	change_scene_to_file("res://scenes/launcher.tscn")
	if not await until(func(): return ready_scene("res://scenes/launcher.tscn")):
		check(false, "Principal launcher loads"); return
	var launcher: Node = current_scene
	for frame in 8: await process_frame
	var preview: Node = launcher._shared_preview
	var viewport_id: int = preview.viewport.get_instance_id()
	var camera_id: int = preview._camera.get_instance_id()
	var music: Node = Music.get_service(launcher)
	var music_id: int = music.get_instance_id()
	var voice_id: int = music._music.get_instance_id()
	launcher.open_online_lobby()
	for frame in 4: await process_frame
	check(current_scene == launcher and launcher._current_page == "online", "ONLINE opens inside existing principal scene")
	check(launcher._shared_preview == preview and preview.viewport.get_instance_id() == viewport_id and preview._camera.get_instance_id() == camera_id, "ONLINE reuses the existing 3D world and camera")
	check(Music.get_service(launcher).get_instance_id() == music_id and music._music.get_instance_id() == voice_id, "ONLINE preserves the single lobby music voice")
	var panel: Node = launcher._online_panel
	panel._select_mode("online")
	check(panel.create_button.disabled and panel.join_button.disabled and panel.public_button.disabled, "Unverified external service cannot create or join rooms")
	panel._select_mode("direct")
	panel._select_game_mode("battle_royale")
	panel._br_bots = 25
	panel._br_max_players = 32
	panel._br_difficulty = "normal"
	panel._sync_battle_options()
	panel.port_input.text = "18716"
	panel._host_direct()
	check(await until(func(): return session.is_in_room()), "Integrated host button opens real IP/VPN room")
	check(session.is_direct_host() and session.game_mode == "battle_royale", "Room owns existing Session and actual BR authority")
	mark("room-ready")
	check(await until(func(): return marked("guest-ready") and session.get_player_profiles().size() == 2), "Real guest joins integrated room")
	check(await until(func(): return preview._party.size() == 1), "Real guest gains one bounded 3D party platform")
	if preview._party.size() == 1:
		var entry: Dictionary = preview._party.values()[0]
		check(str(entry.label.text).contains("LobbyGuest016"), "Party identity comes from real room profile")
		check(str(entry.avatar.skin_id) == "kuro", "Party avatar uses guest's actual equipped skin")
	for tab: String in ["locker", "settings", "friends", "online"]:
		launcher._show_page(tab)
		for frame in 3: await process_frame
		check(session.is_in_room() and session.get_player_profiles().size() == 2 and current_scene == launcher, "Navigating " + tab + " preserves live room")
	check(preview.viewport.get_instance_id() == viewport_id and preview._camera.get_instance_id() == camera_id and music._music.get_instance_id() == voice_id, "Navigation never duplicates preview, camera or music")
	mark("guest-leave")
	check(await until(func(): return marked("guest-left") and session.get_player_profiles().size() == 1), "Guest leaves without closing host room")
	check(await until(func(): return preview._party.is_empty()), "Departed guest's 3D representation is removed")
	panel._start_match_button.pressed.emit()
	if not await until(func(): return ready_scene("res://scenes/main.tscn"), 90.0):
		check(false, "Integrated room enters real world"); return
	var world: Node = current_scene
	check(not is_instance_valid(launcher) and session.match_running, "Confirmed start replaces lobby exactly once")
	check(world.graphics_profile == "ultra" and root.msaa_3d == Viewport.MSAA_4X and world.render_scale == 1.0, "Maximum graphics and full render scale remain intact")
	check(Engine.max_fps == 0 and Engine.physics_ticks_per_second == 60, "Unlimited rendering survives real world startup independently of physics")
	var direct: Node = session._direct
	check(direct._battle != null and direct._battle.actors.size() == 26, "Actual online world has one human and 25 bots")
	Settings.set_value("fps_limit", 30)
	check(Engine.max_fps == 30 and world.graphics_profile == "ultra" and Engine.physics_ticks_per_second == 60, "Live 30 FPS cap preserves maximum graphics and physics")
	Settings.set_value("fps_limit", 120)
	check(Engine.max_fps == 120, "Live 120 FPS cap applies during online match")
	var hud: Node = world.online_world._hud
	var emote: Control = world.match_ui._widgets.emote_button
	var emote_before := emote.visible
	hud._set_inventory_open(true)
	check(not emote.visible, "Existing inventory still hides emote control")
	hud.close_active_overlay()
	check(emote.visible == emote_before, "Closing inventory restores emote state")
	for actor_id: int in direct._battle.actors.keys():
		if actor_id != 2: direct._battle.eliminate(actor_id, "fixture_authority", direct._now(), 2)
	direct._battle_events(direct._battle.step(.001, direct._now()))
	direct._broadcast_battle()
	direct._broadcast_snapshot(true)
	direct._broadcast_stage(true)
	check(await until(func(): return not world._result.is_empty()), "Real authority result reaches existing UI")
	await create_timer(1.15).timeout
	check(world.match_ui._results._title.text == "OMEGAX!" and music._music_id == "remix" and music._music.playing, "OMEGAX! and original Remix survive online integration")
	world._return_to_lobby()
	check(await until(func(): return ready_scene("res://scenes/launcher.tscn"), 90.0), "Real return button opens principal launcher")
	check(current_scene._current_page == "online" and not session.is_in_room(), "Online return restores correct tab and clean disconnected state")
