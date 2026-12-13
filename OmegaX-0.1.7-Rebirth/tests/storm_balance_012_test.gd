extends SceneTree
const Cosmetics = preload("res://scripts/cosmetic_catalog.gd")
## Domínio real: relógio completo, dano ambiental e percepção sem renderização.
const Storm = preload("res://network/storm_rules_012.gd")
const Battle = preload("res://network/battle_royale_rules_012.gd")
const Rooms = preload("res://network/room_registry.gd")
const Stage = preload("res://scripts/stage_authority_011.gd")
const Weapons = preload("res://scripts/weapon_catalog.gd")
const Zombies = preload("res://network/zombie_rules.gd")
var checks := 0
var failures := 0

func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func fixture(bots: int = 2, overrides: Dictionary = {}) -> Dictionary:
	var rooms := Rooms.new()
	rooms.configure(func(_x, _z): return 2.0, func(a, b): return a.distance_to(b))
	var joined := rooms.create_room(2, 0)
	rooms.get_state(2).nick = "KuroBR"
	var stage := Stage.new()
	stage.configure(1212, "battle_royale", [], func(_x, _z): return 2.0)
	var battle := Battle.new()
	battle.configure(rooms, stage, joined.code, 1212, "normal", {
		"height": func(_x, _z): return 2.0,
		"safe": func(x, z): return absf(x) < 270 and absf(z) < 270,
		"blocked": func(a, b): return a.distance_to(b), "storm_config": overrides})
	battle.start(0.0, [2], bots)
	for id in battle.actors:
		battle.actors[id].flight_state = "ground"
		rooms.get_state(id).position = Vector3(0, 2.05, 0)
	return {"battle": battle, "rooms": rooms, "stage": stage}

func run() -> void:
	test_full_clock()
	test_modes_and_health()
	test_formation_and_transport()
	test_result_and_movement()
	test_perception_and_balance()
	print("Storm/balance012: ", checks - failures, "/", checks)
	quit(1 if failures else 0)

func test_full_clock() -> void:
	var storm := Storm.new()
	storm.configure(72, func(_x, _z): return 2.0, func(x, z): return absf(x) < 250 and absf(z) < 250)
	storm.start(0)
	var stages := {}
	var phases := {}
	var nested := true
	var land := true
	var radius := storm.current_radius
	for tick in 4600:
		var now := float(tick) * .25
		storm.step(.25, now)
		stages[storm.state] = true
		phases[storm.phase] = true
		nested = nested and storm.current_radius <= radius + .001
		if storm.state == "WARNING":
			nested = nested and storm.next_center.distance_to(storm.center) + storm.next_radius <= storm.current_radius + .001
			land = land and storm._valid(storm.next_center)
		if tick == int(Storm.DEFAULT_CONFIG.grace_seconds / .25) - 1: check(storm.state == "WAITING" and not storm.is_outside(Vector3(900, 2, 900)), "Graça não aplica tempestade.")
		radius = storm.current_radius
	check(stages.has_all(["WAITING", "WARNING", "SHRINKING", "PAUSED", "FINAL_PHASE"]), "Relógio percorre aviso, fechamento, pausa e fase final.")
	check(phases.size() == 9 and storm.phase == 8, "Todas as oito fases são alcançadas.")
	check(nested and land, "Círculos diminuem, permanecem aninhados e escolhem chão válido.")
	check(storm.current_radius == 0 and storm.is_outside(Vector3(storm.center.x, 2, storm.center.y)), "Círculo final não deixa imunidade num ponto infinitesimal.")
	storm.stop(1150)
	check(storm.step(.25, 1151, {2: {"alive": true, "position": Vector3(200, 2, 200)}}).is_empty() and storm.snapshot().state == "FINISHED", "Fim interrompe dano e relógio.")

func test_modes_and_health() -> void:
	for mode in ["explore", "zombies", "pvp"]:
		var storm := Storm.new()
		storm.configure(4, Callable(), Callable(), mode, {"grace_seconds": 0})
		storm.start(0)
		check(not storm.snapshot().enabled and storm.step(1, 999, {2: {"alive": true, "position": Vector3(999, 0, 999)}}).is_empty(), "Tempestade ausente em " + mode)
	var f := fixture(2, {"grace_seconds": 0, "initial_radius": 80.0, "radii": [30.0], "warnings": [.1], "shrinks": [1.0], "damage": [7]})
	var state: Dictionary = f.rooms.get_state(2)
	state.position = Vector3(230, 2.05, 230)
	state.shield = 100
	state.protected_until = 1000
	var storm_hits := 0
	for tick in 11:
		for event in f.battle.step(.1, float(tick) * .1):
			if event.kind == "storm_damage" and event.target == 2:
				storm_hits += 1
	check(storm_hits == 1 and state.health == 93 and state.shield == 100, "Tempestade aplica 7HP ignorando escudo e proteção inicial.")
	f.battle.cleanup()

