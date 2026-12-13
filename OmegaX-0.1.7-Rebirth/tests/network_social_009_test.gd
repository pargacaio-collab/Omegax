extends SceneTree
const Rules = preload("res://network/room_registry.gd")
const Social = preload("res://network/room_social_009.gd")
const Zombies = preload("res://network/zombie_rules.gd")
const Lan = preload("res://network/lan_discovery.gd")

class SimulatedPeer:
	extends "res://network/direct_peer.gd"
	var clock := 100.0
	var packets: Dictionary = {}
	func _now() -> float: return clock
	func _send_to_peer(id: int, message: Dictionary, reliable: bool) -> void:
		if not packets.has(id): packets[id] = []
		packets[id].append(message.duplicate(true))
	func _disconnect_peer(_id: int) -> void: pass

var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(description)
func host() -> SimulatedPeer:
	var peer := SimulatedPeer.new()
	peer.local_profile = {"nick": "Anfitriao", "profile_id": "host009", "skin": "mr_shadow"}
	root.add_child(peer)
	peer.set_process(false)
	peer.active = true
	peer.host_mode = true
	peer._initialize_host_rules()
	peer._rules.configure(func(_x: float, _z: float): return 0.0)
	return peer
func join(peer: SimulatedPeer, id: int, nick: String = "") -> void:
	peer._pending_peers[id] = peer.clock
	peer._receive_action(id, {"type": "hello", "version": SimulatedPeer.VERSION, "profile": {"nick": nick if not nick.is_empty() else "Jogador%d" % id, "profile_id": "id%d" % id}})
func has_packet(peer: SimulatedPeer, id: int, kind: String) -> bool:
	for message in peer.packets.get(id, []):
		if str(message.get("type", "")) == kind: return true
	return false
