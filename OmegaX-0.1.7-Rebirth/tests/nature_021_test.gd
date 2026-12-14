extends SceneTree
## 0.2.1: árvore de cura nova (aura roxa, flores de luz, coração), som de cura perto
## dela, clima místico da Floresta Corrompida e som baixo nas florestas normais.
const Profile = preload("res://scripts/profile_009.gd")
const Layout = preload("res://scripts/world_layout.gd")
const Fig = preload("res://scripts/mystic_fig_sculpture_015.gd")
const Aura = preload("res://scripts/healing_tree_aura_021.gd")
var checks := 0
var failures := 0


func _initialize() -> void: call_deferred("run")


func check(ok: bool, label: String) -> void:
	checks += 1
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1


func run() -> void:
	root.size = Vector2i(1280, 720)
	set_meta("graphics_quality", "economy"); set_meta("grass_quality", 0); set_meta("view_distance", 120.0)
	if not Profile.has_nick(): Profile.create_nick("Nature_021")
	var session: Node = root.get_node("Session")
	session.leave_room(); session.set_local_profile(Profile.data())
	session.set_game_mode("explore")
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world); current_scene = world
	for i in 5: await process_frame
	var env: Node = world.world_environment
	var nature: Node = env.nature
	check(is_instance_valid(nature), "O ambiente de natureza 0.2.1 existe na cena real")
	check(env._figs.size() > 0, "Há árvores de cura no mapa (%d)" % env._figs.size())
	var first_id: int = env._figs.keys()[0]
	var record: Dictionary = env._figs[first_id]
	var living: Node3D = record.healthy
	check(str(living.get_meta("visual_asset", "")) == "healing_tree_021", "Modelo novo da árvore de cura")
	for label in ["HealingBlooms", "HealingHeart", "HealingAura", "CreviceLight"]:
		check(living.get_node_or_null(label) != null, "A árvore tem %s" % label)
	var aura: Node3D = living.get_node("HealingAura")
	for label in ["HealingHalo", "HealingCurtain", "HealingMotes", "HealingPetals"]:
		check(aura.get_node_or_null(label) != null, "A aura roxa tem %s" % label)
	check((aura.get_node("HealingMotes") as CPUParticles3D).amount == Aura.MOTES[int(world.graphics_level)], "Faíscas de cura seguem a qualidade gráfica")
	check(not (aura.get_node("HealingGlow") as OmniLight3D).visible or int(world.graphics_level) >= 2, "Luz roxa extra só no Alto/Ultra")
	var blooms: Mesh = (living.get_node("HealingBlooms") as MeshInstance3D).mesh
	var bloom_tris := 0
	for s in blooms.get_surface_count(): bloom_tris += (blooms.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	check(bloom_tris > 1000 and bloom_tris < 6000, "Flores de luz com custo leve (%d triângulos, compartilhados)" % bloom_tris)
	var fig_at: Vector3 = (record.root as Node3D).global_position
	world.player.process_mode = Node.PROCESS_MODE_DISABLED
	# Perto da árvore de cura: o som místico de cura toca vindo dela.
	world.player.global_position = fig_at + Vector3(6, 0.5, 0)
	nature._refresh()
	check(nature._heal.playing and nature._heal.global_position.distance_to(fig_at) < 6.0, "Som de cura toca perto da árvore (%.1f m)" % nature.heal_distance)
	world.player.global_position = fig_at + Vector3(80, 0.5, 0)
	nature._refresh()
	check(not nature._heal.playing or nature.heal_distance <= nature.HEAL_REACH, "Longe da árvore o som de cura para")
	world.player.global_position = fig_at + Vector3(400, 0.5, 400)
	env._process(0.3)
	var motes: CPUParticles3D = aura.get_node("HealingMotes")
	check(not motes.emitting and motes.process_mode == Node.PROCESS_MODE_DISABLED, "Longe da árvore as faíscas param de gastar processador")
	world.player.global_position = fig_at + Vector3(10, 0.5, 0)
	env._process(0.3)
	check(motes.emitting and motes.visible, "Perto da árvore as faíscas voltam")
	# Árvore queimando: some a aura e ela deixa de emitir o som de cura.
	env.apply_state([{"id": first_id, "position": [fig_at.x, fig_at.y, fig_at.z], "state": "burning", "health": 50}])
	check(not aura.visible, "Queimando, a aura de cura some")
	check(not env.get_healing_fig_positions().has(fig_at), "Árvore queimando não emite som de cura")
	env.apply_state([{"id": first_id, "position": [fig_at.x, fig_at.y, fig_at.z], "state": "healthy", "health": 100}])
	check(aura.visible, "Saudável de novo, a aura volta")
	# Floresta Corrompida: clima místico (som, faíscas roxas no ar, neblina roxa).
	var c: Vector2 = Layout.corrupted_center()
	var inside := Vector3(c.x + 6, world.terrain.get_height(c.x + 6, c.y) + 1.0, c.y)
	world.player.global_position = inside
	nature._refresh()
	check(nature.corrupted_weight > 0.95, "Dentro da floresta corrompida o clima místico é total (%.2f)" % nature.corrupted_weight)
	check(nature._motes.emitting and nature._motes.global_position.distance_to(inside) < 3.0, "Faíscas roxas no ar em volta do jogador")
	check(world.atmosphere.get_mystic_weight() > 0.95, "Neblina fica roxa dentro da floresta corrompida")
	check(nature.forest_weight < 0.05, "Na floresta corrompida não toca o som da floresta comum")
	world.player.global_position = inside
	await create_timer(4.0).timeout
	check(nature._night.playing and nature._night.volume_db > -30.0 and nature._night.volume_db <= nature.CORRUPTED_DB + 0.5, "Som místico (grilos/vaga-lumes) baixinho tocando (%.1f dB)" % nature._night.volume_db)
	# Floresta normal: som de natureza bem baixo; longe das árvores some.
	var dense := Vector3.INF
	for at in world.forest.get_tree_positions():
		if NatureAmbience021.corrupted_weight_at(at) == 0.0 and nature.trees_near(at) >= nature.FOREST_FULL:
			dense = at
			break
	check(dense.is_finite(), "Existe floresta comum densa no mapa")
	if dense.is_finite():
		world.player.global_position = dense + Vector3(0, 1, 0)
		nature._refresh()
		check(nature.forest_weight > 0.9 and nature.corrupted_weight == 0.0, "Na floresta comum o som de natureza liga (%.2f)" % nature.forest_weight)
		check(world.atmosphere.get_mystic_weight() == 0.0, "Fora da floresta corrompida a neblina volta ao normal")
		world.player.global_position = dense + Vector3(0, 1, 0)
		await create_timer(4.0).timeout
		check(nature._day.playing and nature._day.volume_db > -30.0 and nature._day.volume_db <= nature.FOREST_DB + 0.5, "Som da floresta comum bem baixo (%.1f dB)" % nature._day.volume_db)
		world.player.global_position = dense + Vector3(0, 120, 0)
		nature._refresh()
		check(nature.forest_weight == 0.0, "Voando alto a ambientação do chão some")
	# Mar: na nave do Battle Royale (110 m) não se ouve; na praia continua normal.
	var beach := Vector3(-330, 0, 20)
	var floor_y := maxf(world.terrain.get_height(beach.x, beach.z), 0.0)
	check(env.sea_altitude_gain(Vector3(beach.x, 110.0, beach.z)) == 0.0, "Na altura da nave o som do mar fica mudo")
	check(env.sea_altitude_gain(Vector3(beach.x, floor_y + 1.7, beach.z)) == 1.0, "Em pé na praia o mar toca no volume normal")
	check(env.sea_altitude_gain(Vector3(beach.x, floor_y + 30.0, beach.z)) > 0.0 and env.sea_altitude_gain(Vector3(beach.x, floor_y + 30.0, beach.z)) < 1.0, "Descendo de paraquedas o mar volta aos poucos")
	world.player.global_position = Vector3(beach.x, 110.0, beach.z)
	await create_timer(0.6).timeout
	check(env._sea.volume_db < -60.0, "Na cena real, a 110 m sobre o mar o volume do mar é mudo (%.1f dB)" % env._sea.volume_db)
	world.queue_free()
	for i in 3: await process_frame
	session.leave_room()
	print("NATURE_021 %d/%d" % [checks - failures, checks])
	quit(1 if failures else 0)
