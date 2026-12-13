extends SceneTree
## Rebirth 0.1.7: ida e volta do codec binário de poses e do movimento BR.
const Codec = preload("res://network/pose_codec_017.gd")
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)
func run() -> void:
	var poses: Array = []
	for index in 32:
		poses.append({"id": 1000000 + index * 7919, "position": Vector3(index * 3.25, 12.5, -index), "yaw": -2.5 + index * 0.1,
				"pitch": 0.4, "motion": index % 8, "alive": index % 3 != 0, "aiming": index % 2 == 0, "downed": index == 5, "generation": index, "input_seq": 65530 + index})
	var bytes := Codec.encode(77, 1234.5, poses)
	check(bytes.size() == Codec.HEADER_BYTES + 32 * Codec.ENTRY_BYTES, "tamanho do pacote de 32 poses")
	check(bytes.size() < 1100, "32 poses cabem num datagrama não confiável (%d bytes)" % bytes.size())
	var decoded := Codec.decode(bytes)
	check(not decoded.is_empty() and int(decoded.sequence) == 77 and is_equal_approx(float(decoded.server_time), 1234.5), "cabeçalho decodificado")
	var all_ok := true
	for pose in poses:
		var got: Dictionary = decoded.poses.get(int(pose.id), {})
		all_ok = all_ok and not got.is_empty() and (got.position as Vector3).is_equal_approx(pose.position)
		all_ok = all_ok and absf(angle_difference(float(got.yaw), float(pose.yaw))) < 0.001 and absf(float(got.pitch) - 0.4) < 0.001
		all_ok = all_ok and int(got.motion) == int(pose.motion) and bool(got.alive) == bool(pose.alive) and bool(got.aiming) == bool(pose.aiming)
		all_ok = all_ok and bool(got.downed) == bool(pose.downed) and int(got.generation) == int(pose.generation) and int(got.input_seq) == (int(pose.input_seq) & 0xFFFF)
	check(all_ok, "todos os campos sobrevivem à ida e volta")
	var broken := bytes.slice(0, bytes.size() - 3)
	check(Codec.decode(broken).is_empty(), "pacote truncado é recusado")
	check(Codec.is_newer(5, 4) and not Codec.is_newer(4, 5) and Codec.is_newer(2, 0xFFFFFFF0), "sequência circular")
	var participants: Array = []
	for index in 26:
		participants.append({"id": 100001 + index, "position": [index, 50.0, -index], "velocity": [1.5, -12.25, 3.0], "yaw": 1.0, "pitch": 0.0,
				"motion": 2, "flight_state": ["ground", "ship", "fall", "glide"][index % 4], "alive": true, "bot": index > 0, "health": 87, "shield": 50})
	var battle := Codec.encode_battle(9, 50.25, "match-x", {"current_radius": 180.5, "remaining": 33.0}, participants)
	check(battle.size() < 1100, "movimento de 26 participantes BR cabe num datagrama (%d bytes)" % battle.size())
	var back := Codec.decode_battle(battle)
	check(not back.is_empty() and int(back.token) == Codec.match_token("match-x") and is_equal_approx(float(back.storm_radius), 180.5), "cabeçalho BR")
	var entry: Dictionary = back.entries.get(100004, {})
	check(not entry.is_empty() and str(entry.flight_state) == "glide" and int(entry.health) == 87 and absf(float(entry.velocity[1]) + 12.25) < 0.03, "participante BR decodificado")
	var a := {"participants": [{"id": 1, "position": [1, 2, 3], "kills": 0}], "storm": {"remaining": 3.0, "phase": 1}, "server_time": 1.0}
	var b := {"participants": [{"id": 1, "position": [9, 9, 9], "kills": 0}], "storm": {"remaining": 1.0, "phase": 1}, "server_time": 2.0}
	var c := {"participants": [{"id": 1, "position": [9, 9, 9], "kills": 1}], "storm": {"remaining": 1.0, "phase": 1}, "server_time": 2.0}
	check(Codec.battle_signature(a) == Codec.battle_signature(b), "movimento não altera a assinatura lenta")
	check(Codec.battle_signature(b) != Codec.battle_signature(c), "eliminação altera a assinatura lenta")
	print("Rebirth codec 0.1.7: %d/%d verificações aprovadas." % [checks - failures, checks])
	quit(1 if failures else 0)
