class_name DirectPeer
extends Node
## Sala ENet hospedada pelo próprio jogador. A VPN fornece a rota até o IP dele.
## Converte o domínio autoritativo para o mesmo contrato do cliente WebSocket.

signal message_received(message: Dictionary)
signal transport_failed(reason: String)

const Rules = preload("res://network/room_registry.gd")
const Catalog = preload("res://scripts/weapon_catalog.gd")
const Zombies = preload("res://network/zombie_rules.gd")
const Social = preload("res://network/room_social_009.gd")
const MatchClock = preload("res://network/match_clock_011.gd")
const WorldRules = preload("res://scripts/world_rules_012.gd")
const ControlledLayout = preload("res://scripts/controlled_layout_012.gd")
const PvpRules = preload("res://network/pvp_rules_012.gd")
const PoseCodec = preload("res://network/pose_codec_017.gd")
const Items011 = preload("res://scripts/item_catalog_011.gd")
const NavCache = preload("res://scripts/navigation_cache_015.gd")
## 0.1.7-r1: fluxo de pose binário a 20 Hz, estado lento confiável só quando
## muda, correção explícita do jogador local e validação por orçamento.
const VERSION := "0.1.9-r2"
const POSE_INTERVAL := 0.05
## Canais: 1 snapshots legados, 2 confiável, 3 poses, 4 movimento BR.
const ENET_CHANNELS := 5
const SLOW_STATE_INTERVAL := 1.0
const SLOW_STATE_INTERVAL_DEAD := 0.25
const CORRECTION_INTERVAL := 0.25
const DEFAULT_PORT := 7000
const CONNECTION_TIMEOUT := 15.0
const HELLO_TIMEOUT := 90.0
const WORLD_LOAD_TIMEOUT := 180.0
const MAX_MESSAGE_BYTES := 4096

var game_mode := "explore"
var battle_options: Dictionary = {"difficulty": "normal", "bot_count": 0, "max_players": 32}
var pvp_options: Dictionary = PvpRules.clean_options({})
var _pvp: RefCounted
var _pvp_signature := 0
var _pvp_spectator_targets: Dictionary = {}
var _battle: RefCounted
var _battle_send_clock := 0.0
var _results: Dictionary = {}
var _match_id := ""
var _match_start_at := 0.0
var _zombie_resupply_wave := 0
var _environment: RefCounted
var _environment_clock := 0.0
var local_profile: Dictionary = {}
var _hello_profiles: Dictionary = {}
var _social := Social.new()
var _spawn_validator: Callable
var _zombies := Zombies.new()
var _zombie_spawns: Array = []
var _zombie_height: Callable
var _zombie_clock := 0.0
var _zombie_sequence := 0
var _last_zombie_sequence := -1

var host_mode := false
var active := false
var _peer: ENetMultiplayerPeer
var _rules := Rules.new()
var _peer_to_actor: Dictionary = {}
var _actor_to_peer: Dictionary = {}
var _pending_peers: Dictionary = {}
var _hello_waiting: Dictionary = {}
var _budgets: Dictionary = {}
var _weapon_signatures: Dictionary = {}
var _next_actor := 2
var _connect_started := 0.0
var _snapshot_clock := 0.0
var _pose_clock := 0.0
const BATTLE_FULL_INTERVAL := 2.0
var _battle_signatures: Dictionary = {}
var _battle_full_sent_at: Dictionary = {}
var _battle_motion_sequence := 0
var _battle_motion_clock := 0.0
var _zombies_sent_empty := false
## Diagnóstico de banda: OMEGA_NET_DEBUG=1 imprime os campos que mudaram.
var _net_debug := OS.has_environment("OMEGA_NET_DEBUG")
var _battle_debug_last: Dictionary = {}


func _debug_diff(path: String, a: Variant, b: Variant) -> void:
	if a is Dictionary and b is Dictionary:
		for key in b:
			if not a.has(key): print("NETDIFF + ", path, "/", key)
			else: _debug_diff(path + "/" + str(key), a[key], b[key])
	elif a is Array and b is Array and a.size() == b.size():
		for index in a.size(): _debug_diff(path + "[" + str(index) + "]", a[index], b[index])
	elif var_to_str(a) != var_to_str(b):
		print("NETDIFF ", path, " ", str(a).left(50), " -> ", str(b).left(50))
var _pose_sequence := 0
var _slow_signature: Array = []
var _slow_sent_at := -100.0
var _correction_sent_at: Dictionary = {}
var _input_sequences: Dictionary = {}
var _joined := false
var _world_ready := false
var match_started := false
var _loading_active := false
var _loading_failed := false
var _loading_since := 0.0
var _loading_peers: Dictionary = {}
var _stopping := false
var _delivery_generation := 0
var _snapshot_sequence := 0
var _last_snapshot_sequence := -1
var _terrain: Node3D
var _tree_positions := PackedVector3Array()
var _tree_scales := PackedFloat32Array()
# Static broad phase: exact capsules remain unchanged, including distant trunks.
const TREE_CELL_SIZE := 24.0
var _tree_cells: Dictionary = {}
var tree_capsule_tests := 0
var _match_clock := MatchClock.new()
var _clock_send_at := -100.0
var _room_seed := 0
var _stage: RefCounted
var _stage_ready := false
var _stage_signatures: Dictionary = {}
var _stage_sent_at: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_multiplayer_authority(1)
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(_connection_failed)
	multiplayer.server_disconnected.connect(_server_disconnected)
	multiplayer.peer_connected.connect(_peer_connected)
	multiplayer.peer_disconnected.connect(_peer_disconnected)


func _exit_tree() -> void:
	stop()


static func valid_address(address: String) -> bool:
	var clean := address.strip_edges()
	if clean.is_empty() or clean.length() > 253 or "://" in clean or "/" in clean or "@" in clean:
		return false
	if clean.is_valid_ip_address():
		return true
	# Nomes DNS também são aceitos; a porta tem seu próprio campo.
	for character in clean:
		if not ((character >= "a" and character <= "z") or (character >= "A" and character <= "Z") \
				or (character >= "0" and character <= "9") or character in ["-", "."]):
			return false
	return not clean.begins_with(".") and not clean.ends_with(".") and not ".." in clean


func host_game(port: int = DEFAULT_PORT) -> Error:
	if not Social.valid_nick(str(local_profile.get("nick", ""))):
		return ERR_UNCONFIGURED
	if port < 1 or port > 65535:
		return ERR_INVALID_PARAMETER
	stop()
	_peer = ENetMultiplayerPeer.new()
	# Uma conexão de handshake extra permite responder sala cheia sem exceder 32 atores.
	var error: Error = _peer.create_server(port, Rules.MAX_PLAYERS, ENET_CHANNELS)
	if error != OK:
		_peer = null
		return error
	active = true
	host_mode = true
	_joined = true
	var api := multiplayer as SceneMultiplayer
	if api != null:
		api.allow_object_decoding = false
		api.server_relay = false
	multiplayer.multiplayer_peer = _peer
	_initialize_host_rules()
	call_deferred("_announce_host")
	return OK


func join_game(address: String, port: int = DEFAULT_PORT) -> Error:
	if not Social.valid_nick(str(local_profile.get("nick", ""))):
		return ERR_UNCONFIGURED
	if not valid_address(address) or port < 1 or port > 65535:
		return ERR_INVALID_PARAMETER
	stop()
	_peer = ENetMultiplayerPeer.new()
	var error: Error = _peer.create_client(address.strip_edges(), port, ENET_CHANNELS)
	if error != OK:
		_peer = null
		return error
	active = true
	host_mode = false
	_connect_started = _now()
	var api := multiplayer as SceneMultiplayer
	if api != null:
		api.allow_object_decoding = false
	multiplayer.multiplayer_peer = _peer
	return OK


func _initialize_host_rules() -> void:
	_rules = Rules.new()
	_rules.manual_respawn = true
	_apply_mode_rules()
	_social = Social.new()
	_hello_profiles.clear()
	_peer_to_actor.clear()
	_actor_to_peer.clear()
	_next_actor = 2
	# RoomRegistry reserva os IDs 0/1 para servidor; o host ENet tem ID real 1.
	# A tradução mantém o domínio sem exceções e preserva IDs de rede nos clientes.
	_social.register(1, local_profile)
	_register_actor(1)
	_zombies = Zombies.new()
	_zombies.set_mode(game_mode)
	_apply_mode_rules()
	_rules.friendly_fire = game_mode not in ["zombies", "pvp"]
	_rules.set_npc_block(_zombies.raycast_distance)
	_room_seed = int(Crypto.new().generate_random_bytes(4).decode_u32(0))
	_match_clock = MatchClock.new()
	_stage_ready = false
	_stage = null
	_stage_signatures.clear()


func _register_actor(peer_id: int) -> Dictionary:
	if _peer_to_actor.has(peer_id):
		return {"ok": false, "error": "Você já está na sala."}
	if game_mode == "battle_royale" and _peer_to_actor.size() >= clampi(int(battle_options.get("max_players", 32)), 2, 32):
		return {"ok": false, "error": "Sala Battle Royale cheia."}
	if game_mode == "pvp" and _peer_to_actor.size() >= int(PvpRules.clean_options(pvp_options).max_players):
		return {"ok": false, "error": "Sala PVP cheia: capacidade configurada pelo anfitrião."}
	var actor: int = _next_actor
	var result: Dictionary = _rules.public_room(actor, _now())
	if not bool(result.ok):
		return result
	_next_actor += 1
	_peer_to_actor[peer_id] = actor
	_actor_to_peer[actor] = peer_id
	var state: Dictionary = _rules.get_state(actor)
	state.equip_revision = 0
	state.pitch = 0.0
	state.aiming = false
	if _stage_ready:
		_stage.ensure_player(actor, state)
	return result


func configure_stage_world(seed_value: int, positions: Array) -> void:
	if not active or not host_mode or _stage_ready or not _world_ready:
		return
	var source: Script = load("res://scripts/stage_authority_011.gd")
	_stage = source.new()
	var height_at: Callable = _zombie_height if _zombie_height.is_valid() else _terrain.get_height
	_stage.configure(seed_value, game_mode, positions, height_at, _stage_collision)
	_stage.configure_drop_surface(_battle_safe)
	for actor in _peer_to_actor.values():
		_stage.ensure_player(int(actor), _rules.get_state(int(actor)))
	_rules.ammo_take = _stage.take_ammo
	_rules.ammo_available = _stage_ammo_available
	_rules.inventory_eliminated = _stage.on_player_eliminated
	_rules.inventory_respawned = _stage.on_player_respawned
	_stage_ready = true
	_ensure_battle()
	_broadcast_stage(true)


func _announce_host() -> void:
	if active and host_mode and _peer_to_actor.has(1):
		_send_to_peer(1, _joined_message(1), true)


