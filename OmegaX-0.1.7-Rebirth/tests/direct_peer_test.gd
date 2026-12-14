extends SceneTree
## Orquestração ENet e regras reais, com entrega de mensagens simulada (sem sockets).

const Direct = preload("res://network/direct_peer.gd")
const Catalog = preload("res://scripts/item_catalog_011.gd")

class SimulatedPeer:
	extends "res://network/direct_peer.gd"
	var clock := 100.0
	var output: Dictionary = {}
	var disconnected: Array = []
	var defer_local := false

	func _now() -> float:
		return clock

	func _send_to_peer(peer_id: int, message: Dictionary, reliable: bool) -> void:
		if defer_local and peer_id == 1:
			super._send_to_peer(peer_id, message, reliable)
			return
		if not output.has(peer_id):
			output[peer_id] = []
		output[peer_id].append({"message": message.duplicate(true), "reliable": reliable})

	func _disconnect_peer(peer_id: int) -> void:
		disconnected.append(peer_id)


var checks := 0
var failures := 0
var delivered: Array = []


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func host() -> SimulatedPeer:
	var peer := SimulatedPeer.new()
	peer.local_profile = {"nick": "TestHost", "profile_id": "test_host"}
	root.add_child(peer)
	peer.set_process(false)
	peer.active = true
	peer.host_mode = true
	peer._joined = true
	peer._initialize_host_rules()
	peer._rules.configure(func(_x: float, _z: float): return 0.0)
	peer._world_ready = true
	peer._receive_action(1, {"type": "start_match"})
	finish_loading(peer)
	return peer


# 0.1.7: depois de start_match a sala só libera o jogo quando todos os
# membros confirmam o mapa carregado (barreira de carregamento).
func finish_loading(peer: SimulatedPeer) -> void:
	if not peer._stage_ready:
		peer._zombie_height = func(_x: float, _z: float): return 0.0
		peer.configure_stage_world(16, [])
	for member in peer._loading_peers.keys():
		peer._receive_action(int(member), {"type": "world_ready", "load_token": peer._match_id})


func join(peer: SimulatedPeer, peer_id: int, version: String = Direct.VERSION) -> void:
	peer._peer_connected(peer_id)
	peer._receive_action(peer_id, {"type": "hello", "version": version, "profile": {"nick": "TestGuest%d" % peer_id, "profile_id": "test_%d" % peer_id}})


func actor(peer: SimulatedPeer, peer_id: int) -> Dictionary:
	return peer._rules.get_state(int(peer._peer_to_actor[peer_id]))


func last(peer: SimulatedPeer, peer_id: int) -> Dictionary:
	return peer.output[peer_id].back().message


func run() -> void:
	_test_input_and_capacity()
	_test_handshake_and_protocol()
	_test_movement_and_equipment()
	_test_combat_and_respawn()
	_test_melee_and_blocking()
	_test_leave_and_limits()
	_test_snapshot_order()
	await _test_local_deferred_ack()
	await process_frame
	print("IP/VPN ENet: ", checks - failures, "/", checks, " verificações aprovadas (sem sockets).")
	quit(1 if failures > 0 else 0)


func _test_input_and_capacity() -> void:
	for address in ["100.64.2.5", "192.168.1.20", "10.0.0.2", "fd7a:115c:a1e0::1", "host-vpn.local"]:
		check(Direct.valid_address(address), "IP ou DNS válido: " + address)
	for address in ["", "ws://10.0.0.1", "https://host", "10.0.0.1/play", "100.64.0.1:7000", "a b", "x@host", "bad..host"]:
		check(not Direct.valid_address(address), "Endereço inválido é recusado: " + address)
	var peer := host()
	check(peer._peer_to_actor[1] == 2 and actor(peer, 1).id == 2, "O anfitrião de rede1 tem um ator válido sem alterar as regras compartilhadas.")
	check(peer._joined_message(1).peer_id == 1 and peer._states()[0].id == 1,
			"O cliente recebe IDs reais da rede, incluindo o anfitrião1.")
	for id in range(11, 42):
		join(peer, id)
	check(peer._peer_to_actor.size() == 32 and peer._states().size() == 32, "Anfitrião e 31 convidados ocupam as 32 vagas.")
	join(peer, 42)
	check(peer._peer_to_actor.size() == 32 and last(peer, 42).message.contains("cheia"), "O 33º jogador recebe sala cheia e não ganha ator.")
	check(peer._joined_message(11).count == 32, "Entrada divulga a contagem total, incluindo o anfitrião.")
	peer.stop()
	peer.queue_free()


