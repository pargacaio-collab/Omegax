extends SceneTree
## Ciclo completo, orçamento de nuvens e luzes reais. Não mede GPU de celular.

const Atmosphere = preload("res://scripts/atmosphere.gd")
var failures: int = 0
var checks: int = 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	world.add_child(sun)
	var world_environment := WorldEnvironment.new()
	world_environment.environment = Environment.new()
	world.add_child(world_environment)
	var atmosphere = Atmosphere.new()
	world.add_child(atmosphere)
	atmosphere.configure_quality("balanced")
	atmosphere.setup(sun, world_environment)
	atmosphere.set_cycle_enabled(false)
	# 0.2.1: sem volumes de nuvem 3D baixos (o jogador pediu para tirar); só as nuvens do céu.
	check(atmosphere.get_cloud_count() == 0 and atmosphere.get_batch_count() == 0 and atmosphere.get_triangle_count() == 0,
			"Não há blocos de nuvem 3D sobre o mapa.")
	check(atmosphere.find_children("CloudBank*", "", true, false).is_empty(), "Nenhum lote CloudBank é criado.")
	check(FileAccess.get_file_as_string("res://art/omega_sky.gdshader").contains("cloud_noise"), "As nuvens continuam no shader do céu.")
	check(world_environment.environment.sky.sky_material is ShaderMaterial,
			"O céu foi substituído por um shader atmosférico próprio.")
	check(not atmosphere.is_physics_processing() and not atmosphere.is_processing(),
			"Pausar o ciclo suspende a atualização de iluminação sem criar física.")
	var moons := atmosphere.find_children("MoonLight", "DirectionalLight3D", true, false).size()
	atmosphere.setup(sun, world_environment)
	check(atmosphere.find_children("MoonLight", "DirectionalLight3D", true, false).size() == moons and moons == 1, "Repetir setup mantém uma única lua.")
	var water := ShaderMaterial.new()
	water.shader = load("res://art/water.gdshader")
	atmosphere.bind_water_material(water)
	atmosphere.set_time_of_day(12.0)
	var noon_energy: float = sun.light_energy
	var noon_ambient: float = world_environment.environment.ambient_light_energy
	check(atmosphere.get_daylight() > 0.99 and noon_energy > 1.1,
			"Meio-dia acende o sol e a iluminação diurna.")
	check(not sun.shadow_enabled, "Equilibrado não força sombras pesadas.")
	atmosphere.configure_quality("high")
	check(sun.shadow_enabled and is_equal_approx(sun.directional_shadow_max_distance, 70.0),
			"Alto usa sombras solares dinâmicas em um alcance limitado.")
	check(world_environment.environment.reflected_light_source == Environment.REFLECTION_SOURCE_SKY,
			"Alto habilita a contribuição especular do céu.")
	check(float(water.get_shader_parameter("quality_level")) == 2.0,
			"O perfil gráfico também chega ao shader da água.")
	atmosphere.set_time_of_day(0.0)
	check(atmosphere.get_daylight() < 0.01 and sun.light_energy < 0.01,
			"Meia-noite desliga a luz solar.")
	check(atmosphere._moon.light_energy > 0.15 and atmosphere._moon.shadow_enabled and not sun.shadow_enabled,
			"À noite a lua substitui o sol, sem dois mapas de sombra simultâneos.")
	check(world_environment.environment.ambient_light_energy < noon_ambient,
			"O ambiente escurece suavemente à noite mantendo leitura do cenário.")
	check(float(water.get_shader_parameter("daylight")) < 0.01,
			"O reflexo solar na água acompanha a noite.")
	atmosphere.set_time_of_day(6.0)
	var dawn: float = atmosphere.get_daylight()
	atmosphere.set_time_of_day(6.01)
	check(dawn > 0.0 and dawn < 1.0 and absf(atmosphere.get_daylight() - dawn) < 0.02,
			"Nascer do sol é uma transição contínua sem salto binário.")
	atmosphere.configure_quality("ultra")
	atmosphere.set_time_of_day(12.0)
	check(sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			and is_equal_approx(sun.directional_shadow_max_distance, 110.0),
			"Épico usa quatro cascatas e maior alcance de sombras.")
	atmosphere.set_time_of_day(23.99)
	atmosphere.cycle_duration_seconds = 1200.0
	atmosphere.set_cycle_enabled(true)
	atmosphere._process(1.0)
	check(atmosphere.get_time_of_day() >= 0.0 and atmosphere.get_time_of_day() < 0.02,
			"O relógio atravessa meia-noite sem valores inválidos.")
	atmosphere.set_cycle_enabled(false)
	var stopped: float = atmosphere.get_time_of_day()
	atmosphere._process(10.0)
	check(is_equal_approx(stopped, atmosphere.get_time_of_day()), "Ciclo desativado preserva a hora escolhida.")
	atmosphere.set_time_of_day(NAN)
	check(is_equal_approx(stopped, atmosphere.get_time_of_day()), "Horas inválidas não contaminam luzes e materiais.")
	atmosphere.set_time_of_day(48.0)
	check(is_equal_approx(atmosphere.get_time_of_day(), 0.0), "Horas externas ao dia são normalizadas.")
	atmosphere.enabled = false
	check(not atmosphere.visible, "Ocultar nuvens preserva o céu e os recursos.")
	atmosphere.configure_quality("economy")
	check(not sun.shadow_enabled and not atmosphere._moon.shadow_enabled
			and not world_environment.environment.fog_enabled,
			"Econômico desliga sombras pesadas e neblina.")
	world.queue_free()
	await process_frame
	print("Atmosfera e ciclo 0.0.8: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures > 0 else 0)