func configure_world(terrain: Node3D, forest: Node3D) -> void:
	if not active or not host_mode or not is_instance_valid(terrain) or not is_instance_valid(forest):
		return
	_terrain = terrain
	_tree_positions = forest.get_tree_positions()
	_tree_scales = forest.get("_scales")
	_index_tree_colliders()
	var walkable_height: Callable = _zombie_height if _zombie_height.is_valid() else terrain.get_height
	_rules.configure(walkable_height, _blocked_distance)
	for actor in _peer_to_actor.values():
		var state: Dictionary = _rules.get_state(int(actor))
		var at: Vector3 = state.position
		at.y = float(walkable_height.call(at.x, at.z)) + 0.05
		state.position = at
	_world_ready = true
	_environment = WorldRules.new()
	var placements: Array = []
	if terrain.has_method("is_inside_map") and terrain.has_method("is_water"):
		var parent := terrain.get_parent()
		var houses: Node = parent.get_node_or_null("AbandonedSettlements") if parent != null else null
		var props: Node = parent.get_node_or_null("WorldProps009") if parent != null else null
		placements = ControlledLayout.build_figs(terrain, houses, forest, props)
	_environment.configure(walkable_height, _battle_safe, _blocked_distance, placements)
	_zombies.configure(_zombie_height if _zombie_height.is_valid() else terrain.get_height, _blocked_distance, _zombie_spawns, _spawn_validator)
	for peer_id in _hello_waiting.keys():
		_complete_hello(int(peer_id))
	_hello_waiting.clear()
	_broadcast_snapshot(true)


func configure_zombies(mode: String, spawn_points: Array = [], height_override: Callable = Callable(), spawn_validator: Callable = Callable()) -> void:
	if not active or not host_mode:
		return
	game_mode = mode if mode in ["explore", "zombies", "pvp", "battle_royale"] else "explore"
	_spawn_validator = spawn_validator
	_zombie_spawns = spawn_points.duplicate()
	_zombie_height = height_override
	_zombies.set_mode(game_mode)
	if is_instance_valid(_terrain):
		# O piso e as rampas das casas também sustentam jogadores na autoridade.
		_rules.configure(_zombie_height if _zombie_height.is_valid() else _terrain.get_height, _blocked_distance)
		_zombies.configure(_zombie_height if _zombie_height.is_valid() else _terrain.get_height, _blocked_distance, _zombie_spawns, _spawn_validator)
	_apply_mode_rules()
	_rules.friendly_fire = game_mode not in ["zombies", "pvp"]
	_rules.set_npc_block(_zombies.raycast_distance)
	_broadcast_zombies(true)


func stop() -> void:
	if _stopping:
		return
	_stopping = true
	_delivery_generation += 1
	if active and host_mode and _peer != null:
		for peer_id in _peer_to_actor.keys():
			if int(peer_id) != 1:
				_send_to_peer(int(peer_id), {"type": "error", "message": "O anfitrião encerrou a sala IP/VPN."}, true)
		_peer.get_host().flush()
	active = false
	match_started = false
	_loading_active = false
	_loading_failed = false
	_loading_peers.clear()
	host_mode = false
	_joined = false
	if _peer != null:
		_peer.close()
		_peer = null
		if is_inside_tree():
			multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_release_match_domains()
	_rules = Rules.new()
	_peer_to_actor.clear()
	_actor_to_peer.clear()
	_pending_peers.clear()
	_hello_waiting.clear()
	_budgets.clear()
	_weapon_signatures.clear()
	_stage_signatures.clear()
	_stage_sent_at.clear()
	_stage = null
	_stage_ready = false
	_battle = null
	_pvp = null
	_pvp_signature = 0
	_pvp_spectator_targets.clear()
	_environment = null
	_environment_clock = 0.0
	_zombie_resupply_wave = 0
	_results.clear()
	_match_id = ""
	_battle_send_clock = 0.0
	_match_clock = MatchClock.new()
	_clock_send_at = -100.0
	_snapshot_clock = 0.0
	_pose_clock = 0.0
	_slow_signature = []
	_slow_sent_at = -100.0
	_correction_sent_at.clear()
	_input_sequences.clear()
	_battle_signatures.clear()
	_battle_full_sent_at.clear()
	_battle_motion_clock = 0.0
	_zombie_clock = 0.0
	_zombie_sequence = 0
	_last_zombie_sequence = -1
	_zombies = Zombies.new()
	_zombie_height = Callable()
	_zombie_spawns.clear()
	_snapshot_sequence = 0
	_last_snapshot_sequence = -1
	_world_ready = false
	_release_match_domains()
	_terrain = null
	_tree_positions.clear()
	_tree_scales.clear()
	_tree_cells.clear()
	_stopping = false


func _release_match_domains() -> void:
	# Retire the BR domain before clearing its registry: external observers may
	# still hold it during scene teardown, but must not retain live world queries.
	if _battle != null:
		_battle.cleanup()
		_battle = null
	_rules.ammo_take = Callable()
	_rules.ammo_available = Callable()
	_rules.inventory_eliminated = Callable()
	_rules.inventory_respawned = Callable()


func release_world() -> void:
	# A sala fica sem combate enquanto uma cena de mapa é desmontada.
	_world_ready = false
	_release_match_domains()
	_terrain = null
	_tree_positions.clear()
	_tree_scales.clear()
	_tree_cells.clear()
	_environment = null
	_rules.configure(Callable(), Callable())
	_rules.set_npc_block(Callable())
	_zombie_height = Callable()
	_zombies.configure(Callable(), Callable())


func send_action(message: Dictionary) -> void:
	if not active:
		return
	if host_mode:
		_receive_action(1, message)
	elif _peer != null and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		if str(message.get("type", "")) == "move":
			_move_request.rpc_id(1, message)
		else:
			_action_request.rpc_id(1, message)


func _connected() -> void:
	if not active or host_mode:
		return
	if _peer != null:
		_peer.get_peer(1).set_timeout(32, 10000, 120000)
	_action_request.rpc_id(1, {"type": "hello", "version": VERSION, "profile": local_profile})


func _connection_failed() -> void:
	if active and not host_mode:
		_fail("Não foi possível conectar por IP/VPN. Confira o IP, a porta UDP e a VPN dos dois aparelhos.")


func _server_disconnected() -> void:
	if active and not host_mode:
		_fail("Conexão IP/VPN perdida. O anfitrião pode ter saído ou fechado o jogo.")


func _fail(reason: String) -> void:
	stop()
	transport_failed.emit(reason)


func _peer_connected(peer_id: int) -> void:
	if not active or not host_mode:
		return
	_pending_peers[peer_id] = _now()
	if _peer != null:
		_peer.get_peer(peer_id).set_timeout(32, 10000, 120000)


func _peer_disconnected(peer_id: int) -> void:
	if not active or not host_mode:
		return
	if _loading_active and _peer_to_actor.has(peer_id):
		_abort_loading("Um jogador desconectou durante o carregamento. A partida foi cancelada, sem vitória ou abates.")
		return
	_pending_peers.erase(peer_id)
	_hello_waiting.erase(peer_id)
	_budgets.erase(peer_id)
	_weapon_signatures.erase(peer_id)
	if _peer_to_actor.has(peer_id):
		var actor: int = int(_peer_to_actor[peer_id])
		if _battle != null:
			_battle.eliminate(actor, "disconnect", _now())
			_battle_events(_battle.step(0.001, _now()))
		elif _pvp == null and game_mode != "zombies" and match_started:
			_rules.eliminate_player(actor, _now(), 0, "disconnect")
		if _pvp != null:
			_pvp.remove(peer_id, _now())
			_flush_life_events()
		if _stage_ready:
			_stage.remove_player(actor)
		_actor_to_peer.erase(actor)
		_peer_to_actor.erase(peer_id)
		_broadcast_feed({"kind": "leave", "peer_id": peer_id, "victim_id": peer_id})
		_social.remove(peer_id)
		_rules.leave_room(actor)
		pvp_options.assignments.erase(peer_id)
		pvp_options.assignments.erase(str(peer_id))
		_step_pvp()
		_broadcast_snapshot(true)
		_broadcast_social()


func _process(delta: float) -> void:
	if not active:
		return
	if not host_mode:
		if not _joined and _now() - _connect_started > CONNECTION_TIMEOUT:
			_fail("Tempo de conexão IP/VPN esgotado. Confira o IP e a porta do anfitrião.")
		return
	for peer_id in _pending_peers.keys():
		if _now() - float(_pending_peers[peer_id]) > HELLO_TIMEOUT:
			_send_to_peer(int(peer_id), {"type": "error", "message": "A sala não terminou de iniciar. Tente novamente."}, true)
			_disconnect_peer(int(peer_id))
			_pending_peers.erase(peer_id)
			_hello_waiting.erase(peer_id)
	if _loading_failed: return
	if _loading_active:
		if _now() - _loading_since > WORLD_LOAD_TIMEOUT:
			_abort_loading("Um aparelho não concluiu o carregamento em 180 segundos. A partida foi cancelada.")
			return
		if _loading_peers.is_empty(): _commit_loaded_match()
		if _loading_active or _loading_failed: return
	if not _world_ready:
		return
	if not match_started:
		return
	if _now() - _clock_send_at >= 1.0:
		_clock_send_at = _now()
		_broadcast_message({"type": "clock", "data": _match_clock.snapshot(_now())})
	if _stage_ready and not _rules.match_finished:
		_stage_events(_stage.step(minf(delta, 0.1), _now()))
	_ensure_battle()
	if _battle != null:
		_battle_events(_battle.step(minf(delta, 0.1), _now()))
		_battle_send_clock += delta
		_battle_motion_clock += delta
		if _battle_send_clock >= 0.1:
			_battle_send_clock = 0.0
			_battle_motion_clock = 0.0
			_broadcast_battle()
		elif _battle_motion_clock >= POSE_INTERVAL:
			_battle_motion_clock = 0.0
			_broadcast_battle_motion()
	_step_environment(minf(delta, 0.1), _now())
	_rules.tick(_now())
	_flush_life_events()
	_step_pvp()
	_zombie_clock += delta
	if _zombie_clock >= 0.1:
		_tick_zombies(minf(_zombie_clock, 0.25), _now())
		_zombie_clock = 0.0
	_pose_clock += delta
	if _pose_clock >= POSE_INTERVAL:
		_pose_clock = fmod(_pose_clock, POSE_INTERVAL)
		_broadcast_poses()
	_snapshot_clock += delta
	if _snapshot_clock >= 0.1:
		_snapshot_clock = fmod(_snapshot_clock, 0.1)
		_broadcast_snapshot()
		_broadcast_stage()