func _test_handshake_and_protocol() -> void:
	var peer := host()
	peer._world_ready = false
	peer.match_started = false
	join(peer, 20)
	check(peer._peer_to_actor.has(20) and not peer._pending_peers.has(20), "Convidado entra no lobby antes do carregamento do mapa.")
	var initial_ammo := int(actor(peer, 20).ammo)
	peer._receive_action(20, {"type": "shot", "direction": [0, 0, -1], "sequence": 1, "generation": 0})
	check(int(actor(peer, 20).ammo) == initial_ammo, "A autoridade recusa combate enquanto todos aguardam no lobby.")
	peer._world_ready = true
	peer._receive_action(1, {"type": "start_match"})
	finish_loading(peer)
	check(peer.match_started, "O início exige a ação explícita do anfitrião.")
	var joined_packet: Dictionary = peer.output[20][0].message
	check(joined_packet.type == "joined" and joined_packet.peer_id == 20 and joined_packet.states.size() == 2,
			"Resposta de entrada segue o contrato usado pelo cliente online.")
	check(joined_packet.weapon.weapon_id == "rifle" and joined_packet.weapon.ammo == 30, "Entrada entrega o carregador autoritativo inicial.")
	join(peer, 21, "0.0.4")
	check(not peer._peer_to_actor.has(21) and last(peer, 21).type == "error" and last(peer, 21).message.contains("revisão"), "Versão incompatível é recusada antes de ocupar vaga.")
	peer._receive_action(999, {"type": "shot", "direction": [0, 0, -1], "sequence": 1, "generation": 0})
	check(not peer._peer_to_actor.has(999), "Uma ação sem handshake nunca cria jogador.")
	peer.queue_free()


func _test_movement_and_equipment() -> void:
	var peer := host()
	join(peer, 40)
	var state: Dictionary = actor(peer, 40)
	# Desde 0.1.1 só se equipa o que existe no inventário autoritativo.
	var bag: RefCounted = peer._stage.inventories[int(peer._peer_to_actor[40])]
	var free_slot := 0
	while free_slot < bag.slots.size() and not (bag.slots[free_slot] as Dictionary).is_empty(): free_slot += 1
	bag.slots[mini(free_slot, bag.slots.size() - 1)] = Catalog.make_stack("smg", 1)
	var original: Vector3 = state.position
	peer.clock += .2
	peer._receive_action(40, {"type": "move", "p": [original.x + .5, original.y, original.z], "yaw": .4,
			"pitch": .3, "aiming": true, "motion": 1, "generation": 0})
	check(state.position.x == original.x + .5 and is_equal_approx(float(state.pitch), .3) and state.aiming,
			"Movimento válido sincroniza posição, inclinação e mira.")
	peer._receive_action(40, {"type": "move", "p": [100, 0, 100], "yaw": 0, "pitch": 0, "motion": 1, "generation": 0})
	check(state.position.x == original.x + .5, "Teleportes são rejeitados pelo mesmo domínio autoritativo.")
	peer._receive_action(40, {"type": "equip", "weapon_id": "smg", "revision": 2})
	check(last(peer, 40).weapon.weapon_id == "smg" and last(peer, 40).weapon.ammo == 35,
			"Equipar SMG informa sua munição e revisão ao dono.")
	check(last(peer, 40).weapon.equip_revision == 2, "A revisão solicitada é confirmada pelo servidor.")
	peer._receive_action(40, {"type": "equip", "weapon_id": "rifle", "revision": 1})
	check(state.weapon_id == "smg" and int(state.equip_revision) == 2, "Equipamento antigo não desfaz uma troca recente.")
	peer._receive_action(40, {"type": "equip", "weapon_id": "invalid", "revision": 3})
	check(state.weapon_id == "smg" and int(state.equip_revision) == 2, "Arma desconhecida não ganha revisão válida.")
	state.ammo = 12
	state.magazines.smg = 12
	peer._receive_action(40, {"type": "reload", "request_id": 44, "generation": 0})
	check(last(peer, 40).type == "reload_ack" and last(peer, 40).request_id == 44 and last(peer, 40).weapon.reloading,
			"Recarga confirma o nonce e o estado autoritativo sem exigir WebSocket.")
	peer._receive_action(40, {"type": "equip", "weapon_id": "rifle", "revision": 3})
	check(not last(peer, 40).weapon.reloading and state.magazines.smg == 12, "Trocar cancela recarga sem preencher o pente anterior.")
	peer._receive_action(40, {"type": "equip", "weapon_id": "smg", "revision": 4})
	check(state.ammo == 12, "Reequipar conserva o carregador da arma.")
	peer._send_weapon(40, true)
	check(peer.output[40].back().reliable, "Munição/recarga percorrem o canal confiável.")
	# 0.1.5+: vida/arma/respawn seguem confiáveis e só quando mudam; posições
	# vão no fluxo binário de pose, cujo RPC é não confiável e ordenado.
	state.health = 77
	peer._broadcast_snapshot()
	var native: Dictionary = peer.output[1].back()
	var pose_rpc: Dictionary = ((Direct as Script).get_rpc_config() as Dictionary).get(&"_server_pose", {})
	check(native.message.type in ["snapshot", "weapon"] and native.reliable and int(pose_rpc.get("transfer_mode", -1)) == MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED,
			"Snapshots periódicos usam entrega não confiável ordenada para evitar filas.")
	peer.queue_free()


