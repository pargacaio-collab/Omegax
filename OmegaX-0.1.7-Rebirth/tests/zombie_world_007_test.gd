extends SceneTree
## Orquestração com regras e apresentação reais, sem sala ENet nem sockets.

const World = preload("res://scripts/zombie_world.gd")

class FakeTerrain:
	extends Node3D
	func get_height(_x: float, _z: float) -> float:
		return 0.0

class FakeSettlements:
	extends Node3D
	func get_zombie_spawn_points() -> Array:
		return [Vector3(40, 0, 40), Vector3(-40, 0, 40)]
	func get_walkable_height(_x: float, _z: float) -> float:
		return 0.02

class FakeCombat:
	extends Node
	signal local_attack(weapon_id: String, origin: Vector3, direction: Vector3, sequence: int, max_distance: float, melee: bool)
	var alive := true
	var damage: Array = []
	var hits := 0
	var statuses: Array = []
	func is_local_alive() -> bool:
		return alive
	func apply_enemy_damage(amount: int) -> void:
		damage.append(amount)
	func confirm_enemy_hit(_kind: String = "normal") -> void:
		hits += 1
	func set_zombie_status(data: Dictionary) -> void:
		statuses.append(data.duplicate(true))
	# A faca da 0.1.6 confirma o ponto de contato para o efeito local.
	var melee_impacts := 0
	func confirm_melee_impact(_origin: Vector3, _target: Variant, _key: String = "") -> void:
		melee_impacts += 1

class FakeSession:
	extends Node
	signal zombie_snapshot_received(data: Dictionary)
	signal zombie_event_received(data: Dictionary)
	signal room_left(reason: String)
	var game_mode := "explore"
	var joined := false
	var peer_id := 7
	var last_zombie_snapshot: Dictionary = {}
	func is_in_room() -> bool:
		return joined

class TestWorld:
	extends "res://scripts/zombie_world.gd"
	var test_session: Node
	func _resolve_session() -> Node:
		return test_session

var checks := 0
var failures := 0
var stage: Node3D
var terrain: FakeTerrain
var homes: FakeSettlements
var player: Node3D
var combat: FakeCombat
var session: FakeSession
var world: TestWorld


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func run() -> void:
	stage = Node3D.new()
	root.add_child(stage)
	terrain = FakeTerrain.new()
	homes = FakeSettlements.new()
	player = Node3D.new()
	combat = FakeCombat.new()
	session = FakeSession.new()
	for child in [terrain, homes, player, combat, session]:
		stage.add_child(child)
	world = TestWorld.new()
	world.test_session = session
	stage.add_child(world)
	_test_solo_setup_and_clock()
	_test_solo_damage()
	await _test_static_obstruction()
	_test_online_and_cleanup()
	stage.queue_free()
	await process_frame
	await create_timer(0.3, true).timeout
	print("Mundo zumbi 0.0.7: ", checks - failures, "/", checks, " verificações aprovadas (regras/apresentação reais; sem sockets).")
	quit(1 if failures > 0 else 0)


func _test_solo_setup_and_clock() -> void:
	world.configure(terrain, homes, player, combat)
	world.set_process(false)
	check(not world._online and world._rules != null, "Solo cria exatamente uma simulação autoritativa local.")
	check(world._rules.alive_count(0) == 8 and world.get_alive_count() == 8 + world._rules.CORRUPTED_ALIVE and world._presentation.get_pool_size() == 18,
			"Exploração inicia zumbis ambientais e conserva o pool limitado.")
	check(combat.statuses.size() == 1 and combat.statuses[0].mode == "explore", "Configurar atualiza a HUD com o modo correto.")
	check(is_equal_approx(world._height_at(40, 40), .02), "As alturas de pisos das casas alimentam a simulação.")
	world._process(.099)
	check(world._elapsed == 0.0 and combat.statuses.size() == 1, "A IA não roda a cada quadro antes do intervalo de cem milissegundos.")
	world._process(.002)
	check(is_equal_approx(world._elapsed, .1) and combat.statuses.size() == 2, "Um intervalo produz um tick e um snapshot.")
	world._process(100.0)
	check(world._elapsed <= .4, "Retornar de uma suspensão não dispara centenas de passos de IA.")
	world.clear()
	session.game_mode = "zombies"
	world.configure(terrain, homes, player, combat)
	world.set_process(false)
	check(world.get_snapshot().mode == "zombies" and world.get_snapshot().wave == 0,
			"O modo zumbi começa com contagem antes da primeira onda.")
	for tick in 34:
		world._process(.1)
	check(world.get_snapshot().wave == 1 and world.get_alive_count() > 0,
			"O relógio do controlador inicia a onda real do domínio.")


func spawn_single(at: Vector3) -> void:
	world._rules.reset()
	world._rules._started = true
	world._rules._spawn(at, world._elapsed, 0)
	world._publish_solo_snapshot()


