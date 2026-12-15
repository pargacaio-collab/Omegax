class_name OmegaProfile
extends RefCounted
## Perfil local permanente. Unicidade global depende do serviço de contas.

const PATH := "user://omega_x_profile_009.cfg"
const SafeConfig = preload("res://scripts/safe_config_023.gd")
const OWNED_DEFAULTS := {"skin": ["mr_shadow", "tuneco", "martin", "kuro", "maino", "void", "zero", "raven", "vex"],
	"wrap": ["classic", "ember", "arctic", "nebula"], "melee": ["classic", "circuit", "solstice"],
	"emote": ["shuffle_011", "robot_011", "moonwalk_011", "disco_011", "sync_011", "hiphop_011", "festival_011", "fusion_011"],
	"music": ["original", "remix"],
	"glider_color": ["violet", "cyan", "ember", "gold", "jade", "rose", "ice", "prism"]}
const EMOTE_MIGRATION := {"wave": "sync_011", "victory_wave": "sync_011", "orbit_step": "fusion_011", "shuffle_x": "shuffle_011"}
const REWARD_RECEIPT_LIMIT := 512
static var _cache: Dictionary = {}


static func _ensure_loaded() -> void:
	if _cache.is_empty():
		var config := ConfigFile.new()
		SafeConfig.read(config, PATH)
		_cache = {
			"profile_id": str(config.get_value("profile", "profile_id", "")),
			"nick": str(config.get_value("profile", "nick", "")),
			"xp": maxi(0, int(config.get_value("profile", "xp", 0))),
			"reward_receipts": config.get_value("profile", "reward_receipts", []),
			"skin": str(config.get_value("profile", "skin", "mr_shadow")),
			"wrap": str(config.get_value("profile", "wrap", "classic")),
			"melee": str(config.get_value("profile", "melee", "classic")),
			"emote": str(config.get_value("profile", "emote", "shuffle_011")),
			"music": str(config.get_value("profile", "music", "original")),
			"glider_color": str(config.get_value("profile", "glider_color", "violet")),
			"emote_wheel": config.get_value("profile", "emote_wheel", []),
			"inventory": config.get_value("profile", "inventory", OWNED_DEFAULTS.duplicate(true)),
			"friends": config.get_value("profile", "friends", []),
			"account_type": str(config.get_value("profile", "account_type", "local"))
		}
		if not _cache.friends is Array:
			_cache.friends = []
		var receipts: Array = []
		if _cache.reward_receipts is Array:
			for receipt in _cache.reward_receipts:
				if receipt is String and not receipt.is_empty() and receipt.length() <= 128 and not receipts.has(receipt): receipts.append(receipt)
		while receipts.size() > REWARD_RECEIPT_LIMIT: receipts.pop_front()
		_cache.reward_receipts = receipts
		var saved_inventory: Dictionary = _cache.inventory if _cache.inventory is Dictionary else {}
		var inventory := {}
		for kind in OWNED_DEFAULTS:
			var saved: Variant = saved_inventory.get(kind, OWNED_DEFAULTS[kind])
			var owned: Array = []
			if saved is Array:
				for value in saved:
					var canonical := _canonical(kind, str(value))
					if canonical in OWNED_DEFAULTS[kind] and not owned.has(canonical):
						owned.append(canonical)
			# Esta coleção é gratuita. Os três personagens antigos mantêm o acesso
			# previamente salvo; as duas novas skins são concedidas na migração.
			for grant in (["kuro", "maino", "void", "zero", "raven", "vex"] if kind == "skin" else OWNED_DEFAULTS[kind] if kind in ["emote", "music", "glider_color"] else []):
				if not owned.has(grant):
					owned.append(grant)
			if owned.is_empty():
				owned.append(OWNED_DEFAULTS[kind][0])
			inventory[kind] = owned
			var selected := _canonical(kind, str(_cache[kind]))
			_cache[kind] = selected if selected in owned else owned[0]
		_cache.inventory = inventory
		_cache.emote_wheel = _normalize_wheel(_cache.emote_wheel)
		if str(_cache.profile_id).is_empty():
			_cache.profile_id = "local_" + Crypto.new().generate_random_bytes(16).hex_encode()
		_save()


