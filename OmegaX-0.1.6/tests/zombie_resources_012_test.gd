extends SceneTree
const Authority = preload("res://scripts/stage_authority_011.gd")
const Items = preload("res://scripts/item_catalog_011.gd")
const Rewards = preload("res://scripts/match_rewards_012.gd")
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	var stage := Authority.new()
	stage.configure(12012, "zombies", [], func(_x: float, _z: float): return 0.0)
	stage.ensure_player(1, {"position":Vector3.ZERO,"health":100,"shield":0,"alive":true})
	for index in Authority.MAX_DROPS:
		stage._spawn_drop(Items.make_stack("rifle"), Vector3(index,0,0), 0, Vector3.ZERO)
	stage.inventories[1].reserves = {"medium":0,"light":0,"shells":0,"heavy":0,"belt":0}
	var event := {"match_id":"resource_test", "wave":1,"resources":Rewards.resources_for_wave(1)}
	var events := stage.on_wave_completed(event, 10.0)
	check(stage.drops.size() == Authority.MAX_DROPS, "Suprimentos não ultrapassam o pool de128 drops.")
	check(stage.inventories[1].reserves.medium == 90 and stage.inventories[1].reserves.light == 120,
		"Mesmo com o chão saturado, a recompensa finita chega às reservas.")
	check(stage.inventories[1].reserves.shells == 20 and stage.inventories[1].reserves.heavy == 10 and stage.inventories[1].reserves.belt == 100,
		"Os cinco calibres recebem quantidades específicas.")
	check(stage.on_wave_completed(event, 10.1).is_empty() and stage.inventories[1].reserves.medium == 90,
		"Repetir o mesmo evento de onda não concede munição duplicada.")
	stage.inventories[1].reserves.medium = 499
	var capped := stage.on_wave_completed({"match_id":"resource_test", "wave":2,"resources":Rewards.resources_for_wave(2)}, 20.0)
	check(stage.inventories[1].reserves.medium == 500 and capped[-1].resources[1].ammo_medium == 1,
		"A entrega respeita o limite da reserva e informa apenas o recebido.")
	var before: Dictionary = stage.inventories[1].reserves.duplicate()
	stage.on_wave_completed({"match_id":"resource_test", "wave":10,"final_wave":true,"resources":Rewards.resources_for_wave(10)}, 100.0)
	check(stage.inventories[1].reserves == before, "Vitória na última onda não cria novos suprimentos.")
	var battle := Authority.new()
	battle.configure(12012,"battle_royale",[],func(_x: float, _z: float): return 0.0)
	battle.ensure_player(1,{"position":Vector3.ZERO,"health":100,"shield":0,"alive":true})
	check(battle.on_wave_completed(event,10.0).is_empty() and battle.inventories[1].reserves.medium == 0,
		"Battle Royale não recebe o abastecimento exclusivo de zumbis.")
	var budget := Authority.new()
	budget.configure(12013,"zombies",[],func(_x: float, _z: float): return 0.0)
	budget.ensure_player(1,{"position":Vector3.ZERO,"health":100,"shield":0,"alive":true})
	var clip := 30
	var shots := 0
	var starved := false
	for wave in range(1,11):
		var count := 6 + wave * 2
		var hp := 60 + (wave - 1) * 8
		var hits_per_enemy := ceili(float(hp) / 25.0)
		for shot in count * hits_per_enemy:
			if clip == 0: clip = budget.take_ammo(1,"rifle",30)
			if clip <= 0:
				starved = true
				break
			clip -= 1
			shots += 1
		budget.inventories[1].slots[1].magazine = clip
		budget.on_wave_completed({"match_id":"budget", "wave":wave, "final_wave":wave == 10,"resources":Rewards.resources_for_wave(wave)},wave*90.0)
	check(not starved and shots == 780, "Recargas e reservas reais sustentam todas as dez ondas com tiros corporais, antes de contar baús/drops.")
	check(clip + int(budget.inventories[1].reserves.medium) == 150, "O orçamento termina finito com150 munições restantes, sem recarga infinita.")
	var receipts := budget.on_wave_completed({"match_id":"budget", "wave":9,"resources":Rewards.resources_for_wave(9)},1000.0)
	check(receipts.is_empty(), "Reabrir um resultado antigo não repete recursos entre ondas.")
	print("Recursos Zumbi 0.1.5: ",checks-failures,"/",checks," verificações aprovadas.")
	quit(1 if failures else 0)
