extends SceneTree
## 0.2.1: zumbis da Floresta Corrompida no minimapa (cena real), marcador azul
## mais alto/grosso e cristais sem a placa roxa plana embaixo.
const Profile = preload("res://scripts/profile_009.gd")
const Layout = preload("res://scripts/world_layout.gd")
const Settings = preload("res://scripts/user_settings.gd")
const Marker = preload("res://scripts/world_marker_009.gd")
var checks := 0
var failures := 0
var world: Node3D


func _initialize() -> void: call_deferred("run")


func check(ok: bool, label: String) -> void:
	checks += 1
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1


func run() -> void:
	root.size = Vector2i(1280, 720)
	set_meta("graphics_quality", "economy"); set_meta("grass_quality", 0); set_meta("view_distance", 120.0)
	Settings.set_value("zombie_detection_radius", 80.0)
	if not Profile.has_nick(): Profile.create_nick("Horde_021")
	var session: Node = root.get_node("Session")
	for mode in ["explore", "battle_royale"]:
		session.leave_room(); session.set_local_profile(Profile.data())
		session.set_game_mode(mode)
		world = load("res://scenes/main.tscn").instantiate()
		root.add_child(world); current_scene = world
		for i in 5: await process_frame
		var zw: Node = world.zombie_world
		var c: Vector2 = Layout.corrupted_center()
		var horde: Array = []
		for t in 40:
			if not horde.is_empty(): break
			world.player.global_position = Vector3(c.x + 20, 30, c.y)
			await physics_frame
			horde = zw.get_snapshot().get("enemies", []).filter(func(e): return bool(e.get("corrupted", false)) and bool(e.get("alive", true)))
		check(not horde.is_empty(), "%s: a horda corrompida existe na floresta (%d)" % [mode, horde.size()])
		if horde.is_empty():
			world.queue_free(); for i in 3: await process_frame
			continue
		var a: Array = horde[0].position
		world.player.process_mode = Node.PROCESS_MODE_DISABLED
		var mm: Node = world.match_ui.minimap
		for i in 20:
			world.player.global_position = Vector3(float(a[0]) + 12.0, float(a[1]), float(a[2]))
			await process_frame
		var near := 0
		for at in mm._zombie_positions:
			if at.distance_to(Vector3(float(a[0]), float(a[1]), float(a[2]))) < 30.0: near += 1
		check(near > 0, "%s: o minimapa recebe os zumbis corrompidos por perto (%d)" % [mode, near])
		world.player.global_position = Vector3(c.x + 400, 2, c.y + 400)
		mm._refresh_zombies()
		check(mm._zombie_positions.is_empty(), "%s: longe da floresta nada aparece (respeita o raio de detecção)" % mode)
		world.queue_free()
		for i in 3: await process_frame
	session.leave_room()
	# Marcador azul: novo padrão bem maior e grosso, engrossa com a distância.
	check(float(Settings.DEFAULTS.marker_height) >= 80.0 and float(Settings.DEFAULTS.marker_width) >= 3.0, "Padrão do marcador: alto e grosso")
	var player := Node3D.new(); root.add_child(player)
	var marker := Marker.new(); root.add_child(marker)
	player.global_position = Vector3(0, 0, 10)
	marker.configure({"peer_id": 7, "position": Vector3.ZERO, "nick": "Aliado", "height": 90.0, "width": 3.2}, null, player)
	var near_width: float = marker._outer.scale.x
	check(marker.column_height >= 80.0 and near_width >= 3.0, "Feixe de perto: %.0f m de altura, %.1f m de grossura" % [marker.column_height, near_width])
	player.global_position = Vector3(0, 0, 240)
	marker._process(0.016)
	check(marker._outer.scale.x > near_width * 4.0, "De longe o feixe engrossa para continuar visível (%.1f m)" % marker._outer.scale.x)
	check(marker._label.fixed_size and marker._label.no_depth_test and marker._label.text.contains("Aliado"), "Nome e distância sempre legíveis")
	check(marker._outer.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and marker._halo.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "O feixe não gera sombras")
	marker.queue_free(); player.queue_free()
	# Cristais da floresta sem a placa roxa plana no chão.
	var source := FileAccess.get_file_as_string("res://scripts/poi_sites_019.gd")
	check(not source.contains("Vector3(2.4, 0.06, 2.4)"), "A placa roxa plana embaixo dos cristais foi removida")
	await process_frame
	print("MARKER_HORDE_021 %d/%d" % [checks - failures, checks])
	quit(1 if failures else 0)
