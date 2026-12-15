extends SceneTree
## Rebuild packaged thumbnails from the exact playable meshes and emote animation.
const Preview = preload("res://scripts/skin_preview.gd")
const Cosmetics = preload("res://scripts/cosmetic_catalog.gd")
const Weapons = preload("res://scripts/weapon_catalog.gd")
var preview: Control
func _initialize() -> void: call_deferred("run")
func draw_frames() -> void:
	for frame in 4:
		preview.viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		await process_frame
	await RenderingServer.frame_post_draw
func render(kind: String, id: String) -> void:
	preview.reset_view()
	preview.set_skin(id if kind == "skin" else "mr_shadow")
	preview.set_emote("")
	preview.set_weapon(id if kind == "weapon" else "rifle")
	preview.set_glider_color(id if kind == "glider_color" else "violet")
	preview.set_equipment(kind, id if kind == "wrap" else "classic", id if kind == "melee" else "classic")
	if kind == "emote":
		preview.set_emote(id)
		var animation_name := StringName("emote_" + id)
		preview.avatar.animation_player.play(animation_name)
		# 0.2.1: momentos mais expressivos das coreografias novas.
		var pose := {"shuffle_011": 0.10, "robot_011": 0.20, "moonwalk_011": 0.15, "disco_011": 0.30, "sync_011": 0.0625, "hiphop_011": 0.25, "festival_011": 0.0625, "fusion_011": 0.25}
		preview.avatar.animation_player.seek(preview.avatar.animation_player.get_animation(animation_name).length * float(pose.get(id, 0.3)), true)
		preview.avatar._process(0.0)
	elif kind == "skin":
		preview.avatar.stop_emote(true)
		preview.avatar.animation_player.play("presentation_idle", 0.0)
		preview.avatar.animation_player.seek(0.3, true)
		preview.avatar._process(0.0)
	if kind in ["skin", "emote"]:
		preview._yaw = -0.10 if kind == "skin" else 0.12
		preview.avatar.rotation.y = preview._yaw
		preview.set_zoom(1.07 if kind == "skin" else 1.14)
		if kind == "skin":
			var target := Vector3(0, 1.66 if id == "mr_shadow" else 1.42, 0)
			preview._camera.look_at_from_position(target + Vector3(0, 0.04, -2.0), target, Vector3.UP)
	elif kind == "glider_color":
		preview._pitch = -0.52
		preview._yaw = -0.15
		preview._place_equipment()
		preview.set_zoom(1.12)
	else:
		preview._pitch = -0.19
		preview._yaw = -0.16
		preview._place_equipment()
		preview.set_zoom(1.16)
	await draw_frames()
	var result: Image = preview.viewport.get_texture().get_image()
	var path := "res://art/ui/wardrobe/%s_%s.png" % [kind, id]
	var error := result.save_png(path)
	print("MODEL_ICON ", path, " ", result.get_size(), " saved=", error)
func run() -> void:
	root.size = Vector2i(320, 320)
	root.content_scale_size = Vector2i.ZERO
	DirAccess.make_dir_recursive_absolute("res://art/ui/wardrobe")
	preview = Preview.new()
	preview.size = Vector2(320, 320)
	root.add_child(preview)
	await process_frame
	preview.set_thumbnail(true)
	preview.set_identity("", 1, false)
	for spec in [["skin", Cosmetics.SKINS], ["emote", Cosmetics.EMOTES], ["wrap", Cosmetics.WRAPS], ["melee", Cosmetics.MELEE_SKINS], ["glider_color", Cosmetics.GLIDER_COLORS]]:
		if not OS.get_cmdline_user_args().is_empty() and str(spec[0]) not in OS.get_cmdline_user_args(): continue
		for entry in spec[1]: await render(str(spec[0]), str(entry.id))
	if OS.get_cmdline_user_args().is_empty() or "weapon" in OS.get_cmdline_user_args():
		for id in Weapons.all_ids(): await render("weapon", str(id))
	preview.free()
	quit()