static func _canonical(kind: String, id: String) -> String:
	return str(EMOTE_MIGRATION.get(id, id)) if kind == "emote" else id


static func _normalize_wheel(values: Variant) -> Array:
	var wheel: Array = []
	if values is Array:
		for value in values:
			var id := _canonical("emote", str(value))
			if id in _cache.inventory.emote and not wheel.has(id) and wheel.size() < 8:
				wheel.append(id)
	for id in _cache.inventory.emote:
		if wheel.size() < 8 and not wheel.has(id):
			wheel.append(id)
	return wheel


static func get_emote_wheel() -> Array:
	_ensure_loaded()
	return Array(_cache.emote_wheel).duplicate()


static func set_emote_wheel(values: Array) -> Error:
	_ensure_loaded()
	_cache.emote_wheel = _normalize_wheel(values)
	return _save()


static func data() -> Dictionary:
	_ensure_loaded()
	var snapshot := _cache.duplicate(true)
	snapshot.erase("reward_receipts")
	snapshot["level"] = get_level()
	snapshot["id"] = _cache.profile_id
	snapshot["user_id"] = _cache.profile_id
	return snapshot


static func get_owned(kind: String) -> Array:
	_ensure_loaded()
	return Array(_cache.inventory.get(kind, [])).duplicate()


static func owns(kind: String, id: String) -> bool:
	_ensure_loaded()
	var canonical := _canonical(kind, id)
	return _cache.inventory.has(kind) and canonical in _cache.inventory[kind]


static func get_xp() -> int:
	_ensure_loaded()
	return int(_cache.xp)


static func get_level() -> int:
	return 1 + int(float(get_xp()) / 500.0)


static func _save() -> Error:
	var config := ConfigFile.new()
	for key in _cache:
		if key not in ["level", "id", "user_id"]:
			config.set_value("profile", key, _cache[key])
	var result := SafeConfig.write(config, PATH)
	if result == OK:
		var loop := Engine.get_main_loop()
		if loop is SceneTree:
			var service: Node = loop.root.get_node_or_null("AccountService")
			if service != null and service.has_method("notify_profile_changed"):
				service.call_deferred("notify_profile_changed")
	return result


static func has_nick() -> bool:
	return not get_nick().is_empty()


static func get_nick() -> String:
	_ensure_loaded()
	return str(_cache.nick)


static func get_user_id() -> String:
	_ensure_loaded()
	return str(_cache.profile_id)


static func create_nick(nick: String) -> Dictionary:
	_ensure_loaded()
	if not str(_cache.nick).is_empty():
		return {"ok": false, "error": "Este perfil já tem um nick permanente."}
	var clean := nick.strip_edges()
	var expression := RegEx.new()
	expression.compile("^[\\p{L}\\p{N}_]{3,20}$")
	if expression.search(clean) == null:
		return {"ok": false, "error": "Use de 3 a 20 letras, números ou _ sem espaços."}
	_cache.nick = clean
	var result := _save()
	if result != OK:
		_cache.nick = ""
		return {"ok": false, "error": "Não foi possível salvar o perfil (%d)." % result}
	return {"ok": true, "error": "", "profile": data()}


static func get_selected(kind: String) -> String:
	_ensure_loaded()
	return str(_cache.get(kind, ""))


static func set_selected(kind: String, id: String) -> Error:
	_ensure_loaded()
	var canonical := _canonical(kind, id)
	if not owns(kind, canonical):
		return ERR_INVALID_PARAMETER
	if str(_cache[kind]) == canonical:
		return OK
	_cache[kind] = canonical
	return _save()


