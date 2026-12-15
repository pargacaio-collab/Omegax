class_name PlayerStats019
extends RefCounted
## 0.1.9: estatísticas permanentes, histórico de partidas e missões diárias/semanais.
## Fica em um arquivo próprio (o perfil 0.1.8 não muda). Cada partida conta uma
## única vez (recibo por match_id) e o arquivo é gravado primeiro em .tmp e só
## depois substitui o anterior, para não corromper se o app fechar no meio.

const PATH := "user://omega_x_stats_019.cfg"
const HISTORY_LIMIT := 20
const RECEIPT_LIMIT := 256
const MODES := ["battle_royale", "pvp", "zombies"]

## Missões: tipo, meta, XP. A escolha do dia/semana é determinística pela data.
const DAILY_POOL := [
	{"id": "d_play2", "stat": "matches", "goal": 2, "xp": 150, "pt": "Jogue 2 partidas", "en": "Play 2 matches"},
	{"id": "d_kills5", "stat": "kills", "goal": 5, "xp": 200, "pt": "Elimine 5 adversários", "en": "Eliminate 5 opponents"},
	{"id": "d_survive300", "stat": "survival", "goal": 300, "xp": 150, "pt": "Sobreviva 5 minutos no total", "en": "Survive 5 minutes in total"},
	{"id": "d_zombies20", "stat": "zombie_kills", "goal": 20, "xp": 150, "pt": "Derrote 20 zumbis", "en": "Defeat 20 zombies"},
	{"id": "d_top10", "stat": "top10", "goal": 1, "xp": 200, "pt": "Termine no top 10 do Battle Royale", "en": "Finish top 10 in Battle Royale"},
	{"id": "d_play3", "stat": "matches", "goal": 3, "xp": 200, "pt": "Jogue 3 partidas", "en": "Play 3 matches"},
]
const WEEKLY_POOL := [
	{"id": "w_wins3", "stat": "wins", "goal": 3, "xp": 1000, "pt": "Vença 3 partidas", "en": "Win 3 matches"},
	{"id": "w_kills40", "stat": "kills", "goal": 40, "xp": 800, "pt": "Elimine 40 adversários", "en": "Eliminate 40 opponents"},
	{"id": "w_play15", "stat": "matches", "goal": 15, "xp": 700, "pt": "Jogue 15 partidas", "en": "Play 15 matches"},
	{"id": "w_survive3600", "stat": "survival", "goal": 3600, "xp": 800, "pt": "Sobreviva 60 minutos no total", "en": "Survive 60 minutes in total"},
	{"id": "w_zombies150", "stat": "zombie_kills", "goal": 150, "xp": 700, "pt": "Derrote 150 zumbis", "en": "Defeat 150 zombies"},
]
const DAILY_COUNT := 3
const WEEKLY_COUNT := 2

static var _cache: Dictionary = {}
static var path_override := ""


static func _path() -> String:
	return path_override if not path_override.is_empty() else PATH


static func reset_cache() -> void:
	_cache = {}


static func _empty_totals() -> Dictionary:
	return {"matches": 0, "wins": 0, "kills": 0, "zombie_kills": 0, "survival_seconds": 0.0, "best_placement": 0,
		"top10": 0, "by_mode": {}}


static func _ensure_loaded() -> void:
	if not _cache.is_empty():
		return
	var config := ConfigFile.new()
	var error := config.load(_path())
	if error != OK and FileAccess.file_exists(_path() + ".tmp"):
		# A gravação anterior foi interrompida antes da troca: usa a cópia nova.
		error = config.load(_path() + ".tmp")
	var totals: Variant = config.get_value("stats", "totals", {})
	var history: Variant = config.get_value("stats", "history", [])
	var receipts: Variant = config.get_value("stats", "receipts", [])
	var missions: Variant = config.get_value("stats", "missions", {})
	_cache = {"totals": _empty_totals(), "history": [], "receipts": [], "missions": {}}
	if totals is Dictionary:
		for key in _cache.totals:
			if key == "by_mode":
				if totals.get("by_mode") is Dictionary:
					for mode in MODES:
						var entry: Variant = totals.by_mode.get(mode)
						if entry is Dictionary:
							_cache.totals.by_mode[mode] = {"matches": maxi(0, int(entry.get("matches", 0))), "wins": maxi(0, int(entry.get("wins", 0)))}
			elif totals.has(key):
				var value: Variant = totals[key]
				if typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and float(value) >= 0:
					_cache.totals[key] = float(value) if key == "survival_seconds" else int(value)
	if history is Array:
		for entry in history:
			if entry is Dictionary and _cache.history.size() < HISTORY_LIMIT:
				_cache.history.append(_clean_history(entry))
	if receipts is Array:
		for receipt in receipts:
			if receipt is String and not receipt.is_empty() and receipt.length() <= 128 and not _cache.receipts.has(receipt):
				_cache.receipts.append(receipt)
	if missions is Dictionary:
		_cache.missions = missions.duplicate(true)


