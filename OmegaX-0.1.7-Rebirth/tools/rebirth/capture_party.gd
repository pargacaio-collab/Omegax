extends SceneTree
## Rebirth 0.1.7: captura do lobby com amigos (party simulada) para validar o enquadramento.
const Launcher = preload("res://scripts/launcher.gd")
const Profile = preload("res://scripts/profile_009.gd")
var out := "/tmp/omega_capture"
func _initialize() -> void: call_deferred("run")
func shot(id: String, frames := 40) -> void:
	for i in frames: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + "/" + id + ".png")
	print("CAPTURE ", id)
func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	if not Profile.has_nick(): Profile.create_nick("Rebirth")
	root.size = Vector2i(1280, 720)
	var menu: Control = Launcher.new()
	root.add_child(menu); current_scene = menu
	await shot("party-0", 30)
	var party := [{"id": 1, "nick": "Host", "skin": "mr_shadow", "level": 3}, {"id": 2, "nick": "AmigoUm", "skin": "tuneco", "level": 5}]
	menu._shared_preview.set_party(party, 1, 1)
	await shot("party-1")
	party.append({"id": 3, "nick": "AmigoDois", "skin": "martin", "level": 2})
	menu._shared_preview.set_party(party, 1, 1)
	await shot("party-2")
	quit()
