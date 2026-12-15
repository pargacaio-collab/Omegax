extends SceneTree
## Contrato cliente/serviço, reconciliação de armas e UI sem abrir sockets.
var checks := 0
var failures := 0
var session: Node
var acknowledgements: Array = []
var shots: Array = []

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func weapon(id: String, revision: int, generation: int, sequence: int, ammo: int) -> Dictionary:
	return {"weapon_id": id, "equip_revision": revision, "generation": generation,
		"sequence": sequence, "ammo": ammo, "reloading": false, "remaining": 0.0,
		"magazines": WeaponCatalog.default_magazines()}

func actor(id: int, generation: int = 0) -> Dictionary:
	return {"id": id, "position": [1.25, 0.5, -2.0], "yaw": 1.0, "pitch": .35,
		"health": 100, "alive": true, "motion": 2, "generation": generation,
		"weapon_id": "sniper", "aiming": true}

func run() -> void:
	session = root.get_node("Session")
	session.leave_room()
	var previous_url: String = session.service_url
	session.service_url = ""
	check(session.connect_and_create() == ERR_UNCONFIGURED and not session.is_in_room(), "Sem hospedagem real, criar sala informa pendência e não inventa sala online.")
	check(session.connect_public() == ERR_UNCONFIGURED and session.peer_id == 0, "Sala pública depende do serviço real, sem host local oculto.")
	check(session.connect_and_join("ABC") == ERR_INVALID_PARAMETER, "Código curto inválido falha antes da conexão.")
	check(session.connect_and_join("AB!234") == ERR_INVALID_PARAMETER, "Código aceita apenas letras e números.")
	check(session.send_equip("rifle") == -1 and session.send_reload() == -1, "Ações fora da sala não criam pedidos pendentes.")
	session.reload_acknowledged.connect(func(id: int, _ammo: int, _reloading: bool, _remaining: float): acknowledgements.append(id))
	session.shot_received.connect(func(event: Dictionary): shots.append(event))
	session._handle_message({"type": "joined", "room_code": "AB1234", "peer_id": 12, "count": 2,
		"states": [actor(12), actor(13)], "weapon": weapon("rifle", 0, 0, -1, 30)})
	check(session.peer_id == 12 and session.is_in_room() and session.player_count == 2, "Entrada aplica identidade e contagem do servidor.")
	check(session.last_states[13].position == Vector3(1.25, .5, -2) and session.last_states[13].aiming, "JSON reconstrói posição, pitch, animação e ADS remoto.")
	check(session.last_states[13].weapon_id == "sniper" and session.last_states[13].motion == 2, "Snapshot inclui arma equipada e animação de corrida.")
	session._handle_message({"type": "snapshot", "owner": 13, "states": [actor(12), actor(13)]})
	check(session.room_owner == 13, "Snapshot transfere a autoridade de iniciar para um membro existente.")
	session._handle_message({"type": "snapshot", "owner": 999, "states": [actor(12), actor(13)]})
	check(session.room_owner == 13, "Um ID ausente da sala não pode receber autoridade pelo snapshot.")
	var first: int = session.send_equip("sniper")
	var second: int = session.send_equip("rifle")
	check(first > 0 and second > first, "Trocas rápidas geram revisões estritamente crescentes.")
	session._handle_message({"type": "weapon", "weapon": weapon("rifle", second, 0, 4, 26)})
	session._handle_message({"type": "weapon", "weapon": weapon("sniper", first, 0, 3, 5)})
	check(session.local_weapon_id == "rifle" and session.local_ammo == 26, "ACK atrasado da arma anterior não restaura equipamento antigo.")
	session._handle_message({"type": "weapon", "weapon": weapon("rifle", second, 0, 2, 28)})
	check(session.local_ammo == 26 and session.local_weapon_sequence == 4, "ACK anterior não devolve disparos gastos.")
	session._handle_message({"type": "snapshot", "states": [actor(12, 1)], "weapon": weapon("rifle", second, 1, 0, 30)})
	session._handle_message({"type": "reload_ack", "request_id": 8, "weapon": weapon("rifle", second, 0, 5, 10)})
	check(session.local_generation == 1 and session.local_ammo == 30 and acknowledgements.is_empty(), "ACK da vida anterior não libera recarga depois de respawn.")
	session._handle_message({"type": "reload_ack", "request_id": 9, "weapon": weapon("rifle", second, 1, 0, 30)})
	check(acknowledgements == [9], "Confirmação de recarga válida identifica o pedido.")
	session._handle_message({"type": "shot", "event": {"shooter": 13, "origin": [0, 1, 0], "end": [0, 1, -20], "normal": [0, 0, 1], "weapon_id": "sniper", "hit": true}})
	check(shots.size() == 1 and shots[0].origin == Vector3(0, 1, 0) and shots[0].end == Vector3(0, 1, -20), "Evento de tiro converte vetores para efeitos remotos.")
	var crowded: Array = []
	for id in range(1, 33):
		crowded.append(actor(id))
	session._handle_message({"type": "snapshot", "states": crowded})
	check(session.player_count == 32 and session.last_states.size() == 32, "Cliente aceita snapshot com as 32 vagas válidas.")
	crowded.append(actor(33))
	session._handle_message({"type": "snapshot", "states": crowded})
	check(session.player_count == 32 and session.last_states.size() == 32, "Cliente rejeita o 33º jogador preservando o último estado válido.")
	session._handle_message({"type": "error", "message": "A sala está cheia."})
	check(not session.is_in_room() and session.local_equip_revision == 0 and session.last_states.is_empty(), "Saída/erro limpa arma, revisões e avatares da sessão anterior.")
	session.service_url = previous_url
	var lobby = load("res://scenes/lobby.tscn").instantiate()
	lobby.initial_mode = "online"
	# 0.1.6+: o painel online vive embutido no launcher; a cena solta só redireciona.
	lobby.embedded = true
	root.add_child(lobby)
	await process_frame
	check(lobby.public_button != null and lobby.code_input.max_length <= 24, "Lobby disponibiliza entrada pública e código curto.")
	var fields: Array = lobby.find_children("*", "LineEdit", true, false)
	var visible_fields: Array = fields.filter(func(field: Node): return field.is_visible_in_tree())
	check(visible_fields.size() == 1 and visible_fields[0].name == "RoomCode", "A aba Online exibe apenas código; IP/porta ficam na aba VPN opcional.")
	lobby.queue_free()
	await process_frame
	# O mixer libera o playback OGG fora da thread principal.
	await create_timer(0.4).timeout
	print("Protocolo online 0.0.9: ", checks - failures, "/", checks, " verificações aprovadas (sem rede).")
	quit(1 if failures > 0 else 0)
