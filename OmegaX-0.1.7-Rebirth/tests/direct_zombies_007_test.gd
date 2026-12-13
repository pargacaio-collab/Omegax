extends SceneTree
## Autoridade cooperativa com transporte simulado e os mesmos handlers de RPC.
const Direct = preload("res://network/direct_peer.gd")
const Items = preload("res://scripts/item_catalog_011.gd")
class SimulatedPeer:
	extends "res://network/direct_peer.gd"
	var clock := 100.0
	var output: Dictionary = {}
	func _now() -> float:
		return clock
	func _send_to_peer(id: int, message: Dictionary, reliable: bool) -> void:
		if not output.has(id): output[id] = []
		output[id].append({"message": message.duplicate(true), "reliable": reliable})

var checks := 0
var failures := 0
var delivered: Array = []

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func host() -> SimulatedPeer:
	var peer := SimulatedPeer.new()
	peer.local_profile = {"nick": "CoopHost", "profile_id": "coop_host"}
	root.add_child(peer)
	peer.set_process(false)
	peer.active = true
	peer.host_mode = true
	peer.game_mode = "zombies"
	peer._initialize_host_rules()
	peer._rules.configure(func(_x: float, _z: float): return 0.0)
	peer._zombies.configure(func(_x: float, _z: float): return 0.0)
	peer._world_ready = true
	peer._zombie_height = func(_x: float, _z: float) -> float: return 0.0
	peer.configure_stage_world(7, [])
	peer._receive_action(1, {"type": "start_match"})
	# 0.1.6+: barreira de carregamento; o anfitrião confirma o mundo pronto.
	peer._receive_action(1, {"type": "world_ready", "load_token": peer._match_id})
	return peer

func actor(peer: SimulatedPeer, id: int) -> Dictionary:
	return peer._rules.get_state(int(peer._peer_to_actor[id]))

func messages(peer: SimulatedPeer, id: int, type: String) -> Array:
	var result: Array = []
	for packet in peer.output.get(id, []):
		if str(packet.message.type) == type: result.append(packet.message)
	return result