@rpc("any_peer", "call_remote", "reliable", 2)
func _action_request(message: Dictionary) -> void:
	if active and host_mode:
		_receive_action(multiplayer.get_remote_sender_id(), message)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _move_request(message: Dictionary) -> void:
	if active and host_mode and str(message.get("type", "")) == "move":
		_receive_action(multiplayer.get_remote_sender_id(), message)


func _receive_action(peer_id: int, message: Dictionary) -> void:
	if not active or not host_mode or peer_id <= 0 or message.size() > 12 or var_to_bytes(message).size() > MAX_MESSAGE_BYTES:
		return
	var now: float = _now()
	var kind := str(message.get("type", ""))
	if kind != "move" and not _take_budget(peer_id, now):
		return
	if kind == "hello":
		if not _pending_peers.has(peer_id) or _peer_to_actor.has(peer_id):
			return
		if str(message.get("version", "")) != VERSION:
			_send_to_peer(peer_id, {"type": "error", "message": "Todos precisam usar esta revisão Omega X 0.1.9."}, true)
			return
		_hello_profiles[peer_id] = message.get("profile", {}) if message.get("profile") is Dictionary else {}
		_complete_hello(peer_id)
		return
	if not _peer_to_actor.has(peer_id):
		return
	if kind == "leave":
		if peer_id != 1:
			_disconnect_peer(peer_id)
			_peer_disconnected(peer_id)
		return
	if kind == "ping":
		_send_to_peer(peer_id, {"type": "pong"}, true)
		return
	if _handle_social(peer_id, message, now):
		return
	if kind in ["pvp_options", "pvp_assign"]:
		if game_mode != "pvp" or peer_id != 1 or match_started: return
		if kind == "pvp_options" and message.get("options") is Dictionary:
			var proposed := PvpRules.clean_options(message.options)
			if int(proposed.max_players) < _peer_to_actor.size():
				_send_to_peer(peer_id, {"type": "stage_event", "data": {"kind": "action_rejected", "error": "A capacidade não pode ser menor que a sala atual."}}, true)
				return
			pvp_options = proposed
		elif kind == "pvp_assign":
			var target := int(message.get("target", 0))
			var team := int(message.get("team_id", 0))
			if not _peer_to_actor.has(target) or team < 1 or team > int(pvp_options.team_count): return
			pvp_options.assignments.erase(str(target))
			pvp_options.assignments[target] = team
		_broadcast_message({"type": "pvp_options", "data": pvp_options.duplicate(true)})
		_broadcast_social()
		return
	if kind == "start_match":
		if peer_id == 1 and not match_started:
			if game_mode == "battle_royale" and not _battle_start_allowed():
				_send_to_peer(peer_id, {"type": "stage_event", "data": {"kind": "action_rejected", "error": "Battle Royale exige duas equipes adversárias ou bots configurados."}}, true)
				return
			if game_mode == "pvp":
				var validation := PvpRules.resolve(pvp_options, _peer_to_actor.keys())
				if not bool(validation.get("ok", false)):
					_send_to_peer(peer_id, {"type":"stage_event", "data":{"kind":"action_rejected", "error":str(validation.get("error", "Equipes inválidas."))}}, true)
					return
			match_started = true
			_match_start_at = now
			_match_id = "enet-%s-%s" % [_room_seed, Time.get_ticks_usec()]
			_loading_active = true
			_loading_failed = false
			_loading_since = now
			_loading_peers.clear()
			for member in _peer_to_actor: _loading_peers[int(member)] = true
			_broadcast_message({"type":"match_start", "load_token":_match_id, "clock":_match_clock.snapshot(now)})
		return
	if kind == "world_ready":
		if _loading_active and str(message.get("load_token", "")) == _match_id and _peer_to_actor.has(peer_id):
			_loading_peers.erase(peer_id)
			if _loading_peers.is_empty(): _commit_loaded_match()
		return
	if kind == "clock_control":
		if peer_id != 1 or not message.get("control") is Dictionary or not _match_clock.apply_control(message.control, now, game_mode):
			_send_to_peer(peer_id, {"type":"stage_event", "data":{"kind":"action_rejected", "error":"Somente o anfitrião pode alterar o horário fora do Battle Royale."}}, true)
			return
		_clock_send_at = now
		_broadcast_message({"type":"clock", "data":_match_clock.snapshot(now)})
		return
	if kind == "play_again":
		_send_to_peer(peer_id, {"type": "stage_event", "data": {"kind": "rematch_requested", "requester": peer_id, "owner": 1}}, true)
		return
	if not _world_ready or not match_started or _loading_active or _loading_failed:
		return
	var actor: int = int(_peer_to_actor[peer_id])
	var state: Dictionary = _rules.get_state(actor)
	if state.is_empty():
		return
	match kind:
		"battle_action":
			if _battle != null and message.get("action") is Dictionary:
				_battle_events(_battle.action(actor, message.action, now).get("events", []))
				_broadcast_battle()
		"stage_action":
			if _rules.match_finished: return
			if not _stage_ready or not message.get("action") is Dictionary:
				return
			_sync_stage_magazines(actor)
			var result: Dictionary = _stage.action(actor, message.action, now)
			if bool(result.get("ok", false)) and str(message.action.get("type", "")) in ["select", "pickup", "move", "drop"]:
				_equip_stage_selection(actor, now)
			if bool(result.get("ok", false)) and str(message.action.get("type", "")) in ["use", "throw_grenade"]:
				state.reload_until = 0.0
				state.reload_weapon = ""
			if not _stage_has_weapon(actor, str(state.weapon_id)):
				if game_mode == "battle_royale":
					state.weapon_id = ""
					state.ammo = 0
				else: _rules.equip(actor, "melee", now)
				state.equip_revision = int(state.equip_revision) + 1
				_send_weapon(peer_id, true)
			_stage_events(result.get("events", []))
			if not bool(result.get("ok", false)):
				_send_to_peer(peer_id, {"type": "stage_event", "data": {"kind": "action_rejected", "error": str(result.get("error", "Ação indisponível."))}}, true)
			_broadcast_stage(true)
		"fall_damage":
			# Self-inflicted only: a client may hurt itself, never anyone else.
			var fall := clampi(int(message.get("amount", 0)), 0, 100)
			if fall > 0 and bool(state.get("alive", false)) and not bool(state.get("downed", false)):
				_rules.damage_health(actor, fall, now, "fall")
		"respawn":
			if game_mode not in ["battle_royale", "pvp"] and _rules.request_respawn(actor, now):
				_flush_life_events()
				_broadcast_snapshot(true)
		"revive":
			var target := int(_peer_to_actor.get(int(message.get("target", 0)), 0))
			_rules.request_revive(actor, target, now)
		"move":
			var at: Vector3 = _vector(message.get("p", []))
			var yaw: float = float(message.get("yaw", INF))
			var pitch: float = float(message.get("pitch", INF))
			if _battle != null and _battle.is_airborne(actor):
				if _battle.validate_motion(actor, at, now) and is_finite(yaw) and is_finite(pitch):
					state.yaw = wrapf(yaw, -PI, PI)
					state.pitch = clampf(pitch, -1.4, 1.4)
				return
			var input_seq := int(message.get("seq", -1))
			if input_seq >= 0:
				# Movimentos fora de ordem são descartados (canal não confiável).
				var last_seq := int(_input_sequences.get(peer_id, -1))
				if last_seq >= 0 and ((input_seq - last_seq) & 0xFFFF) >= 0x8000: return
				_input_sequences[peer_id] = input_seq & 0xFFFF
			if is_finite(pitch) and _rules.movement(actor, at, yaw, int(message.get("motion", -1)), int(message.get("generation", -1)), now):
				state.pitch = clampf(pitch, -1.4, 1.4)
				state.aiming = bool(message.get("aiming", false))
				if int(state.motion) != 0 or bool(state.aiming): _stop_emote(peer_id)
			elif bool(state.get("alive", false)) and int(message.get("generation", -1)) == int(state.generation) and at.is_finite():
				_send_correction(peer_id, state, now)
		"equip":
			_cancel_stage_use(actor, now)
			_sync_stage_magazines(actor)
			var revision: int = int(message.get("revision", -1))
			var weapon := str(message.get("weapon_id", ""))
			if revision > int(state.equip_revision) and _stage_has_weapon(actor, weapon) and _rules.equip(actor, weapon, now):
				if _stage_ready:
					var inventory: RefCounted = _stage.inventories[actor]
					if str(inventory.slots[int(inventory.selected)].get("id", "")) != weapon:
						inventory.selected = inventory.find_item(weapon)
					_restore_stage_magazines(actor)
				state.equip_revision = revision
			_send_weapon(peer_id, true)
		"reload":
			_cancel_stage_use(actor, now)
			if int(message.get("generation", -1)) == int(state.generation):
				if _rules.request_reload(actor, now):
					_stage_events([{"kind": "reload_started", "player": actor,
						"weapon_id": str(state.get("weapon_id", "")),
						"position": state.get("position", Vector3.ZERO)}])
			_send_to_peer(peer_id, {"type": "reload_ack", "request_id": int(message.get("request_id", -1)), "weapon": _weapon(actor)}, true)
		"shot", "melee":
			if _rules.match_finished: return
			if _battle != null and not _battle.can_attack(actor): return
			if not _stage_weapon_selected(actor, "melee" if kind == "melee" else str(state.weapon_id)):
				_send_weapon(peer_id, true)
				return
			_cancel_stage_use(actor, now)
			_stop_emote(peer_id)
			if int(message.get("generation", -1)) != int(state.generation):
				_send_weapon(peer_id, true)
				return
			var direction: Vector3 = _vector(message.get("direction", []))
			var sequence: int = int(message.get("sequence", -1))
			var heavy: bool = kind == "melee" and message.get("heavy", false) is bool and bool(message.get("heavy", false))
			var event: Dictionary = _rules.melee(actor, direction, sequence, now, heavy) if kind == "melee" else _rules.shoot(actor, direction, sequence, now)
			_send_weapon(peer_id, true)
			if bool(event.get("ok", false)):
				# Em coop cada pellet consulta sua própria obstrução. Usar o menor
				# impacto de todos cortaria os outros pellets na superfície do NPC.
				var npc_range: float = float(Catalog.get_weapon(str(event.weapon_id)).range) if (event.hits as Array).is_empty() else event.origin.distance_to(event.end)
				var hits: Array = _zombies.melee(event.origin, direction, sequence, now, npc_range) \
						if kind == "melee" else _zombies.shoot(event.origin, direction, str(event.weapon_id), sequence, now, npc_range)
				event.zombie_hits = hits
				_damage_environment_ray(event)
				for hit in hits:
					event.damage = int(event.damage) + int(hit.damage)
					if bool(hit.killed):
						_zombie_kill_resources(hit, str(event.weapon_id), actor)
						_social.award(peer_id, true)
						_broadcast_social()
						_broadcast_feed({"kind": "zombie_kill", "killer_id": peer_id, "victim_id": int(hit.id), "weapon_id": str(event.weapon_id)})
					var blood: Dictionary = hit.duplicate(true)
					blood.kind = "death" if bool(hit.killed) else "hit"
					blood.shooter = peer_id
					_broadcast_zombie_event(blood)
				_flush_life_events(str(event.weapon_id))
				var converted: Dictionary = _event(event)
				for member in _peer_to_actor.keys():
					_send_to_peer(int(member), {"type": "shot", "event": converted}, true)


