extends SceneTree

var checks := 0
var failures := 0


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var rules := RoomRegistry.new()
	rules.configure(func(_x: float, _z: float) -> float: return 0.0)
	var created := rules.create_room(2, 0.0)
	check(created.ok and str(created.code).length() == 6, "Criar deve gerar um código curto.")
	var code: String = created.code
	for id in range(3, RoomRegistry.MAX_PLAYERS + 2):
		check(rules.join_room(id, code.to_lower(), 0.0).ok, "Código deve aceitar letras minúsculas até a capacidade da sala.")
	check(not rules.join_room(RoomRegistry.MAX_PLAYERS + 2, code, 0.0).ok and rules.members_for(2).size() == RoomRegistry.MAX_PLAYERS,
			"O jogador acima da capacidade de 32 deve ser recusado.")
	check(not rules.join_room(RoomRegistry.MAX_PLAYERS + 3, "BAD", 0.0).ok, "Código inválido deve falhar.")
	check(not rules.create_room(2, 0.0).ok, "Um jogador não pode ocupar várias salas.")
	check(rules.movement(2, Vector3(0.2, 0.05, 0), 0.1, 1, 0, 0.1), "Movimento normal deve ser aceito.")
	check(not rules.movement(2, Vector3(200, 0.05, 0), 0, 2, 0, 0.2), "Teleporte deve ser rejeitado.")
	check(not rules.movement(2, Vector3(NAN, 0, 0), 0, 0, 0, 0.2), "NaN deve ser rejeitado.")
	check(not rules.movement(2, Vector3(0, -1, 0), 0, 0, 0, 0.2), "Não deve atravessar o terreno.")
	var other := rules.create_room(88, 0.0)
	check(other.ok and other.code != code, "Outra sala deve ter código diferente.")
	var direction: Vector3 = (rules.get_state(3).position - rules.get_state(2).position).normalized()
	var shot := rules.shoot(2, direction, 1, 2.0)
	check(shot.ok and shot.target == 3 and shot.health == 75, "Tiro deve calcular acerto e dano no servidor.")
	check(rules.get_state(88).health == 100, "Dano não pode atravessar salas.")
	check(not rules.shoot(2, direction, 2, 2.1).ok, "Cadência deve ser limitada pelo servidor.")
	check(not rules.shoot(2, direction, 1, 2.5).ok, "Repetir sequência de tiro deve falhar.")
	check(not rules.shoot(2, Vector3(INF, 0, 0), 3, 2.5).ok, "Direção inválida deve falhar.")
	for index in 3:
		shot = rules.shoot(2, direction, 4 + index, 2.5 + index * 0.4)
	check(shot.killed and not rules.get_state(3).alive and rules.get_state(3).health == 0, "Quatro acertos devem matar sem vida negativa.")
	check(not rules.shoot(3, Vector3.FORWARD, 1, 4.0).ok, "Mortos não podem atirar.")
	check(not rules.movement(3, Vector3.ZERO, 0, 0, 0, 4.0), "Mortos não podem mover.")
	check(rules.tick(6.0).is_empty(), "Respawn não pode ocorrer antes de três segundos.")
	check(rules.tick(6.4).has(3) and rules.get_state(3).health == 100 and rules.get_state(3).generation == 1,
			"Respawn deve restaurar a vida e avançar a geração.")
	check(not rules.movement(3, rules.get_state(3).position, 0, 0, 0, 6.5), "Pacotes anteriores ao respawn devem ser ignorados.")
	rules.configure(func(_x: float, _z: float) -> float: return 0.0, func(_a: Vector3, _b: Vector3) -> float: return 1.0)
	var blocked := rules.shoot(2, direction, 10, 8.0)
	check(blocked.ok and blocked.target == 0, "Uma parede deve bloquear tiros antes do alvo.")
	check(rules.snapshot(code, 8.0).size() == RoomRegistry.MAX_PLAYERS * RoomRegistry.STRIDE, "Snapshot deve conter um estado compacto por jogador aceito.")
	var result := rules.leave_room(2)
	check(not result.closed and rules.rooms[code].owner != 2, "A saída do criador deve manter a sala dos amigos.")
	for id in range(3, RoomRegistry.MAX_PLAYERS + 2):
		rules.leave_room(id)
	check(not rules.rooms.has(code), "Sala vazia deve ser removida.")
	var unique: Dictionary = {}
	for id in range(100, 150):
		var new_code: String = rules.create_room(id, 10.0).code
		unique[new_code] = true
	check(unique.size() == 50, "Códigos ativos não podem colidir.")
	print("Salas e combate: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures > 0 else 0)
