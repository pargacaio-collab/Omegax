extends SceneTree
## Horário por modo, sem criar o modo Battle Royale da Etapa 2.

const Rules = preload("res://scripts/time_rules_011.gd")
const Atmosphere = preload("res://scripts/atmosphere.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func run() -> void:
	for mode in ["explore", "zombies", "pvp", "battle_royale", "br"]:
		check(not Rules.can_choose_time(mode, true), "Nenhuma sala aceita alteração manual: " + mode)
		check(not Rules.can_pause_simulation(mode, true), "Menus não pausam salas: " + mode)
		check(Rules.can_choose_time(mode, false) == (mode in ["explore", "zombies", "pvp"]), "Somente modos casuais offline oferecem o seletor: " + mode)
	check(not Rules.can_pause_simulation("battle_royale", false), "A política futura de BR não permite pausa real.")
	check(Rules.can_pause_simulation("zombies", false), "Pausa offline permanece disponível.")
	check(is_equal_approx(Rules.initial_hours("zombies", false, 22.0), 22.0), "Preferência manual do Zumbi preservada.")
	check(is_equal_approx(Rules.initial_hours("zombies", true, 22.0, {"hours": 6.5}), 6.5), "Zumbi online usa o horário da sala em vez da preferência offline.")
	check(is_equal_approx(Rules.initial_hours("pvp", true, 22.0, {"hours": 17.75}), 17.75), "Sala utiliza o mesmo entardecer da autoridade.")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11131
	var periods := {}
	for index in 30:
		var value := Rules.random_start(rng)
		check(value in Rules.START_HOURS, "Sorteio usa os horários configuráveis.")
		periods[value] = true
	check(periods.size() > 3, "Partidas independentes podem começar em atmosferas diferentes.")
	var sky := Atmosphere.new()
	root.add_child(sky)
	sky.apply_network_clock({"hours": 23.99, "cycle_seconds": 1200.0, "cycle_enabled": true})
	check(is_equal_approx(sky.get_time_of_day(), 23.99), "Primeiro relógio autoritativo aplica a hora recebida.")
	sky._built = true
	sky._process(1.0)
	check(sky.get_time_of_day() < 0.1, "O ciclo cruza meia-noite sem resetar a partida.")
	var before := sky.get_time_of_day()
	sky.apply_network_clock({"hours": before + 0.01, "cycle_seconds": 1200.0, "cycle_enabled": true})
	check(is_equal_approx(sky.get_time_of_day(), before), "Pequenos erros de relógio corrigem suavemente.")
	sky.apply_network_clock({"hours": NAN, "cycle_seconds": 1200.0})
	check(is_finite(sky.get_time_of_day()), "Relógio inválido não corrompe a iluminação.")
	sky.queue_free()
	await process_frame
	print("Horário 0.1.1: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures else 0)