func _take_budget(peer_id: int, now: float) -> bool:
	var bucket: Dictionary = _budgets.get(peer_id, {"tokens": 40.0, "at": now})
	bucket.tokens = minf(40.0, float(bucket.tokens) + maxf(0.0, now - float(bucket.at)) * 35.0)
	bucket.at = now
	_budgets[peer_id] = bucket
	if float(bucket.tokens) < 1.0:
		return false
	bucket.tokens = float(bucket.tokens) - 1.0
	return true


func _complete_hello(peer_id: int) -> void:
	if game_mode in ["battle_royale", "pvp"] and match_started:
		_send_to_peer(peer_id, {"type": "error", "message": "Partida já iniciada. Entre na próxima partida."}, true)
		_pending_peers.erase(peer_id)
		_hello_profiles.erase(peer_id)
		return
	var social_result: Dictionary = _social.register(peer_id, _hello_profiles.get(peer_id, {}))
	if not bool(social_result.ok):
		_send_to_peer(peer_id, {"type": "error", "message": str(social_result.error)}, true)
		return
	var result: Dictionary = _register_actor(peer_id)
	if not bool(result.ok):
		_social.remove(peer_id)
		_send_to_peer(peer_id, {"type": "error", "message": str(result.error)}, true)
		return
	_pending_peers.erase(peer_id)
	_hello_profiles.erase(peer_id)
	_send_to_peer(peer_id, _joined_message(peer_id), true)
	_broadcast_social()
	_broadcast_feed({"kind": "join", "peer_id": peer_id, "victim_id": peer_id})
	_broadcast_snapshot(true)


func _joined_message(peer_id: int) -> Dictionary:
	var actor: int = int(_peer_to_actor.get(peer_id, 0))
	_snapshot_sequence += 1
	var zombie_state: Dictionary = _zombies.snapshot()
	zombie_state.sequence = _zombie_sequence
	return {"type": "joined", "peer_id": peer_id, "room_code": Rules.PUBLIC_CODE, "owner": 1,
			"count": _peer_to_actor.size(), "capacity": clampi(int(battle_options.get("max_players", 32)), 2, 32) if game_mode == "battle_royale" else (int(pvp_options.get("max_players", 32)) if game_mode == "pvp" else 32), "states": _states(), "weapon": _weapon(actor), "snapshot_seq": _snapshot_sequence,
			"game_mode": game_mode, "battle_options": battle_options.duplicate(true), "version": VERSION, "features_009": true, "features_011": true, "features_012": true, "match_started": match_started, "social": _social.snapshot(), "zombie_snapshot": zombie_state,
			"clock": _match_clock.snapshot(_now()), "stage": _stage_snapshot(peer_id), "markers": _social.marker_snapshot(peer_id, _now()), "battle": _battle_snapshot(peer_id), "pvp_options": pvp_options.duplicate(true), "pvp": _pvp.snapshot(_now()) if _pvp != null else {}, "result": _results.get(peer_id, {}), "world": _world_snapshot()}


func _states() -> Array:
	var result: Array = []
	var now: float = _now()
	for peer_id in _peer_to_actor.keys():
		var state: Dictionary = _rules.get_state(int(_peer_to_actor[peer_id]))
		if state.is_empty():
			continue
		var at: Vector3 = state.position
		result.append({"id": int(peer_id), "position": [snappedf(at.x, .01), snappedf(at.y, .01), snappedf(at.z, .01)],
				"yaw": snappedf(float(state.yaw), .001), "motion": int(state.motion), "health": int(state.health), "shield": int(state.get("shield", 0)),
				"alive": bool(state.alive), "generation": int(state.generation), "respawns_left": _rules.respawns_left(int(_peer_to_actor[peer_id])), "can_respawn": _rules.respawns_left(int(_peer_to_actor[peer_id])) != 0,
				"respawn_remaining": maxf(0.0, float(state.respawn_at) - now), "weapon_id": str(state.weapon_id),
				"pitch": float(state.get("pitch", 0.0)), "aiming": bool(state.get("aiming", false)),
				"downed": bool(state.get("downed", false)), "downed_remaining": maxf(0.0, float(state.get("downed_until", 0)) - now) if bool(state.get("downed", false)) else 0.0,
				"revive_remaining": maxf(0.0, float(state.get("revive_at", 0)) - now) if int(state.get("revive_by", 0)) > 0 else 0.0,})
	return result


func _weapon(actor: int) -> Dictionary:
	var state: Dictionary = _rules.get_state(actor)
	if state.is_empty():
		return {}
	var remaining: float = maxf(0.0, float(state.reload_until) - _now()) if bool(state.alive) else 0.0
	return {"weapon_id": str(state.weapon_id), "ammo": int(state.ammo), "reloading": remaining > 0.0,
			"remaining": remaining, "generation": int(state.generation), "sequence": int(state.last_seq),
			"equip_revision": int(state.get("equip_revision", 0)), "magazines": state.magazines.duplicate(), "reserves": _stage_reserves(actor)}


func _send_weapon(peer_id: int, force: bool = false) -> void:
	if not _peer_to_actor.has(peer_id):
		return
	var actor: int = int(_peer_to_actor[peer_id])
	var weapon: Dictionary = _weapon(actor)
	var signature := [weapon.ammo, weapon.reloading, weapon.generation, weapon.sequence, weapon.equip_revision]
	if force or _weapon_signatures.get(peer_id, []) != signature:
		_weapon_signatures[peer_id] = signature
		# Municão/reload são confiáveis no mesmo canal dos ACKs e ações.
		_send_to_peer(peer_id, {"type": "weapon", "weapon": weapon}, true)


func _broadcast_snapshot(force: bool = false) -> void:
	# Estado lento (vida, escudo, arma, respawn...) é confiável e só sai quando
	# muda, a cada 1 s, ou a 4 Hz enquanto alguém aguarda respawn/reanimação.
	# Posições trafegam no fluxo binário de pose (_broadcast_poses).
	var states: Array = _states()
	var signature: Array = []
	var waiting := false
	for item in states:
		signature.append([item.id, item.health, item.shield, item.alive, item.generation, item.weapon_id, item.downed, item.respawns_left])
		if not bool(item.alive) or bool(item.downed): waiting = true
	var now := _now()
	var interval := SLOW_STATE_INTERVAL_DEAD if waiting else SLOW_STATE_INTERVAL
	var changed := signature != _slow_signature
	if force or changed or now - _slow_sent_at >= interval:
		_slow_signature = signature
		_slow_sent_at = now
		_snapshot_sequence += 1
		for peer_id in _peer_to_actor.keys():
			if not active:
				return
			_send_to_peer(int(peer_id), {"type": "snapshot", "states": states, "snapshot_seq": _snapshot_sequence}, true)
	for peer_id in _peer_to_actor.keys():
		if not active:
			return
		_send_weapon(int(peer_id), force)
	if force or changed:
		_broadcast_poses()


func _broadcast_poses() -> void:
	if not active or _peer_to_actor.is_empty():
		return
	var poses: Array = []
	for peer_id in _peer_to_actor.keys():
		var state: Dictionary = _rules.get_state(int(_peer_to_actor[peer_id]))
		if state.is_empty():
			continue
		poses.append({"id": int(peer_id), "position": state.position, "yaw": float(state.yaw), "pitch": float(state.get("pitch", 0.0)),
				"motion": int(state.motion), "alive": bool(state.alive), "aiming": bool(state.get("aiming", false)),
				"downed": bool(state.get("downed", false)), "generation": int(state.generation), "input_seq": int(_input_sequences.get(peer_id, 0))})
	_pose_sequence += 1
	var bytes := PoseCodec.encode(_pose_sequence, _now(), poses)
	for peer_id in _peer_to_actor.keys():
		var id := int(peer_id)
		if id == 1 and host_mode:
			call_deferred("_deliver_host", {"type": "pose", "bytes": bytes}, _delivery_generation)
		elif _peer != null and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and multiplayer.get_peers().has(id):
			var destination := _peer.get_peer(id)
			if destination != null and destination.get_state() == ENetPacketPeer.STATE_CONNECTED:
				_server_pose.rpc_id(id, bytes)


func _send_correction(peer_id: int, state: Dictionary, now: float) -> void:
	# O cliente só reposiciona o próprio personagem com esta mensagem explícita.
	if now - float(_correction_sent_at.get(peer_id, -100.0)) < CORRECTION_INTERVAL:
		return
	_correction_sent_at[peer_id] = now
	var at: Vector3 = state.position
	_send_to_peer(peer_id, {"type": "correction", "position": [at.x, at.y, at.z], "generation": int(state.generation)}, true)


## Estatísticas reais do ENet para o indicador de conexão (cliente).
func get_connection_stats() -> Dictionary:
	if not active:
		return {"ping_ms": -1, "loss": 0.0, "host": false}
	if host_mode:
		return {"ping_ms": 0, "loss": 0.0, "host": true}
	if _peer == null or _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return {"ping_ms": -1, "loss": 0.0, "host": false}
	var server := _peer.get_peer(1)
	if server == null:
		return {"ping_ms": -1, "loss": 0.0, "host": false}
	return {"ping_ms": int(server.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)),
			"loss": float(server.get_statistic(ENetPacketPeer.PEER_PACKET_LOSS)) / float(ENetPacketPeer.PACKET_LOSS_SCALE), "host": false}


func _zombie_players() -> Dictionary:
	var players: Dictionary = {}
	for peer_id in _peer_to_actor:
		players[int(peer_id)] = _rules.get_state(int(_peer_to_actor[peer_id]))
	# 0.2.1: bots em terra também atraem (e enfrentam) a horda corrompida.
	if _battle != null and game_mode == "battle_royale":
		var bots: Dictionary = _battle.zombie_target_players()
		for actor in bots:
			if not players.has(int(actor)): players[int(actor)] = bots[actor]
	return players


