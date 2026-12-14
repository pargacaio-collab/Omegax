extends SceneTree
var checks := 0
var failures := 0
func _initialize() -> void:
	call_deferred("run")
func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
func run() -> void:
	var rules := RoomRegistry.new()
	rules.configure(func(_x: float, _z: float): return 0.0)
	var code: String = rules.create_room(2, 0.0).code
	rules.join_room(3, code, 0.0)
	var state: Dictionary = rules.get_state(2)
	check(rules.movement(2, Vector3(.78, .05, 0), 0.0, 4, 0, .1), "Corrida rápida7.8m/s é aceita pelo servidor.")
	check(state.motion == 4, "Estado de corrida rápida chega aos snapshots.")
	check(rules.movement(2, Vector3(.915, .05, 0), 0.0, 5, 0, .2), "Caminhada agachada1.35m/s é aceita.")
	check(rules.movement(2, state.position, 0.0, 6, 0, .3), "Agachado parado é um estado válido.")
	check(not rules.movement(2, Vector3(9, .05, 0), 0.0, 4, 0, .4), "Correr rápido não libera teleporte.")
	check(rules.movement(2, state.position, 0.0, 7, 0, .4), "Estado7 aceita o deslizamento da versão0.1.1.")
	check(not rules.movement(2, state.position, 0.0, 8, 0, .4), "Estado desconhecido continua rejeitado.")
	state.position = Vector3(0, 5.0, 0)
	state.last_move = .4
	check(rules.movement(2, Vector3(.5, 2.0, 0), 0.0, 3, 0, .5), "Queda vertical não é confundida com velocidade horizontal ilegal.")
	state.position = Vector3(0, .05, 0);state.motion = 6
	var victim: Dictionary = rules.get_state(3)
	victim.position = Vector3(0, .05, -4);victim.protected_until = 0.0;victim.motion = 6
	var shot: Dictionary = rules.shoot(2, Vector3.FORWARD, 1, 2.0)
	check(is_equal_approx(shot.origin.y, .90), "Disparo agachado parte da altura correta.")
	check(shot.target == 3 and victim.health == 75, "Tiro agachado encontra a cápsula baixa do amigo.")
	state.motion = 0;state.next_attack_at = 0.0
	shot = rules.shoot(2, Vector3.FORWARD, 2, 3.0)
	check(shot.target == 0 and victim.health == 75, "Tiro alto passa acima de alvo agachado.")
	state.motion = 6;state.next_attack_at = 0.0;victim.position.z = -1.0;victim.yaw = PI # de frente: sem bônus pelas costas
	var hit: Dictionary = rules.melee(2, Vector3.FORWARD, 3, 4.0)
	check(hit.target == 3 and is_equal_approx(hit.origin.y, .75), "Melee usa a altura baixa e o próprio dano.")
	var packet: PackedInt32Array = rules.snapshot(code, 4.0)
	check(packet[5] == 6 and packet[15] == 6, "Snapshot preserva estado agachado dos dois personagens.")
	print("Rede/movimento006: ",checks-failures,"/",checks," verificações aprovadas.")
	quit(1 if failures > 0 else 0)