static func _clean_history(entry: Dictionary) -> Dictionary:
	return {"mode": str(entry.get("mode", "")).left(20), "won": bool(entry.get("won", false)),
		"placement": maxi(0, int(entry.get("placement", 0))), "kills": maxi(0, int(entry.get("kills", 0))),
		"zombie_kills": maxi(0, int(entry.get("zombie_kills", 0))),
		"survival_seconds": maxf(0.0, float(entry.get("survival_seconds", 0.0))), "at": maxi(0, int(entry.get("at", 0)))}


static func _save() -> Error:
	var config := ConfigFile.new()
	config.set_value("stats", "totals", _cache.totals)
	config.set_value("stats", "history", _cache.history)
	config.set_value("stats", "receipts", _cache.receipts)
	config.set_value("stats", "missions", _cache.missions)
	var temporary := _path() + ".tmp"
	var error := config.save(temporary)
	if error != OK:
		return error
	var directory := DirAccess.open(_path().get_base_dir())
	if directory == null:
		return ERR_CANT_OPEN
	if FileAccess.file_exists(_path()):
		directory.remove(_path().get_file())
	return directory.rename(temporary.get_file(), _path().get_file())


## Dia e semana (UTC) usados para escolher e renovar as missões.
static func period_keys(unix_time: int) -> Dictionary:
	var day := int(floor(float(unix_time) / 86400.0))
	# 1970-01-01 foi quinta-feira: +3 faz a semana começar na segunda.
	var week := int(floor(float(day + 3) / 7.0))
	return {"daily": "d%d" % day, "weekly": "w%d" % week, "day": day, "week": week}


static func _pick(pool: Array, count: int, seed_value: int) -> Array:
	var order: Array = []
	for index in pool.size(): order.append(index)
	var generator := RandomNumberGenerator.new()
	generator.seed = hash("omega-missions-%d" % seed_value)
	for index in range(order.size() - 1, 0, -1):
		var swap := generator.randi_range(0, index)
		var held: Variant = order[index]
		order[index] = order[swap]
		order[swap] = held
	var picked: Array = []
	for index in mini(count, order.size()): picked.append(pool[order[index]])
	return picked


static func _refresh_missions(unix_time: int) -> bool:
	var keys := period_keys(unix_time)
	var changed := false
	for kind in ["daily", "weekly"]:
		var current: Variant = _cache.missions.get(kind)
		if current is Dictionary and str(current.get("period", "")) == str(keys[kind]):
			continue
		var pool: Array = DAILY_POOL if kind == "daily" else WEEKLY_POOL
		var picked := _pick(pool, DAILY_COUNT if kind == "daily" else WEEKLY_COUNT, int(keys["day" if kind == "daily" else "week"]))
		var entries: Array = []
		for mission in picked:
			entries.append({"id": mission.id, "progress": 0, "claimed": false})
		_cache.missions[kind] = {"period": keys[kind], "entries": entries}
		changed = true
	return changed


static func _definition(id: String) -> Dictionary:
	for mission in DAILY_POOL + WEEKLY_POOL:
		if mission.id == id: return mission
	return {}


static func get_missions(unix_time: int = -1) -> Array:
	_ensure_loaded()
	if unix_time < 0: unix_time = int(Time.get_unix_time_from_system())
	if _refresh_missions(unix_time): _save()
	var result: Array = []
	for kind in ["daily", "weekly"]:
		for entry in _cache.missions[kind].entries:
			var mission := _definition(str(entry.id))
			if mission.is_empty(): continue
			result.append({"kind": kind, "id": mission.id, "pt": mission.pt, "en": mission.en, "goal": int(mission.goal),
				"progress": mini(int(entry.progress), int(mission.goal)), "xp": int(mission.xp), "done": bool(entry.claimed)})
	return result


