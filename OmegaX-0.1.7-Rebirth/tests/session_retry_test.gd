extends SceneTree
## Falhas de transporte e relógio simulados; nenhuma conexão de rede é aberta.

class RetrySession:
	extends "res://network/session.gd"
	var clock := 1000.0
	var attempts := 0
	var opening_error: Error = ERR_CANT_CONNECT
	var intents: Array = []

	func _ready() -> void:
		set_process(false)
		service_url = "wss://example.invalid/play"


	func _now() -> float:
		return clock


	func _open_connection() -> Error:
		attempts += 1
		intents.append([_pending_action, _pending_code])
		return opening_error


var checks := 0
var failures := 0
var notices: Array = []
var statuses: Array = []


func _initialize() -> void:
	call_deferred("run")


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func session() -> RetrySession:
	var client := RetrySession.new()
	root.add_child(client)
	client.room_left.connect(func(reason: String): notices.append(reason))
	client.connection_status.connect(func(message: String): statuses.append(message))
	return client


func joined(client: RetrySession) -> void:
	client._handle_message({"type": "joined", "peer_id": 8, "room_code": "PUBLIC", "count": 1, "features_009": true, "features_011": true, "features_012": true, "version": client.ONLINE_PROTOCOL,
			"states": [{"id": 8, "position": [0.0, 0.05, 0.0], "yaw": 0.0,
			"pitch": 0.0, "health": 100, "alive": true, "generation": 0,
			"motion": 0, "weapon_id": "rifle", "aiming": false}]})


func run() -> void:
	_test_backoff_and_deadline()
	_test_cancel_and_replacement()
	_test_backend_errors_and_join()
	_test_invalid_configuration()
	await process_frame
	print("Reconexão inicial: ", checks - failures, "/", checks, " verificações aprovadas (sem sockets).")
	quit(1 if failures > 0 else 0)


func _test_backoff_and_deadline() -> void:
	notices.clear()
	var client := session()
	check(client.connect_and_join("ab1234") == OK, "Falha de transporte inicial continua como operação pendente.")
	check(client.attempts == 1 and client._initial_connecting and not client.is_in_room(),
			"A primeira falha não inventa sala nem encerra o lobby.")
	check(notices.is_empty(), "Falhas transitórias antes da entrada não emitem saída da sala.")
	var expected_delays := [0.8, 1.6, 3.0, 6.0, 10.0, 10.0]
	for delay in expected_delays:
		var before: int = client.attempts
		check(is_equal_approx(client._retry_at - client.clock, float(delay)),
				"O recuo respeita %.1f s, limitado a dez segundos." % delay)
		client.clock = client._retry_at - 0.001
		client._process(0.0)
		check(client.attempts == before, "Nenhuma tentativa acontece antes do prazo.")
		client.clock += 0.001
		client._process(0.0)
		check(client.attempts == before + 1, "Uma única tentativa acontece no prazo agendado.")
	check(client.intents.all(func(intent: Array): return intent == ["join", "AB1234"]),
			"Reconectar preserva a operação e o código normalizado, sem criar outra sala.")
	check(client._started == 1000.0, "Tentativas não reiniciam o prazo total de noventa segundos.")
	client.clock = client._started + 89.8
	client._connection_failed("Rede indisponível.")
	check(is_equal_approx(client._retry_at, client._started + 90.0), "O último recuo não ultrapassa o limite total.")
	var last_attempts: int = client.attempts
	client.clock = client._started + 90.0
	client._process(0.0)
	check(not client._initial_connecting and client._retry_at < 0.0 and notices.size() == 1,
			"Noventa segundos encerram a operação e notificam o usuário uma vez.")
	check(notices[0].contains("demorou"), "O prazo esgotado produz mensagem compreensível.")
	client.clock += 1000.0
	client._process(0.0)
	check(client.attempts == last_attempts and notices.size() == 1, "Nenhuma tentativa ou aviso continua após o prazo.")
	client.queue_free()


func _test_cancel_and_replacement() -> void:
	notices.clear()
	var client := session()
	client.connect_public()
	check(client._pending_action == "public" and client._retry_at > 0.0, "Entrada pública também pode aguardar o despertar do servidor.")
	var initial_attempts: int = client.attempts
	client.leave_room()
	check(not client._initial_connecting and client._retry_at < 0.0 and client._pending_action.is_empty(),
			"Cancelar, voltar ou jogar solo limpa a operação e a tentativa agendada.")
	client.clock += 100.0
	client._process(0.0)
	check(client.attempts == initial_attempts, "Uma tentativa cancelada não ressuscita ao passar seu prazo.")
	check(notices.size() == 1, "Cancelar uma tentativa pendente libera o lobby uma única vez.")
	client.connect_and_create()
	check(client._pending_action == "create" and client._retry_count == 1,
			"Um novo pedido começa com seu próprio recuo inicial.")
	check(client._started == client.clock, "O novo pedido recebe um novo prazo total.")
	client.leave_room()
	client.queue_free()


func _test_backend_errors_and_join() -> void:
	for reason in ["Sala cheia: máximo de 32 jogadores.", "Atualize o jogo para a versão 0.1.1.", "Sala não encontrada. Confira o código."]:
		notices.clear()
		var client := session()
		client.connect_and_create()
		client._handle_message({"type": "error", "message": reason})
		var count: int = client.attempts
		client.clock += 20.0
		client._process(0.0)
		check(client.attempts == count and not client._initial_connecting and client._retry_at < 0.0,
				"Resposta explícita do servidor nunca provoca nova tentativa: " + reason)
		check(notices == [reason], "O motivo enviado pelo servidor é preservado.")
		client.queue_free()
	notices.clear()
	var client := session()
	client.connect_public()
	joined(client)
	check(client.is_in_room() and not client._initial_connecting and client._retry_at < 0.0,
			"Entrar cancela qualquer tentativa inicial já agendada.")
	client.clock += 100.0
	client._process(0.0)
	check(client.is_in_room(), "O prazo de entrada não derruba uma sala que já está conectada.")
	client._connection_failed("Conexão perdida.")
	check(not client.is_in_room() and notices == ["Conexão perdida."] and client._retry_at < 0.0,
			"Perder uma conexão de jogo mantém a saída normal, sem criar outra sala automaticamente.")
	client.queue_free()


func _test_invalid_configuration() -> void:
	var client := session()
	client.service_url = ""
	check(client.connect_and_create() == ERR_UNCONFIGURED and client.attempts == 0,
			"Serviço não configurado falha imediatamente, sem abrir ou reagendar socket.")
	client.service_url = "wss://"
	check(client.connect_and_create() == ERR_INVALID_PARAMETER and client.attempts == 0,
			"URL sem host falha imediatamente.")
	client.service_url = "wss://bad host/play"
	check(client.connect_and_create() == ERR_INVALID_PARAMETER and client.attempts == 0,
			"Configuração com espaço no endereço não aguarda noventa segundos.")
	client.service_url = "wss://example.invalid/play"
	client.opening_error = ERR_INVALID_PARAMETER
	check(client.connect_and_create() == ERR_INVALID_PARAMETER and client._retry_at < 0.0 and not client._initial_connecting,
			"Erro de parâmetro do próprio WebSocketPeer é fatal em vez de repetido.")
	client.opening_error = OK
	client.connect_and_create()
	client.clock += 90.0
	client._process(0.0)
	check(not client._initial_connecting and client._retry_at < 0.0,
			"Handshake pendurado respeita o mesmo prazo, mesmo sem eventos de falha.")
	client.queue_free()
