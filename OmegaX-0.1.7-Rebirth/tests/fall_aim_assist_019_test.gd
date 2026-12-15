extends SceneTree
## 0.1.9: dano de queda (curva e caminho autoritativo) e assistência de mira.

const Assist = preload("res://scripts/combat_assist_019.gd")
const Rooms = preload("res://network/room_registry.gd")
const Settings = preload("res://scripts/user_settings.gd")
var checks := 0
var failures := 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL: ", message)


func _initialize() -> void:
	call_deferred("_run")


func _speed_for_drop(height: float) -> float:
	return sqrt(2.0 * 9.8 * 1.4 * height)


func _run() -> void:
	# Curva: pulo normal e quedas curtas não machucam; quedas altas sim, até 100.
	check(Assist.fall_damage_for(7.2) == 0, "pulo normal não fere")
	check(Assist.fall_damage_for(_speed_for_drop(3.0)) == 0, "queda de 3 m não fere")
	var mid := Assist.fall_damage_for(_speed_for_drop(10.0))
	check(mid > 20 and mid < 50, "queda de 10 m fere moderadamente (%d)" % mid)
	check(Assist.fall_damage_for(_speed_for_drop(20.0)) > mid, "queda maior fere mais")
	check(Assist.fall_damage_for(200.0) == 100, "teto de 100")
	check(Assist.fall_damage_for(NAN) == 0, "valor inválido ignorado")
	# Caminho autoritativo: dano de queda ignora escudo e registra o motivo.
	var rooms := Rooms.new()
	rooms.create_room(2, 0.0)
	var state: Dictionary = rooms.get_state(2)
	state.shield = 50
	var hit: Dictionary = rooms.damage_health(2, 30, 1.0, "fall")
	if int(hit.get("health_damage", 0)) != 30: print(hit, rooms.get_state(2))
	check(int(hit.get("health_damage", 0)) == 30 and int(rooms.get_state(2).shield) == 50, "queda tira vida, não escudo")
	# Assistência de mira.
	var forward := Vector3(0, 0, -1)
	var near := Vector3(0.6, 0, -20)  # ~1,7° fora do centro
	var far_off := Vector3(8, 0, -20)  # ~22°
	var assisted: Vector3 = Assist.assisted_direction(Vector3.ZERO, forward, 100.0, 0.5, [near])
	check(assisted.angle_to(near.normalized()) < forward.angle_to(near.normalized()), "puxa para alvo quase na mira")
	check(Assist.assisted_direction(Vector3.ZERO, forward, 100.0, 0.0, [near]) == forward, "0 desliga")
	check(Assist.assisted_direction(Vector3.ZERO, forward, 100.0, 1.0, [far_off]) == forward, "não puxa alvo longe da mira")
	check(Assist.assisted_direction(Vector3.ZERO, forward, 10.0, 1.0, [near]) == forward, "não puxa além do alcance")
	var blocked := func(_a: Vector3, _b: Vector3) -> bool: return false
	check(Assist.assisted_direction(Vector3.ZERO, forward, 100.0, 1.0, [near], blocked) == forward, "não puxa alvo atrás de parede")
	Settings.set_value("aim_assist", 7.0)
	check(is_equal_approx(float(Settings.get_value("aim_assist")), 1.0), "configuração limitada a 0..1")
	Settings.set_value("aim_assist", 0.5)
	print("fall_aim_assist_019: %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