static func get_totals() -> Dictionary:
	_ensure_loaded()
	return _cache.totals.duplicate(true)


static func get_history() -> Array:
	_ensure_loaded()
	return _cache.history.duplicate(true)


## Registra um resultado final. Devolve as missões concluídas nesta partida e o XP delas.
## `grant_xp` recebe o XP das missões (o jogo usa o perfil; os testes podem trocar).
static func record_match(result: Dictionary, unix_time: int = -1, grant_xp := Callable()) -> Dictionary:
	_ensure_loaded()
	if unix_time < 0: unix_time = int(Time.get_unix_time_from_system())
	var match_id := str(result.get("match_id", "")).strip_edges()
	var mode := str(result.get("mode", ""))
	if match_id.is_empty() or match_id.length() > 128 or mode not in MODES:
		return {"applied": false, "error": "Resultado inválido."}
	if match_id in _cache.receipts:
		return {"applied": false, "duplicate": true}
	var won := bool(result.get("won", false))
	var kills := clampi(int(result.get("kills", 0)), 0, 500)
	var zombie_kills := clampi(int(result.get("zombie_kills", kills if mode == "zombies" else 0)), 0, 5000)
	var player_kills := 0 if mode == "zombies" else kills
	var survival := clampf(float(result.get("survival_seconds", result.get("duration", 0.0))), 0.0, 7200.0)
	if not is_finite(survival): survival = 0.0
	var placement := clampi(int(result.get("placement", 0)), 0, 1000)
	var totals: Dictionary = _cache.totals
	totals.matches = int(totals.matches) + 1
	totals.wins = int(totals.wins) + (1 if won else 0)
	totals.kills = int(totals.kills) + player_kills
	totals.zombie_kills = int(totals.zombie_kills) + zombie_kills
	totals.survival_seconds = float(totals.survival_seconds) + survival
	var top10 := mode == "battle_royale" and placement > 0 and placement <= 10
	if top10: totals.top10 = int(totals.top10) + 1
	if mode == "battle_royale" and placement > 0 and (int(totals.best_placement) == 0 or placement < int(totals.best_placement)):
		totals.best_placement = placement
	var by_mode: Dictionary = totals.by_mode.get(mode, {"matches": 0, "wins": 0})
	by_mode.matches = int(by_mode.matches) + 1
	by_mode.wins = int(by_mode.wins) + (1 if won else 0)
	totals.by_mode[mode] = by_mode
	_cache.history.push_front(_clean_history({"mode": mode, "won": won, "placement": placement, "kills": player_kills,
		"zombie_kills": zombie_kills, "survival_seconds": survival, "at": unix_time}))
	while _cache.history.size() > HISTORY_LIMIT: _cache.history.pop_back()
	_cache.receipts.append(match_id)
	while _cache.receipts.size() > RECEIPT_LIMIT: _cache.receipts.pop_front()
	_refresh_missions(unix_time)
	var gains := {"matches": 1, "wins": 1 if won else 0, "kills": player_kills, "zombie_kills": zombie_kills,
		"survival": roundi(survival), "top10": 1 if top10 else 0}
	var completed: Array = []
	var mission_xp := 0
	for kind in ["daily", "weekly"]:
		for entry in _cache.missions[kind].entries:
			var mission := _definition(str(entry.id))
			if mission.is_empty() or bool(entry.claimed): continue
			entry.progress = mini(int(mission.goal), int(entry.progress) + int(gains.get(str(mission.stat), 0)))
			if int(entry.progress) >= int(mission.goal):
				entry.claimed = true
				mission_xp += int(mission.xp)
				completed.append({"id": mission.id, "pt": mission.pt, "en": mission.en, "xp": int(mission.xp), "kind": kind})
	var error := _save()
	if error != OK:
		# Mantém a memória coerente com o disco: a partida poderá contar de novo.
		reset_cache()
		return {"applied": false, "error": "Não foi possível salvar as estatísticas (%d)." % error}
	if mission_xp > 0 and grant_xp.is_valid():
		grant_xp.call(mission_xp)
	return {"applied": true, "completed": completed, "mission_xp": mission_xp}
