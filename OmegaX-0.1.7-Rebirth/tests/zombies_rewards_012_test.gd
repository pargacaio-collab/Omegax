extends SceneTree
## Regras completas de dez ondas e persistência de recompensas; sem godmode no produto.
const Zombies = preload("res://network/zombie_rules.gd")
const Rewards = preload("res://scripts/match_rewards_012.gd")
const Profile = preload("res://scripts/profile_009.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func run() -> void:
	_test_waves()
	_test_rewards()
	_test_profile()
	await process_frame
	print("Ondas/recompensas 0.1.5: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures else 0)


func _test_waves() -> void:
	var rules := Zombies.new()
	rules.configure(func(_x: float, _z: float): return 0.0)
	rules.configure_waves(10, 0.0)
	rules.set_mode("zombies")
	var players := {1: {"position": Vector3.ZERO, "alive": true}}
	var now := 0.0
	var shots := 0
	var last_shot := -1.0
	var started := []
	var ended := []
	var finish_count := 0
	var peak := 0
	for tick in 18000:
		now += 0.1
		rules.step(0.1, players, now)
		peak = maxi(peak, rules.alive_count())
		for event in rules.take_events():
			if event.kind == "wave_started": started.append(int(event.wave))
			elif event.kind == "wave_completed": ended.append(int(event.wave))
			elif event.kind == "match_finished": finish_count += 1
		if rules.completed: break
		# Exercita dano real e cadáveres; o teste de ondas não simula a habilidade
		# humana de esquiva. Uma bala por intervalo compatível com o rifle.
		if now - last_shot < 0.35: continue
		for enemy in rules.enemies.values():
			if not bool(enemy.alive): continue
			var origin := Vector3(0, 1.2, 0)
			var direction := ((enemy.position as Vector3) + Vector3.UP * 1.1 - origin).normalized()
			rules.shoot(origin, direction, "rifle", shots + 1, now)
			shots += 1
			last_shot = now
			break
	check(rules.completed and rules.wave == 10, "Dez ondas possuem término real sem avançar para onze.")
	check(rules.waves_completed == 10 and rules.kills == 170, "Todas as ondas e seus 170 inimigos obrigatórios foram concluídos.")
	check(started == [1,2,3,4,5,6,7,8,9,10] and ended == started, "Eventos de início e fim aparecem uma vez para cada onda.")
	check(finish_count == 1, "A vitória tem somente um evento autoritativo.")
	check(peak <= 18 and rules.enemies.size() <= 18, "Mesmo a última onda conserva o limite mobile de dezoito entidades.")
	check(rules.snapshot().phase == "completed" and rules.snapshot().countdown == 0.0, "Snapshot terminal não anuncia um novo spawn.")
	for tick in 50: rules.step(0.25, players, now + tick + 1)
	check(rules.wave == 10 and rules.alive_count() == 0 and rules.take_events().is_empty(), "Esperar após vencer não cria inimigos ou recompensas novamente.")
	var guaranteed_medium := 120 + 9 * int(Rewards.resources_for_wave(1).ammo_medium)
	check(shots <= guaranteed_medium and guaranteed_medium < 1200, "Rifle inicial e recompensas finitas podem cobrir os tiros corporais necessários antes de baús/drops.")
	var loss := Zombies.new()
	loss.configure(func(_x: float, _z: float): return 0.0)
	loss.set_mode("zombies")
	loss.step(0.25, players, 0.25)
	loss.finish_defeat()
	for tick in 100: loss.step(0.25, players, tick + 1)
	check(loss.phase == "defeat" and not loss.completed and loss.alive_count() == 0, "Derrota definitiva não se transforma em vitória nem reinicia ondas.")
	var br := Zombies.new()
	br.configure(func(_x: float, _z: float): return 0.0)
	br.set_mode("battle_royale")
	for tick in 100: br.step(0.25, players, tick + 1)
	# 0.2.0: no Battle Royale só existem os zumbis corrompidos da Floresta Corrompida.
	var only_corrupted := true
	for id in br.enemies: only_corrupted = only_corrupted and bool(br.enemies[id].get("corrupted", false))
	check(only_corrupted, "Battle Royale não recebe zumbis ambientais por fallback de modo (só os corrompidos da floresta).")
	print("BALANCE_012 rifle_body_shots=", shots, " guaranteed_medium=", guaranteed_medium, " kills=", rules.kills)


func _test_rewards() -> void:
	var z := Rewards.calculate("zombies", {"kills":170, "kill_xp_credited":4250, "waves_completed":10, "duration":900}, true)
	var br := Rewards.calculate("battle_royale", {"kills":25, "kill_xp_credited":2500, "placement":1, "duration":900}, true)
	check(z.victory_xp == 1200 and z.wave_xp == 550 and z.final_wave_xp == 200, "Vitória e ondas têm valores configuráveis explícitos.")
	check(br.victory_xp == 3000 and br.placement_xp == 1000 and br.xp > z.xp, "Concluir Battle Royale recompensa mais XP adicional do que concluir Zumbi.")
	check(z.xp == z.total_xp - 4250 and br.xp == br.total_xp - 2500, "XP de eliminações já creditado não é pago novamente.")
	var early := Rewards.calculate("battle_royale", {"duration":15,"kills":0,"placement":26}, false)
	check(early.xp == 0, "Abandono/derrota imediata não entrega bônus de participação ou colocação.")
	var defeat := Rewards.calculate("zombies", {"duration":90,"kills":10,"kill_xp_credited":250,"waves_completed":3}, false)
	check(defeat.victory_xp == 0 and defeat.xp > 0 and defeat.xp < z.xp, "Derrota concede desempenho proporcional sem falsificar vitória.")
	check(Rewards.respawn_limit("zombies") == 2 and Rewards.respawn_limit("battle_royale") == 0 and Rewards.respawn_limit("explore") == -1, "Permissões de renascimento diferem por modo.")


func _test_profile() -> void:
	var previous: Variant = FileAccess.get_file_as_bytes(Profile.PATH) if FileAccess.file_exists(Profile.PATH) else null
	var config := ConfigFile.new()
	config.set_value("profile", "nick", "Legado_012")
	config.set_value("profile", "xp", 1234)
	config.set_value("profile", "skin", "martin")
	config.set_value("profile", "music", "remix")
	config.save(Profile.PATH)
	Profile.reload()
	check(Profile.get_xp() == 1234 and Profile.get_nick() == "Legado_012", "Perfil anterior mantém nick e experiência.")
	var result := {"match_id":"zombies_test_once_012", "mode":"zombies", "won":true, "xp":2250}
	var awarded := Profile.award_match_result(result)
	check(awarded.applied and Profile.get_xp() == 3484 and awarded.after_level > awarded.before_level, "Recompensa real soma ao progresso e sobe de nível.")
	check(not Profile.award_match_result(result).applied and Profile.get_xp() == 3484, "Reabrir resultados não duplica XP.")
	Profile.reload()
	check(not Profile.award_match_result(result).applied and Profile.get_xp() == 3484, "Recibo sobrevive ao fechamento/reabertura do perfil.")
	check(Profile.get_selected("skin") == "martin" and Profile.get_selected("music") == "remix", "Skins e música equipadas não são apagadas pelo prêmio.")
	check(not Profile.data().has("reward_receipts"), "Recibos privados não são enviados como perfil público.")
	check(not Profile.award_match_result({"match_id":"bad","mode":"zombies","xp":-1}).applied, "Recompensa negativa é rejeitada.")
	check(not Profile.award_match_result({"match_id":"bad","mode":"zombies","xp":9000000}).applied, "Recompensa excessiva é rejeitada.")
	check(not Profile.award_match_result({"match_id":"bad","mode":"explore","xp":100}).applied, "Exploração não ganha vitória inventada.")
	if previous == null:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Profile.PATH))
	else:
		var file := FileAccess.open(Profile.PATH, FileAccess.WRITE)
		file.store_buffer(previous)
	Profile.reload()
