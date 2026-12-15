extends SceneTree
## 0.1.9: voltar para a partida depois de uma queda. Relógio e socket simulados; nenhuma rede é aberta.

class ResumeSession:
	extends "res://network/session.gd"
	var clock := 500.0
	var attempts := 0
	var opening_error: Error = ERR_CANT_CONNECT
	var sent: Array = []

	func _ready() -> void:
		set_process(false)
		service_url = "wss://example.invalid/play"

	func _now() -> float:
		return clock

	func _open_connection() -> Error:
		attempts += 1
		return opening_error

	func _send(message: Dictionary) -> void:
		sent.append(message.duplicate(true))


var checks := 0
var failures := 0
var left: Array = []
var statuses: Array = []
var joins := 0
var starts := 0


func _initialize() -> void:
	call_deferred("run")


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)
		print("FAIL ", message)


func session() -> ResumeSession:
	var client := ResumeSession.new()
	root.add_child(client)
	client.room_left.connect(func(reason: String): left.append(reason))
	client.connection_status.connect(func(message: String): statuses.append(message))
	client.room_joined.connect(func(_code: String): joins += 1)
	client.match_started.connect(func(): starts += 1)
	return client


func joined(client: ResumeSession, health := 100, resumed := false) -> void:
	client._handle_message({"type": "joined", "resumed": resumed, "resume_token": "ab".repeat(16), "resume_grace": 60,
			"peer_id": 8, "room_code": "QWERTY", "count": 2, "features_009": true, "features_011": true, "features_012": true,
			"version": client.ONLINE_PROTOCOL, "match_started": true, "game_mode": "battle_royale",
			"states": [{"id": 8, "position": [3.0, 0.05, 4.0], "yaw": 0.0, "pitch": 0.0, "health": health, "alive": true,
			"generation": 0, "motion": 0, "weapon_id": "rifle", "aiming": false}]})


func run() -> void:
	_test_drop_and_resume()
	_test_resume_refused()
	_test_deadline()
	_test_voluntary_leave_never_resumes()
	await process_frame
	print("Session resume 0.1.9: %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)


func _test_drop_and_resume() -> void:
	left.clear(); statuses.clear(); joins = 0; starts = 0
	var client := session()
	client._connect("join", "QWERTY")
	joined(client)
	check(client.match_running and joins == 1 and starts == 1, "Entrou na partida normalmente")
	check(client._resume_token.length() == 32, "Código secreto de volta guardado só em memória")
	client._connection_failed("Conexão perdida.")
	check(client.is_resuming() and client.is_in_room() and client.match_running, "Queda no meio da partida não sai da sala")
	check(left.is_empty(), "Nenhuma volta para o menu durante a tentativa")
	check(statuses.back().begins_with("Conexão perdida. Reconectando"), "Aviso de reconexão aparece")
	check(client._retry_at > client.clock and client._retry_at <= client.clock + 0.6, "Primeira tentativa rápida")
	# Socket abre: hello de volta leva só sala, código secreto e versão.
	client._hello_sent = false
	client.sent.clear()
	client._resuming = true
	var hello := {"type": "hello", "action": "resume", "code": client.room_code, "resume_token": client._resume_token, "version": client.ONLINE_PROTOCOL}
	client._send(hello)
	check(client.sent[0].action == "resume" and client.sent[0].code == "QWERTY" and not client.sent[0].has("profile"), "Pedido de volta não reenvia perfil")
	joined(client, 57, true)
	check(not client.is_resuming() and client.is_in_room(), "Volta aceita encerra a reconexão")
	check(joins == 1 and starts == 1, "Voltar não recarrega o mapa nem reinicia a partida")
	check(int(client.last_states[8].health) == 57, "Estado atual do servidor é aplicado (vida 57)")
	check(statuses.back().begins_with("Conexão restabelecida"), "Aviso de sucesso")
	client.queue_free()


func _test_resume_refused() -> void:
	left.clear()
	var client := session()
	client._connect("join", "QWERTY")
	joined(client)
	client._connection_failed("Conexão perdida.")
	client._handle_message({"type": "resume_failed", "message": "A partida terminou ou o tempo para voltar acabou."})
	check(not client.is_resuming() and not client.is_in_room(), "Volta recusada sai da partida")
	check(left.size() == 1 and "tempo para voltar" in str(left[0]), "Motivo mostrado ao jogador")
	client.queue_free()


func _test_deadline() -> void:
	left.clear()
	var client := session()
	client._connect("join", "QWERTY")
	joined(client)
	client._connection_failed("Conexão perdida.")
	var tries := 0
	while client.is_resuming() and tries < 100:
		client.clock = client._retry_at + 0.01
		client._start_attempt()  # falha ao abrir: agenda a próxima tentativa
		tries += 1
	check(not client.is_resuming() and not client.is_in_room(), "Depois do prazo o jogo desiste")
	check(client.clock <= 500.0 + 56.0, "Prazo do aparelho termina antes do prazo do servidor")
	check(tries >= 10, "Várias tentativas durante o prazo (%d)" % tries)
	check(left.size() == 1, "Uma única volta ao menu")
	client.queue_free()


func _test_voluntary_leave_never_resumes() -> void:
	left.clear()
	var client := session()
	client._connect("join", "QWERTY")
	joined(client)
	client.leave_room("Você saiu.")
	check(not client.is_resuming() and client._resume_token.is_empty(), "Sair pelo menu apaga o código de volta")
	var lobby := session()
	lobby._connect("join", "QWERTY")
	lobby._handle_message({"type": "joined", "resume_token": "cd".repeat(16), "peer_id": 9, "room_code": "QWERTY", "count": 1,
			"features_009": true, "features_011": true, "features_012": true, "version": lobby.ONLINE_PROTOCOL, "match_started": false})
	lobby._connection_failed("Conexão perdida.")
	check(not lobby.is_resuming() and not lobby.is_in_room(), "Queda no lobby (sem partida) não tenta voltar")
	client.queue_free(); lobby.queue_free()
