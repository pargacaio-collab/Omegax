extends SceneTree
## Regressão dos recursos visuais 0.0.8 no menu e mundo da atualização 0.0.9.

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func run() -> void:
	# A versão acompanha cada lançamento (ex.: "ALPHA 0.2.0"); o contrato é ser uma versão ALPHA 0.x.
	check(str(ProjectSettings.get_setting("application/config/version")).begins_with("ALPHA 0."), "O projeto deve identificar a nova versão.")
	check(str(ProjectSettings.get_setting("rendering/renderer/rendering_method")) == "gl_compatibility", "O padrão do projeto deve ser OpenGL Compatibility.")
	check(str(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile")) == "gl_compatibility", "O Android também deve usar o mesmo renderizador fixo.")
	var reference := PackedVector3Array()
	for profile in ["economy", "ultra"]:
		set_meta("graphics_quality", profile)
		set_meta("grass_quality", 5 if profile == "ultra" else 0)
		set_meta("view_distance", 480 if profile == "ultra" else 120)
		set_meta("time_of_day", 10.0)
		set_meta("day_night_enabled", true)
		var game = load("res://scenes/main.tscn").instantiate()
		root.add_child(game)
		current_scene = game
		await physics_frame
		await process_frame
		check(game.graphics_profile == profile, "O perfil do menu chega ao mundo antes de criar os pools.")
		check(game.settlements.get_building_count() == 9, "O mundo inclui as nove novas casas.")
		# Teto de 780 troncos; a ilha com costa (0.1.2) comporta 750 posições válidas.
		check(game.forest.get_tree_count() >= 700 and game.forest.get_tree_count() <= game.forest.max_trees, "O mapa completo inclui os bosques ampliados.")
		if reference.is_empty():
			reference = game.forest.get_tree_positions().duplicate()
		else:
			check(reference == game.forest.get_tree_positions(), "O perfil alto não muda a distribuição física da rede.")
		check(game.grass.get_render_distance() == (128.0 if profile == "ultra" else 16.0), "A distância da grama escolhida é aplicada antes da geração.")
		# 0.1.5: plano de corte fixo (OrbitCamera.WORLD_CLIP_FAR) para nuvens/tempestade não serem cortadas;
		# a distância do menu controla só o orçamento de LOD. O contrato é o plano ficar estável.
		check(game.camera_rig.camera.far == OrbitCamera.WORLD_CLIP_FAR, "A câmera usa a distância de mundo escolhida.")
		check(game.terrain_material.get_shader_parameter("ground_normal") is Texture2D, "O mundo liga a nova textura de relevo do chão.")
		check(game.terrain_material.get_shader_parameter("rock_texture") is Texture2D, "O mundo liga a nova textura das encostas.")
		var atmosphere: CartoonAtmosphere = game.atmosphere
		atmosphere.set_cycle_enabled(false)
		atmosphere.set_time_of_day(12)
		var sun: DirectionalLight3D = game.get_node("Sun")
		var noon_energy: float = sun.light_energy
		check(atmosphere.get_daylight() > 0.95, "O meio-dia usa iluminação diurna.")
		check(sun.shadow_enabled == (profile == "ultra"), "Sombras dinâmicas são ativadas no perfil alto e poupadas no econômico.")
		check(game.get_viewport().msaa_3d == (Viewport.MSAA_4X if profile == "ultra" else Viewport.MSAA_DISABLED), "O perfil controla a suavização da cena real.")
		check(float(game.water._material.get_shader_parameter("daylight")) > 0.95, "A água recebe o ciclo de iluminação do mundo.")
		check(game.settlements._lamps.all(func(lamp): return not lamp.visible), "As casas não gastam iluminação interna durante o dia.")
		atmosphere.set_time_of_day(0)
		check(atmosphere.get_daylight() < 0.05 and sun.light_energy < noon_energy * 0.1, "A meia-noite muda a iluminação e não conserva o sol do dia.")
		check(float(game.water._material.get_shader_parameter("daylight")) < 0.05, "O reflexo solar da água é atualizado durante a noite.")
		check(game.settlements._lamps.all(func(lamp): return lamp.visible == (profile == "ultra")), "As lâmpadas das casas acompanham a noite e o perfil gráfico.")
		check(game.settlements._materials["glass"].emission_enabled, "As janelas ganham luz quente à noite.")
		atmosphere.set_time_of_day(23.999)
		atmosphere.set_cycle_enabled(true)
		atmosphere._process(1.0)
		check(atmosphere.get_time_of_day() < 1.0, "O ciclo passa de 24h para 0h sem travar.")
		atmosphere.set_cycle_enabled(false)
		var paused_hour: float = atmosphere.get_time_of_day()
		atmosphere._process(2.0)
		check(is_equal_approx(paused_hour, atmosphere.get_time_of_day()), "Pausar o ciclo conserva o horário escolhido.")
		game.queue_free()
		await process_frame
	for key in ["graphics_quality", "grass_quality", "view_distance", "time_of_day", "day_night_enabled"]:
		remove_meta(key)
	# O mixer libera playbacks interrompidos em outra thread antes de encerrar.
	await create_timer(0.30).timeout
	print("Integração 0.0.8: ", checks - failures, "/", checks, " verificações aprovadas.")
	quit(1 if failures else 0)