func _tick_zombies(delta: float, now: float) -> void:
	for attack in _zombies.step(delta, _zombie_players(), now):
		var wire_target: int = int(attack.target)
		if _peer_to_actor.has(wire_target):
			_rules.damage_player(int(_peer_to_actor[wire_target]), int(attack.damage), now)
		elif _battle != null and _battle.actors.has(wire_target):
			_battle.damage_from_zombie(wire_target, int(attack.damage), now)
	_flush_life_events()
	if game_mode == "zombies":
		if _zombies.has_method("take_events"):
			for event in _zombies.take_events():
				_broadcast_message({"type": "stage_event", "data": event})
				if str(event.get("kind", "")) == "wave_completed": _zombie_wave_resources(event, now)
				if str(event.get("kind", "")) == "match_finished": _finish_zombie_results(true)
		var anyone_available := false
		for actor in _peer_to_actor.values():
			var state := _rules.get_state(int(actor))
			if bool(state.get("alive", false)) or bool(state.get("downed", false)) or _rules.respawns_left(int(actor)) != 0: anyone_available = true
		if not anyone_available: _finish_zombie_results(false)
	_broadcast_zombies()


func _broadcast_zombies(force: bool = false) -> void:
	if not active or not host_mode:
		return
	var state: Dictionary = _zombies.snapshot()
	# 0.1.7: sem inimigos (BR/PvP), o estado vazio é enviado uma única vez.
	var empty: bool = game_mode in ["battle_royale", "pvp"] and state.get("enemies", []).is_empty()
	if empty and _zombies_sent_empty and not force:
		return
	_zombies_sent_empty = empty
	_zombie_sequence += 1
	state.sequence = _zombie_sequence
	for peer_id in _peer_to_actor.keys():
		_send_to_peer(int(peer_id), {"type": "zombies", "snapshot": state, "zombie_seq": _zombie_sequence}, force)


func _broadcast_zombie_event(event: Dictionary) -> void:
	for peer_id in _peer_to_actor.keys():
		_send_to_peer(int(peer_id), {"type": "zombie_event", "event": event}, true)


func _event(event: Dictionary) -> Dictionary:
	var result: Dictionary = event.duplicate(true)
	result.shooter_actor = int(event.get("shooter", 0))
	result.target_actor = int(event.get("target", 0))
	result.shooter = _wire_actor(int(event.get("shooter", 0)))
	result.target = _wire_actor(int(event.get("target", 0)))
	for hit in result.get("hits", []):
		hit.target_actor = int(hit.get("target", 0))
		hit.target = _wire_actor(int(hit.get("target", 0)))
		for key in ["victim_id", "shooter", "killer_id"]:
			if hit.has(key): hit[key] = _wire_actor(int(hit[key]))
	for key in ["origin", "end"]:
		var point: Vector3 = event.get(key, Vector3.ZERO)
		result[key] = [point.x, point.y, point.z]
	result.hit = int(result.target) != 0 or (event.origin as Vector3).distance_to(event.end) < float(Catalog.get_weapon(str(event.weapon_id)).range) - 0.02
	result.normal = [0.0, 1.0, 0.0]
	return result


func _send_to_peer(peer_id: int, message: Dictionary, reliable: bool) -> void:
	if peer_id == 1 and host_mode:
		# ACKs do host também passam pelo próximo ciclo. send_reload/send_equip
		# precisam retornar o nonce antes de o controlador receber a confirmação.
		call_deferred("_deliver_host", message.duplicate(true), _delivery_generation)
	elif _peer != null and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		if not multiplayer.get_peers().has(peer_id):
			return
		var destination := _peer.get_peer(peer_id)
		if destination == null or destination.get_state() != ENetPacketPeer.STATE_CONNECTED:
			return
		# Pacotes grandes usam fragmentação confiável; não ultrapassar o MTU em modo não confiável.
		if reliable or var_to_bytes(message).size() > 1100:
			_server_packet.rpc_id(peer_id, message)
		else:
			_server_snapshot.rpc_id(peer_id, message)


func _deliver_host(message: Dictionary, generation: int) -> void:
	if active and host_mode and generation == _delivery_generation:
		_accept_server_message(message)


@rpc("authority", "call_remote", "reliable", 2)
func _server_packet(message: Dictionary) -> void:
	if active and not host_mode:
		_accept_server_message(message)


@rpc("authority", "call_remote", "unreliable_ordered", 4)
func _server_battle_motion(bytes: PackedByteArray) -> void:
	if active and not host_mode and _joined:
		message_received.emit({"type": "battle_motion", "bytes": bytes})


@rpc("authority", "call_remote", "unreliable_ordered", 3)
func _server_pose(bytes: PackedByteArray) -> void:
	if active and not host_mode and _joined:
		message_received.emit({"type": "pose", "bytes": bytes})


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _server_snapshot(message: Dictionary) -> void:
	if active and not host_mode and _joined:
		_accept_server_message(message)


func _accept_server_message(message: Dictionary) -> void:
	var kind := str(message.get("type", ""))
	if kind in ["joined", "snapshot"]:
		# Controle e snapshots usam canais distintos; sequência global impede
		# um pacote confiável antigo de desfazer posição/vida/respawn mais novos.
		var sequence: int = int(message.get("snapshot_seq", -1))
		if sequence <= _last_snapshot_sequence:
			return
		_last_snapshot_sequence = sequence
	if kind == "zombies":
		var sequence: int = int(message.get("zombie_seq", -1))
		if sequence <= _last_zombie_sequence:
			return
		_last_zombie_sequence = sequence
	if kind == "joined":
		_joined = true
		if message.get("zombie_snapshot") is Dictionary:
			_last_zombie_sequence = maxi(_last_zombie_sequence, int(message.zombie_snapshot.get("sequence", -1)))
		game_mode = str(message.get("game_mode", "explore"))
		if game_mode not in ["explore", "zombies", "pvp", "battle_royale"]: game_mode = "explore"
	message_received.emit(message)


func _disconnect_peer(peer_id: int) -> void:
	if _peer != null:
		_peer.disconnect_peer(peer_id)


func _blocked_distance(origin: Vector3, end: Vector3) -> float:
	var distance: float = origin.distance_to(end)
	if distance < 0.0001:
		return 0.0
	var direction: Vector3 = (end - origin) / distance
	if is_instance_valid(_terrain) and _terrain.is_inside_tree():
		var query := PhysicsRayQueryParameters3D.create(origin, end, 1)
		var hit: Dictionary = _terrain.get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			distance = origin.distance_to(hit.position)
	# The physical pool contains only nearby trunks. Query the static index so
	# all distant trees still block bots/shots without780 capsule solves per ray.
	var seen: Dictionary = {}
	var low := Vector2i(floori(minf(origin.x, end.x) / TREE_CELL_SIZE), floori(minf(origin.z, end.z) / TREE_CELL_SIZE))
	var high := Vector2i(floori(maxf(origin.x, end.x) / TREE_CELL_SIZE), floori(maxf(origin.z, end.z) / TREE_CELL_SIZE))
	for x in range(low.x, high.x + 1):
		for z in range(low.y, high.y + 1):
			for index in _tree_cells.get(Vector2i(x, z), []):
				if seen.has(index): continue
				seen[index] = true
				var size: float = _tree_scales[index]
				tree_capsule_tests += 1
				var tree_distance: float = Rules.ray_capsule(origin, direction, _tree_positions[index], .46 * size, 3.4 * size)
				if tree_distance >= 0.0: distance = minf(distance, tree_distance)
	return distance


func _index_tree_colliders() -> void:
	_tree_cells.clear()
	for index in mini(_tree_positions.size(), _tree_scales.size()):
		var point := _tree_positions[index]
		var radius := .46 * _tree_scales[index]
		var low := Vector2i(floori((point.x - radius) / TREE_CELL_SIZE), floori((point.z - radius) / TREE_CELL_SIZE))
		var high := Vector2i(floori((point.x + radius) / TREE_CELL_SIZE), floori((point.z + radius) / TREE_CELL_SIZE))
		for x in range(low.x, high.x + 1):
			for z in range(low.y, high.y + 1):
				var cell := Vector2i(x, z)
				if not _tree_cells.has(cell): _tree_cells[cell] = []
				_tree_cells[cell].append(index)


static func _vector(value: Variant) -> Vector3:
	if value is Array and value.size() == 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return Vector3.INF


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _broadcast_message(message: Dictionary, targets: Array = []) -> void:
	for peer in _peer_to_actor:
		if targets.is_empty() or int(peer) in targets:
			_send_to_peer(int(peer), message, true)


func _broadcast_social() -> void:
	for peer in _peer_to_actor:
		var state := _rules.get_state(int(_peer_to_actor[peer]))
		if _social.profiles.has(peer) and not state.is_empty():
			if _pvp != null and _pvp.teams.has(peer):
				_social.profiles[peer].squad_id = 1000000 + int(_pvp.teams[peer])
				_social.profiles[peer].team_id = int(_pvp.teams[peer])
			state.squad_id = int(_social.profiles[peer].squad_id)
	_broadcast_message({"type": "social", "data": _social.snapshot()})
	for peer in _peer_to_actor:
		_send_to_peer(int(peer), {"type": "marker_state", "data": _social.marker_snapshot(int(peer), _now())}, true)


func _broadcast_feed(event: Dictionary) -> void:
	var data := event.duplicate(true)
	var killer := _actor_name(int(data.get("killer_id", 0)))
	var victim := _actor_name(int(data.get("victim_id", 0)))
	data.killer = killer
	data.victim = victim
	match str(data.get("kind", "")):
		"join": data.text = victim + " entrou no servidor"
		"leave": data.text = victim + " saiu do servidor"
		"kill": data.text = killer + " eliminou " + victim
		"zombie_kill": data.text = killer + " eliminou um zumbi"
		"downed": data.text = killer + " derrubou " + victim
		"revive": data.text = killer + " reviveu " + victim
		"spawn": data.text = victim + " reapareceu"
	_broadcast_message({"type": "feed", "data": data})


func _flush_life_events(weapon: String = "") -> void:
	if _rules.life_events.is_empty():
		return
	for item in _rules.life_events:
		var killer := _wire_actor(int(item.get("shooter", 0)))
		var victim := _wire_actor(int(item.get("target", 0)))
		if str(item.kind) == "kill" and killer > 0 and killer != victim:
			_social.award(killer, false)
		var at: Vector3 = _rules.get_state(int(item.get("target", 0))).get("position", Vector3.ZERO)
		_broadcast_feed({"kind": str(item.kind), "event_id": item.get("event_id", 0), "killer_id": killer, "victim_id": victim, "weapon_id": weapon, "reason": item.get("reason", ""), "position": item.get("position", [at.x, at.y, at.z]), "confirmed": true, "headshot": bool(item.get("headshot", false)), "total_kills": int(_rules.get_state(int(item.get("shooter", 0))).get("kills", 0)), "match_id": _match_id})
	_rules.life_events.clear()
	_broadcast_social()