func _test_combat_and_respawn() -> void:
	var peer := host()
	join(peer, 80)
	var shooter: Dictionary = actor(peer, 1)
	var victim: Dictionary = actor(peer, 80)
	shooter.position = Vector3(0, .05, 0)
	victim.position = Vector3(0, .05, -5)
	victim.protected_until = 0.0
	for shot in 4:
		peer.clock += .4
		peer._receive_action(1, {"type": "shot", "direction": [0, 0, -1], "sequence": shot + 1, "generation": 0})
	check(not victim.alive and victim.health == 0, "Quatro tiros de rifle causam morte no servidor do anfitrião.")
	check(shooter.ammo == 26, "O servidor desconta a munição do próprio anfitrião.")
	var event: Dictionary = last(peer, 80).event
	check(event.shooter == 1 and event.target == 80 and event.hits[0].target == 80,
			"Eventos convertem atirador, vítima e pellets para IDs reais da rede.")
	check(event.origin is Array and event.end is Array and event.damage == 25, "Eventos seguem o formato de efeitos/dano do cliente existente.")
	var before := int(victim.ammo)
	peer._receive_action(80, {"type": "shot", "direction": [0, 0, 1], "sequence": 1, "generation": 0})
	check(victim.ammo == before, "Jogador morto não dispara.")
	peer.clock += 3.1
	peer._process(.11)
	check(not victim.alive, "Expirar o intervalo não ressuscita o jogador automaticamente.")
	peer._receive_action(80, {"type": "respawn"})
	check(victim.alive and victim.health == 100 and victim.generation == 1, "Pedido explícito após três segundos restaura vida com nova geração.")
	check(victim.ammo == 30, "Respawn recompõe o pente do jogador que morreu.")
	peer._receive_action(80, {"type": "reload", "request_id": 90, "generation": 0})
	check(not last(peer, 80).weapon.reloading and last(peer, 80).weapon.generation == 1,
			"Recarga de uma vida anterior recebe o estado atual sem iniciar ação.")
	peer.queue_free()


func _test_melee_and_blocking() -> void:
	var peer := host()
	join(peer, 99)
	var shooter: Dictionary = actor(peer, 1)
	var victim: Dictionary = actor(peer, 99)
	shooter.position = Vector3(0, .05, 0)
	victim.position = Vector3(0, .05, -1.2)
	victim.yaw = PI # de frente para o atacante (sem bônus pelas costas)
	victim.protected_until = 0.0
	peer._receive_action(1, {"type": "equip", "weapon_id": "melee", "revision": 1})
	peer._receive_action(1, {"type": "melee", "direction": [0, 0, -1], "sequence": 1, "generation": 0})
	check(victim.health == 60 and last(peer, 99).event.melee, "Faca tem animação/evento próprios e causa40 de dano.")
	peer._receive_action(1, {"type": "melee", "direction": [0, 0, -1], "sequence": 2, "generation": 0})
	check(victim.health == 60, "Repetir melee antes do intervalo não causa dano extra.")
	peer.clock += .8
	peer._rules.configure(func(_x: float, _z: float): return 0.0, func(_from: Vector3, _to: Vector3): return .1)
	peer._receive_action(1, {"type": "melee", "direction": [0, 0, -1], "sequence": 3, "generation": 0})
	check(victim.health == 60, "Uma cobertura bloqueia o golpe corpo a corpo.")
	peer._tree_positions = PackedVector3Array([Vector3(0, 0, -2)])
	peer._tree_scales = PackedFloat32Array([1.0])
	peer._index_tree_colliders()
	check(peer._blocked_distance(Vector3(0, 1, 0), Vector3(0, 1, -20)) < 2.0,
			"O raycast analítico inclui troncos além do pool físico do cliente.")
	peer.release_world()
	check(not peer._world_ready and peer._terrain == null and peer._tree_positions.is_empty(),
			"Desmontar o mapa solta referências físicas e suspende o combate.")
	peer.clock += .8
	peer._receive_action(1, {"type": "melee", "direction": [0, 0, -1], "sequence": 4, "generation": 0})
	check(victim.health == 60, "Nenhum dano é processado durante troca de cena sem mapa.")
	peer.queue_free()


