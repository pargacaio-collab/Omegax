extends SceneTree
## 0.1.9: bots/outros jogadores usam a malha leve; o jogador local só no preset Economia; o lobby
## sempre a completa. A versão leve tem o mesmo esqueleto e bem menos vértices que a completa.

const Catalog = preload("res://scripts/cosmetic_catalog.gd")
var checks := 0
var failures := 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL: ", message)


func _initialize() -> void:
	call_deferred("_run")


func _model_info(path: String) -> Dictionary:
	var node: Node = (load(path) as PackedScene).instantiate()
	var info := {"bones": [], "vertices": 0}
	for skeleton in node.find_children("*", "Skeleton3D", true, false):
		for bone in (skeleton as Skeleton3D).get_bone_count(): info.bones.append((skeleton as Skeleton3D).get_bone_name(bone))
	for mesh in node.find_children("*", "MeshInstance3D", true, false):
		info.vertices += (mesh as MeshInstance3D).mesh.surface_get_array_len(0)
	node.free()
	return info


func _run() -> void:
	for skin in Catalog.SKINS:
		var full: String = skin.model
		var lite := full.trim_suffix(".glb") + "_lite.glb"
		check(ResourceLoader.exists(lite), "Skin sem versão leve: " + str(skin.id))
		if not ResourceLoader.exists(lite): continue
		var a := _model_info(full)
		var b := _model_info(lite)
		check(a.bones == b.bones, "Esqueleto da versão leve difere: " + str(skin.id))
		check(b.vertices > 3000 and b.vertices * 2 < a.vertices, "Versão leve deveria ter menos da metade dos vértices: %s %d/%d" % [skin.id, b.vertices, a.vertices])
	set_meta("graphics_quality", "balanced")
	var remote: Node3D = (load("res://scenes/remote_player.tscn") as PackedScene).instantiate()
	root.add_child(remote)
	await process_frame
	var mannequin = remote.get_node("Mannequin")
	mannequin.set_skin("kuro")
	check(mannequin.get_model_path().ends_with("kuro_lite.glb"), "Bot/jogador remoto deve usar a malha leve")
	var local: Node3D = (load("res://scenes/player.tscn") as PackedScene).instantiate()
	root.add_child(local)
	await process_frame
	var avatar: Node = null
	for child in local.find_children("*", "Node3D", true, false):
		if child.has_method("get_model_path"): avatar = child; break
	check(avatar != null, "Jogador local sem avatar")
	if avatar != null:
		avatar.set_skin("kuro")
		check(avatar.get_model_path().ends_with("kuro.glb"), "Jogador local no Equilibrado deve usar a malha completa")
		set_meta("graphics_quality", "economy")
		check(avatar.get_model_path().ends_with("kuro_lite.glb"), "Jogador local no Economia deve usar a malha leve")
		set_meta("graphics_quality", "balanced")
	var preview: Node3D = load("res://scripts/skin_avatar.gd").new()
	root.add_child(preview)
	await process_frame
	preview.set_skin("kuro")
	check(preview.get_model_path().ends_with("kuro.glb"), "Lobby deve mostrar a malha completa")
	print("Malhas leves 0.1.9: %d/%d verificações aprovadas." % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