func _handle_social(peer: int, message: Dictionary, now: float) -> bool:
	match str(message.get("type", "")):
		"profile":
			_social.update_cosmetics(peer, message.get("profile", {}))
			_broadcast_social()
		"chat":
			var data := _social.chat(peer, str(message.get("text", "")), now)
			if not data.is_empty():
				_broadcast_message({"type": "chat", "data": data})
		"emote":
			var state := _rules.get_state(int(_peer_to_actor.get(peer, 0)))
			if bool(state.get("alive", false)) and _social.profiles.has(peer):
				var id := str(message.get("emote", ""))
				if id.is_empty() or id in Social.EMOTE_IDS:
					_cancel_stage_use(int(_peer_to_actor[peer]), now)
					_social.profiles[peer].active_emote = id
					_social.profiles[peer].emote_revision = int(_social.profiles[peer].get("emote_revision", 0)) + 1
					_broadcast_social()
		"marker":
			var point := _vector(message.get("position", []))
			if point.is_finite() and _zombie_height.is_valid():
				point.y = float(_zombie_height.call(point.x, point.z)) + 0.05
			elif point.is_finite() and is_instance_valid(_terrain):
				point.y = float(_terrain.get_height(point.x, point.z)) + 0.05
			var data := _social.marker(peer, point, now, bool(message.get("cancelled", false)))
			if not data.is_empty():
				_broadcast_message({"type": "marker", "data": data}, _social.members(peer))
		"squad_invite":
			if game_mode == "pvp" or (game_mode == "battle_royale" and match_started): return true
			var data := _social.request_invite(peer, int(message.get("target", 0)), now)
			if not data.is_empty():
				_send_to_peer(int(data.to), {"type": "squad_invite", "data": data}, true)
			_broadcast_social()
		"squad_respond":
			if game_mode == "pvp" or (game_mode == "battle_royale" and match_started): return true
			_social.respond(peer, int(message.get("invitation", 0)), bool(message.get("accept", false)), now)
			_broadcast_social()
		_:
			return false
	return true


func _stop_emote(peer: int) -> void:
	if _social.profiles.has(peer) and not str(_social.profiles[peer].get("active_emote", "")).is_empty():
		_social.profiles[peer].active_emote = ""
		_social.profiles[peer].emote_revision = int(_social.profiles[peer].get("emote_revision", 0)) + 1
		_broadcast_social()


func _stage_has_weapon(actor: int, weapon: String) -> bool:
	return not _stage_ready or bool(_stage.has_weapon(actor, weapon))


func _stage_weapon_selected(actor: int, weapon: String) -> bool:
	if not _stage_ready or (weapon == "melee" and game_mode != "battle_royale"):
		return true
	var inventory: RefCounted = _stage.inventories[actor]
	return str(inventory.slots[int(inventory.selected)].get("id", "")) == weapon


func _cancel_stage_use(actor: int, now: float) -> void:
	if _stage_ready and _stage.actions.has(actor):
		var result: Dictionary = _stage.action(actor, {"type": "cancel_use"}, now)
		_stage_events(result.get("events", []))


func _stage_reserves(actor: int) -> Dictionary:
	if not _stage_ready or not _stage.inventories.has(actor):
		return {}
	return _stage.inventories[actor].reserves.duplicate()


func _stage_ammo_available(actor: int, weapon: String) -> int:
	var caliber := Items011.ammo_for_weapon(weapon)
	return int(_stage_reserves(actor).get(caliber, 0))


func _sync_stage_magazines(actor: int) -> void:
	if not _stage_ready or not _stage.inventories.has(actor):
		return
	var state := _rules.get_state(actor)
	var inventory: RefCounted = _stage.inventories[actor]
	var stack: Dictionary = inventory.slots[int(inventory.selected)]
	if Catalog.is_valid(str(state.get("weapon_id", ""))) and str(stack.get("id", "")) == str(state.weapon_id):
		stack.magazine = int(state.ammo)


func _restore_stage_magazines(actor: int) -> void:
	var state := _rules.get_state(actor)
	var inventory: RefCounted = _stage.inventories[actor]
	var stack: Dictionary = inventory.slots[int(inventory.selected)]
	var id := str(stack.get("id", ""))
	if Catalog.is_valid(id) and stack.has("magazine"):
		state.magazines[id] = clampi(int(stack.magazine), 0, int(Catalog.get_weapon(id).capacity))
		if id == str(state.weapon_id):
			state.ammo = int(state.magazines[id])


func _equip_stage_selection(actor: int, now: float) -> void:
	var inventory: RefCounted = _stage.inventories[actor]
	if int(inventory.selected) < 0 or int(inventory.selected) >= inventory.slots.size(): inventory.selected = 0
	if inventory.slots[int(inventory.selected)].is_empty():
		var fallback: int = inventory.find_item("melee")
		if fallback >= 0: inventory.selected = fallback
	var id := str(inventory.slots[int(inventory.selected)].get("id", ""))
	var state := _rules.get_state(actor)
	state.reload_until = 0.0
	state.reload_weapon = ""
	if not Catalog.is_valid(id):
		if game_mode == "battle_royale":
			state.weapon_id = ""
			state.ammo = 0
			state.equip_revision = int(state.equip_revision) + 1
			if _actor_to_peer.has(actor): _send_weapon(int(_actor_to_peer[actor]), true)
		return
	if _rules.equip(actor, id, now):
		_restore_stage_magazines(actor)
		state.equip_revision = int(state.equip_revision) + 1
		if _actor_to_peer.has(actor): _send_weapon(int(_actor_to_peer[actor]), true)


func _pvp_spectator_state(viewer: int, now: float) -> Dictionary:
	# Only a dead participant receives the inventory of an authority-selected
	# living human. No client can request arbitrary opponents' inventories.
	var own := _rules.get_state(viewer)
	if game_mode != "pvp" or not match_started or _pvp == null or not bool(_pvp.active) or bool(_pvp.finished) or own.is_empty() or bool(own.get("alive", false)):
		_pvp_spectator_targets.erase(viewer)
		return {"active": false}
	var living: Array[int] = []
	for id in _actor_to_peer:
		if int(_actor_to_peer[id]) > 0 and bool(_rules.get_state(int(id)).get("alive", false)):
			living.append(int(id))
	living.sort()
	var next := int(_pvp_spectator_targets.get(viewer, viewer))
	var seen: Dictionary = {}
	while next > 0 and not seen.has(next):
		seen[next] = true
		if next != viewer and living.has(next): break
		next = int(_rules.get_state(next).get("knocked_by", 0))
	if not living.has(next): next = living[0] if not living.is_empty() else 0
	if next <= 0 or not _stage.inventories.has(next): return {"active": false}
	_pvp_spectator_targets[viewer] = next
	var state := _rules.get_state(next)
	var inventory: RefCounted = _stage.inventories[next]
	var slots: Array = inventory.snapshot()
	var selected := clampi(int(inventory.selected), 0, slots.size() - 1)
	var current: Dictionary = slots[selected]
	var magazine := int(current.get("magazine", 0))
	if str(current.get("id", "")) == str(state.get("weapon_id", "")):
		magazine = int(state.get("ammo", magazine))
		if not current.is_empty(): current.magazine = magazine
	var remaining := maxf(0.0, float(state.get("reload_until", 0.0)) - now)
	var action: Dictionary = _stage.actions.get(next, {}).duplicate(true)
	if not action.is_empty():
		action.remaining = maxf(0.0, float(action.get("started", now)) + float(action.get("duration", 0.0)) - now)
		action.erase("position")
		action.erase("damage_revision")
	var peer := _wire_actor(next)
	return {"active": true, "phase": "spectating", "transition": false, "peer_id": peer,
		"nick": str(_social.profiles.get(peer, {}).get("nick", state.get("nick", "Jogador"))),
		"health": int(state.get("health", 0)), "shield": int(state.get("shield", 0)), "kills": int(state.get("kills", 0)),
		"weapon_id": str(state.get("weapon_id", "")), "inventory": {"slots": slots, "selected": selected, "reserves": inventory.reserves.duplicate(true)},
		"ammo": magazine, "reloading": remaining > 0.0, "reload_remaining": remaining, "action": action,
		"alive": living.size(), "can_replay": false}


func _stage_snapshot(peer: int) -> Dictionary:
	if not _stage_ready or not _peer_to_actor.has(peer):
		return {}
	var actor := int(_peer_to_actor[peer])
	_sync_stage_magazines(actor)
	var data: Dictionary = _stage.snapshot(actor, _now())
	if game_mode == "pvp": data.spectator = _pvp_spectator_state(actor, _now())
	for grenade in data.get("grenades", []):
		grenade.owner = int(_actor_to_peer.get(int(grenade.get("owner", 0)), 0))
	return data


func _broadcast_stage(force := false) -> void:
	if not _stage_ready:
		return
	for peer in _peer_to_actor:
		var data := _stage_snapshot(int(peer))
		var fingerprint := data.duplicate(true)
		fingerprint.erase("now")
		var signature := hash(fingerprint)
		if force or signature != int(_stage_signatures.get(peer, 0)) or _now() - float(_stage_sent_at.get(peer, -100.0)) >= 1.0:
			_stage_signatures[peer] = signature
			_stage_sent_at[peer] = _now()
			_send_to_peer(int(peer), {"type": "stage_state", "data": data}, true)


func _stage_events(events: Array) -> void:
	for original in events:
		if not original is Dictionary:
			continue
		if str(original.get("kind", "")) == "explosion":
			_apply_explosion(original)
		var event: Dictionary = original.duplicate(true)
		for key in ["player", "owner"]:
			if event.has(key):
				event[key] = _wire_actor(int(event[key]))
		_broadcast_message({"type": "stage_event", "data": event})


func _apply_explosion(event: Dictionary) -> void:
	if _rules.match_finished: return
	var at := _vector(event.get("position", []))
	if not at.is_finite():
		return
	var radius := clampf(float(event.get("radius", 7.5)), 0.1, 12.0)
	var source_actor := int(event.get("owner", 0))
	if float(event.get("impulse", 0.0)) > 0.0:
		# Granada de Impulso: sem dano. Libera o deslocamento extra de quem foi
		# lançado (o cliente se empurra) e lança os bots da partida.
		for actor in _rules.peer_rooms:
			var pushed := _rules.get_state(int(actor))
			if bool(pushed.get("alive", false)) and _rules.has_method("grant_impulse"):
				var body: Vector3 = pushed.position + Vector3.UP * 0.9
				if at.distance_to(body) < radius and _blocked_distance(at + Vector3.UP * 0.12, body) >= at.distance_to(body) - 0.25:
					_rules.grant_impulse(int(actor), _now())
		if _battle != null and _battle.has_method("apply_impulse"):
			_battle.apply_impulse(at, radius, float(event.get("impulse", 17.0)))
		return
	var wire_owner := int(_actor_to_peer.get(source_actor, 0))
	for actor in _rules.peer_rooms:
		var state := _rules.get_state(int(actor))
		if not bool(state.get("alive", false)) or (int(actor) != source_actor and ((not _rules.friendly_fire and game_mode != "pvp") or _rules._allied(source_actor, int(actor)))):
			continue
		var target: Vector3 = state.position + Vector3.UP * 0.9
		var distance := at.distance_to(target)
		if distance >= radius or _blocked_distance(at + Vector3.UP * 0.12, target) < distance - 0.25:
			continue
		var damage := maxi(1, roundi(float(event.get("damage", 100)) * (1.0 - distance / radius)))
		var result := _rules.damage_player(int(actor), damage, _now(), source_actor)
		result.kind = "damage"
		result.owner = wire_owner
		result.target = _wire_actor(int(actor))
		for key in ["victim_id", "shooter", "killer_id"]:
			if result.has(key): result[key] = _wire_actor(int(result[key]))
		_broadcast_message({"type": "stage_event", "data": result})
	if _environment != null:
		_world_events(_environment.damage_radius(at, radius, int(event.get("damage", 100)), _now()))
	for hit in _zombies.radial_damage(at, radius, int(event.get("damage", 100)), _now()):
		hit.shooter = wire_owner
		hit.weapon_id = "grenade"
		hit.kind = "death" if bool(hit.killed) else "hit"
		_broadcast_zombie_event(hit)
		if bool(hit.killed):
			_zombie_kill_resources(hit, "grenade", source_actor)
			_social.award(wire_owner, true)
			_broadcast_feed({"kind": "zombie_kill", "killer_id": wire_owner, "victim_id": int(hit.id), "weapon_id": "grenade"})
	_flush_life_events("grenade")
	_broadcast_social()