func _test_solo_damage() -> void:
	spawn_single(Vector3(0, 0, -5))
	var baseline := combat.hits
	combat.local_attack.emit("rifle", Vector3(0, 1.2, 0), Vector3.FORWARD, 1, 100.0, false)
	check(world.get_snapshot().enemies[0].hp == 35 and combat.hits == baseline + 1,
			"Um tiro validado pelo controlador reduz a vida real e confirma o acerto.")
	var active_blood := 0
	for timer in world._presentation._blood._drop_time:
		if timer > 0.0:
			active_blood += 1
	check(active_blood > 0, "Um acerto real ativa o sangue estilizado do pool.")
	combat.local_attack.emit("rifle", Vector3(0, 1.2, 0), Vector3.FORWARD, 2, 100.0, false)
	combat.local_attack.emit("rifle", Vector3(0, 1.2, 0), Vector3.FORWARD, 3, 100.0, false)
	check(world.get_alive_count() == 0 and world.get_snapshot().enemies[0].hp == 0,
			"Os tiros seguintes matam uma vez e atualizam apresentação/HUD imediatamente.")
	spawn_single(Vector3(0, 0, -1.0))
	combat.local_attack.emit("melee", Vector3(0, .85, 0), Vector3.FORWARD, 4, 2.25, true)
	check(world.get_snapshot().enemies[0].hp == 20, "O caminho solo de corpo a corpo usa o dano próprio da faca.")
	combat.alive = false
	combat.local_attack.emit("sniper", Vector3(0, 1.2, 0), Vector3.FORWARD, 5, 240.0, false)
	check(world.get_snapshot().enemies[0].hp == 20, "Personagem morto não consegue causar dano por sinal atrasado.")
	combat.alive = true
	spawn_single(Vector3(0, 0, -1.0))
	world._rules.enemies[1].next_attack = 0.0
	var before := combat.damage.size()
	world._process(.11)
	check(combat.damage.size() == before + 1 and int(combat.damage.back()) > 0,
			"O ataque de um inimigo próximo chega à vida do personagem local.")
	combat.local_attack.emit("sniper", Vector3(0, 1.2, 0), Vector3.FORWARD, 6, NAN, false)
	check(world.get_alive_count() == 1, "Distância não finita nunca libera um ataque local.")


func _test_static_obstruction() -> void:
	spawn_single(Vector3(0, 0, -5))
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	wall.collision_mask = 0
	wall.position = Vector3(0, 1, -2)
	var shape_node := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2, 2, .2)
	shape_node.shape = box
	wall.add_child(shape_node)
	stage.add_child(wall)
	for tick in 3:
		await physics_frame
	check(world._blocked_distance(Vector3(0, 1.2, 0), Vector3(0, 1.2, -10)) < 2.1,
			"A consulta da IA enxerga a colisão física das construções.")
	combat.local_attack.emit("sniper", Vector3(0, 1.2, 0), Vector3.FORWARD, 7, 240.0, false)
	check(world.get_snapshot().enemies[0].hp == 60, "A arma não causa dano no zumbi atrás de uma parede real.")
	wall.queue_free()
	await process_frame


func packet(sequence: int, wave: int) -> Dictionary:
	return {"sequence": sequence, "mode": "zombies", "wave": wave, "alive": 1, "remaining": 2, "countdown": 0.0,
		"enemies": [{"id": 20, "position": [3.0, 0.02, -4.0], "yaw": 0.0, "hp": 60, "alive": true, "state": 1}]}


func _test_online_and_cleanup() -> void:
	world.clear()
	session.joined = true
	session.game_mode = "zombies"
	session.last_zombie_snapshot = packet(4, 2)
	world.configure(terrain, homes, player, combat)
	check(world._online and world._rules == null and not world.is_processing(),
			"Um cliente ou host conectado nunca cria uma segunda simulação visual de IA.")
	check(world.get_alive_count() == 1 and world.get_snapshot().wave == 2,
			"Entrar no mapa utiliza o snapshot já recebido antes de a cena carregar.")
	session.zombie_snapshot_received.emit(packet(6, 3))
	session.zombie_snapshot_received.emit(packet(5, 1))
	check(world.get_snapshot().wave == 3, "Um snapshot atrasado não faz a HUD regredir para outra onda.")
	var before := combat.hits
	var hit := {"id": 20, "damage": 25, "position": [3.0, 1.0, -4.0], "shooter": 8, "killed": false}
	session.zombie_event_received.emit(hit)
	check(combat.hits == before, "O disparo de um amigo não acende o marcador de acerto local.")
	hit.shooter = 7
	session.zombie_event_received.emit(hit)
	check(combat.hits == before + 1, "O evento autoritativo do dono confirma seu acerto.")
	combat.local_attack.emit("sniper", Vector3(0, 1.2, 0), Vector3.FORWARD, 9, 240.0, false)
	check(world.get_snapshot().enemies[0].hp == 60,
			"A apresentação online não aplica dano previsto nem duplica sangue da rede.")
	session.room_left.emit("Anfitrião saiu")
	check(world.get_snapshot().is_empty() and world._presentation == null and not world.is_processing(),
			"Sair da sala libera os registros, a apresentação e o processamento.")
	check(not session.is_connected("zombie_snapshot_received", world._on_remote_snapshot),
			"A cena antiga não recebe snapshots depois da saída.")
	session.zombie_snapshot_received.emit(packet(7, 4))
	check(world.get_snapshot().is_empty(), "Mensagens tardias não recriam inimigos na cena desmontada.")