func run() -> void:
	var social := Social.new()
	check(not bool(social.register(99, {}).ok), "A autoridade exige nick explícito antes de entrar.")
	check(bool(social.register(1, {"nick": "Caio", "profile_id": "a"}).ok), "Nick aceito na sala.")
	check(not bool(social.register(2, {"nick": "caio"}).ok), "Nick duplicado sem distinção de maiúsculas é recusado.")
	social.register(2, {"nick": "Martin", "profile_id": "b"})
	check(str(social.profiles[1].active_emote).is_empty(), "Selecionar emote no perfil não inicia dança automaticamente.")
	var invitation := social.request_invite(1, 2, 0.0)
	check(not invitation.is_empty() and not social.same_squad(1, 2), "Convite existe, mas não forma equipe antes do aceite.")
	check(not social.respond(1, int(invitation.id), true, 1.0), "Apenas o destinatário pode aceitar convite.")
	check(social.respond(2, int(invitation.id), true, 1.0), "O destinatário aceita o convite válido.")
	check(social.same_squad(1, 2) and social.members(1).size() == 2, "Aliados compartilham equipe após aceite.")
	check(not social.chat(1, "Olá\n amigos", 2.0).is_empty(), "Chat aceita texto curto e limpa caracteres de controle.")
	check(social.chat(1, "spam", 2.2).is_empty(), "O servidor limita frequência do chat.")
	check(social.marker(1, Vector3.INF, 3.0).is_empty(), "Marcador não finito é recusado.")
	check(not social.marker(1, Vector3(4, 1, 8), 3.0).is_empty(), "Marcador possui coordenadas reais do mundo.")
	social.award(1, false)
	social.award(1, true)
	check(int(social.profiles[1].xp) == 125 and int(social.profiles[1].kills) == 1 and int(social.profiles[1].zombie_kills) == 1, "Mortes de jogadores e zumbis concedem XP distinto.")
	var lan := Lan.new()
	lan.max_capacity = 2
	lan._server_id = "1234567890abcdef"
	lan._server_port = 7000
	lan._player_count = 2
	var announcement := lan._announcement()
	var browser := Lan.new()
	check(browser._accept_room(announcement, "192.168.1.4", 1.0), "Descoberta aceita sala PVP com capacidade dois.")
	announcement.players = 3
	check(not browser._accept_room(announcement, "192.168.1.4", 1.0), "Descoberta recusa contagem acima da capacidade anunciada.")
	announcement.max = 32
	announcement.players = 32
	check(browser._accept_room(announcement, "192.168.1.4", 1.0), "Descoberta anuncia e aceita a capacidade expandida de 32 jogadores.")
	lan.free()
	browser.free()
	var rules := Rules.new()
	rules.manual_respawn = true
	rules.configure(func(_x: float, _z: float): return 0.0)
	for id in range(2, 34): check(bool(rules.public_room(id, 0.0).ok), "Vaga %d de 32 é admitida." % (id - 1))
	check(not bool(rules.public_room(34, 0.0).ok), "A sala recusa o 33º jogador.")
	var shooter: Dictionary = rules.get_state(2)
	var victim: Dictionary = rules.get_state(3)
	shooter.position = Vector3.ZERO
	victim.position = Vector3(0, 0, -10)
	victim.protected_until = 0.0
	for id in range(4, 34): rules.get_state(id).position = Vector3(80 + id, 0, 50)
	rules.equip(2, "sniper", 2.0)
	var hit := rules.shoot(2, Vector3(0, 0.03, -1).normalized(), 1, 2.0)
	check(bool(hit.ok) and int(hit.target) == 3 and bool(hit.killed), "A autoridade confirma a vítima e o hitkill de sniper.")
	check(bool(hit.hits[0].headshot), "A altura de impacto identifica headshot no servidor.")
	rules.tick(20.0)
	check(not bool(victim.alive), "Esperar o tempo não ressuscita automaticamente.")
	check(rules.request_respawn(3, 20.0) and bool(victim.alive), "Renascer exige pedido explícito após o tempo mínimo.")
	shooter.squad_id = 77
	victim.squad_id = 77
	shooter.position = Vector3.ZERO
	victim.position = Vector3(0, 0, -2)
	victim.protected_until = 0.0
	check(int(rules.shoot(2, Vector3.FORWARD, 2, 21.0).get("target", 0)) == 0, "Tiros não atingem aliados da mesma equipe.")
	rules.damage_player(3, 100, 22.0)
	check(bool(victim.downed) and not bool(victim.alive), "Um aliado vivo permite estado derrubado antes da eliminação.")
	check(not rules.request_respawn(3, 30.0), "Derrubados não podem ignorar a janela de resgate renascendo.")
	check(rules.request_revive(2, 3, 23.0), "Aliado próximo inicia o resgate temporizado.")
	check(rules.request_revive(2, 3, 24.0) and is_equal_approx(float(victim.revive_at), 27.0), "Repetir o pedido não reinicia o progresso de reviver.")
	rules.tick(26.0)
	check(bool(victim.downed), "Reviver não é instantâneo.")
	rules.tick(27.1)
	check(bool(victim.alive) and int(victim.health) == 35, "Resgate de quatro segundos restaura parte da vida.")
	victim.protected_until = 0.0
	rules.damage_player(3, 100, 30.0)
	rules.tick(61.0)
	check(not bool(victim.alive) and not bool(victim.downed), "Sem resgate, o aliado é eliminado ao fim da janela.")
	var zombie := Zombies.new()
	zombie.configure(func(_x: float, _z: float): return 0.0)
	zombie.set_mode("pvp")
	zombie.step(0.25, {1: {"position": Vector3.ZERO, "alive": true}}, 1.0)
	check(zombie.enemies.is_empty(), "PVP X1 não cria zumbis.")
	zombie.set_mode("explore")
	zombie.configure(func(_x: float, _z: float): return 0.0, Callable(), [], func(x: float, z: float): return absf(x) > 4 or absf(z) > 4)
	check(zombie._spawn(Vector3.ZERO, 1.0, 0), "O spawn procura ponto alternativo fora da construção.")
	check(absf(zombie.enemies[1].position.x) > 4 or absf(zombie.enemies[1].position.z) > 4, "O ponto alternativo respeita o validador de construções.")
	var peer := host()
	join(peer, 42)
	check(peer._peer_to_actor.size() == 2 and has_packet(peer, 42, "joined"), "A sala admite convidados no lobby antes de criar o mapa.")
	peer._receive_action(42, {"type": "chat", "text": "Olá lobby"})
	check(has_packet(peer, 1, "chat") and has_packet(peer, 42, "chat"), "O chat é distribuído enquanto todos aguardam no lobby.")
	peer._receive_action(42, {"type": "start_match"})
	check(not peer.match_started, "Um convidado não pode iniciar a partida do anfitrião.")
	peer._receive_action(1, {"type": "start_match"})
	check(peer.match_started and has_packet(peer, 42, "match_start"), "O anfitrião inicia a partida para todos.")
	peer._world_ready = true
	# 0.1.7: barreira de carregamento — o jogo só roda depois que todos
	# confirmam o mapa e a autoridade do estágio existe.
	peer._zombie_height = func(_x: float, _z: float): return 0.0
	peer.configure_stage_world(16, [])
	for member in peer._loading_peers.keys():
		peer._receive_action(int(member), {"type": "world_ready", "load_token": peer._match_id})
	peer._receive_action(42, {"type": "emote", "emote": "fusion_011"})
	check(str(peer._social.profiles[42].active_emote) == "fusion_011", "Emote ativo é replicado separadamente da seleção do armário.")
	var state: Dictionary = peer._rules.get_state(int(peer._peer_to_actor[42]))
	var at: Vector3 = state.position
	peer.clock += 1.0
	peer._receive_action(42, {"type": "move", "p": [at.x, at.y, at.z], "yaw": 0.0, "pitch": 0.0, "motion": 1, "generation": 0})
	check(str(peer._social.profiles[42].active_emote).is_empty(), "Movimento cancela o emote replicado.")
	var pvp := host()
	pvp.game_mode = "pvp"
	pvp.pvp_options.max_players = 2
	join(pvp, 42)
	join(pvp, 43)
	pvp._receive_action(1, {"type": "squad_invite", "target": 42})
	check(pvp._social.invites.is_empty(), "PVP X1 não aceita equipe que impediria o duelo.")
	check(pvp._peer_to_actor.size() == 2 and has_packet(pvp, 43, "error"), "A sala PVP X1 limita a dois jogadores.")
	peer.queue_free()
	pvp.queue_free()
	await process_frame
	print("Rede/social 0.0.9: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures else 0)
