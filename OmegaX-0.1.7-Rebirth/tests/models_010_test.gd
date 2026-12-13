extends SceneTree
## Verifica geometria facial real, orçamento de superfícies, emotes e prévia ociosa.

const AvatarScript = preload("res://scripts/skin_avatar.gd")
const PreviewScript = preload("res://scripts/skin_preview.gd")
const Catalog = preload("res://scripts/cosmetic_catalog.gd")
var _checks := 0
var _failures := 0
var _finished := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(value: bool, message: String) -> void:
	_checks += 1
	if not value:
		_failures += 1
		push_error(message)


func _face_depth(point: Vector3, triangles: Array) -> float:
	var nearest := INF
	var origin := point - Vector3(0, 0, 0.03)
	for tri in triangles:
		var hit = Geometry3D.ray_intersects_triangle(origin, Vector3.BACK, tri[0], tri[1], tri[2])
		if hit != null:
			nearest = minf(nearest, hit.z)
	return nearest


func _check_face(mesh: MeshInstance3D, id: String) -> void:
	var arrays := mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var origin := Vector3(0, 1.71, -0.004)
	# Recover the actual cheek material from the exported lower face. This
	# checks the current model itself, independent of older palette/ring values.
	var frequency := {}
	for index in vertices.size():
		var at := vertices[index] - origin
		if absf(at.x) < 0.065 and at.y > -0.095 and at.y < -0.025 and at.z < -0.04:
			var key := colors[index].to_rgba32()
			frequency[key] = int(frequency.get(key, 0)) + 1
	var skin_key := 0
	var count := 0
	for key in frequency:
		if int(frequency[key]) > count:
			count = int(frequency[key]); skin_key = int(key)
	var head_triangles: Array = []
	var skull_triangles: Array = []
	for index in range(0, indices.size(), 3):
		var a := indices[index]; var b := indices[index + 1]; var c := indices[index + 2]
		if colors[a].to_rgba32() != skin_key or colors[b].to_rgba32() != skin_key or colors[c].to_rgba32() != skin_key:
			continue
		var va := vertices[a] - origin; var vb := vertices[b] - origin; var vc := vertices[c] - origin
		if minf(va.y, minf(vb.y, vc.y)) < -0.15 or maxf(va.y, maxf(vb.y, vc.y)) > 0.15:
			continue
		var triangle := PackedVector3Array([va, vb, vc])
		head_triangles.append(triangle)
		# Narrow nasal strips are excluded from the underlying skull raycast.
		if maxf(va.x, maxf(vb.x, vc.x)) - minf(va.x, minf(vb.x, vc.x)) > 0.008:
			skull_triangles.append(triangle)
	var eye_vertices := 0
	var eye_gap := 0.0
	var nose_gap := 0.0
	var nose_tip := INF
	var cheek := INF
	for index in vertices.size():
		var at := vertices[index] - origin
		var color := colors[index]
		# 0.1.7 (personagens refeitos no Blender): esclera marfim D6D0CA, mais
		# quente que o cabelo branco do Martin.
		var is_eye := absf(color.r - 0.839) < 0.02 and absf(color.g - 0.816) < 0.02 and absf(color.b - 0.792) < 0.02
		if absf(at.x) > 0.012 and absf(at.x) < 0.073 and at.y >= -0.014 and at.y <= 0.022 and at.z < -0.04 and is_eye:
			var depth := _face_depth(at, head_triangles)
			if is_finite(depth):
				eye_gap = maxf(eye_gap, absf(depth - at.z)); eye_vertices += 1
		# 0.1.7: o nariz é um volume próprio, pintado com a pele; mede-se sua
		# projeção à frente da face logo ao lado (bochecha interna).
		if color.to_rgba32() == skin_key and at.y >= -0.052 and at.y <= -0.02 and at.z < -0.04:
			if absf(at.x) < 0.006: nose_tip = minf(nose_tip, at.z)
			elif absf(at.x) > 0.026 and absf(at.x) < 0.034: cheek = minf(cheek, at.z)
	if is_finite(nose_tip) and is_finite(cheek): nose_gap = cheek - nose_tip
	if id in ["void", "zero"]:
		# Máscara (void) e capacete com viseira (zero) cobrem o rosto inteiro.
		_check(eye_vertices == 0, "Rosto coberto por máscara/viseira não expõe olhos soltos: " + id)
		return
	_check(eye_vertices > 20 and eye_gap < 0.006, "Olhos acompanham a superfície real da face: " + id)
	# Nariz pequeno de cartum da 0.1.7: projeção visível, mas limitada.
	_check(nose_gap > 0.002 and nose_gap <= 0.012, "Nariz integrado tem projeção anatômica limitada: " + id)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	var avatar = AvatarScript.new()
	root.add_child(avatar)
	avatar.emote_finished.connect(func(_id: String): _finished += 1)
	await process_frame
	var cached_material: Material
	for skin in Catalog.SKINS:
		avatar.set_skin(skin.id)
		var meshes := avatar.find_children("*", "MeshInstance3D", true, false)
		var surfaces := 0
		var parameters_valid := true
		for node in meshes:
			var part := node as MeshInstance3D
			surfaces += part.mesh.get_surface_count()
			for surface in part.mesh.get_surface_count():
				var arrays := part.mesh.surface_get_arrays(surface)
				parameters_valid = parameters_valid and arrays[Mesh.ARRAY_COLOR] != null and arrays[Mesh.ARRAY_TEX_UV] != null
				var material := part.get_active_material(surface)
				if cached_material == null:
					cached_material = material
				_check(material == cached_material, "Todas as skins compartilham o mesmo material de iluminação.")
		# 0.1.7: todos os personagens (inclusive Shadow) são uma única superfície ponderada.
		var expected_surfaces := 1
		_check(surfaces == expected_surfaces and meshes.size() == expected_surfaces and meshes[0].skin != null, "Corpo ponderado e carta independente de Shadow respeitam orçamento de superfícies: " + skin.id)
		_check(parameters_valid, "Cor e parâmetros físicos permanecem nos vértices: " + skin.id)
		if str(skin.id) != "mr_shadow":
			_check_face(meshes[0] as MeshInstance3D, str(skin.id))
		avatar.play_emote("disco_011")
		avatar.animation_player.advance(0.9)
		avatar.animation_player.advance(0.0)
		var hand: Node3D = avatar.get_node("Body/RightShoulder/Elbow/Hand")
		var hand_in_avatar := avatar.to_local(hand.global_position)
		var head_in_avatar := avatar.to_local(avatar.get_node("Body/Head").global_position)
		_check(hand_in_avatar.is_finite() and hand_in_avatar.distance_to(head_in_avatar) > 0.08, "Dança eleva o braço sem atravessar o rosto: " + skin.id)
		_check(not avatar.animation_player.has_animation("emote_wave") and avatar.animation_player.get_animation("emote_disco_011").loop_mode == Animation.LOOP_LINEAR, "A coleção antiga foi substituída por danças originais em loop.")
		avatar.play_emote("moonwalk_011")
		avatar.animation_player.advance(0.3)
		avatar.play_emote("shuffle_011")
		_check(avatar.emote_id == "shuffle_011" and avatar.animation_player.current_animation == "emote_enter_shuffle_011", "Trocar de emote inicia a transição suave de entrada.")
		avatar.animation_player.advance(0.4)
		_check(avatar.animation_player.current_animation == "emote_shuffle_011", "A transição de entrada chega ao loop selecionado.")
		avatar.stop_emote()
		avatar.animation_player.advance(0.4)
		_check(hand.rotation.length() < 0.001, "Parar a dança restaura a rotação natural do punho.")
	_finished = 0
	avatar.play_emote("disco_011")
	avatar.animation_player.advance(4.3)
	await process_frame
	_check(avatar.is_emoting() and _finished == 0, "A dança em loop continua até parar ou uma ação prioritária.")
	avatar.stop_emote()
	_check(not avatar.is_emoting(), "Parar libera as mãos sem depender do fim do loop.")
	for index in 30:
		avatar.set_skin(str(Catalog.SKINS[index % Catalog.SKINS.size()].id))
	_check(AvatarScript._skin_scenes.size() == Catalog.SKINS.size() and AvatarScript._toon_materials.size() == 1, "Trocas repetidas mantêm uma cena por personagem e um material, sem cache crescente.")
	avatar.set_motion(0, false, true)
	avatar.animation_player.advance(0.8)
	avatar.animation_player.advance(0.0)
	var head_position: Vector3 = avatar.get_node("Body/Head").position
	avatar.set_skin("mr_shadow")
	_check(avatar.animation_player.current_animation == "crouch_idle" and avatar.get_node("Body/Head").position.is_equal_approx(head_position), "Trocar skin agachado preserva animação e altura da cabeça.")
	var preview = PreviewScript.new()
	preview.size = Vector2(360, 480)
	root.add_child(preview)
	await process_frame
	await process_frame
	var before: int = preview._render_ticks
	for frame in 240:
		preview._process(1.0 / 240.0)
	_check(preview._render_ticks - before <= 31, "A prévia faz no máximo trinta atualizações por segundo.")
	preview.set_active(false)
	var idle_count: int = preview._render_ticks
	for frame in 120:
		preview._process(1.0 / 60.0)
	_check(preview._render_ticks == idle_count and preview.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED and preview.viewport.process_mode == Node.PROCESS_MODE_DISABLED, "Prévia oculta não renderiza nem processa a cena3D.")
	preview.set_active(true)
	preview.set_equipment("wrap", "arctic", "circuit")
	var gun = preview._gun
	var muzzle = gun._muzzle
	_check(not preview.avatar.visible and gun.visible and gun.weapon_id == "rifle" and gun.get_cosmetics().wrap == "arctic", "Aba de envelopes mostra o rifle com o envelope aplicado.")
	preview.set_equipment("wrap", "arctic", "circuit")
	_check(preview._gun == gun and gun._muzzle == muzzle, "Repetir a seleção não reconstrói o modelo da arma.")
	preview.set_equipment("melee", "arctic", "solstice")
	_check(gun.visible and gun.weapon_id == "melee" and gun.get_cosmetics().melee == "solstice", "Aba de ferramentas mostra a lâmina selecionada.")
	preview.set_equipment("emote")
	preview.set_emote("moonwalk_011")
	_check(preview.avatar.visible and not gun.visible and preview.avatar.emote_id == "moonwalk_011", "Voltar aos emotes restaura o personagem e esconde a arma isolada.")
	preview.set_active(false)
	preview.queue_free()
	avatar.queue_free()
	await process_frame
	await create_timer(0.15).timeout
	print("Modelos/animações migrados 0.1.1: ", _checks - _failures, "/", _checks, " verificações aprovadas.")
	quit(1 if _failures > 0 else 0)
