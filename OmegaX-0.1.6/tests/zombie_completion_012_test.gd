extends SceneTree
## Ponte real ZombieWorld/presentation; confronto de uma onda configurada com tiros válidos.
const World = preload("res://scripts/zombie_world.gd")
var checks := 0
var failures := 0

class Terrain extends Node3D:
	func get_height(_x: float, _z: float) -> float: return 0.0
	func get_normal(_x: float, _z: float) -> Vector3: return Vector3.UP
	func is_water(_x: float, _z: float) -> bool: return false

class SessionFixture extends Node:
	var game_mode := "zombies"
	func is_in_room() -> bool: return false

class Combat extends Node:
	signal local_attack(weapon_id: String, origin: Vector3, direction: Vector3, sequence: int, max_distance: float, melee: bool)
	var health := 100
	var kills := 0
	var hits := 0
	func is_local_alive() -> bool: return health > 0
	func apply_enemy_damage(amount: int) -> void: health = maxi(0, health - amount)
	func confirm_enemy_hit(_kind: String = "normal") -> void: hits += 1
	func record_zombie_kill(_event: Dictionary) -> void: kills += 1
	func set_zombie_status(_data: Dictionary) -> void: pass
	func get_match_stats() -> Dictionary: return {"zombie_kills": kills}

class TestWorld extends World:
	var fixture: Node
	func _resolve_session() -> Node: return fixture


func _initialize() -> void: call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var terrain := Terrain.new()
	var player := Node3D.new()
	var combat := Combat.new()
	var session := SessionFixture.new()
	for node in [terrain, player, combat, session]: holder.add_child(node)
	var world := TestWorld.new()
	world.fixture = session
	holder.add_child(world)
	var finished: Array = []
	var completed_waves: Array = []
	var killed: Array = []
	world.match_finished.connect(func(data): finished.append(data))
	world.wave_completed.connect(func(data): completed_waves.append(data))
	world.enemy_eliminated.connect(func(data): killed.append(data))
	world.configure(terrain, null, player, combat)
	world.set_process(false)
	world._rules.configure_waves(1, 0)
	var sequence := 0
	var shot_clock := 0.0
	for tick in 600:
		world._process(0.1)
		shot_clock += 0.1
		if not finished.is_empty(): break
		if shot_clock < 0.4: continue
		for enemy in world._rules.enemies.values():
			if not bool(enemy.alive): continue
			var origin := player.global_position + Vector3.UP * 1.2
			var direction := ((enemy.position as Vector3) + Vector3.UP * 1.1 - origin).normalized()
			sequence += 1
			combat.local_attack.emit("rifle", origin, direction, sequence, 100.0, false)
			shot_clock = 0.0
			break
	check(finished.size() == 1 and bool(finished[0].won), "A conclusão real gera a vitória uma única vez.")
	check(combat.health > 0 and combat.kills == 8 and killed.size() == 8 and sequence <= 30,
		"A onda foi eliminada por tiros do controlador com jogador vivo, dentro de um carregador inicial.")
	check(completed_waves.size() == 1 and completed_waves[0].resources.is_empty(), "Última onda encerra sem abastecimento desnecessário.")
	check(world.get_snapshot().completed and world.get_match_result().match_id == world.get_match_id(), "Snapshot e resultado compartilham o mesmo término/identificador.")
	check(not world.is_processing(), "Após a vitória o controlador não continua produzindo ondas.")
	world.finish_attempt(true)
	world.finish_attempt(false)
	check(finished.size() == 1 and world.get_match_result().won, "Reabrir ou reenviar ações não duplica nem altera o resultado.")
	var prior_id := world.get_match_id()
	world.configure(terrain, null, player, combat)
	world.set_process(false)
	check(world.get_match_id() != prior_id and world.get_match_result().is_empty(), "Jogar novamente inicia tentativa nova sem reutilizar o resultado.")
	check(world.finish_attempt(true).is_empty(), "Não é possível conceder vitória antes de concluir as ondas.")
	var loss := world.finish_attempt(false)
	check(not loss.won and finished.size() == 2 and world._rules.phase == "defeat", "Encerramento sem respawn gera derrota funcional.")
	holder.queue_free()
	await process_frame
	await create_timer(0.4, true).timeout
	print("Conclusão Zumbi 0.1.5: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures else 0)
