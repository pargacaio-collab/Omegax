extends SceneTree
## Run two real ENet processes, host first; synchronization files only pace the
## fixture. Profiles, chat and clocks are received through the production wire.
const Profile = preload("res://scripts/profile_009.gd")
var session: Node
var checks := 0
var failures := 0
var chats: Array = []
var fixture_dir := "/tmp/omega016-room-wire"
var port := 17616
var lan := false

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print("PASS " if ok else "FAIL ", label)

func until(predicate: Callable, seconds: float = 15.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if predicate.call(): return true
		await process_frame
	return false

func mark(name: String) -> void:
	var file := FileAccess.open(fixture_dir.path_join(name), FileAccess.WRITE)
	file.store_string("ready")

func marked(name: String) -> bool:
	return FileAccess.file_exists(fixture_dir.path_join(name))

func profile(id: int) -> Dictionary:
	for value: Dictionary in session.get_player_profiles():
		if int(value.get("id", 0)) == id: return value
	return {}

func held_at(hours: float) -> bool:
	var clock: Dictionary = session.get_match_clock()
	return not bool(clock.get("cycle_enabled", true)) and absf(float(clock.get("hours", -1.0)) - hours) < 0.00001

func chat_contains(text: String) -> bool:
	for message: Dictionary in chats:
		if str(message.get("text", "")) == text: return true
	return false

func run() -> void:
	var host := OS.get_cmdline_user_args().has("--host")
	lan = OS.get_cmdline_user_args().has("--lan")
	if not OS.get_environment("OMEGA016_WIRE_DIR").is_empty(): fixture_dir = OS.get_environment("OMEGA016_WIRE_DIR")
	DirAccess.make_dir_recursive_absolute(fixture_dir)
	session = root.get_node("Session")
	session.chat_message_received.connect(func(data: Dictionary): chats.append(data))
	Profile.create_nick("WireHost016" if host else "WireGuest016")
	var supplied: Dictionary = Profile.data().duplicate(true)
	supplied.skin = "maino" if host else "kuro"
	supplied.glider_color = "ice" if host else "cyan"
	session.set_local_profile(supplied)
	if host: await run_host()
	else: await run_client()
	session.leave_room()
	await create_timer(0.3).timeout
	print("ROOM_WIRE_016 ", "HOST " if host else "GUEST ", checks - failures, "/", checks)
	quit(1 if failures else 0)

func run_host() -> void:
	session.set_game_mode("explore")
	check((session.host_lan("Omega016Wire") if lan else session.host_direct(port)) == OK, "ENet host binds real UDP socket")
	if not await until(func(): return session.is_in_room()):
		check(false, "Host receives joined packet"); return
	# 0.1.6+: a partida só é confirmada depois da barreira de carregamento; o anfitrião
	# precisa de um mundo real (terreno + floresta) e de confirmar que o carregou.
	var terrain: Node3D = load("res://scripts/terrain.gd").new()
	var forest: Node3D = load("res://scripts/forest.gd").new()
	root.add_child(terrain); root.add_child(forest)
	session.configure_direct_world(terrain, forest)
	session.start_match()
	await until(func(): return session.is_loading_match())
	session.configure_stage_world(16, [])
	session.notify_world_ready()
	check(await until(func(): return session.match_running and not session.is_loading_match()), "Authority confirms exploration start")
	check(session.request_match_clock({"hours": 13.25, "cycle_enabled": false}), "Host requests paused phase")
	check(await until(func(): return held_at(13.25)), "Host receives authoritative paused clock")
	mark("host-ready")
	if not await until(func(): return session.get_player_profiles().size() == 2, 25.0):
		check(false, "Guest joins running room"); return
	check(true, "Late guest joins existing ENet room")
	check(await until(func(): return marked("guest-checked")), "Guest verified late-join snapshot")
	check(held_at(13.25), "Forged guest time edit rejected by server")
	check(await until(func(): return chat_contains("guest-wire-016")), "Guest chat arrives through authority")
	var guest_id := 0
	for value: Dictionary in session.get_player_profiles():
		if int(value.id) != session.peer_id: guest_id = int(value.id)
	check(await until(func(): return str(profile(guest_id).get("skin", "")) == "martin"), "Guest wardrobe update reaches host")
	var own: Dictionary = Profile.data().duplicate(true)
	own.skin = "mr_shadow"
	own.glider_color = "ember"
	session.set_local_profile(own)
	session.send_chat("host-wire-016")
	check(session.request_match_clock({"cycle_enabled": true}), "Host resumes same clock")
	check(await until(func(): return bool(session.get_match_clock().get("cycle_enabled", false))), "Resume is confirmed over wire")
	await create_timer(0.35).timeout
	var running: Dictionary = session.get_match_clock()
	check(float(running.get("hours", 0)) >= 13.25 and float(running.get("hours", 24)) < 13.30, "Resume advances from paused phase")
	check(session.request_match_clock({"hours": 6.5, "cycle_enabled": false}), "Host changes to paused dawn")
	check(await until(func(): return held_at(6.5)), "Dawn update confirmed")
	mark("host-updated")
	check(await until(func(): return marked("guest-done")), "Guest receives final cosmetics, chat and clock")
	check(await until(func(): return session.get_player_profiles().size() == 1), "Guest disconnect removes real participant")
	check(session.is_in_room() and session.is_direct_host(), "Guest departure preserves host room")
	session.leave_room()
	await process_frame
	check((session.host_lan("Omega016Wire") if lan else session.host_direct(port)) == OK, "Same host can open another room after leaving")
	check(await until(func(): return session.is_in_room()), "New room confirms fresh handshake")

func run_client() -> void:
	if not await until(func(): return marked("host-ready"), 25.0):
		check(false, "Host fixture readiness"); return
	if lan:
		check(session.start_lan_browser() == OK, "Real UDP discovery browser starts")
		if not await until(func(): return not session.get_lan_servers().is_empty()):
			check(false, "Room discovered without an IP field"); return
		var rooms: Array = session.get_lan_servers()
		var room: Dictionary = rooms[0]
		check(str(room.get("name", "")) == "Omega016Wire" and int(room.get("players", 0)) == 1 and int(room.get("max", 0)) == 32, "Discovery publishes real name, occupancy and capacity")
		check(session.connect_lan(str(room.ip), int(room.port)) == OK, "Guest joins discovered real IP and ENet port")
		session.stop_lan_browser()
	else:
		check(session.connect_direct("127.0.0.1", port) == OK, "Guest connects via actual ENet socket")
	if not await until(func(): return session.is_in_room()):
		check(false, "Guest receives joined packet"); return
	check(await until(func(): return session.match_running and session.get_player_profiles().size() == 2), "Late join receives running room and real profiles")
	check(session.peer_id != session.room_owner, "Guest remains non-owner")
	check(await until(func(): return held_at(13.25)), "Late join receives exact paused phase")
	check(str(profile(session.room_owner).get("skin", "")) == "maino", "Guest sees host's real equipped skin")
	check(not session.request_match_clock({"hours": 22.0}), "Guest UI/API cannot edit room clock")
	# Bypass the public UI guard deliberately: authority must reject this too.
	session._send({"type": "clock_control", "control": {"hours": 22.0, "cycle_enabled": true}})
	await create_timer(0.35).timeout
	check(held_at(13.25), "Forged guest packet cannot change shared clock")
	var own: Dictionary = Profile.data().duplicate(true)
	own.skin = "martin"
	session.set_local_profile(own)
	session.send_chat("guest-wire-016")
	mark("guest-checked")
	check(await until(func(): return marked("host-updated")), "Host fixture publishes second shared phase")
	check(await until(func(): return held_at(6.5)), "Guest receives immediate host time/cycle edit")
	check(await until(func(): return str(profile(session.room_owner).get("skin", "")) == "mr_shadow" and str(profile(session.room_owner).get("glider_color", "")) == "ember"), "Host wardrobe and glider changes synchronize")
	check(await until(func(): return chat_contains("host-wire-016")), "Host chat reaches guest")
	await create_timer(0.2).timeout
	check(held_at(6.5), "Paused phase stays stable on guest")
	mark("guest-done")