func _test_leave_and_limits() -> void:
	var peer := host()
	join(peer, 101)
	peer._receive_action(101, {"type": "leave"})
	check(peer.disconnected.has(101) and peer._states().size() == 1, "Saída remove o convidado e libera a vaga.")
	peer._peer_connected(102)
	peer.clock += Direct.HELLO_TIMEOUT + 1.0
	peer._process(.1)
	check(peer.disconnected.has(102) and not peer._pending_peers.has(102), "Conexão sem handshake expira sem ocupar uma vaga permanentemente.")
	var accepted := 0
	for index in 60:
		if peer._take_budget(555, peer.clock):
			accepted += 1
	check(accepted == 40, "Orçamento bloqueia rajadas de mensagens além do limite.")
	peer.clock += 1.0
	check(peer._take_budget(555, peer.clock), "O orçamento se recupera sem desconectar o jogador normal.")
	peer.stop()
	check(not peer.active and not peer.host_mode and peer._peer_to_actor.is_empty(), "Encerrar sala solta atores, rede e estado do anfitrião.")
	peer.queue_free()


func _test_snapshot_order() -> void:
	var peer := host()
	delivered.clear()
	peer.message_received.connect(func(message: Dictionary): delivered.append(message))
	peer._accept_server_message({"type": "snapshot", "snapshot_seq": 10, "states": [{"generation": 1}]})
	peer._accept_server_message({"type": "snapshot", "snapshot_seq": 9, "states": [{"generation": 0}]})
	check(delivered.size() == 1 and delivered[0].states[0].generation == 1,
			"Pacote confiável antigo não desfaz snapshot novo de outro canal ou respawn.")
	peer._accept_server_message({"type": "snapshot", "snapshot_seq": 10, "states": []})
	check(delivered.size() == 1, "Snapshot duplicado também é descartado.")
	peer._accept_server_message({"type": "weapon", "weapon": {"ammo": 30}})
	check(delivered.size() == 2, "A sequência de snapshots não bloqueia confirmações de arma confiáveis.")
	peer._accept_server_message({"type": "snapshot", "snapshot_seq": 11, "states": []})
	check(delivered.size() == 3, "Próximo snapshot válido continua normalmente.")
	peer.stop()
	check(peer._last_snapshot_sequence == -1, "Entrar noutra sala reinicia a sequência de entrega.")
	peer.queue_free()


func _test_local_deferred_ack() -> void:
	var peer := host()
	peer.defer_local = true
	# A barreira de carregamento já enfileirou a primeira pose compacta; o
	# contrato aqui é só a ordem dos ACKs locais.
	await process_frame
	delivered.clear()
	peer.message_received.connect(func(message: Dictionary):
		if str(message.get("type", "")) == "reload_ack": delivered.append(message))
	peer._send_to_peer(1, {"type": "reload_ack", "request_id": 8}, true)
	check(delivered.is_empty(), "ACK local não chega antes de send_reload retornar o nonce.")
	await process_frame
	check(delivered.size() == 1 and delivered[0].request_id == 8, "ACK local é entregue no ciclo seguinte.")
	peer._send_to_peer(1, {"type": "reload_ack", "request_id": 9}, true)
	peer.stop()
	await process_frame
	check(delivered.size() == 1, "Cancelar descarta mensagens locais já enfileiradas da conexão anterior.")
	peer.queue_free()
