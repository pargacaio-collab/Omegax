extends SceneTree
var checks := 0
var errors: Array[String] = []
func check(condition: bool, note: String):
	checks += 1
	if not condition: errors.append(note); printerr("FAIL ", note)
func _initialize(): call_deferred("run")
func run():
	var Profile = load("res://scripts/profile_009.gd")
	Profile.create_nick("Room016")
	var launcher = load("res://scripts/launcher.gd").new()
	root.add_child(launcher)
	await process_frame
	await process_frame
	var session = root.get_node("Session")
	var session_id = session.get_instance_id()
	var preview_id = launcher._shared_preview.get_instance_id()
	var audio_id = launcher._audio.get_instance_id()
	var controller = launcher._online_panel
	launcher.open_online_lobby()
	check(launcher._current_page == "online", "tab integrated")
	check(controller.embedded, "controller embedded")
	check(launcher._shared_preview.get_parent() == controller.preview_mount, "shared stage")
	controller._select_mode("online")
	check(controller.create_button.disabled and controller.join_button.disabled and controller.public_button.disabled, "remote disabled unconfirmed")
	check(not controller.verify_public_button.disabled, "probe available")
	var bad = {"service":"Omega X", "protocol":"websocket-json", "max_players":32, "online":true, "version":"0.1.5-r1", "features_012":true}
	controller._public_health_message(200, JSON.stringify(bad).to_utf8_buffer())
	check(not controller._external_available, "old protocol rejected")
	# A versão compatível acompanha o jogo (Lobby.LAN_VERSION), não um texto fixo.
	bad.version = controller.LAN_VERSION
	controller._public_health_message(200, JSON.stringify(bad).to_utf8_buffer())
	controller._refresh_external_buttons()
	check(controller._external_available and not controller.create_button.disabled, "compatible health unlock")
	controller._external_available = false
	controller._refresh_external_buttons()
	controller._select_mode("direct")
	controller._select_game_mode("battle_royale")
	controller._br_bots = 25
	controller._br_max_players = 32
	controller._sync_battle_options()
	controller.port_input.text = "17016"
	controller._host_direct()
	await create_timer(.2).timeout
	check(session.is_in_room(), "actual ENet host room")
	check(controller._ready_room.visible and controller._room_actions.visible, "room chat and actions")
	check(not controller._start_match_button.disabled, "owner start")
	check(controller.back_button.visible == false, "leave is explicit")
	check(session.get_battle_options().bot_count == 25, "25 bots preserved")
	for page in ["locker", "settings", "friends", "online", "play", "online"]:
		launcher._show_page(page)
		await process_frame
		check(session.is_in_room(), "session retained " + page)
		check(root.get_node("Session").get_instance_id() == session_id, "single Session " + page)
		check(launcher._shared_preview.get_instance_id() == preview_id, "single preview " + page)
		check(launcher._audio.get_instance_id() == audio_id, "single music " + page)
	controller._chat_input.text = "ENet room hello"
	controller._send_chat()
	await create_timer(.1).timeout
	check(controller._chat_label.get_parsed_text().contains("ENet room hello"), "actual room chat")
	check(launcher._next_game_mode == "battle_royale", "mode sync across tabs")
	var fake_profiles := []
	for id in range(1, 9): fake_profiles.append({"id":id,"skin":["tuneco","mr_shadow","martin","maino","kuro"][id%5],"nick":"GeometryProbe"+str(id),"level":id})
	launcher._shared_preview.set_party(fake_profiles, 1, 1)
	await process_frame
	check(launcher._shared_preview._party.size() == 2, "bounded actual avatar API")
	check(launcher._shared_preview.viewport.find_children("*", "Camera3D", true, false).size() == 1, "single stage camera")
	launcher._shared_preview.set_party(session.get_player_profiles(), int(session.peer_id), int(session.room_owner))
	controller._leave_room()
	await process_frame
	check(not session.is_in_room(), "explicit leave")
	check(not controller._ready_room.visible, "room UI cleared")
	print("LOBBY016 ", checks-errors.size(), "/", checks, " ", errors)
	launcher.queue_free()
	await process_frame
	await create_timer(.5).timeout
	quit(0 if errors.is_empty() else 1)
