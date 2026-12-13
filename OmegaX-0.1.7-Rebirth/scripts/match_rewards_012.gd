class_name MatchRewards012
extends RefCounted
## Valores de conclusão são adicionais ao XP já entregue pelas eliminações.

const ZOMBIE_VICTORY_XP := 1200
const BATTLE_VICTORY_XP := 3000
const ZOMBIE_KILL_XP := 25
const PLAYER_KILL_XP := 100
const ZOMBIE_FINAL_WAVE_XP := 200
const MIN_PARTICIPATION_SECONDS := 15.0
const MAX_REWARD_XP := 50000
const WAVE_RESOURCES := {"ammo_medium": 90, "ammo_light": 120, "ammo_shells": 20, "ammo_heavy": 10, "ammo_belt": 100}


static func respawn_limit(mode: String) -> int:
	return 2 if mode == "zombies" else (0 if mode == "battle_royale" else -1)


static func resources_for_wave(wave: int) -> Dictionary:
	return WAVE_RESOURCES.duplicate() if wave > 0 else {}


static func calculate(mode: String, stats: Dictionary, won: bool) -> Dictionary:
	var duration := float(stats.get("duration", stats.get("survival_seconds", 0.0)))
	if not is_finite(duration): duration = 0.0
	duration = clampf(duration, 0.0, 14400.0)
	var kills := clampi(int(stats.get("kills", stats.get("zombie_kills", 0))), 0, 10000)
	var waves := clampi(int(stats.get("waves_completed", 0)), 0, 50)
	var placement := clampi(int(stats.get("placement", 1 if won else 26)), 1, 100)
	var victory := 0
	var wave_bonus := 0
	var final_wave := 0
	var placement_bonus := 0
	var kill_bonus := 0
	if mode == "zombies":
		victory = ZOMBIE_VICTORY_XP if won else 0
		wave_bonus = 5 * waves * (waves + 1) # 10 XP por número de onda concluída.
		final_wave = ZOMBIE_FINAL_WAVE_XP if won else 0
		kill_bonus = kills * ZOMBIE_KILL_XP
	elif mode == "battle_royale":
		victory = BATTLE_VICTORY_XP if won else 0
		placement_bonus = 1000 if won else (maxi(0, 27 - mini(placement, 26)) * 12 if duration >= MIN_PARTICIPATION_SECONDS else 0)
		kill_bonus = kills * PLAYER_KILL_XP
	elif mode == "pvp":
		victory = 500 if won else 0
		kill_bonus = kills * PLAYER_KILL_XP
	var survival := (mini(450,floori(duration/5.0)) if mode == "battle_royale" else mini(300,floori(duration/30.0)*5)) if duration >= MIN_PARTICIPATION_SECONDS and mode in ["zombies", "battle_royale"] else 0
	if mode == "pvp" and duration >= MIN_PARTICIPATION_SECONDS: survival = mini(100,floori(duration/10.0))
	var credited := clampi(int(stats.get("kill_xp_credited", 0)), 0, kill_bonus)
	var total := clampi(victory + wave_bonus + final_wave + placement_bonus + kill_bonus + survival, 0, MAX_REWARD_XP)
	var awarded := maxi(0, total - credited)
	return {"xp": awarded, "total_xp": total, "already_credited_xp": credited, "victory_xp": victory,
		"wave_xp": wave_bonus, "final_wave_xp": final_wave, "placement_xp": placement_bonus,
		"kill_xp": kill_bonus, "survival_xp": survival}