static func add_xp(amount: int) -> Dictionary:
	_ensure_loaded()
	_cache.xp = mini(2000000000, int(_cache.xp) + clampi(amount, 0, 100000))
	_save()
	return data()


static func award_match_result(result: Dictionary) -> Dictionary:
	# Chamado pelo controlador solo ou pelo sinal autoritativo da sessão.
	# Não é um RPC nem aceita pedidos de XP enviados por jogadores remotos.
	_ensure_loaded()
	var match_id := str(result.get("match_id", "")).strip_edges()
	var mode := str(result.get("mode", ""))
	var value: Variant = result.get("xp", result.get("reward_xp", 0))
	if match_id.is_empty() or match_id.length() > 128 or mode not in ["zombies", "battle_royale", "pvp"] or typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
		return {"applied": false, "xp": 0, "error": "Resultado inválido."}
	if not is_finite(float(value)) or float(value) < 0 or float(value) > 50000:
		return {"applied": false, "xp": 0, "error": "Recompensa inválida."}
	var before := get_level()
	if match_id in _cache.reward_receipts:
		return {"applied": false, "xp": 0, "before_level": before, "after_level": before, "duplicate": true}
	var previous_xp := int(_cache.xp)
	var previous_receipts: Array = _cache.reward_receipts.duplicate()
	var amount := clampi(int(value), 0, 50000)
	_cache.xp = mini(2000000000, previous_xp + amount)
	_cache.reward_receipts.append(match_id)
	while _cache.reward_receipts.size() > REWARD_RECEIPT_LIMIT: _cache.reward_receipts.pop_front()
	var error := _save()
	if error != OK:
		_cache.xp = previous_xp
		_cache.reward_receipts = previous_receipts
		return {"applied": false, "xp": 0, "error": "Não foi possível salvar a recompensa (%d)." % error}
	return {"applied": true, "xp": int(_cache.xp) - previous_xp, "before_level": before,
		"after_level": get_level(), "before_xp": previous_xp, "after_xp": int(_cache.xp), "match_id": match_id}


static func get_friends() -> Array:
	_ensure_loaded()
	return Array(_cache.friends).duplicate(true)


static func add_friend(id: String, nick: String) -> Error:
	_ensure_loaded()
	if id.is_empty() or id == get_user_id():
		return ERR_INVALID_PARAMETER
	for friend in _cache.friends:
		if friend is Dictionary and str(friend.get("profile_id", "")) == id:
			return OK
	_cache.friends.append({"profile_id": id.left(80), "nick": nick.strip_edges().left(20)})
	return _save()


static func remove_friend(id: String) -> Error:
	_ensure_loaded()
	for index in range(_cache.friends.size() - 1, -1, -1):
		if str(_cache.friends[index].get("profile_id", "")) == id:
			_cache.friends.remove_at(index)
	return _save()


static func apply_cloud_profile(remote: Dictionary) -> Dictionary:
	# Só o adaptador de conta autenticado deve chamar esta restauração.
	var nick := str(remote.get("nick", "")).strip_edges()
	var id := str(remote.get("profile_id", ""))
	var expression := RegEx.new()
	expression.compile("^[\\p{L}\\p{N}_]{3,20}$")
	if id.is_empty() or id.length() > 80 or expression.search(nick) == null:
		return {"ok": false, "error": "O perfil da conta não é compatível com esta versão."}
	_ensure_loaded()
	var previous := _cache.duplicate(true)
	_cache.profile_id = id
	_cache.nick = nick
	_cache.xp = clampi(int(remote.get("xp", _cache.xp)), 0, 2000000000)
	_cache.account_type = "google"
	for kind in OWNED_DEFAULTS:
		var canonical := _canonical(kind, str(remote.get(kind, "")))
		if owns(kind, canonical):
			_cache[kind] = canonical
	if _save() != OK:
		_cache = previous
		return {"ok": false, "error": "Não foi possível salvar o perfil restaurado."}
	return {"ok": true, "error": "", "profile": data()}


static func reload() -> void:
	_cache.clear()