func _stage_collision(from: Vector3, to: Vector3) -> Dictionary:
	if is_instance_valid(_terrain) and _terrain.is_inside_tree():
		var query := PhysicsRayQueryParameters3D.create(from, to, 1)
		var hit := _terrain.get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			return {"position": hit.position, "normal": hit.normal,
				"chest_id": int(hit.collider.get_meta("loot_chest_id", 0)) if is_instance_valid(hit.get("collider")) else 0}
	var distance := from.distance_to(to)
	var blocked := _blocked_distance(from, to)
	if blocked < distance - 0.001:
		var direction := (to - from).normalized()
		return {"position": from + direction * blocked, "normal": -direction}
	return {}


func _apply_mode_rules() -> void:
	_rules.game_mode = game_mode
	_rules.allow_ocean_travel = true
	_rules.map_half_extent = 901.0
	_rules.respawn_limit = 2 if game_mode == "zombies" else (0 if game_mode in ["battle_royale", "pvp"] else -1)
	_rules.permanent_elimination = game_mode in ["battle_royale", "pvp"]


func _wire_actor(actor: int) -> int:
	return int(_actor_to_peer.get(actor, actor if actor >= 100001 else 0))


func _abort_loading(reason: String) -> void:
	if _loading_failed: return
	_loading_failed = true
	_broadcast_message({"type":"error", "message":reason})
	_fail.call_deferred(reason)


func _commit_loaded_match() -> void:
	if not _loading_active or _loading_failed or not _loading_peers.is_empty() or not _world_ready or not _stage_ready: return
	var now := _now()
	if game_mode == "pvp":
		var pvp := PvpRules.new()
		var validation := pvp.start(_rules, _peer_to_actor, pvp_options, now, _battle_height, _pvp_spawn_safe)
		if not bool(validation.get("ok", false)):
			_abort_loading(str(validation.get("error", "Equipes inválidas.")))
			return
		_pvp = pvp
	_loading_active = false
	_match_start_at = now
	_match_clock.start(now, _room_seed, game_mode)
	_ensure_battle()
	_broadcast_message({"type":"match_ready", "load_token":_match_id, "clock":_match_clock.snapshot(now)})
	_broadcast_social()
	_broadcast_snapshot(true)
	if _pvp != null: _broadcast_message({"type":"pvp_state", "data":_pvp.snapshot(now)})


func _ensure_battle() -> void:
	if game_mode != "battle_royale" or _battle != null or not _stage_ready or not match_started or _loading_active or _loading_failed:
		return
	var source: Script = load("res://network/battle_royale_rules_012.gd")
	if source == null:
		return
	_battle = source.new()
	for peer in _peer_to_actor:
		var actor := int(_peer_to_actor[peer])
		var state := _rules.get_state(actor)
		state.skin = str(_social.profiles.get(peer, {}).get("skin", "mr_shadow"))
		state.glider_color = str(_social.profiles.get(peer, {}).get("glider_color", "violet"))
		state.nick = str(_social.profiles.get(peer, {}).get("nick", "Jogador"))
	var code := _rules.get_room_code(int(_peer_to_actor.get(1, 2)))
	var callbacks := {"height": _battle_height, "blocked": _blocked_distance, "safe": _battle_safe, "ocean": _battle_ocean, "nav_points": _battle_nav_points(), "navigation_cache_id":NavCache.MAP_ID, "nav_exclude": _battle_nav_exclude, "zombie_targets": _battle_zombie_targets, "zombie_hit": _battle_zombie_hit}
	_battle.configure(_rules, _stage, code, _room_seed, str(battle_options.get("difficulty", "normal")), callbacks)
	_battle.start(_now(), _peer_to_actor.values(), mini(int(battle_options.get("bot_count", 0)), Rules.MAX_PLAYERS - _peer_to_actor.size()))
	_broadcast_battle()


func _battle_height(x: float, z: float) -> float:
	if _zombie_height.is_valid(): return float(_zombie_height.call(x,z))
	return float(_terrain.get_height(x,z)) if is_instance_valid(_terrain) else 0.0


func _battle_safe(x: float, z: float) -> bool:
	if absf(x) > 267.0 or absf(z) > 267.0: return false
	# Exclusions for zombie spawning reserve entire houses; BR walks through
	# doors and along actual floor colliders. Shallow inland rivers are walkable.
	if _battle_ocean(Vector3(x, -2.0, z)): return false
	if is_instance_valid(_terrain):
		var ground: float = float(_terrain.get_height(x,z))
		if _battle_height(x,z) > ground + 0.04: return true
		if _terrain.has_method("get_normal") and Vector3(_terrain.get_normal(x,z)).y < 0.68: return false
	return true


func _battle_zombie_targets() -> Array:
	var result: Array = []
	if _zombies == null or game_mode != "battle_royale": return result
	for id in _zombies.enemies:
		var enemy: Dictionary = _zombies.enemies[id]
		if bool(enemy.get("alive", false)) and bool(enemy.get("corrupted", false)):
			result.append({"id": int(id), "position": enemy.position})
	return result


func _battle_zombie_hit(owner: int, weapon: String, origin: Vector3, direction: Vector3, sequence: int, max_distance: float, melee: bool) -> Array:
	if _zombies == null: return []
	var now := _now()
	var hits: Array = _zombies.melee(origin, direction, sequence, now, max_distance) if melee \
			else _zombies.shoot(origin, direction, weapon, sequence, now, max_distance)
	for hit in hits:
		if bool(hit.killed): _zombie_kill_resources(hit, weapon, owner)
		var blood: Dictionary = hit.duplicate(true)
		blood.kind = "death" if bool(hit.killed) else "hit"
		blood.shooter = _wire_actor(owner)
		_broadcast_zombie_event(blood)
	return hits


func _battle_nav_exclude(x: float, z: float) -> bool:
	if not is_instance_valid(_terrain): return false
	var world: Node = _terrain.get_parent()
	return is_instance_valid(world) and world.has_method("is_bot_navigation_blocked") and bool(world.is_bot_navigation_blocked(x, z))


func _battle_nav_points() -> Array:
	var points: Array = []
	if not is_instance_valid(_terrain): return points
	var world: Node = _terrain.get_parent()
	if is_instance_valid(world) and world.has_method("get_bot_navigation_points"):
		points.append_array(world.get_bot_navigation_points())
	if _terrain.has_method("get_mountain_routes"):
		for route in _terrain.get_mountain_routes():
			for point in route: points.append(point)
	return points


func _battle_ocean(at: Vector3) -> bool:
	if not at.is_finite(): return true

	return ((maxf(absf(at.x), absf(at.z)) >= 288.0 and at.y <= -1.8) or maxf(absf(at.x), absf(at.z)) > 900.0 or at.y < -80.0)


func _battle_snapshot(peer: int) -> Dictionary:
	if _battle == null: return {}
	var data: Dictionary = _battle.snapshot(_now(), int(_peer_to_actor.get(peer, 0)))
	for participant in data.get("participants", []):
		if participant is Dictionary:
			participant.actor_id = int(participant.get("id", 0))
			participant.id = _wire_actor(int(participant.actor_id))
			if participant.has("squad_id"): participant.squad_id = _wire_actor(int(participant.squad_id))
			if participant.has("killer_id"): participant.killer_id = _wire_actor(int(participant.killer_id))
	data.spectator_target = _wire_actor(int(data.get("spectator_target", 0)))
	if data.get("spectator_inventory") is Dictionary and not data.spectator_inventory.is_empty():
		data.spectator_inventory.actor_id = _wire_actor(int(data.spectator_inventory.get("actor_id", 0)))
	if data.get("result") is Dictionary:
		if data.result.has("killer_id"): data.result.killer_id = _wire_actor(int(data.result.killer_id))
		var winners: Array = []
		for winner in data.result.get("winner_ids", []): winners.append(_wire_actor(int(winner)))
		data.result.winner_ids = winners
	data.local_actor_id = int(_peer_to_actor.get(peer, 0))
	return data


func _broadcast_battle() -> void:
	# 0.1.7: o estado completo (~15 KB com 26 participantes) ia 10x/s pelo canal
	# confiável fragmentado. Agora segue só quando a parte lenta muda ou a cada
	# BATTLE_FULL_INTERVAL; o movimento vai no pacote binário _broadcast_battle_motion.
	if _battle == null: return
	var now := _now()
	for peer in _peer_to_actor:
		var id := int(peer)
		var data := _battle_snapshot(id)
		var signature := PoseCodec.battle_signature(data)
		if _net_debug and signature != int(_battle_signatures.get(id, 0)) and _battle_debug_last.has(id):
			_debug_diff("battle", _battle_debug_last[id], data)
		if _net_debug: _battle_debug_last[id] = data.duplicate(true)
		if signature != int(_battle_signatures.get(id, 0)) or now - float(_battle_full_sent_at.get(id, -100.0)) >= BATTLE_FULL_INTERVAL:
			_battle_signatures[id] = signature
			_battle_full_sent_at[id] = now
			_send_to_peer(id, {"type": "battle_state", "data": data}, true)
	_broadcast_battle_motion()


