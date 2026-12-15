extends SceneTree
## 0.1.9: táticas de combate dos bots offline/host direto (mesmas do servidor Node).
const BR = preload("res://network/battle_royale_rules_012.gd")

var _fails := 0
var _passes := 0

func _check(ok: bool, label: String) -> void:
	if ok:
		_passes += 1
	else:
		_fails += 1
		print("FAIL ", label)

func _init() -> void:
	var forward := Vector3(0, 0, -1)
	var far: Vector3 = BR.combat_move_direction(Vector3(0, 0, -80), "smg", "balanced", 1.0, false)
	_check(far.dot(forward) > 0.5, "aproxima quando longe")
	var close: Vector3 = BR.combat_move_direction(Vector3(0, 0, -5), "rifle", "balanced", 1.0, false)
	_check(close.dot(forward) < -0.3, "rifle recua quando perto demais")
	var mid: Vector3 = BR.combat_move_direction(Vector3(0, 0, -12), "smg", "balanced", 1.0, false)
	_check(absf(mid.dot(forward)) < 0.05 and absf(mid.length() - 1.0) < 0.001, "na distância ideal só esquiva lateral")
	var other: Vector3 = BR.combat_move_direction(Vector3(0, 0, -12), "smg", "balanced", -1.0, false)
	_check(mid.x * other.x < 0.0, "troca de lado inverte a esquiva")
	var push: Vector3 = BR.combat_move_direction(Vector3(0, 0, -12), "rifle", "balanced", 1.0, true)
	_check(push.dot(forward) > 0.5, "pressiona inimigo fraco")
	_check(absf(BR.accuracy_scale(0.0, false) - 1.5) < 0.001, "primeiro tiro mais impreciso")
	_check(absf(BR.accuracy_scale(5.0, false) - 1.0) < 0.001, "mira estabiliza")
	_check(absf(BR.accuracy_scale(5.0, true) - 1.25) < 0.001, "alvo correndo é mais difícil")
	var source := FileAccess.get_file_as_string("res://network/battle_royale_rules_012.gd")
	_check(source.contains("strafe_sign") and source.contains("spread *= accuracy_scale("), "regras usam esquiva e mira progressiva")
	print("bot_ai_019: %d/%d" % [_passes, _passes + _fails])
	quit(1 if _fails > 0 else 0)
