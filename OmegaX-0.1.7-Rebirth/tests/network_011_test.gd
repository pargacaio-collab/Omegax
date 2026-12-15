extends SceneTree
## Autoridade real ENet sem sockets: slots/escudo/relógio e permissões por jogador.
const Direct = preload("res://network/direct_peer.gd")
const Items = preload("res://scripts/item_catalog_011.gd")
const Clock = preload("res://network/match_clock_011.gd")
class Terrain:
	extends Node3D
	func get_height(_x: float, _z: float) -> float: return 0.0
class Forest:
	extends Node3D
	var _scales := PackedFloat32Array()
	func get_tree_positions() -> PackedVector3Array: return PackedVector3Array()
class HostFixture:
	extends "res://network/direct_peer.gd"
	var clock := 100.0
	var messages: Dictionary = {}
	func _now() -> float: return clock
	func _send_to_peer(id: int, data: Dictionary, _reliable: bool) -> void:
		if not messages.has(id): messages[id] = []
		messages[id].append(data.duplicate(true))
	func _disconnect_peer(_id: int) -> void: pass
var checks := 0
var failures := 0
var host: HostFixture
var terrain: Terrain
var forest: Forest
func _initialize() -> void: call_deferred("run")
func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)
func message(id: int, type: String) -> Dictionary:
	var entries: Array = host.messages.get(id, [])
	for index in range(entries.size() - 1, -1, -1):
		if str(entries[index].get("type", "")) == type: return entries[index]
	return {}
func send(id: int, action: Dictionary, advance := 0.5) -> void:
	host.clock += advance
	host._receive_action(id, {"type": "stage_action", "action": action})
