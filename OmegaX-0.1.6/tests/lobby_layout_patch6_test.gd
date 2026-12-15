extends SceneTree
## Uses actual Window viewports; also captures the rendered profile plate with --capture.
const Launcher = preload("res://scripts/launcher.gd")
const Profile = preload("res://scripts/profile_009.gd")
var checks := 0
var failures := 0
var capture := false
func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func frames() -> void:
	for index in 12: await process_frame
func run() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	if not Profile.has_nick(): Profile.create_nick("OmegaPatch6")
	Profile.set_selected("skin","mr_shadow")
	var menu := Launcher.new()
	root.add_child(menu)
	current_scene = menu
	for resolution in [Vector2i(1280,720), Vector2i(640,360)]:
		root.size = resolution
		await frames()
		var bounds := Rect2(Vector2.ZERO, menu.get_viewport_rect().size)
		var left: Control = menu.find_child("LobbyModesPanel",true,false)
		var right: Control = menu.find_child("LobbyQueuePanel",true,false)
		var preview: Control = menu._shared_preview
		check(absf(left.size.x-right.size.x)<1,"Mode and queue columns have matching widths at %s"%resolution)
		check(absf(left.global_position.y-right.global_position.y)<1 and absf(left.size.y-right.size.y)<1,"Both side panels share their top and bottom edges")
		check(absf(preview.get_global_rect().get_center().x-bounds.get_center().x)<1,"Character stage is centered in the landscape viewport")
		check(bounds.encloses(left.get_global_rect()) and bounds.encloses(right.get_global_rect()),"Both panels fit the actual viewport")
		check(preview._identity.text==Profile.get_nick() and preview._identity_level_badge.text=="LVL "+str(Profile.get_level()),"Nameplate reads the saved profile nickname and level")
		check(Rect2(Vector2.ZERO,preview.size).encloses(preview._identity_plate.get_rect()),"Compact nameplate fits the character stage")
		var head: Vector2 = preview._camera.unproject_position(Vector3(0,2.22 if preview._skin_id=="mr_shadow" else 1.98,0)) * preview.size / Vector2(preview.viewport.size)
		check(preview._identity_plate.get_rect().end.y <= head.y-12,"Nameplate clears the top of the ears")
		var emote: Button = menu.find_child("OpenEmotes",true,false)
		check(emote.size.x<=180 and preview._container.stretch_shrink==1,"Compact emote control and native preview resolution retained")
		if capture:
			await RenderingServer.frame_post_draw
			DirAccess.make_dir_recursive_absolute("res://docs/validacao-patch6-012/lobby")
			root.get_texture().get_image().save_png("res://docs/validacao-patch6-012/lobby/lobby-%dx%d.png"%[resolution.x,resolution.y])
	menu.queue_free()
	await frames()
	print("Lobby layout Patch6: ",checks-failures,"/",checks)
	quit(1 if failures else 0)