func _broadcast_battle_motion() -> void:
	if _battle == null: return
	var data: Dictionary = _battle.snapshot(_now(), 0)
	var participants: Array = []
	for participant in data.get("participants", []):
		if participant is Dictionary:
			var entry: Dictionary = participant.duplicate()
			entry.id = _wire_actor(int(participant.get("id", 0)))
			participants.append(entry)
	_battle_motion_sequence += 1
	var bytes := PoseCodec.encode_battle(_battle_motion_sequence, float(data.get("server_time", _now())), str(data.get("match_id", "")), data.get("storm", {}), participants)
	for peer in _peer_to_actor:
		var id := int(peer)
		if id == 1 and host_mode:
			call_deferred("_deliver_host", {"type": "battle_motion", "bytes": bytes}, _delivery_generation)
		elif _peer != null and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and multiplayer.get_peers().has(id):
			var destination := _peer.get_peer(id)
			if destination != null and destination.get_state() == ENetPacketPeer.STATE_CONNECTED:
				_server_battle_motion.rpc_id(id, bytes)


func _battle_events(events: Array) -> void:
	for original in events:
		if not original is Dictionary: continue
		var kind := str(original.get("kind", ""))
		if kind in ["shot", "melee", "bot_shot"]:
			var shot: Dictionary = original.get("event", original)
			if shot.get("origin") is Vector3:
				_damage_environment_ray(shot)
				_broadcast_message({"type": "shot", "event": _event(shot)})
		elif kind == "bot_reload":
			var actor_id := int(original.get("player", 0))
			var state: Dictionary = _rules.get_state(actor_id)
			if not state.is_empty():
				_stage_events([{"kind": "reload_started", "player": actor_id,
					"weapon_id": str(state.get("weapon_id", "")),
					"position": state.get("position", Vector3.ZERO)}])
		elif kind == "storm_damage":
			var damage_event: Dictionary = original.duplicate(true)
			damage_event.kind = "damage"
			damage_event.target = _wire_actor(int(original.get("target", 0)))
			for key in ["victim_id", "shooter", "killer_id"]:
				if damage_event.has(key): damage_event[key] = _wire_actor(int(damage_event[key]))
			_broadcast_message({"type": "stage_event", "data": damage_event})
		elif kind == "stage_event":
			_stage_events([original.get("data", original.get("event", {}))])
		elif kind == "match_finished":
			_finish_battle_results()
		elif kind in ["kill", "elimination", "battle_eliminated"]:
			_flush_life_events()
	for peer in _peer_to_actor:
		if _battle != null and not bool(_rules.get_state(int(_peer_to_actor[peer])).get("alive", false)):
			_deliver_battle_result(int(peer))
	if _battle != null and str(_battle.snapshot(_now()).get("phase", "")) == "finished":
		_finish_battle_results()


func _finish_battle_results() -> void:
	if _battle == null: return
	# The final confirmed kill must reach clients before their result screen.
	_flush_life_events()
	_rules.match_finished = true
	for peer in _peer_to_actor:
		_deliver_battle_result(int(peer))


func _deliver_battle_result(peer: int) -> void:
	if _battle == null: return
	var actor := int(_peer_to_actor.get(peer, 0))
	var result: Dictionary = _battle.result_for(actor)
	if result.is_empty(): return
	result.match_id = str(result.get("match_id", _match_id))
	result.mode = "battle_royale"
	result.finished = true
	result.global_finished = str(_battle.phase) == "finished"
	var wire_winners: Array = []
	for winner in result.get("winner_ids", []): wire_winners.append(_wire_actor(int(winner)))
	result.winner_ids = wire_winners
	for key in ["killer_id"]:
		if result.has(key): result[key] = _wire_actor(int(result[key]))
	if _results.has(peer):
		if not bool(result.global_finished) or bool(_results[peer].get("global_finished", false)): return
		var updated: Dictionary = _results[peer].duplicate(true)
		updated.global_finished = true
		updated.winner_ids = result.get("winner_ids", [])
		_results[peer] = updated
		_send_to_peer(peer, {"type": "match_result", "data": updated}, true)
		return
	result.won = bool(result.get("won", result.get("victory", false)))
	result.placement = int(result.get("placement", result.get("place", 0)))
	result.duration = float(result.get("duration", result.get("survival_seconds", 0.0)))
	result.kill_xp_credited = int(_social.profiles.get(peer, {}).get("xp", 0))
	_result_reward(result)
	_results[peer] = result
	_send_to_peer(peer, {"type": "match_result", "data": result}, true)


func _result_reward(result: Dictionary) -> void:
	if ResourceLoader.exists("res://scripts/match_rewards_012.gd"):
		var rewards: Script = load("res://scripts/match_rewards_012.gd")
		var stats := result.duplicate(true)
		if str(result.get("mode", game_mode)) == "zombies": stats.kills = int(result.get("zombie_kills", 0))
		var calculated: Dictionary = rewards.calculate(str(result.get("mode", game_mode)), stats, bool(result.get("won", false)))
		result.duration = float(result.get("duration", result.get("survival_seconds", 0.0)))
		result.stats = result.duplicate(true)
		result.rewards = calculated
		result.xp = int(calculated.get("xp", 0))
		result.finished = true


func _finish_zombie_results(won: bool) -> void:
	if game_mode != "zombies" or not _results.is_empty(): return
	_rules.match_finished = true
	if not won and _zombies.has_method("finish_defeat"): _zombies.finish_defeat()
	for peer in _peer_to_actor:
		var own: Dictionary = _social.profiles.get(peer, {})
		var result := {"match_id": _match_id, "mode": "zombies", "won": won, "finished": true, "placement": 1 if won else 0,
			"kills": int(own.get("kills", 0)), "zombie_kills": int(own.get("zombie_kills", 0)),
			"waves_completed": int(_zombies.get("waves_completed")), "wave": int(_zombies.wave),
			"survival_seconds": maxf(0.0, _now() - _match_start_at), "kill_xp_credited": int(own.get("xp", 0))}
		_result_reward(result)
		_results[peer] = result
		_send_to_peer(int(peer), {"type": "match_result", "data": result}, true)


func _zombie_wave_resources(event: Dictionary, now: float) -> void:
	var wave := int(event.get("wave", 0))
	if not _stage_ready or wave <= _zombie_resupply_wave: return
	_zombie_resupply_wave = wave
	if _stage.has_method("on_wave_completed"):
		_stage_events(_stage.on_wave_completed(event, now))
	_broadcast_stage(true)


func _zombie_kill_resources(event: Dictionary, weapon: String, actor: int) -> void:
	if _stage_ready and _stage.has_method("on_zombie_killed"):
		_stage_events(_stage.on_zombie_killed(event, weapon, actor))


func _world_snapshot() -> Dictionary:
	return {"figs": _environment.snapshot(), "revision": int(_environment.revision)} if _environment != null else {}


func _world_events(events: Array) -> void:
	for event in events:
		_broadcast_message({"type": "stage_event", "data": event})
	if not events.is_empty(): _broadcast_message({"type": "world_state", "data": _world_snapshot()})


func _damage_environment_ray(event: Dictionary) -> void:
	if _environment == null: return
	var weapon := Catalog.get_weapon(str(event.get("weapon_id", "rifle")))
	_world_events(_environment.damage_ray(event.origin, event.end, int(weapon.get("damage", 25)), _now()))


func _step_environment(delta: float, now: float) -> void:
	if _rules.match_finished: return
	var players: Dictionary = {}
	for actor in _rules.peer_rooms:
		var state := _rules.get_state(int(actor))
		players[int(actor)] = state
		if bool(state.get("alive", false)) and WorldRules.is_ocean(state.position):
			if _battle != null: _battle.eliminate(int(actor), "ocean", now)
			else: _rules.eliminate_player(int(actor), now, 0, "ocean")
	if _environment == null: return
	var storm_state: Dictionary = _battle.storm.snapshot(now) if _battle != null else {}
	for event in _environment.step(delta, players, now, storm_state):
		var target := int(event.get("target", 0))
		var state := _rules.get_state(target)
		if str(event.get("kind", "")) == "environment_heal" and bool(state.get("alive", false)):
			state.health = mini(100, int(state.health) + int(event.get("amount", 0)))
		elif str(event.get("kind", "")) == "environment_damage":
			_rules.damage_player(target, int(event.get("damage", 0)), now)
	_environment_clock += delta
	if _environment_clock >= 0.5:
		_environment_clock = 0.0
		_broadcast_message({"type": "world_state", "data": _world_snapshot()})


func _actor_name(wire_id: int) -> String:
	if _social.profiles.has(wire_id): return str(_social.profiles[wire_id].nick)
	return str(_rules.get_state(wire_id).get("nick", "Zumbi"))


func _battle_start_allowed() -> bool:
	if int(battle_options.get("bot_count", 0)) > 0: return true
	var factions := {}
	for actor in _peer_to_actor.values():
		var state := _rules.get_state(int(actor))
		factions[int(state.get("squad_id", actor))] = true
	return factions.size() >= 2


func _pvp_spawn_safe(x: float, z: float) -> bool:
	if not _battle_safe(x, z): return false
	if _spawn_validator.is_valid() and not bool(_spawn_validator.call(x, z)): return false
	var feet := Vector3(x, _battle_height(x, z) + 0.1, z)
	for offset in [Vector3(0.45, 0, 0), Vector3(-0.45, 0, 0), Vector3(0, 0, 0.45), Vector3(0, 0, -0.45)]:
		if _blocked_distance(feet + Vector3.UP * 0.85, feet + Vector3.UP * 0.85 + offset) < 0.43: return false
	return true


func _step_pvp() -> void:
	if _pvp == null: return
	var just_finished: bool = _pvp.step(_now())
	for peer in _peer_to_actor:
		var actor := int(_peer_to_actor[peer])
		if just_finished or (not bool(_rules.get_state(actor).get("alive", false)) and not _pvp.team_alive(int(peer))):
			_deliver_pvp_result(int(peer))
	var state: Dictionary = _pvp.snapshot(_now())
	var fingerprint := state.duplicate(true)
	fingerprint.erase("server_time")
	var signature := hash(fingerprint)
	if signature != _pvp_signature:
		_pvp_signature = signature
		_broadcast_message({"type": "pvp_state", "data": state})
	if just_finished: _broadcast_snapshot(true)


func _deliver_pvp_result(peer: int) -> void:
	if _pvp == null: return
	var data: Dictionary = _pvp.result_for(peer, _now())
	if data.is_empty(): return
	if _results.has(peer):
		if not bool(data.global_finished) or bool(_results[peer].get("global_finished", false)): return
		var updated: Dictionary = _results[peer].duplicate(true)
		for key in ["global_finished", "won", "placement", "team_kills"]: updated[key] = data[key]
		_results[peer] = updated
		_send_to_peer(peer, {"type": "match_result", "data": updated}, true)
		return
	data.match_id = _match_id
	data.mode = "pvp"
	data.kill_xp_credited = int(_social.profiles.get(peer, {}).get("xp", 0))
	_result_reward(data)
	_results[peer] = data
	_send_to_peer(peer, {"type": "match_result", "data": data}, true)
