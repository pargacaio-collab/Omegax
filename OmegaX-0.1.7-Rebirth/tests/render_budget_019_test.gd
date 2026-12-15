extends SceneTree
## 0.1.9: orçamento de desenho do gráfico Mínimo (celular de entrada).
## Figueiras com níveis de detalhe e alcance; variantes leves dos shaders do
## chão, da grama e das árvores; sol/lua apagados não entram na iluminação;
## a grama chega do céu crescendo do centro (sem surgir toda de uma vez).
const Fig = preload("res://scripts/mystic_fig_sculpture_015.gd")
const GrassDescent = preload("res://tools/rebirth/grass_descent_019.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func _triangles(mesh: Mesh) -> int:
	return mesh.surface_get_array_index_len(0) / 3


func run() -> void:
	# Figueiras: antes 32,5 mil triângulos cada, sempre desenhadas na ilha toda.
	var living: Node3D = Fig.create(false)
	var charred: Node3D = Fig.create(true)
	root.add_child(living)
	root.add_child(charred)
	# Peças esculpidas (madeira, copa, veios) têm LOD. 0.2.1: as flores de luz, o
	# coração e a aura são leves e usam só alcance de desenho (conferido abaixo).
	for part in living.get_children() + charred.get_children():
		if not part.name in ["SculptedWood", "FigLeafCanopy", "CreviceLight"]: continue
		var visual := part as MeshInstance3D
		check(Fig.lod_count(visual.mesh) >= 2, "%s precisa de pelo menos dois níveis de detalhe." % part.name)
	var canopy := living.get_node("FigLeafCanopy") as MeshInstance3D
	var lods: Array = RenderingServer.mesh_get_surface(canopy.mesh.get_rid(), 0).get("lods", [])
	var lowest := 0
	for lod in lods:
		lowest = (lod.index_data as PackedByteArray).size()
	check(_triangles(canopy.mesh) > 20000, "A copa perto da câmera mantém o detalhe esculpido.")
	check(lowest > 0 and lowest / 4 / 3 < 9000, "O nível mais simples da copa deve ter menos de 9 mil triângulos.")
	Fig.apply_draw_range(living, 0)
	check(is_equal_approx(canopy.visibility_range_end, 240.0), "No Mínimo a figueira distante deixa de ser desenhada.")
	check(canopy.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "No Mínimo a copa não projeta sombra.")
	for label in ["HealingBlooms", "HealingHeart"]:
		check(is_equal_approx((living.get_node(label) as GeometryInstance3D).visibility_range_end, 240.0), "No Mínimo %s some de longe junto com a árvore." % label)
	var halo := living.get_node("HealingAura/HealingHalo") as GeometryInstance3D
	check(halo.visibility_range_end > 0.0 and halo.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "A aura tem alcance de desenho e não projeta sombra.")
	check((living.get_node("HealingAura/HealingMotes") as CPUParticles3D).amount <= 16, "No Mínimo a aura usa poucas faíscas.")
	Fig.apply_draw_range(living, 2)
	check(canopy.visibility_range_end == 0.0, "No Alto a figueira continua visível de qualquer distância.")
	living.free()
	charred.free()

	# Variantes leves: mesmos parâmetros, menos trabalho por pixel.
	for pair in [["res://art/grass_ground.gdshader", "res://art/grass_ground_lite.gdshader"],
			["res://art/grass_blades.gdshader", "res://art/grass_blades_lite.gdshader"],
			["res://art/tree.gdshader", "res://art/tree_lite.gdshader"]]:
		var full: Shader = load(pair[0])
		var lite: Shader = load(pair[1])
		var full_names := full.get_shader_uniform_list().map(func(u): return u.name)
		var lite_names := lite.get_shader_uniform_list().map(func(u): return u.name)
		check(not lite_names.is_empty() and lite_names.all(func(n): return n in full_names), "%s deve aceitar os mesmos parâmetros." % pair[1])
		check("diffuse_lambert" in lite.code and "specular_disabled" in lite.code, "%s usa luz Lambert sem especular." % pair[1])
		check("OMEGA_LITE" in lite.code and not "OMEGA_LITE" in full.code, "Só a variante leve define OMEGA_LITE.")
	var ground_body := FileAccess.get_file_as_string("res://art/grass_ground_body.gdshaderinc")
	check(ground_body.contains("#ifdef OMEGA_LITE") and ground_body.contains("triplanar(rock_texture"), "O chão leve troca a rocha triplanar (3 leituras) por uma leitura.")

	var forest := CartoonForest.new()
	forest.configure_quality("economy")
	check(forest.TREE_SHADER_LITE != null, "A floresta conhece a variante leve.")
	forest.free()

	# Grama: shader leve no Mínimo, completo nos outros perfis.
	var holder := Node3D.new()
	root.add_child(holder)
	var terrain := CartoonTerrain.new()
	holder.add_child(terrain)
	terrain._ensure_height_data()
	var player := Node3D.new()
	holder.add_child(player)
	player.position = terrain.get_spawn_position()
	for profile in ["economy", "balanced"]:
		var field := GrassField.new()
		field.distance_quality = 2
		field.configure_quality(profile)
		holder.add_child(field)
		field.configure(player, terrain)
		field.set_physics_process(false)
		var lite: bool = field._material.shader == field.GRASS_SHADER_LITE
		check(lite == (profile == "economy"), "Grama: shader leve só no Mínimo (%s)." % profile)
		if profile == "economy":
			await field.prepare_initial_data()
			field.set_aerial_view(true)
			# Queda de 220 m até o chão: o primeiro quadro com grama não pode
			# mostrar o alcance inteiro de uma vez.
			var shown_at_arrival := -1
			var shown_later := 0
			var dt := 1.0 / 60.0
			for tick in 900:
				var t := float(tick) / 899.0
				var at := Vector3(-150.0, 0.0, -120.0).lerp(Vector3(40.0, 0.0, 35.0), t)
				at.y = terrain.get_height(at.x, at.z) + lerpf(220.0, 1.0, t)
				player.global_position = at
				field._physics_process(dt)
				var visible_now := 0
				for chunk in field.get_children():
					if chunk is MultiMeshInstance3D and chunk.visible: visible_now += 1
				if shown_at_arrival < 0 and visible_now > 0: shown_at_arrival = visible_now
				shown_later = visible_now
			check(shown_at_arrival > 0, "A grama aparece antes do pouso.")
			check(shown_at_arrival < shown_later, "Na chegada a grama começa pelo centro e se expande (%d -> %d chunks)." % [shown_at_arrival, shown_later])
			check(field._arrival_visibility >= 0.99, "Ao tocar o chão a grama já está completa.")
			var descent: Dictionary = GrassDescent.descend(field, terrain, player, 600, 120)
			check(int(descent.ticks_over_4ms) == 0, "A grama não deve custar mais de 4 ms em nenhum tick da queda (pior: %s ms)." % descent.max_ms)
		field.queue_free()

	# Sol apagado à noite e lua apagada de dia: luz invisível não entra em nenhum shader.
	var sun := DirectionalLight3D.new()
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	root.add_child(sun)
	root.add_child(environment)
	var atmosphere := CartoonAtmosphere.new()
	root.add_child(atmosphere)
	atmosphere.configure_quality("economy")
	atmosphere.setup(sun, environment)
	atmosphere.set_time_of_day(12.0)
	var moon: DirectionalLight3D = atmosphere.get("_moon")
	check(sun.visible and is_instance_valid(moon) and not moon.visible, "Meio-dia: só o sol ilumina.")
	atmosphere.set_time_of_day(0.0)
	check(not sun.visible and moon.visible, "Meia-noite: só a lua ilumina.")

	print("RENDER_BUDGET019 checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