func run() -> void:
	terrain = Terrain.new();forest = Forest.new();root.add_child(terrain);root.add_child(forest)
	host = HostFixture.new();host.local_profile = {"nick": "Host011", "skin": "kuro"};host.game_mode = "explore"
	root.add_child(host);host.set_process(false);host.active = true;host.host_mode = true
	host._initialize_host_rules();host.configure_world(terrain, forest)
	var points: Array = []
	for index in 9: points.append(Vector3.INF)
	points.append(Vector3(0, 0, -2))
	host.configure_stage_world(291, points)
	var actor := int(host._peer_to_actor[1])
	var state: Dictionary = host._rules.get_state(actor)
	var inventory: RefCounted = host._stage.inventories[actor]
	host._receive_action(1, {"type": "start_match"})
	# 0.1.6+: a partida só começa quando todos confirmam o mundo carregado.
	host._receive_action(1, {"type": "world_ready", "load_token": host._match_id})
	check(host.match_started and host._stage_ready and not host._loading_active, "A sala usa a autoridade de itens e partida existente.")
	var joined := host._joined_message(1)
	check(bool(joined.features_011) and str(joined.version) == Direct.VERSION, "Handshake preserva 0.1.1 e exige o protocolo atual.")
	check((joined.stage.inventory as Array).size() == 6, "A entrada entrega seis slots privados.")
	var initial := float(host._match_clock.snapshot(host.clock).hours)
	host.clock += 15.0
	var current: Dictionary = host._match_clock.snapshot(host.clock)
	check(float(current.elapsed) == 15.0 and not is_equal_approx(float(current.hours), initial), "O relógio progride por tempo da autoridade sem depender da interface.")
	host._receive_action(1, {"type": "clock", "hours": 3.0})
	check(is_equal_approx(float(host._match_clock.snapshot(host.clock).hours), float(current.hours)), "O cliente não consegue escolher a hora online.")
	var starts: Dictionary = {}
	for seed_value in 24:
		var clock := Clock.new();clock.start(0, seed_value);starts[clock.initial_hours] = true
	check(starts.size() > 1, "Partidas com sementes diferentes oferecem horários iniciais diferentes.")
	check(host._rules._crouched({"motion": 7}), "Deslizamento usa cápsula e origem de tiro agachadas na autoridade.")
	state.protected_until = 0.0;state.shield = 100
	var hit: Dictionary = host._rules.damage_player(actor, 40, host.clock)
	check(int(state.health) == 100 and int(state.shield) == 60, "Escudo absorve dano antes da vida.")
	check(int(hit.shield_damage) == 40 and int(hit.health_damage) == 0 and str(hit.hit_kind) == "shield", "O acerto confirmado diferencia escudo roxo.")
	hit = host._rules.damage_player(actor, 80, host.clock)
	check(int(state.health) == 80 and int(state.shield) == 0 and bool(hit.shield_broken), "Dano excedente quebra escudo e alcança a vida.")
	state.health = 100;state.shield = 0
	inventory.slots[2] = Items.make_stack("mini_shield", 3)
	send(1, {"type": "use", "slot": 2})
	check(host._stage.actions.has(actor) and int(state.shield) == 0, "Usar mini inicia duração sem curar instantaneamente.")
	host.clock += 1.9;host._stage_events(host._stage.step(.1, host.clock))
	check(int(state.shield) == 0, "Consumível não aplica antes do tempo.")
	host.clock += .11;host._stage_events(host._stage.step(.1, host.clock))
	check(int(state.shield) == 25 and int(inventory.slots[2].count) == 2, "Consumível conclui na autoridade e consome uma unidade.")
	send(1, {"type": "use", "slot": 2});host._rules.damage_player(actor, 1, host.clock)
	host.clock += 3.0;host._stage_events(host._stage.step(.1, host.clock))
	check(int(state.shield) == 24 and int(inventory.slots[2].count) == 2, "Receber dano cancela o uso sem consumir o item.")
	for priority in ["shot", "reload", "equip", "emote"]:
		state.health = 100;state.shield = 0;state.ammo = 20;state.magazines.rifle = 20;state.weapon_id = "rifle";inventory.selected = 1
		send(1, {"type": "use", "slot": 2})
		host.clock += .5
		if priority == "shot": host._receive_action(1, {"type": "shot", "direction": [0, 0, -1], "sequence": int(state.last_seq) + 1, "generation": 0})
		elif priority == "reload": host._receive_action(1, {"type": "reload", "generation": 0})
		elif priority == "equip": host._receive_action(1, {"type": "equip", "weapon_id": "melee", "revision": int(state.equip_revision) + 1})
		else: host._receive_action(1, {"type": "emote", "emote": "robot_011"})
		check(not host._stage.actions.has(actor), "A autoridade cancela consumo por prioridade: " + priority)
	state.weapon_id = "rifle";state.ammo = 0;state.magazines.rifle = 0;state.reload_until = 0.0;inventory.selected = 1;inventory.reserves.medium = 7
	check(host._rules.request_reload(actor, host.clock), "Recarga usa a arma e o calibre existentes.")
	host.clock += 3;host._rules.tick(host.clock)
	check(int(state.ammo) == 7 and int(inventory.reserves.medium) == 0, "Recarga transfere somente a reserva disponível.")
	state.ammo = 0;state.magazines.rifle = 0
	check(not host._rules.request_reload(actor, host.clock), "Reserva vazia não gera munição infinita.")
	state.ammo = 5;state.magazines.rifle = 5;inventory.slots[2] = Items.make_stack("rifle");inventory.slots[2].magazine = 9
	send(1, {"type": "select", "slot": 2})
	check(int(state.ammo) == 9 and int(inventory.slots[1].magazine) == 5, "Duas armas iguais preservam carregadores próprios ao selecionar.")
	host.clock += .5;host._receive_action(1, {"type": "shot", "direction": [0, 0, -1], "sequence": int(state.last_seq) + 1, "generation": 0})
	send(1, {"type": "select", "slot": 1})
	check(int(state.ammo) == 5 and int(inventory.slots[2].magazine) == 8, "Disparo e retorno não copiam munição entre duas armas iguais.")
	send(1, {"type": "drop", "slot": 1})
	check(str(state.weapon_id) == "melee", "Descartar arma ativa volta para a ferramenta permanente.")
	var dropped: Dictionary = host._stage.drops.values().back()
	check(int(dropped.magazine) == 5 and int(inventory.slots[2].magazine) == 8, "O item no chão mantém a munição real sem alterar outro slot.")
	state.position = Vector3(200, 0, 200)
	send(1, {"type": "open_chest", "id": 10})
	check(not bool(host._stage.chests[10].opened), "Não é possível abrir um baú à distância.")
	state.position = Vector3(0, 0, -1)
	send(1, {"type": "open_chest", "id": 10})
	check(bool(host._stage.chests[10].opened), "Baú acessível abre pela autoridade.")
	var drops := int(host._stage.drops.size());send(1, {"type": "open_chest", "id": 10})
	check(host._stage.drops.size() == drops, "Repetir abertura não duplica loot.")
	for peer in [20, 30]:
		host._pending_peers[peer] = host.clock
		host._receive_action(peer, {"type": "hello", "version": Direct.VERSION, "profile": {"nick": "Guest%d" % peer, "skin": "maino"}})
	check(host._peer_to_actor.size() == 3, "Entrada tardia registra novos jogadores também na autoridade de itens.")
	check(message(20, "joined").clock == host._match_clock.snapshot(host.clock), "Entrada tardia recebe o horário atual da mesma partida.")
	host.clock += .5;host._receive_action(1, {"type": "squad_invite", "target": 20})
	var invite: Dictionary = message(20, "squad_invite").data
	host._receive_action(20, {"type": "squad_respond", "invitation": invite.id, "accept": true})
	host.clock += .5;host._receive_action(1, {"type": "marker", "position": [12, 99, 7]})
	check(Vector3(float(message(20, "marker").data.position[0]), float(message(20, "marker").data.position[1]), float(message(20, "marker").data.position[2])).distance_to(Vector3(12, .05, 7)) < .001, "Marcador alinha a base à superfície real e chega ao aliado.")
	check(message(30, "marker").is_empty(), "Adversário não recebe a localização marcada.")
	host.clock += .5;host._receive_action(1, {"type": "marker", "position": [18, -99, 9]})
	check(host._social.markers.size() == 1 and float(host._social.markers[1].position[0]) == 18.0, "Nova marca atualiza a existente sem duplicar.")
	host._receive_action(1, {"type": "marker", "cancelled": true})
	check(bool(message(20, "marker").data.cancelled) and host._social.markers.is_empty(), "Cancelar marcação remove para toda a equipe.")
	check(message(30, "marker").is_empty(), "Cancelamento também não vaza a adversários.")
	var inventory20: RefCounted = host._stage.inventories[int(host._peer_to_actor[20])]
	inventory20.slots[2] = Items.make_stack("medkit")
	host._broadcast_stage(true)
	check((message(20, "stage_state").data.inventory as Array)[2].id == "medkit", "Inventário privado é enviado ao proprietário correto.")
	check(not (message(30, "stage_state").data.inventory as Array).any(func(item: Dictionary): return str(item.get("id", "")) == "medkit"), "Outro jogador não recebe o inventário privado do aliado.")
	host.queue_free();terrain.queue_free();forest.queue_free();await process_frame;await create_timer(.15).timeout
	print("Rede/autoridade 0.1.1: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures else 0)
