extends SceneTree
const Fixture = preload("res://tests/session_fixture.gd")
## Regras autoritativas sem abrir sockets; tempo simulado, sem esperas reais.

var checks := 0
var failures := 0
var received_states := 0
var reload_acks: Array = []


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var rules := RoomRegistry.new()
	var created: Dictionary = rules.create_room(2, 0.0)
	var code: String = created.code
	var state: Dictionary = rules.get_state(2)
	check(RoomRegistry.MAGAZINE_SIZE == 30 and RoomRegistry.RELOAD_TIME == 1.6,
			"Cliente e servidor devem compartilhar carregador de 30 tiros e recarga de 1,6 s.")
	check(int(state.ammo) == 30 and float(state.reload_until) == 0.0, "Novo jogador começa carregado.")
	check(not rules.request_reload(2, 0.1), "Carregador cheio não pode recarregar.")
	check(not rules.request_reload(999, 0.1), "Jogador fora da sala não pode recarregar.")
	check(not rules.shoot(999, Vector3.UP, 1, 2.0).ok, "RPC sem membro válido não pode disparar.")
	for index in 30:
		var shot: Dictionary = rules.shoot(2, Vector3.UP, index + 1, 2.0 + index * 0.4)
		check(bool(shot.ok) and int(state.ammo) == 29 - index, "Somente tiros aceitos gastam uma bala: %d." % index)
	var last_time := 2.0 + 29.0 * 0.4
	var reload_until := last_time + RoomRegistry.RELOAD_TIME
	check(int(state.ammo) == 0 and is_equal_approx(float(state.reload_until), reload_until),
			"Última bala deve iniciar recarga automática imediatamente.")
	var blocked: Dictionary = rules.shoot(2, Vector3.UP, 31, last_time + 0.4)
	check(not blocked.ok and blocked.reason == "reloading" and int(state.ammo) == 0,
			"Disparos do cliente não podem ignorar recarga automática.")
	check(not rules.request_reload(2, last_time + 0.5) and is_equal_approx(float(state.reload_until), reload_until),
			"Repetir pedido de recarga não deve antecipar nem reiniciar o tempo.")
	blocked = rules.shoot(2, Vector3.UP, 9000, reload_until - 0.01)
	check(not blocked.ok and int(state.ammo) == 0, "Uma sequência alta não pode ignorar o temporizador do servidor.")
	rules.tick(reload_until - 0.001)
	check(int(state.ammo) == 0, "Tick anterior ao prazo não repõe munição.")
	rules.tick(reload_until)
	check(int(state.ammo) == 30 and float(state.reload_until) == 0.0, "Tick no prazo completa a recarga.")
	var next_time := reload_until + 0.1
	check(rules.shoot(2, Vector3.UP, 9001, next_time).ok and int(state.ammo) == 29, "Pode disparar após a recarga.")
	check(not rules.shoot(2, Vector3.UP, 9002, next_time + 0.1).ok and int(state.ammo) == 29,
			"Cadência rejeitada não gasta munição.")
	check(not rules.shoot(2, Vector3.UP, 9001, next_time + 0.4).ok and int(state.ammo) == 29,
			"Repetição de sequência não gasta munição.")
	check(rules.request_reload(2, next_time + 0.5) and int(state.ammo) == 29,
			"Recarga manual aceita carregador parcial e aguarda o prazo para preenchê-lo.")
	var manual_until: float = state.reload_until
	rules.tick(manual_until - 0.01)
	check(int(state.ammo) == 29 and not rules.shoot(2, Vector3.UP, 9003, manual_until - 0.01).ok,
			"Recarga parcial também bloqueia o disparo no servidor.")
	# A própria ação conclui um prazo vencido, mesmo antes do próximo tick.
	check(rules.shoot(2, Vector3.UP, 9004, manual_until).ok and int(state.ammo) == 29
			and float(state.reload_until) == 0.0, "Ação após o prazo usa o carregador restaurado.")
	for index in 3:
		var at := 25.0 + float(index) * 3.0
		check(rules.request_reload(2, at), "Reserva infinita permite novas recargas.")
		rules.tick(at + RoomRegistry.RELOAD_TIME)
		check(int(state.ammo) == 30, "Reserva infinita sempre completa o carregador.")
		check(rules.shoot(2, Vector3.UP, 9010 + index, at + 2.0).ok, "Recarga não altera a sequência válida.")
	# Estado vazio sem recarga (por exemplo, migração de estado) continua protegido.
	state.ammo = 0
	state.reload_until = 0.0
	blocked = rules.shoot(2, Vector3.UP, 9020, 35.0)
	check(not blocked.ok and blocked.reason == "empty" and int(state.ammo) == 0
			and is_equal_approx(float(state.reload_until), 35.0 + RoomRegistry.RELOAD_TIME),
			"Tiro vazio nunca cria projétil e agenda recarga no servidor.")
	rules.tick(37.0)
	check(rules.join_room(3, code, 0.0).ok, "Adversário deve entrar na mesma sala.")
	var victim: Dictionary = rules.get_state(3)
	victim.health = RoomRegistry.DAMAGE
	victim.ammo = 12
	check(rules.request_reload(3, 39.5), "Adversário pode iniciar recarga parcial.")
	var direction: Vector3 = (victim.position - state.position).normalized()
	var lethal: Dictionary = rules.shoot(2, direction, 9030, 40.0)
	check(lethal.ok and lethal.killed and not victim.alive and float(victim.reload_until) == 0.0,
			"Morte cancela a recarga pendente.")
	check(not rules.request_reload(3, 40.1) and not rules.shoot(3, Vector3.UP, 1, 40.1).ok,
			"Morto não pode recarregar nem atirar usando RPCs.")
	rules.tick(42.0)
	check(int(victim.ammo) == 12 and not victim.alive, "Recarga cancelada não termina durante a morte.")
	check(rules.tick(43.0).has(3) and victim.alive and int(victim.ammo) == 30
			and float(victim.reload_until) == 0.0 and int(victim.generation) == 1,
			"Respawn restaura carregador e cancela qualquer recarga antiga.")
	check(RoomRegistry.STRIDE == 10 and rules.snapshot(code, 43.0).size() == 20,
			"Munição não deve aumentar o snapshot de movimento.")
	check(int(state.ammo) == 29, "Recarga e respawn de outro jogador não alteram a munição do atirador.")
	_test_client_state()
	print("Munição autoritativa: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures > 0 else 0)


func _test_client_state() -> void:
	var session: Node = root.get_node("Session")
	check(session.get_script().get_rpc_config().is_empty(), "O transporte usa WebSocket TLS e não expõe RPCs ENet antigas.")
	session.weapon_state_received.connect(func(_ammo: int, _reload: bool, _remaining: float): received_states += 1)
	session.reload_acknowledged.connect(func(id: int, ammo: int, reloading: bool, remaining: float):
		reload_acks.append([id, ammo, reloading, remaining]))
	session._apply_weapon(Fixture.weapon(22, true, 1.25, 3, 42))
	check(session.room_code.is_empty() and session.local_ammo == 22 and session.local_reloading
			and session.local_weapon_generation == 3 and is_equal_approx(session.local_reload_remaining, 1.25),
			"Estado da arma pode chegar antes da confirmação de entrada em outro canal.")
	check(received_states == 1, "Estado do servidor emite um único sinal local.")
	check(session.local_weapon_sequence == 42, "ACK de sequência permite descontar apenas tiros locais ainda em trânsito.")
	session._apply_weapon(Fixture.weapon(7, false, 0.0, 2))
	check(session.local_ammo == 22 and received_states == 1, "Pacote anterior ao respawn não sobrescreve a geração atual.")
	session._process(0.25)
	check(is_equal_approx(session.local_reload_remaining, 1.0), "Contagem local preserva o tempo para consumidores tardios.")
	session._apply_weapon(Fixture.weapon(100, false, 99.0, 3, 42))
	check(session.local_ammo == 30 and session.local_reload_remaining == 0.0, "Estado local mantém valores válidos.")
	session._apply_weapon(Fixture.weapon(0, true, 99.0, 3, 42))
	check(is_equal_approx(session.local_reload_remaining, RoomRegistry.RELOAD_TIME), "Tempo recebido respeita o limite da recarga.")
	session.room_code = "TESTXX"
	session._handle_message({"type": "reload_ack", "request_id": 11, "weapon": Fixture.weapon(13, true, 0.8, 3, 44)})
	check(reload_acks.size() == 1 and reload_acks[0][0] == 11 and reload_acks[0][1] == 13
			and reload_acks[0][2] and is_equal_approx(float(reload_acks[0][3]), 0.8)
			and session.local_ammo == 13 and session.local_weapon_sequence == 44,
			"ACK identifica o pedido e aplica estado autoritativo antes de avisar a interface.")
	session._handle_message({"type": "reload_ack", "request_id": 12, "weapon": Fixture.weapon(30, false, 0.0, 2, 44)})
	check(reload_acks.size() == 1 and session.local_ammo == 13, "ACK de geração antiga não libera uma recarga atual.")
	session._handle_message({"type": "reload_ack", "request_id": 13, "weapon": Fixture.weapon(30, false, 0.0, 3, 44)})
	check(reload_acks.size() == 2 and reload_acks[1][0] == 13 and not reload_acks[1][2]
			and session.local_ammo == 30 and not session.local_reloading,
			"Pedido rejeitado por carregador cheio também confirma o estado para liberar espera local.")
	session.room_code = ""
	check(session.send_reload() == -1 and session._reload_request_serial == 0,
			"Fora de sala, recarregar não cria um pedido pendente.")
	session._reload_request_serial = 9
	session.leave_room()
	check(session.local_ammo == 30 and not session.local_reloading and session.local_reload_remaining == 0.0
			and session.local_weapon_generation == 0 and session.local_weapon_sequence == -1
			and session._reload_request_serial == 0,
			"Sair da sala remove estado de arma da conexão anterior.")
