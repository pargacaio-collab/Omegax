extends SceneTree
const Launcher = preload("res://scripts/launcher.gd")
const Profile = preload("res://scripts/profile_009.gd")
var menu: Control
func _initialize() -> void: call_deferred("run")
func capture(id: String) -> void:
	for index in 20: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/validacao-015-p1/wardrobe/" + id + ".png")
func run() -> void:
	if not Profile.has_nick(): Profile.create_nick("Omega015")
	root.size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute("res://docs/validacao-015-p1/wardrobe")
	menu = Launcher.new()
	root.add_child(menu)
	current_scene = menu
	await capture("01-lobby-1280")
	menu._show_page("locker")
	await capture("02-outfits-1280")
	menu._show_locker_tab("glider_color")
	menu._select_cosmetic("glider_color", "prism", false)
	await capture("03-glider-1280")
	menu._show_locker_tab("emote")
	menu._select_cosmetic("emote", "disco_011", false)
	await capture("04-emotes-1280")
	menu._show_locker_tab("wrap")
	menu._select_cosmetic("wrap", "nebula", false)
	await capture("05-wraps-1280")
	root.size = Vector2i(640, 360)
	menu._show_locker_tab("skin")
	await capture("06-outfits-640")
	menu._show_locker_tab("emote")
	await capture("07-emotes-640")
	menu._show_page("play")
	await capture("08-lobby-640")
	menu.queue_free()
	for index in 3: await process_frame
	quit()