func run() -> void:
	var peer := host()
	peer._peer_connected(20)
	peer._receive_action(20, {"type": "hello", "version": Direct.VERSION, "profile": {"nick": "CoopGuest", "profile_id": "coop_guest"}})
	var entry: Dictionary = messages(peer, 20, "joined")[0]
	check(entry.game_mode == "zombies" and entry.zombie_snapshot.mode == "zombies", "O convidado recebe a modalidade real do anfitrião.")
	check(entry.zombie_snapshot.has("sequence"), "Entrada fornece snapshot inicial ordenável dos NPCs.")
	check(not peer._rules.friendly_fire, "Horda cooperativa desativa dano entre amigos.")
	actor(peer, 1).position = Vector3.ZERO
	actor(peer, 20).position = Vector3(0, 0, -6)
	actor(peer, 20).protected_until = 0.0
	peer._zombies._started = true
	peer._zombies._spawn(Vector3(0, 0, -3), peer.clock, 0)
	for shot in range(1, 4):
		peer.clock += .4
		peer._receive_action(1, {"type": "shot", "direction": [0, -0.15, -1], "sequence": shot, "generation": 0})
	check(actor(peer, 1).ammo == 27, "Tiros contra zumbi consomem uma única bala cada, no servidor.")
	check(actor(peer, 20).health == 100, "Cooperativo não fere o amigo atrás do zumbi.")
	check(peer._zombies.kills == 1 and peer._zombies.alive_count() == 0, "Três tiros matam uma única vez o zumbi de sessenta de vida.")
	var events: Array = messages(peer, 20, "zombie_event")
	check(events.size() == 3 and events.back().event.killed and events.back().event.kind == "death", "Dano e morte enviam eventos de sangue confiáveis a todos os colegas.")
	check(events[0].event.shooter == 1 and events[0].event.zombie_id == 1, "Evento mantém IDs de atirador e zumbi sem confundir atores de jogadores.")
	check(messages(peer, 1, "zombie_event").size() == 3, "O próprio anfitrião recebe os mesmos eventos visuais.")
	var shot_event: Dictionary = messages(peer, 20, "shot").back().event
	check(shot_event.damage == 10 and shot_event.zombie_hits.size() == 1, "Confirmação normal de tiro inclui dano e morte do NPC para o marcador de acerto.")
	peer._receive_action(1, {"type": "shot", "direction": [0, -0.15, -1], "sequence": 3, "generation": 0})
	check(actor(peer, 1).ammo == 27 and messages(peer, 20, "zombie_event").size() == 3, "Sequência repetida não consome munição nem repete dano de NPC.")
	peer._zombies.enemies.clear()
	peer._zombies._spawn(Vector3(0, 0, -5), peer.clock, 0)
	peer.clock += 2.0
	# Com o palco de itens, só se equipa arma que está no inventário real.
	var host_actor := int(peer._peer_to_actor[1])
	peer._stage.inventories[host_actor].slots[3] = Items.make_stack("shotgun")
	peer._stage.inventories[host_actor].slots[3].magazine = 6
	peer._receive_action(1, {"type": "stage_action", "action": {"type": "select", "slot": 3}})
	peer._receive_action(1, {"type": "shot", "direction": [0, -0.15, -1], "sequence": 5, "generation": 0})
	check(peer._zombies.alive_count() == 0 and actor(peer, 1).ammo == 5, "Escopeta aplica seus pellets completos ao NPC sem descontar um cartucho por pellet.")
	peer._zombies.enemies.clear()
	peer._zombies._spawn(Vector3(0, 0, -1), peer.clock - 2.0, 0)
	peer.clock += 2.0
	peer._tick_zombies(.1, peer.clock)
	check(actor(peer, 1).health < 100 and actor(peer, 20).health == 100, "IA escolhe o jogador próximo e aplica dano autoritativo ao ID correto.")
	var zombie_packet: Dictionary = messages(peer, 20, "zombies").back()
	check(zombie_packet.snapshot.enemies.size() == 1 and zombie_packet.snapshot.sequence == zombie_packet.zombie_seq, "Snapshot dos inimigos mantém sequência própria e população real.")
	check(peer.output[20].back().reliable == false, "Movimentos periódicos dos inimigos usam snapshots leves não confiáveis ordenados.")
	peer.message_received.connect(func(message: Dictionary): delivered.append(message))
	peer._accept_server_message({"type": "zombies", "zombie_seq": 9, "snapshot": {"wave": 2}})
	peer._accept_server_message({"type": "zombies", "zombie_seq": 8, "snapshot": {"wave": 1}})
	check(delivered.size() == 1 and delivered[0].snapshot.wave == 2, "Snapshot antigo não reverte uma onda nova.")
	peer._accept_server_message({"type": "snapshot", "snapshot_seq": 99, "states": []})
	check(delivered.size() == 2, "Fluxo de NPCs não bloqueia snapshots de jogadores.")
	peer._accept_server_message({"type": "joined", "snapshot_seq": 100, "game_mode": "zombies",
			"zombie_snapshot": {"sequence": 15, "wave": 3}})
	peer._accept_server_message({"type": "zombies", "zombie_seq": 14, "snapshot": {"wave": 2}})
	check(delivered.size() == 3 and peer._last_zombie_sequence == 15,
			"Snapshot atrasado de outro canal não desfaz o estado recebido ao entrar na sala.")
	peer._accept_server_message({"type": "zombies", "zombie_seq": 16, "snapshot": {"wave": 3}})
	check(delivered.size() == 4, "O próximo estado de zumbis é recebido normalmente depois da entrada.")

	var floor_node := Node3D.new()
	root.add_child(floor_node)
	peer._terrain = floor_node
	peer.configure_zombies("explore", [Vector3(10, 0, 10)], func(_x: float, _z: float): return .97)
	peer._tick_zombies(.1, peer.clock + .1)
	check(peer._zombies.snapshot().enemies.size() == 8, "Voltar à exploração usa zumbis ambientais perto dos pontos informados.")
	check(absf(peer._zombies.snapshot().enemies[0].position[1] - .99) < .0001, "NPCs usam altura de piso da construção quando há callback próprio.")
	check(peer._rules.friendly_fire, "Exploração recupera combate PvP.")
	peer.release_world()
	check(not peer._zombie_height.is_valid(), "Ao liberar a cena nenhuma callback de construção fica pendurada.")
	peer.stop()
	check(peer._zombies.enemies.is_empty() and not peer.active, "Encerrar sala libera também a simulação dos zumbis.")
	floor_node.queue_free()
	peer.queue_free()
	await process_frame
	print("Coop zumbis 0.0.9: ", checks - failures, "/", checks, " verificações aprovadas (sem sockets).")
	quit(1 if failures > 0 else 0)
