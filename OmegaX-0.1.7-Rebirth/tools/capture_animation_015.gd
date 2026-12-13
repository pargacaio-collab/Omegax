extends SceneTree
## Render the actual playable rig/controller and consumable attachment.
const Avatar = preload("res://scripts/skin_avatar.gd")
const Catalog = preload("res://scripts/cosmetic_catalog.gd")
const Items = preload("res://scripts/item_models_011.gd")
const UseHands = preload("res://scripts/consumable_hands_015.gd")
var scene: Node3D
var actors: Array[SkinAvatar] = []
var props: Array[Node3D] = []
const OUT := "res://docs/validacao-015/animacoes"
func _initialize() -> void: call_deferred("run")
func step(avatar: SkinAvatar, seconds: float) -> void:
	for frame in ceili(seconds * 60.0):
		avatar.animation_player.advance(1.0 / 60.0)
		avatar._process(1.0 / 60.0)
func capture(file: String) -> void:
	for frame in 4: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT + "/" + file + ".png")
	print("ANIMATION_CAPTURE ", file)
func run() -> void:
	root.size = Vector2i(1600, 640)
	root.content_scale_size = Vector2i.ZERO
	DirAccess.make_dir_recursive_absolute(OUT)
	scene = Node3D.new(); root.add_child(scene)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR; env.background_color = Color("182331")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("C6D8EB"); env.ambient_light_energy = 0.7
	var environment := WorldEnvironment.new(); environment.environment = env; scene.add_child(environment)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-35, -25, 0); sun.light_energy = 1.5; scene.add_child(sun)
	var camera := Camera3D.new(); camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.0; camera.position = Vector3(0, 1.3, -8); scene.add_child(camera)
	camera.look_at(Vector3(0, 0.95, 0)); camera.make_current()
	var floor_mesh := PlaneMesh.new(); floor_mesh.size = Vector2(30, 12)
	var floor_node := MeshInstance3D.new(); floor_node.mesh = floor_mesh; floor_node.position.y = -0.015
	var floor_mat := StandardMaterial3D.new(); floor_mat.albedo_color = Color("25384A"); floor_node.material_override = floor_mat; scene.add_child(floor_node)
	for index in 5:
		var avatar := Avatar.new(); avatar.set_skin(str(Catalog.SKINS[index].id)); scene.add_child(avatar)
		avatar.position.x = (index - 2) * 1.3; avatar.rotation.y = -0.28
		avatar.set_process(false); avatar.animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		actors.append(avatar)
	for action in ["mini_shield", "large_shield", "medkit"]:
		for avatar in actors:
			avatar.play_action("", 0)
			avatar.set_motion(0, false, true, false); step(avatar, 0.4)
			avatar.play_action(action, 3.0); step(avatar, 1.0)
			var item: String = "big_shield" if action == "large_shield" else str(action)
			var prop := Items.create_item(item); scene.add_child(prop)
			prop.global_transform = avatar.get_action_item_transform(item); props.append(prop)
		await capture("crouch_" + action)
		for prop in props: prop.free()
		props.clear()
	for avatar in actors:
		avatar.play_action("", 0); avatar.set_motion(0); step(avatar, 0.5)
	await capture("cancel_posture")
	var fractions := [0.0625, 0.18, 0.125, 0.125, 0.25, 0.0625, 0.0625, 0.20]
	for batch in 2:
		for index in actors.size():
			var avatar := actors[index]
			var emote_index := batch * 4 + index
			avatar.visible = index < 4
			if index >= 4: continue
			avatar.position.x = (index - 1.5) * 1.65
			avatar.play_emote(Avatar.EMOTE_IDS[emote_index])
			var clip: String = "emote_" + str(Avatar.EMOTE_IDS[emote_index])
			avatar.animation_player.play(clip, 0)
			avatar.animation_player.seek(avatar.animation_player.get_animation(clip).length * fractions[emote_index], true)
			avatar._process(0)
		await capture("emotes_" + str(batch + 1))
	for avatar in actors: avatar.hide()
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 70; camera.near = 0.04
	camera.position = Vector3(0, 1.5, 0)
	camera.rotation = Vector3.ZERO
	for skin in Catalog.SKINS:
		for item in ["mini_shield", "big_shield", "medkit"]:
			var prop := Items.create_item(item); scene.add_child(prop)
			var hands := UseHands.new(); prop.add_child(hands)
			hands.update_view(camera, str(skin.id), item, 0.44, true)
			await capture("first_person_" + str(skin.id) + "_" + item)
			prop.free()
	scene.free(); quit()
