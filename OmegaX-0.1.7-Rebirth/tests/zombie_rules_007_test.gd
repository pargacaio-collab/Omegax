extends SceneTree
## Domínio autoritativo real, sem abrir sockets ou criar modelos.
const Z = preload("res://network/zombie_rules.gd")
const R = preload("res://network/room_registry.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func world() -> RefCounted:
	var rules := Z.new()
	rules.configure(func(_x: float, _z: float): return 0.0)
	rules.set_mode("explore")
	return rules

func one_zombie(at: Vector3 = Vector3(0, 0, -5)) -> RefCounted:
	var rules: RefCounted = world()
	rules._started = true
	rules._spawn(at, 0.0, 0)
	return rules

func player(at: Vector3 = Vector3.ZERO, alive: bool = true) -> Dictionary:
	return {1: {"position": at, "alive": alive}}

func run() -> void:
	_test_modes_and_limits()
	_test_damage_and_occlusion()
	_test_ai_attacks()
	_test_registry_coop()
	_test_ambient_distribution()
	print("Zumbis 0.0.7: ", checks - failures, "/", checks, " verificações aprovadas (sem sockets).")
	quit(1 if failures > 0 else 0)

func _test_modes_and_limits() -> void:
	var rules: RefCounted = world()
	rules.configure(func(_x: float, _z: float): return 4.0, Callable(), [Vector3(20, 0, 20)])
	rules.step(.1, player(), .1)
	check(rules.alive_count(0) == 8 and rules.alive_count(1) == rules.CORRUPTED_ALIVE, "Exploração inicia oito zumbis ambientais (mais a horda fixa da floresta, 0.2.1), sem criar uma horda ilimitada.")
	check(rules.snapshot().mode == "explore" and rules.snapshot().wave == 0, "Exploração mantém o HUD sem número de onda ativo.")
	for enemy in rules.snapshot().enemies:
		if bool(enemy.corrupted): continue
		check(absf(float(enemy.position[1]) - 4.02) < .0001 and enemy.hp == 60, "Spawn segue o terreno e entrega vida inicial.")
	rules.set_mode("zombies")
	check(rules.enemies.is_empty() and rules.wave == 0 and rules.kills == 0, "Trocar modalidade reinicia entidades e progressão.")
	for tick in 20:
		rules.step(.25, {}, float(tick) * .25)
	check(rules.wave == 0 and rules.alive_count() == 0, "Sem jogador vivo a onda não nasce sozinha.")
	for tick in 13:
		rules.step(.25, player(), 5.0 + float(tick) * .25)
	check(rules.wave == 1 and rules.alive_count() > 0, "A primeira onda começa depois da contagem com jogadores vivos.")
	check(int(rules.snapshot().remaining) > 0, "A horda nasce gradualmente, sem criar todos os inimigos no mesmo quadro.")
	rules._pending_spawn = 100
	for tick in 100:
		rules.step(.25, player(), 10.0 + float(tick) * .25)
	check(rules.alive_count() <= Z.MAX_ENEMIES and rules.enemies.size() <= Z.MAX_ENEMIES, "Mesmo uma fila longa respeita o limite de dezoito registros.")
	check(rules.snapshot().enemies.size() <= 18 and int(rules.snapshot().remaining) > 0, "Snapshot e fila continuam limitados.")
	var before: int = rules.alive_count()
	rules.step(NAN, player(), 50.0)
	check(rules.alive_count() == before, "Tempo não finito é descartado.")
	var invalid := Z.new()
	var attempted: Array = []
	invalid.configure(func(x: float, z: float): attempted.append(Vector2(x, z)); return INF)
	invalid.set_mode("zombies")
	for tick in 24:
		invalid.step(.25, player(), float(tick) * .25)
	check(attempted.size() > 1 and attempted[0] != attempted[1], "Spawn inválido tenta outro ponto em vez de prender a onda numa coordenada.")
	check(invalid.alive_count() == 0 and int(invalid.snapshot().remaining) > 0, "Spawn inválido não publica posição infinita nem consome a fila.")
	var next_wave: RefCounted = world()
	next_wave.set_mode("zombies")
	next_wave._started = true
	next_wave.wave = 1
	next_wave._countdown = .2
	next_wave.step(.25, player(), 10.0)
	check(next_wave.wave == 2 and next_wave.alive_count() == 1, "Eliminar todos permite iniciar outra onda após o intervalo, com spawn gradual.")

func _test_damage_and_occlusion() -> void:
	var rules: RefCounted = one_zombie()
	var origin := Vector3(0, 1.20, 0)
	var direction := Vector3.FORWARD
	check(is_equal_approx(rules.raycast_distance(origin, Vector3(0, 1.20, -20)), 4.69), "Cápsula de zumbi corresponde ao corpo de raio0,31m.")
	var first: Array = rules.shoot(origin, direction, "rifle", 1, 1.0)
	check(first.size() == 1 and first[0].damage == 25 and first[0].hp == 35 and not first[0].killed, "Tiro de rifle causa dano autoritativo e informa o impacto.")
	check(first[0].position is Array and first[0].position.size() == 3, "Impacto fornece o ponto serializável para sangue e efeitos.")
	rules.shoot(origin, direction, "rifle", 2, 1.4)
	var final_hit: Array = rules.shoot(origin, direction, "rifle", 3, 1.8)
	check(final_hit.size() == 1 and final_hit[0].killed and final_hit[0].damage == 10, "Morte contabiliza apenas a vida restante, sem dano negativo.")
	check(rules.alive_count() == 0 and rules.kills == 1 and rules.snapshot().enemies[0].state == 3, "Morte gera pose própria e contagem única.")
	check(rules.shoot(origin, direction, "rifle", 4, 2.2).is_empty() and rules.kills == 1, "Cadáver não recebe nova morte nem dano repetido.")
	rules.step(.1, {}, 2.7)
	check(rules.enemies.is_empty(), "Cadáver sai do snapshot após o período curto de animação.")
	var blocked: RefCounted = one_zombie()
	blocked.configure(func(_x: float, _z: float): return 0.0, func(_a: Vector3, _b: Vector3): return .5)
	check(blocked.shoot(origin, direction, "sniper", 1, 2.0).is_empty(), "Parede impede dano mesmo com sniper.")
	check(blocked.shoot(origin, direction, "rifle", 2, 2.0, 2.0).is_empty(), "Limite de alvo mais próximo impede atirar através de um jogador.")
	check(blocked.shoot(Vector3.INF, direction, "rifle", 3, 2.0).is_empty(), "Origem não finita é recusada.")
	check(blocked.shoot(origin, Vector3.ZERO, "rifle", 3, 2.0).is_empty(), "Direção vazia é recusada.")
	check(blocked.shoot(origin, direction, "arbitrary", 3, 2.0).is_empty(), "Arma desconhecida é recusada.")
	var knife: RefCounted = one_zombie(Vector3(0, 0, -1.2))
	var melee: Array = knife.melee(Vector3(0, .85, 0), direction, 1, 2.0)
	check(melee.size() == 1 and melee[0].damage == 40 and melee[0].hp == 20, "Faca usa quarenta de dano a curta distância.")
	check(knife.melee(Vector3(0, .85, 0), -direction, 2, 2.7).is_empty(), "Corpo a corpo não acerta atrás do jogador.")
	check(knife.melee(Vector3(0, .85, 0), direction, 3, 3.0)[0].killed, "Segundo golpe válido pode matar o zumbi.")
	var shotgun: RefCounted = one_zombie()
	var hits: Array = shotgun.shoot(origin, direction, "shotgun", 1, 2.0)
	check(hits.size() == 1 and hits[0].damage > 25 and hits[0].killed, "Pellets de escopeta são agregados e causam dano próximo maior.")

func _test_ai_attacks() -> void:
	var rules: RefCounted = one_zombie(Vector3(0, 0, -1.2))
	var attacks: Array = rules.step(.1, player(), 2.0)
	check(attacks.size() == 1 and attacks[0].target == 1 and attacks[0].damage == 3, "Zumbi próximo ataca o jogador vivo com dano próprio.")
	check(rules.step(.1, player(), 2.2).is_empty(), "Ataque respeita intervalo e não ocorre a cada quadro.")
	check(rules.step(.1, player(Vector3.ZERO, false), 4.0).is_empty(), "Jogador morto não vira alvo de dano.")
	check(rules.step(.1, player(), 4.1).size() == 1, "Alvo vivo volta a ser atacado após o intervalo.")
	var distant: RefCounted = one_zombie(Vector3(0, 0, -8))
	var before: Vector3 = distant.enemies[1].position
	distant.step(.1, player(), 2.0)
	check((distant.enemies[1].position as Vector3).z > before.z and distant.snapshot().enemies[0].state == 1, "Perseguição anda na direção do jogador sem teleportar.")
	distant.configure(func(_x: float, _z: float): return 0.0, func(_a: Vector3, _b: Vector3): return 0.0)
	before = distant.enemies[1].position
	distant.step(.1, player(), 2.1)
	check(distant.enemies[1].position == before, "Obstáculo impede que a IA atravesse parede.")
	var ambient: RefCounted = one_zombie(Vector3(0, 0, -60))
	before = ambient.enemies[1].position
	ambient.step(.1, player(), 2.0)
	check(ambient.enemies[1].position == before and ambient.snapshot().enemies[0].state == 0, "Zumbi ambiental distante permanece ocioso.")

func _test_registry_coop() -> void:
	var rooms := R.new()
	rooms.configure(func(_x: float, _z: float): return 0.0)
	var code: String = rooms.create_room(2, 0.0).code
	rooms.join_room(3, code, 0.0)
	rooms.get_state(2).position = Vector3.ZERO
	rooms.get_state(3).position = Vector3(0, 0, -5)
	rooms.friendly_fire = false
	rooms.shoot(2, Vector3.FORWARD, 1, 2.0)
	check(rooms.get_state(3).health == 100, "Cooperativo desliga dano aos amigos.")
	rooms.friendly_fire = true
	rooms.shoot(2, Vector3.FORWARD, 2, 2.4)
	check(rooms.get_state(3).health == 75, "Exploração conserva o combate entre jogadores.")
	rooms.damage_player(3, 80, 3.0)
	check(not rooms.get_state(3).alive and rooms.get_state(3).health == 0, "Ataque de NPC usa a mesma morte autoritativa do jogador.")
	rooms.tick(6.1)
	check(rooms.get_state(3).alive and rooms.get_state(3).generation == 1, "Dano de zumbi preserva o respawn já existente.")
	check(rooms.damage_player(3, 20, 6.2).damage == 0, "Proteção de respawn também vale para ataques de NPC.")
	var npc: RefCounted = one_zombie(Vector3(0, 0, -2))
	rooms.set_npc_block(npc.raycast_distance)
	rooms.get_state(3).protected_until = 0.0
	rooms.shoot(2, Vector3.FORWARD, 3, 8.0)
	check(rooms.get_state(3).health == 100, "Zumbi na frente bloqueia tiro que antes atingiria amigo atrás.")


func _test_ambient_distribution() -> void:
	var points: Array = []
	for house in 7:
		for corner in 4:
			points.append(Vector3(-90.0 + float(house) * 30.0, 0.0, float(corner) * 2.0))
	var rules := Z.new()
	rules.configure(func(_x: float, _z: float): return 0.0, Callable(), points)
	rules.step(0.0, player(), 0.0)
	var areas: Dictionary = {}
	for enemy in rules.enemies.values():
		areas[roundi(((enemy.position as Vector3).x + 90.0) / 30.0)] = true
	check(areas.size() == 7, "Os zumbis ambientais se distribuem pelas sete áreas, sem concentrar todos nos primeiros abrigos.")
