class_name RoomSocial009
extends RefCounted
## Estado social limitado à sala, validado pelo anfitrião; sem simular serviço global.

const MAX_SQUAD := 4
const MAX_CHAT := 180
const SKIN_IDS := ["mr_shadow", "tuneco", "martin", "kuro", "maino"]
const GLIDER_COLORS := ["violet", "cyan", "ember", "gold", "jade", "rose", "ice", "prism"]
const EMOTE_IDS := ["shuffle_011", "robot_011", "moonwalk_011", "disco_011", "sync_011", "hiphop_011", "festival_011", "fusion_011"]
var profiles: Dictionary = {}
var invites: Dictionary = {}
var _serial := 0
var _last_chat: Dictionary = {}
var _last_marker: Dictionary = {}
var markers: Dictionary = {}


static func clean_text(value: String, limit: int = MAX_CHAT) -> String:
	var result := ""
	for character in value:
		if character.unicode_at(0) >= 32 and character.unicode_at(0) != 127:
			result += character
	return result.strip_edges().left(limit)


static func valid_nick(nick: String) -> bool:
	var expression := RegEx.new()
	expression.compile("^[\\p{L}\\p{N}_]{3,20}$")
	return expression.search(nick) != null


func register(id: int, supplied: Dictionary) -> Dictionary:
	var nick := str(supplied.get("nick", "")).strip_edges()
	if not valid_nick(nick):
		return {"ok": false, "error": "O nick precisa ter de 3 a 20 caracteres."}
	for other in profiles:
		if int(other) != id and str(profiles[other].nick).to_lower() == nick.to_lower():
			return {"ok": false, "error": "Este nick já está em uso nesta sala. Entre em outra sala."}
	profiles[id] = {"id": id, "profile_id": clean_text(str(supplied.get("profile_id", supplied.get("user_id", "local-%d" % id))), 64),
		"nick": nick, "skin": "mr_shadow", "wrap": "classic", "melee": "classic", "emote": "", "glider_color": "violet",
		"active_emote": "", "emote_revision": 0, "squad_id": id, "kills": 0, "zombie_kills": 0, "xp": 0, "level": clampi(int(supplied.get("level", 1)), 1, 100000), "account_level": clampi(int(supplied.get("level", 1)), 1, 100000), "online": true}
	update_cosmetics(id, supplied)
	return {"ok": true}


func update_cosmetics(id: int, supplied: Dictionary) -> void:
	if not profiles.has(id):
		return
	for key in ["skin", "wrap", "melee", "emote", "glider_color"]:
		var value := clean_text(str(supplied.get(key, profiles[id][key])), 40)
		if key == "glider_color" and value not in GLIDER_COLORS:
			continue
		if key == "skin" and value not in SKIN_IDS:
			continue
		if key == "emote" and not value.is_empty() and value not in EMOTE_IDS:
			continue
		# IDs são dados, nunca caminhos de recursos carregáveis enviados pelo cliente.
		if value.is_empty() and key == "emote":
			profiles[id][key] = ""
		elif not value.is_empty() and value.is_valid_identifier():
			profiles[id][key] = value


func remove(id: int) -> void:
	profiles.erase(id)
	_last_chat.erase(id)
	_last_marker.erase(id)
	markers.erase(id)
	for key in invites.keys():
		if int(invites[key].from) == id or int(invites[key].to) == id:
			invites.erase(key)


func snapshot() -> Dictionary:
	return {"profiles": profiles.values().duplicate(true), "invites": invites.values().duplicate(true)}


func same_squad(a: int, b: int) -> bool:
	return a != b and profiles.has(a) and profiles.has(b) and int(profiles[a].squad_id) == int(profiles[b].squad_id)


func members(id: int) -> Array:
	var result: Array = []
	if not profiles.has(id):
		return result
	for other in profiles:
		if int(profiles[other].squad_id) == int(profiles[id].squad_id):
			result.append(int(other))
	return result


func request_invite(from: int, to: int, now: float) -> Dictionary:
	if from == to or not profiles.has(from) or not profiles.has(to) or same_squad(from, to):
		return {}
	if members(from).size() >= MAX_SQUAD or members(to).size() != 1:
		return {}
	for invitation in invites.values():
		if int(invitation.from) == from and int(invitation.to) == to and float(invitation.expires) > now:
			return {}
	_serial += 1
	var result := {"id": _serial, "from": from, "to": to, "nick": str(profiles[from].nick), "expires": now + 30.0}
	invites[_serial] = result
	return result


func respond(id: int, invitation_id: int, accept: bool, now: float) -> bool:
	if not invites.has(invitation_id) or int(invites[invitation_id].to) != id:
		return false
	var invitation: Dictionary = invites[invitation_id]
	invites.erase(invitation_id)
	var from: int = int(invitation.from)
	if not accept or now > float(invitation.expires) or not profiles.has(from) or not profiles.has(id):
		return false
	if members(from).size() >= MAX_SQUAD or members(id).size() != 1:
		return false
	profiles[id].squad_id = int(profiles[from].squad_id)
	return true


func chat(id: int, text: String, now: float) -> Dictionary:
	if not profiles.has(id) or now - float(_last_chat.get(id, -100.0)) < 0.7:
		return {}
	var clean := clean_text(text)
	if clean.is_empty():
		return {}
	_last_chat[id] = now
	return {"peer_id": id, "nick": str(profiles[id].nick), "text": clean, "channel": "room"}


func marker(id: int, at: Vector3, now: float, cancelled := false) -> Dictionary:
	if cancelled and profiles.has(id):
		markers.erase(id)
		return {"peer_id": id, "nick": str(profiles[id].nick), "squad_id": int(profiles[id].squad_id), "cancelled": true}
	if not profiles.has(id) or not at.is_finite() or absf(at.x) > 288 or absf(at.z) > 288 or absf(at.y) > 200 \
			or now - float(_last_marker.get(id, -100.0)) < 0.4:
		return {}
	_last_marker[id] = now
	var data := {"peer_id": id, "nick": str(profiles[id].nick), "squad_id": int(profiles[id].squad_id),
		"position": [at.x, at.y, at.z], "expires": now + 120.0}
	markers[id] = data
	return data.duplicate(true)


func marker_snapshot(id: int, now: float) -> Array:
	var result: Array = []
	for owner in markers.keys():
		if float(markers[owner].expires) <= now:
			markers.erase(owner)
		elif members(id).has(owner):
			result.append(markers[owner].duplicate(true))
	return result


func award(id: int, zombie: bool) -> void:
	if not profiles.has(id):
		return
	var key := "zombie_kills" if zombie else "kills"
	profiles[id][key] = int(profiles[id][key]) + 1
	profiles[id].xp = int(profiles[id].xp) + (25 if zombie else 100)
	profiles[id].level = int(profiles[id].get("account_level", 1)) + int(float(profiles[id].xp) / 500.0)