func test_formation_and_transport() -> void:
	var storm := Storm.new()
	storm.configure(91, func(_x, _z): return 2.0, func(_x, _z): return true, "battle_royale", {"grace_seconds":1.0,"initial_radius":80.0,"radii":[30.0,10.0],"warnings":[1.0,1.0],"shrinks":[1.0,1.0],"pauses":[1.0,1.0],"damage":[7,9]})
	var far := Vector3(355,110,0)
	var players := {2:{"alive":true,"position":far},3:{"alive":true,"position":far}}
	var actors := {2:{"flight_state":"ship"},3:{"flight_state":"ground"}}
	storm.start(0)
	check(not storm.snapshot().zone_formed and not Storm.is_storm_exposed(far,storm.snapshot()), "Trajeto fora da ilha durante graça não é tempestade.")
	check(storm.step(.5,.5,players,actors).is_empty() and storm.guidance(far,.5).is_empty(), "Graça não emite dano nem fuga de tempestade.")
	storm.step(.5,1,players,actors)
	check(storm.state=="WARNING" and Storm.has_formed_zone(storm.snapshot()) and storm.snapshot().reveal_progress==0, "Primeira formação ativa exposição sem depender da animação de revelação.")
	check(not Storm.is_storm_exposed(far,storm.snapshot(),"battle_royale","ship") and Storm.is_storm_exposed(far,storm.snapshot()), "Mesma posição tem imunidade apenas durante transporte na nave.")
	var events: Array=storm.step(.5,1.5,players,actors)
	check(events.size()==1 and events[0].target==3, "Dano autoritativo usa contexto de voo separado do registro de jogadores.")
	for transition in [[2.0,"SHRINKING"],[3.0,"PAUSED"],[4.0,"WARNING"],[5.0,"SHRINKING"],[6.0,"FINAL_PHASE"]]:
		storm.step(.5,float(transition[0]),players,actors)
		check(storm.state==transition[1] and storm.is_outside(far) and not storm.is_outside(far,0.0,"ship") and not storm.is_outside(Vector3(storm.center.x,2,storm.center.y)), "Exposição real preservada e nave imune em "+str(transition[1]))
	actors[2].flight_state="fall"
	events=storm.step(.5,6.5,players,actors)
	check(events.size()==2 and events[0].target==2 and events[1].target==3, "Saltar restaura exposição verdadeira fora do círculo.")
	check(not Storm.is_storm_exposed(far,storm.snapshot(),"pvp") and not Storm.is_storm_exposed(Vector3.INF,storm.snapshot()), "Modo sem tempestade e coordenadas inválidas não expõem o ator.")
	storm.stop(7)
	check(not Storm.is_storm_exposed(far,storm.snapshot()), "Fim da partida encerra exposição.")
	# Exercise the production battle-to-storm handoff, whose registry does not
	# carry flight_state: only the separate actor table knows who is aboard.
	var f := fixture(2,{"grace_seconds":0.0,"initial_radius":80.0,"radii":[30.0],"warnings":[30.0],"damage":[7]})
	f.battle.actors[2].flight_state="ship"
	var passenger: Dictionary=f.rooms.get_state(2)
	passenger.position=far
	f.rooms.get_state(100001).position=far
	f.battle._tick_storm(.5,0)
	f.battle._tick_storm(.5,.5)
	check(passenger.health==100 and f.rooms.get_state(100001).health==93, "Domínio BR passa tabela de voo: nave preserva HP, jogador exposto recebe dano.")
	f.battle.actors[2].flight_state="fall"
	f.battle._tick_storm(.5,1)
	f.battle._tick_storm(.5,1.5)
	check(passenger.health==93, "Domínio BR volta a aplicar dano real após sair da nave.")
	f.battle.cleanup()

