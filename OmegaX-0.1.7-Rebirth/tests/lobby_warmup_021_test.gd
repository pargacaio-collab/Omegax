extends SceneTree
## 0.2.1: o lobby pré-carrega skins, armas, facas, envelopes, emotes e asas-delta.
## Passe "-- sem" para medir o primeiro clique SEM o pré-carregamento.
const Warmup = preload("res://scripts/lobby_warmup_021.gd")
const Preview = preload("res://scripts/skin_preview.gd")
const Cosmetics = preload("res://scripts/cosmetic_catalog.gd")
const Weapons = preload("res://scripts/weapon_catalog.gd")
const Loader = preload("res://scripts/scene_loader.gd")
const Profile = preload("res://scripts/profile_009.gd")
var passed := 0
var failed := 0

func _initialize() -> void: call_deferred("run")

func check(ok: bool, label: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		print("FALHA: ", label)

func clicks() -> Dictionary:
	# Os mesmos pedidos que o guarda-roupa faz ao tocar num item.
	var preview: Control = Preview.new()
	preview.size = Vector2(320, 320)
	root.add_child(preview)
	await process_frame
	var times := {}
	var worst := 0.0
	var plan: Array = []
	for skin in Cosmetics.SKINS: plan.append(["skin", str(skin.id)])
	for emote in Cosmetics.EMOTES: plan.append(["emote", str(emote.id)])
	for melee in Cosmetics.MELEE_SKINS: plan.append(["melee", str(melee.id)])
	for wrap in Cosmetics.WRAPS: plan.append(["wrap", str(wrap.id)])
	for id in Weapons.all_ids(): plan.append(["weapon", str(id)])
	for color in Cosmetics.GLIDER_COLORS: plan.append(["glider_color", str(color.id)])
	for item in plan:
		var started := Time.get_ticks_usec()
		match str(item[0]):
			"skin": preview.set_equipment("skin"); preview.set_skin(item[1])
			"emote": preview.set_equipment("emote"); preview.set_emote(item[1])
			"melee": preview.set_equipment("melee", "classic", item[1])
			"wrap": preview.set_equipment("wrap", item[1], "classic")
			"weapon": preview.set_weapon(item[1]); preview.set_equipment("weapon")
			"glider_color": preview.set_glider_color(item[1]); preview.set_equipment("glider_color")
		var cpu := (Time.get_ticks_usec() - started) / 1000.0
		await process_frame
		await process_frame
		var ms := (Time.get_ticks_usec() - started) / 1000.0
		if ms > 100.0: print("  DETALHE %s:%s cpu=%.0fms total=%.0fms" % [item[0], item[1], cpu, ms])
		times["%s:%s" % item] = ms
		worst = maxf(worst, ms)
	preview.queue_free()
	await process_frame
	return {"times": times, "worst": worst}

func run() -> void:
	var skip := "sem" in OS.get_cmdline_user_args()
	if not skip:
		var warmup: Node = Warmup.new()
		root.add_child(warmup)
		check(Warmup.needed(), "pré-carregamento pendente ao abrir o jogo")
		var steps: int = warmup.get_step_count()
		var seen := [0.0]
		warmup.progressed.connect(func(value: float): seen[0] = value)
		var started := Time.get_ticks_msec()
		await warmup.run()
		print("WARMUP passos=", steps, " tempo_ms=", Time.get_ticks_msec() - started)
		check(Warmup.done and not Warmup.needed(), "pré-carregamento concluído")
		check(is_equal_approx(seen[0], 1.0), "barra chega a 100%")
		var expected := Cosmetics.SKINS.size() + Cosmetics.EMOTES.size() + Cosmetics.WRAPS.size() + Cosmetics.MELEE_SKINS.size() + Cosmetics.GLIDER_COLORS.size() + Weapons.all_ids().size()
		check(Warmup._kept.size() == expected, "miniaturas do guarda-roupa guardadas (%d/%d)" % [Warmup._kept.size(), expected])
		check(SkinAvatar._skin_scenes.size() >= Cosmetics.SKINS.size(), "todas as skins carregadas")
		check(SkinAvatar._shared_animation_library != null and SkinAvatar._shared_animation_library.has_animation(&"emote_fusion_011"), "emotes prontos")
		check(FlightModels012._meshes.has("glider_core"), "asa-delta pronta")
		check(not SimpleGun._shared_meshes.is_empty(), "armas e facas prontas")
		await process_frame
		check(warmup.get_child_count() == 0 or not is_instance_valid(warmup.get_node_or_null("LobbyWarmupView")), "mini-tela escondida é removida")
		warmup.queue_free()
		# Segunda vez (voltar de uma partida) não repete.
		var again: Node = Warmup.new()
		root.add_child(again)
		var t0 := Time.get_ticks_msec()
		await again.run()
		check(Time.get_ticks_msec() - t0 < 50, "voltar ao lobby não repete o pré-carregamento")
		again.queue_free()
	var result: Dictionary = await clicks()
	print("CLIQUES ", "sem" if skip else "com", " pior_ms=%.1f" % float(result.worst))
	var slow: Array = []
	for key in result.times:
		if float(result.times[key]) > 40.0: slow.append("%s=%.0fms" % [key, float(result.times[key])])
	print("LENTOS ", slow)
	if not skip:
		# Tela real de carregamento do lobby passa pelo pré-carregamento.
		Warmup.done = false
		if not Profile.has_nick(): Profile.create_nick("Lobby021")
		Loader.go(self, "res://scenes/launcher.tscn", "Carregando lobby…")
		var waited := 0
		var saw_status := false
		while waited < 1200 and (current_scene == null or current_scene.scene_file_path != "res://scenes/launcher.tscn"):
			await process_frame
			waited += 1
			var status: Label = current_scene.find_child("LoadingStatus", true, false) as Label if current_scene != null else null
			if status != null and status.text.begins_with("Preparando skins") or (status != null and status.text.begins_with("Preparing lobby")): saw_status = true
		check(current_scene != null and current_scene.scene_file_path == "res://scenes/launcher.tscn", "lobby abre depois do pré-carregamento")
		check(saw_status and Warmup.done, "tela de carregamento mostrou 'Preparando skins, armas e itens do lobby'")
	print("RESULT lobby_warmup_021 %d/%d" % [passed, passed + failed])
	quit(0 if failed == 0 else 1)
