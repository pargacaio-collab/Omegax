extends SceneTree
## 0.1.9: estatísticas, histórico e missões diárias/semanais.

const Stats = preload("res://scripts/player_stats_019.gd")
var checks := 0
var failures := 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL: ", message)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var path := "user://omega_x_stats_019_test.cfg"
	for extra in ["", ".tmp"]:
		if FileAccess.file_exists(path + extra): DirAccess.remove_absolute(ProjectSettings.globalize_path(path + extra))
	Stats.path_override = path
	Stats.reset_cache()
	var now := 1_765_000_000
	var missions := Stats.get_missions(now)
	check(missions.size() == 5, "3 diárias + 2 semanais")
	check(missions.filter(func(m): return m.kind == "daily").size() == 3, "3 diárias")
	Stats.reset_cache()
	var again := Stats.get_missions(now)
	check(again.map(func(m): return m.id) == missions.map(func(m): return m.id), "mesmas missões no mesmo dia (salvas)")
	var granted := [0]
	var grant := func(xp: int): granted[0] += xp
	var br := {"match_id": "br-1", "mode": "battle_royale", "won": true, "kills": 4, "placement": 1, "survival_seconds": 600.0}
	var first := Stats.record_match(br, now, grant)
	check(bool(first.applied), "partida registrada")
	check(not bool(Stats.record_match(br, now, grant).applied), "mesma partida não conta duas vezes")
	Stats.record_match({"match_id": "z-1", "mode": "zombies", "won": false, "kills": 30, "duration": 200.0}, now, grant)
	check(not bool(Stats.record_match({"match_id": "", "mode": "battle_royale"}, now, grant).applied), "resultado inválido recusado")
	check(not bool(Stats.record_match({"match_id": "x", "mode": "hack"}, now, grant).applied), "modo inválido recusado")
	var totals := Stats.get_totals()
	check(int(totals.matches) == 2 and int(totals.wins) == 1, "partidas e vitórias")
	check(int(totals.kills) == 4 and int(totals.zombie_kills) == 30, "abates separados de zumbis")
	check(is_equal_approx(float(totals.survival_seconds), 800.0), "tempo de sobrevivência somado")
	check(int(totals.best_placement) == 1 and int(totals.top10) == 1, "melhor colocação")
	var history := Stats.get_history()
	check(history.size() == 2 and str(history[0].mode) == "zombies", "histórico do mais recente para o mais antigo")
	# Recarrega do disco.
	Stats.reset_cache()
	check(int(Stats.get_totals().matches) == 2 and Stats.get_history().size() == 2, "salvo e recarregado")
	check(not FileAccess.file_exists(path + ".tmp"), "arquivo temporário substituído")
	# Missões progridem e dão XP uma única vez.
	var progressed := Stats.get_missions(now).filter(func(m): return int(m.progress) > 0)
	check(not progressed.is_empty(), "missões progrediram")
	var done_xp := 0
	for mission in Stats.get_missions(now): if bool(mission.done): done_xp += int(mission.xp)
	check(done_xp == granted[0], "XP concedido = XP das missões concluídas (%d)" % granted[0])
	# Novo dia: diárias renovam, semanais mantêm (mesma semana).
	var weekly_before := Stats.get_missions(now).filter(func(m): return m.kind == "weekly")
	var keys := Stats.period_keys(now)
	var next_day := now + 86400
	if Stats.period_keys(next_day).week != keys.week: next_day = now - 86400
	var renewed := Stats.get_missions(next_day)
	check(renewed.filter(func(m): return m.kind == "daily" and int(m.progress) > 0).is_empty(), "diárias zeram no dia seguinte")
	check(renewed.filter(func(m): return m.kind == "weekly") == weekly_before, "semanais continuam na mesma semana")
	# Histórico limitado.
	for index in 30: Stats.record_match({"match_id": "p-%d" % index, "mode": "pvp", "kills": 1}, now, grant)
	check(Stats.get_history().size() == Stats.HISTORY_LIMIT, "histórico limitado a 20")
	# Arquivo corrompido não derruba o jogo.
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("[stats]\ntotals=\"lixo\"\nhistory=42\n")
	file.close()
	Stats.reset_cache()
	check(int(Stats.get_totals().matches) == 0 and Stats.get_history().is_empty(), "arquivo inválido vira perfil limpo")
	for extra in ["", ".tmp"]:
		if FileAccess.file_exists(path + extra): DirAccess.remove_absolute(ProjectSettings.globalize_path(path + extra))
	# Painel do lobby abre com totais, missões e histórico.
	Stats.record_match({"match_id": "ui-1", "mode": "battle_royale", "won": false, "kills": 2, "placement": 7, "survival_seconds": 420.0}, now, grant)
	var menu = load("res://scenes/launcher.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	for i in 4: await process_frame
	var button: Button = menu.find_child("StatsMissions", true, false)
	check(button != null, "botão de estatísticas no lobby")
	if button != null:
		button.pressed.emit()
		await process_frame
		var panel: Node = menu.find_child("StatsScroll", true, false)
		check(panel != null, "painel de estatísticas abre")
		var texts := ""
		if panel != null:
			for label in panel.find_children("*", "Label", true, false): texts += (label as Label).text + "\n"
		check("#7" in texts and "Battle Royale" in texts, "histórico mostra a partida")
		check("XP" in texts, "missões listadas")
	menu.queue_free()
	for extra in ["", ".tmp"]:
		if FileAccess.file_exists(path + extra): DirAccess.remove_absolute(ProjectSettings.globalize_path(path + extra))
	print("player_stats_019: %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
