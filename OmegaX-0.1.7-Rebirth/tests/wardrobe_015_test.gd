extends SceneTree
## Real pointer paths, profile round-trip and isolated per-instance 3D materials.
const Launcher = preload("res://scripts/launcher.gd")
const Profile = preload("res://scripts/profile_009.gd")
const Palette = preload("res://scripts/glider_palette_015.gd")
const Models = preload("res://scripts/flight_models_012.gd")
const PlayerScene = preload("res://scenes/player.tscn")
const RemoteScene = preload("res://scenes/remote_player.tscn")
const Cosmetics = preload("res://scripts/cosmetic_catalog.gd")
const Social = preload("res://network/room_social_009.gd")
var checks := 0
var failures := 0
var finger := 4200
var menu: Control
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)
func frames() -> void:
	for index in 5: await process_frame
func touch(at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = at
	event.pressed = pressed
	root.push_input(event, true)
func tap(control: Control) -> void:
	finger += 1
	var at := control.get_global_rect().get_center()
	touch(at, true)
	touch(at, false)
	await frames()
func drag(control: Control, movement: Vector2) -> void:
	finger += 1
	var at := control.get_global_rect().get_center()
	touch(at, true)
	var event := InputEventScreenDrag.new()
	event.index = finger
	event.position = at + movement
	event.relative = movement
	root.push_input(event, true)
	touch(event.position, false)
	await frames()
func run() -> void:
	if not Profile.has_nick(): Profile.create_nick("Wardrobe015")
	var original := Profile.data()
	Profile.set_selected("glider_color", "violet")
	var xp := Profile.get_xp()
	var wheel := Profile.get_emote_wheel()
	check(Profile.get_owned("glider_color").size() == 8, "Old profile receives every free glider palette")
	check(Profile.set_selected("glider_color", "../../invalid") == ERR_INVALID_PARAMETER, "Arbitrary palette paths cannot enter the saved profile")
	check(Profile.set_selected("glider_color", "prism") == OK, "Allowed glider selection saves")
	Profile.reload()
	check(Profile.get_selected("glider_color") == "prism" and Profile.get_xp() == xp and Profile.get_emote_wheel() == wheel, "Palette round-trip preserves XP and the emote wheel")
	var violet := Models.glider("violet")
	var cyan := Models.glider("cyan")
	root.add_child(violet)
	root.add_child(cyan)
	var violet_mesh: MeshInstance3D = violet.get_node("PurpleGravityCore")
	var cyan_mesh: MeshInstance3D = cyan.get_node("PurpleGravityCore")
	var unchanged: Material = violet_mesh.material_override
	check(violet_mesh.mesh == cyan_mesh.mesh and violet_mesh.material_override != cyan_mesh.material_override, "Gliders share geometry and own independent color materials")
	Palette.apply(cyan, "ember")
	check(violet_mesh.material_override == unchanged and violet.get_meta("glider_color") == "violet" and cyan.get_meta("glider_color") == "ember", "Recoloring one actor leaves the other actor and shared resources unchanged")
	Palette.apply(cyan, "invalid")
	check(cyan.get_meta("glider_color") == "violet", "Unknown old wire colors resolve to the default")
	violet.free()
	cyan.free()
	var player := PlayerScene.instantiate()
	root.add_child(player)
	player.set_physics_process(false)
	check(player.get_cosmetics().glider_color == "prism", "The local playable actor reads the saved glider palette")
	player.apply_cosmetics("martin", "classic", "classic", "rose")
	check(player.get_cosmetics().glider_color == "rose", "Applying live local cosmetics includes the glider color")
	player.free()
	var remote := RemoteScene.instantiate()
	root.add_child(remote)
	remote.set_cosmetics({"skin": "martin", "glider_color": "jade"})
	remote.set_flight_state("glide")
	check(remote._flight_glider.get_meta("glider_color") == "jade", "A remote actor deploys its validated profile palette")
	remote.set_cosmetics({"skin": "martin", "glider_color": "gold"})
	check(remote._flight_glider.get_meta("glider_color") == "gold", "Existing remote gliders recolor when a profile update arrives")
	remote.free()
	var hashes := {}
	for entry in Cosmetics.EMOTES:
		var icon := Image.new()
		icon.load_png_from_buffer(FileAccess.get_file_as_bytes("res://art/ui/wardrobe/emote_%s.png" % entry.id))
		if icon != null and not icon.is_empty(): hashes[hash(icon.get_data())] = true
	check(hashes.size() == 8, "All eight packaged emote icons render distinct actual 3D poses")
	var social := Social.new()
	social.register(2, {"nick": "Palette015", "glider_color": "jade"})
	social.update_cosmetics(2, {"glider_color": "bad"})
	check(social.profiles[2].glider_color == "jade", "Native authority accepts known colors and rejects invalid updates")
	var session := root.get_node("Session")
	var previous_profile: Dictionary = session.get("local_profile").duplicate(true)
	session.set("local_profile", {"nick": "Palette015"})
	var outgoing: Dictionary = session.call("_outgoing_profile")
	check(outgoing.glider_color == "violet", "An older outgoing profile receives the backward-compatible default")
	session.set("local_profile", Profile.data())
	outgoing = session.call("_outgoing_profile")
	check(outgoing.glider_color == "prism", "The network payload includes the actual saved palette")
	session.set("local_profile", previous_profile)
	root.size = Vector2i(1280, 720)
	menu = Launcher.new()
	root.add_child(menu)
	current_scene = menu
	await frames()
	var preview: Control = menu._shared_preview
	await drag(preview, Vector2(80, 0))
	check(is_zero_approx(preview._yaw), "Lobby always presents the saved skin from the front")
	await tap(menu._tabs.locker)
	check(menu._locker_pages.size() == 6 and not menu._locker_tabs.has("weapon") and not menu._locker_pages.has("weapon") and menu._skin_buttons.size() == Cosmetics.SKINS.size() and menu._cosmetic_buttons.emote.size() == 8, "Six cosmetic categories, every skin and eight emotes remain; ARMAS is absent")
	check(not menu._locker_description.visible and menu._locker_description.text.is_empty(), "Skin names have no redundant description below them")
	await drag(preview, Vector2(120, 0))
	check(absf(preview._yaw) > 0.5, "Actual wardrobe touch drag rotates the model through 360 degrees")
	await tap(menu._locker_tabs.glider_color)
	await tap(menu._cosmetic_buttons.glider_color.cyan)
	check(preview._glider.visible and preview._glider.get_meta("glider_color") == "cyan" and Profile.get_selected("glider_color") == "prism", "Glider card previews the real model without saving early")
	await tap(menu._equip_button)
	Profile.reload()
	check(Profile.get_selected("glider_color") == "cyan", "Actual Equip touch persists the chosen glider color")
	await tap(menu._locker_tabs.wrap)
	await tap(menu._cosmetic_buttons.wrap.nebula)
	check(preview._gun.weapon_id == "rifle" and preview._gun.get_cosmetics().wrap == "nebula", "Wraps still preview the actual playable weapon after removing the inspection category")
	var center: Vector3 = preview._item_pivot.transform * preview._item_center
	check(center.distance_to(Vector3(0, 1.15, 0)) < 0.001, "Real mesh bounds stay centered independently of gun origin")
	await drag(preview, Vector2(70, 30))
	center = preview._item_pivot.transform * preview._item_center
	check(center.distance_to(Vector3(0, 1.15, 0)) < 0.001 and absf(preview._pitch + 0.16) > 0.01, "Dragging an item changes pitch and yaw around its own center")
	var old_zoom: float = preview._zoom
	await tap(menu.find_child("PreviewView_+", true, false))
	check(preview._zoom > old_zoom, "Mobile zoom control changes the actual preview camera")
	await tap(menu._locker_tabs.emote)
	var scroll: ScrollContainer = menu.find_child("LockerScroll", true, false)
	var before: String = menu._candidate("emote")
	await drag(scroll, Vector2(0, -100))
	check(scroll.scroll_vertical > 0 and menu._candidate("emote") == before, "Inventory swipe scrolls without selecting or equipping a card")
	for resolution in [Vector2i(1280, 720), Vector2i(640, 360)]:
		root.size = resolution
		await frames()
		var categories: Control = menu.find_child("LockerCategories", true, false)
		check(menu.get_viewport_rect().encloses(categories.get_global_rect()), "Every category fits the viewport at %s" % resolution)
	await tap(menu._tabs.play)
	check(not preview.rotation_enabled and is_zero_approx(preview._yaw) and preview.avatar.visible, "Returning from inspection restores a frontal lobby character")
	for kind in ["skin", "wrap", "melee", "emote", "music", "glider_color"]: Profile.set_selected(kind, str(original[kind]))
	menu.queue_free()
	var audio := root.get_node_or_null("EventAudio014")
	if audio != null: audio.call("clear")
	await create_timer(0.15).timeout
	await frames()
	print("Wardrobe 0.1.5: ", checks - failures, "/", checks)
	quit(1 if failures else 0)