func test_result_and_movement() -> void:
	var f := fixture(2, {"grace_seconds": 0, "initial_radius": 250.0, "radii": [30.0], "warnings": [60.0]})
	var bot: Dictionary = f.rooms.get_state(100001)
	bot.position = Vector3(230, 2.05, 230)
	f.battle.step(.1, 0.0)
	var guidance: Dictionary = f.battle.storm.guidance(bot.position, .1)
	var before: Vector3 = bot.position
	f.battle.step(.1, .3)
	check(not guidance.is_empty() and (bot.position as Vector3).distance_to(before) > 0 and (bot.position as Vector3).distance_to(before) <= 2.31, "Bot caminha antes do fechamento respeitando velocidade física.")
	var victim: Dictionary = f.rooms.get_state(2)
	victim.protected_until = 0
	var death_position: Vector3 = victim.position
	f.rooms.damage_player(2, 100, 1, 100001)
	f.battle.step(.1, 1)
	var receipt: Dictionary = f.battle.result_for(2)
	check(receipt.finished and receipt.eliminated and not receipt.global_finished and f.battle.alive_count() == 2, "Resultado pessoal não encerra o mundo dos sobreviventes.")
	check(receipt.killer_id == 100001 and receipt.killer_nick == bot.nick and not receipt.elimination_id.is_empty() and receipt.elimination_position == [death_position.x, death_position.y, death_position.z], "Recibo identifica assassino, evento e posição reais.")
	f.battle.cleanup()
	var end := fixture(1, {"grace_seconds": 0, "initial_radius": 50.0, "radii": [20.0], "warnings": [.1], "shrinks": [1.0], "damage": [100]})
	end.rooms.get_state(2).position = Vector3(240, 2.05, 240)
	for tick in 11: end.battle.step(.1, float(tick) * .1)
	check(end.battle.phase == "finished" and end.battle.alive_count() == 1 and end.battle.storm.state == "FINISHED", "Dano legítimo produz vencedor e desliga tempestade imediatamente.")
	var survivor_hp := int(end.rooms.get_state(100001).health)
	end.battle.step(.25, 5000)
	check(end.rooms.get_state(100001).health == survivor_hp, "Vencedor fica congelado contra dano posterior.")
	end.battle.cleanup()

func test_perception_and_balance() -> void:
	var f := fixture(25)
	var seen := {}
	var skins := {}
	var unique := true
	for id in f.battle.actors:
		var actor: Dictionary = f.battle.actors[id]
		unique = unique and not seen.has(actor.nick.to_lower())
		seen[actor.nick.to_lower()] = true
		if actor.bot: skins[actor.skin] = int(skins.get(actor.skin, 0)) + 1
	check(unique and seen.size() == 26, "Apelidos estáveis não colidem entre bots e humano.")
	# 0.1.7: 25 bots distribuídos em rodízio pelas 9 skins (diferença máxima de 1).
	var counts: Array = skins.values()
	check(skins.size() == Cosmetics.SKINS.size() and counts.max() - counts.min() <= 1, "Todas as skins aparecem nos bots, em rodízio equilibrado.")
	for id in f.battle.actors:
		if id != 2 and id != 100001: f.rooms.get_state(id).alive = false
	var bot: Dictionary = f.rooms.get_state(100001)
	bot.yaw = 0
	f.rooms.get_state(2).position = Vector3(0, 2.05, 20)
	check(f.battle._nearest_hostile(100001, 60).is_empty(), "Visão não revela inimigo distante atrás do bot.")
	f.rooms.get_state(2).position = Vector3(0, 2.05, -20)
	check(not f.battle._nearest_hostile(100001, 60).is_empty(), "Inimigo visível no campo de visão é detectado.")
	f.battle._callbacks.blocked = func(_a, _b): return 0.0
	check(f.battle._nearest_hostile(100001, 60).is_empty(), "Paredes bloqueiam percepção mesmo dentro do campo visual.")
	check(f.battle._bot_range("smg") < f.battle._bot_range("rifle") and f.battle._bot_range("shotgun") < 20, "Alcance de combate respeita a arma equipada.")
	var released: WeakRef = weakref(f.battle)
	f.battle.cleanup()
	f.battle = null
	check(released.get_ref() == null, "Sair libera domínio, consultas da tempestade e callbacks de munição sem ciclos.")
	for weapon in ["rifle", "smg", "shotgun", "sniper", "heavy"]:
		check(Weapons.damage_at_distance(weapon, 1) > Weapons.damage_at_distance(weapon, float(Weapons.get_weapon(weapon).range)), "Dano cai com distância: " + weapon)
	check(Weapons.damage_at_distance("smg", 1) == 14 and Weapons.damage_at_distance("heavy", 1) == 23 and Weapons.damage_at_distance("rifle", INF) == 0, "Balanceamento central e distâncias inválidas permanecem seguros.")
	var zombies := Zombies.new()
	zombies.configure(func(_x, _z): return 0.0)
	var progressive := true
	for wave in range(1, 11):
		zombies.enemies.clear()
		zombies.wave = wave
		zombies._spawn(Vector3.ZERO, 0, 0)
		progressive = progressive and int(zombies.enemies.values()[0].damage) == wave + 2
	check(progressive and zombies.max_waves == 10, "Zumbis escalam de3a12 de dano mantendo dez ondas.")
