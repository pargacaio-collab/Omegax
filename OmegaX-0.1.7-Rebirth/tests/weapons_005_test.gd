extends SceneTree
## Cenários de combate com relógio simulado, sem sockets nem esperas.

const Rules = preload("res://network/room_registry.gd")
const Catalog = preload("res://scripts/weapon_catalog.gd")
var checks := 0
var failures := 0


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	_test_public()
	_test_inventory()
	_test_combat()
	_test_melee()
	print("Armas e melee 0.0.5: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures > 0 else 0)


func _test_public() -> void:
	var rules := Rules.new()
	for id in range(2, Rules.MAX_PLAYERS + 2):
		check(rules.public_room(id, 0.0).ok, "Sala pública recebe jogadores sem código até sua capacidade.")
	check(not rules.public_room(Rules.MAX_PLAYERS + 2, 0.0).ok, "Sala pública rejeita um jogador acima da capacidade de 32.")
	for id in range(2, Rules.MAX_PLAYERS + 2):
		rules.leave_room(id)
	check(rules.rooms.has(Rules.PUBLIC_CODE), "Sala pública continua disponível vazia.")
	check(rules.public_room(9, 2.0).ok, "Sala pública vazia volta a aceitar jogadores.")
	var private: Dictionary = rules.create_room(10, 2.0)
	check(private.ok and private.code != Rules.PUBLIC_CODE, "Sala privada continua isolada da pública.")


func _test_inventory() -> void:
	var rules := Rules.new()
	rules.create_room(2, 0.0)
	var state: Dictionary = rules.get_state(2)
	# 0.1.9: DMR, escopeta tática e SMG compacta entraram no arsenal (8 armas de fogo + faca).
	check(Catalog.all_ids().size() == 9 and Catalog.default_magazines().size() == 9, "Arsenal contém oito armas de fogo e faca.")
	check(not rules.equip(2, "inventada", 1.0), "Servidor rejeita arma inexistente.")
	check(not rules.equip(1000, "smg", 1.0), "Jogador fora de sala não pode equipar.")
	check(rules.shoot(2, Vector3.UP, 1, 2.0).ok and state.ammo == 29, "Disparar consome apenas munição da arma equipada.")
	check(rules.equip(2, "sniper", 2.1) and state.ammo == 5, "Trocar para sniper usa carregador próprio.")
	check(not rules.shoot(2, Vector3.UP, 2, 2.1).ok, "Trocar arma não ignora cooldown anterior.")
	check(rules.shoot(2, Vector3.UP, 3, 3.0).ok and state.ammo == 4, "Sniper gasta uma bala do próprio carregador.")
	check(rules.equip(2, "smg", 3.1), "SMG pode ser equipada enquanto cadência anterior continua pendente.")
	check(not rules.shoot(2, Vector3.UP, 4, 3.2).ok and state.ammo == 35, "Troca sniper-SMG não acelera o disparo da sniper.")
	check(rules.equip(2, "rifle", 5.0) and state.ammo == 29, "Reequipar mantém munição anterior do rifle.")
	check(rules.request_reload(2, 5.0), "Recarga parcial é aceita.")
	check(rules.equip(2, "heavy", 5.1) and state.reload_until == 0.0, "Troca de arma cancela recarga em andamento.")
	rules.tick(7.0)
	check(rules.equip(2, "rifle", 7.0) and state.ammo == 29, "Recarga cancelada não devolve munição escondida.")
	check(rules.request_reload(2, 7.0), "Pode reiniciar recarga ao reequipar.")
	rules.tick(8.6)
	check(state.ammo == 30 and state.magazines.rifle == 30, "Reserva infinita completa só a arma recarregada.")
	check(rules.equip(2, "melee", 10.0) and state.ammo == 0, "Faca não usa munição.")
	check(not rules.request_reload(2, 10.1), "Faca não possui recarga.")
	var stats: Dictionary = Catalog.get_weapon("smg")
	var original_damage: int = int(Catalog.get_weapon("smg").damage)
	stats.damage = 99999
	check(Catalog.get_weapon("smg").damage == original_damage and original_damage < 99999, "Consumidor não pode modificar catálogo compartilhado.")
	check(Catalog.get_weapon("heavy").reload_time > Catalog.get_weapon("smg").reload_time,
			"Arma pesada rápida compensa dano alto com recarga maior.")
	var equipment: Dictionary = rules.equipment_snapshot(rules.get_room_code(2))
	check(equipment[2] == "melee" and rules.snapshot(rules.get_room_code(2), 10.0).size() == 10,
			"Arma equipada é sincronizada separadamente do snapshot compacto de movimento.")


func _test_combat() -> void:
	var rules := Rules.new()
	var code: String = rules.create_room(2, 0.0).code
	rules.join_room(3, code, 0.0)
	var shooter: Dictionary = rules.get_state(2)
	var victim: Dictionary = rules.get_state(3)
	shooter.position = Vector3.ZERO
	victim.position = Vector3(0, 0, -3)
	check(rules.equip(2, "shotgun", 1.0), "Escopeta pode ser equipada.")
	var blast: Dictionary = rules.shoot(2, Vector3.FORWARD, 1, 2.0)
	check(blast.ok and blast.target == 3 and blast.killed and victim.health == 0,
			"Escopeta causa dano alto de múltiplos projéteis a curta distância.")
	check(shooter.ammo == 5 and blast.weapon_id == "shotgun" and blast.hits.size() == 1,
			"Uma rajada de escopeta gasta uma bala e agrega dano por alvo.")
	rules.tick(5.0)
	victim.position = Vector3(0, 0, -20)
	victim.protected_until = 0.0
	var distant: Dictionary = rules.shoot(2, Vector3.FORWARD, 2, 6.0)
	check(distant.ok and distant.damage < blast.damage and not distant.killed, "Escopeta perde alcance e potência à distância.")
	check(rules.equip(2, "sniper", 7.0), "Sniper pode ser equipada.")
	victim.position = Vector3(0, 0, -150)
	victim.health = 100
	var sniper: Dictionary = rules.shoot(2, Vector3.FORWARD, 3, 8.0)
	# Rebalanceamento 0.1.x: queda por distância (90 → 280 m) — no corpo a
	# 150 m ainda tira ~99, mas não elimina sozinho sem tiro na cabeça.
	check(sniper.ok and sniper.target == 3 and int(sniper.damage) >= 95, "Sniper alcança 150 metros e causa dano muito alto.")
	check(not rules.shoot(2, Vector3.FORWARD, 4, 8.3).ok, "Sniper respeita baixa cadência.")
	rules.tick(11.0)
	check(victim.alive and victim.magazines.sniper == 5 and victim.magazines.heavy == 60,
			"Respawn restaura munição de todas as armas.")
	victim.position = Vector3(0, 0, -8)
	victim.protected_until = 0.0
	victim.health = 100
	rules.configure(Callable(), func(_a: Vector3, _b: Vector3) -> float: return 2.0)
	var blocked: Dictionary = rules.shoot(2, Vector3.FORWARD, 5, 12.0)
	check(blocked.ok and blocked.target == 0 and victim.health == 100, "Muro bloqueia dano de sniper.")
	check(not rules.shoot(2, Vector3(NAN, 0, 0), 6, 14.0).ok, "Direção inválida não pode criar tiro.")
	check(not rules.shoot(2, Vector3.FORWARD, 6, NAN).ok, "Relógio inválido não pode alterar combate.")


func _test_melee() -> void:
	var rules := Rules.new()
	var code: String = rules.create_room(2, 0.0).code
	rules.join_room(3, code, 0.0)
	var shooter: Dictionary = rules.get_state(2)
	var victim: Dictionary = rules.get_state(3)
	shooter.position = Vector3.ZERO
	victim.position = Vector3(0, 0, -1.7)
	victim.yaw = PI # de frente para o atacante (sem bônus pelas costas)
	var attack: Dictionary = rules.melee(2, Vector3.FORWARD, 1, 2.0)
	check(attack.ok and attack.melee and attack.damage == 40 and victim.health == 60, "Melee acerta 40 de dano a curta distância.")
	check(shooter.ammo == 30, "Melee direto não gasta balas da arma equipada.")
	check(not rules.melee(2, Vector3.FORWARD, 2, 2.1).ok, "Melee não aceita spam.")
	check(not rules.melee(2, Vector3.FORWARD, 1, 3.0).ok, "Sequência de melee não pode ser repetida.")
	victim.position = Vector3(0, 0, 1.0)
	attack = rules.melee(2, Vector3.FORWARD, 3, 3.0)
	check(attack.ok and attack.target == 0 and victim.health == 60, "Melee não atinge quem está atrás do atacante.")
	victim.position = Vector3(0, 0, -4)
	attack = rules.melee(2, Vector3.FORWARD, 4, 4.0)
	check(attack.ok and attack.target == 0, "Melee não atinge à distância.")
	victim.position = Vector3(0, 0, -1.5)
	rules.configure(Callable(), func(_a: Vector3, _b: Vector3) -> float: return 0.5)
	attack = rules.melee(2, Vector3.FORWARD, 5, 5.0)
	check(attack.ok and attack.target == 0, "Melee respeita obstáculos.")
	rules.configure(Callable())
	check(rules.equip(2, "melee", 6.0), "Pode selecionar faca pelo inventário.")
	attack = rules.shoot(2, Vector3.FORWARD, 6, 6.0)
	check(attack.ok and attack.melee and victim.health == 20, "Botão de ataque com faca usa a regra de melee.")
	victim.protected_until = 9.0
	attack = rules.melee(2, Vector3.FORWARD, 7, 7.0)
	check(attack.ok and attack.damage == 0 and victim.health == 20, "Proteção de respawn também vale para melee.")
	victim.protected_until = 0.0
	attack = rules.melee(2, Vector3.FORWARD, 8, 8.0)
	check(attack.ok and attack.killed and victim.health == 0, "Melee mata e agenda respawn normal.")
	check(not rules.melee(3, Vector3.FORWARD, 1, 8.1).ok, "Jogador morto não pode usar melee.")
