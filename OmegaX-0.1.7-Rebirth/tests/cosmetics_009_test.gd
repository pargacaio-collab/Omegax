extends SceneTree
## Teste de modelos importados, troca em tempo de execução e animações reais.
const AvatarScript = preload("res://scripts/skin_avatar.gd")
const Catalog = preload("res://scripts/cosmetic_catalog.gd")
const PreviewScript = preload("res://scripts/skin_preview.gd")
var _checks := 0
var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(value: bool, message: String) -> void:
	_checks += 1
	if not value:
		_failures += 1
		push_error(message)

func _run() -> void:
	var avatar = AvatarScript.new()
	root.add_child(avatar)
	await process_frame
	var elbow: Node3D = avatar.get_node("Body/RightShoulder/Elbow")
	var attached_weapon := Node3D.new()
	attached_weapon.name = "ExternalWeapon"
	elbow.add_child(attached_weapon)
	for skin in Catalog.SKINS:
		avatar.set_skin(skin.id)
		_check(avatar.get_skin_id() == skin.id and avatar._model_loaded, "O modelo da skin carrega: " + skin.id)
		_check(avatar.get_node("Body/RightShoulder/Elbow") == elbow and attached_weapon.get_parent() == elbow,
				"Trocar a skin preserva pivô e arma externa: " + skin.id)
		var meshes := avatar.find_children("*", "MeshInstance3D", true, false)
		var vertices := 0
		for part in meshes:
			for surface in part.mesh.get_surface_count():
				vertices += part.mesh.surface_get_array_len(surface)
		_check(vertices > 2500 and meshes.size() <= 25, "A skin preserva detalhes com peças agrupadas para celular: " + skin.id)
		var accessories: Array = avatar._accessories
		_check(not accessories.is_empty(), "Acessórios articulados existem: " + skin.id)
		for state in [&"idle", &"walk", &"run", &"sprint", &"jump", &"crouch_walk"]:
			_check(avatar.animation_player.has_animation(state), "Animação compatível com o manequim: " + str(state))
		for emote in Catalog.EMOTES:
			avatar.play_emote(emote.id)
			var animation: Animation = avatar.animation_player.get_animation(StringName("emote_" + str(emote.id)))
			_check(animation.get_track_count() >= 10 and avatar.emote_id == emote.id,
					"Emote possui movimento completo: " + str(emote.id))
			avatar.set_motion(2.0)
			_check(avatar.emote_id.is_empty(), "Movimentar cancela o emote: " + str(emote.id))
		avatar.play_emote("robot_011")
		avatar._process(1.0 / 30.0)
		_check(avatar._accessories[0].angle.length() > 0.00001, "Mola do acessório responde à animação: " + skin.id)
		avatar.stop_emote()
		if skin.id in ["mr_shadow", "tuneco", "martin", "kuro", "maino"]:
			_check(skin.rarity == "legendary", "As primeiras skins são lendárias.")
	avatar.set_skin("invalid")
	_check(avatar.get_skin_id() == "mr_shadow", "Skin desconhecida usa uma alternativa válida.")
	var second = AvatarScript.new()
	root.add_child(second)
	var mesh_a: MeshInstance3D = avatar.get_node("SkinnedModel").find_children("*", "MeshInstance3D", true, false)[0]
	var mesh_b: MeshInstance3D = second.get_node("SkinnedModel").find_children("*", "MeshInstance3D", true, false)[0]
	_check(mesh_a.mesh == mesh_b.mesh, "Instâncias da mesma skin compartilham a geometria importada.")
	_check(mesh_a.get_active_material(0) == mesh_b.get_active_material(0), "Instâncias da mesma skin compartilham materiais cartoon.")
	avatar.set_motion(0.0, false, true)
	avatar.animation_player.advance(1.0)
	var head: Node3D = avatar.get_node("Body/Head")
	var torso: Node3D = avatar.get_node("Body/Torso")
	_check(is_equal_approx(head.position.y - torso.position.y, 0.46), "Agachar preserva a relação do capuz com a cabeça.")
	second.free()
	_check(Catalog.get_wrap("arctic").rarity == "rare" and Catalog.get_melee("solstice").rarity == "epic", "Envelopes e lâminas possuem raridades distintas.")
	_check(Catalog.rarity_color("legendary").r > 0.9 and Catalog.rarity_color("legendary").b < 0.2, "Lendária usa cor laranja.")
	var preview = PreviewScript.new()
	preview.size = Vector2(360, 480)
	preview.set_skin("martin")
	root.add_child(preview)
	await process_frame
	_check(preview.avatar.get_skin_id() == "martin" and preview.viewport.own_world_3d,
			"Prévia usa o modelo selecionado em mundo separado.")
	preview.set_emote("fusion_011")
	_check(preview.avatar.emote_id == "fusion_011", "Prévia executa o emote selecionado.")
	preview.set_emote("")
	_check(preview.avatar.emote_id.is_empty(), "Parar prévia retorna ao repouso.")
	preview.free()
	avatar.free()
	print("Cosméticos 0.0.9: ", _checks - _failures, "/", _checks, " verificações aprovadas.")
	quit(1 if _failures > 0 else 0)
