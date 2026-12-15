class_name GamePrepare020
extends RefCounted
## 0.2.0: preparação geral do jogo (como "baixando recursos" de jogos BR de celular).
##
## Na primeira abertura (e depois de cada atualização, troca do perfil gráfico ou de
## GPU) o jogo abre o mapa real do Battle Royale atrás da tela de carregamento e
## passeia a câmera por ele: vista do céu, cada local do mapa, florestas, casas,
## água, todas as roupas e os zumbis. Assim o driver compila todos os shaders e o
## Godot guarda os programas prontos em user:// (cache de shaders do OpenGL); nas
## partidas seguintes nada precisa ser compilado pela primeira vez no pouso.

const Settings = preload("res://scripts/user_settings.gd")
const Layout = preload("res://scripts/world_layout.gd")
const Cosmetics = preload("res://scripts/cosmetic_catalog.gd")
const FLAG := "user://omega_preparo_020.cfg"
const SafeConfig = preload("res://scripts/safe_config_023.gd")
const FORMAT := 2
const META := "omega_first_run_prepare"
const FRAMES_PER_STOP := 3


## Perfil gráfico salvo no lobby (o mesmo que a partida vai usar).
static func saved_graphics() -> Dictionary:
	var config := ConfigFile.new()
	SafeConfig.read(config, "user://graphics.cfg")
	return {"quality": str(config.get_value("graphics", "quality", "balanced")),
		"view_distance": int(config.get_value("graphics", "view_distance", 220)),
		"grass_quality": int(config.get_value("graphics", "grass_quality", 1))}


static func signature() -> String:
	return "%d|%s|%s" % [FORMAT, _version(), str(saved_graphics().quality)]


static func _version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


## 0.2.3: a instalação vale por versão do jogo. Antes a assinatura levava também o
## nome da placa de vídeo e só guardava UM perfil gráfico: trocar Mínimo/Médio no
## lobby (ou o driver do celular informar o nome da GPU de outro jeito) apagava a
## instalação e ela voltava a cada abertura. Agora cada perfil já instalado nesta
## versão fica guardado e o nome da GPU não conta mais.
static func needs_preparation() -> bool:
	if DisplayServer.get_name() == "headless": return false
	return not is_prepared(str(saved_graphics().quality))


static func is_prepared(quality: String) -> bool:
	var config := ConfigFile.new()
	if SafeConfig.read(config, FLAG) != OK: return false
	if int(config.get_value("preparo", "formato", 0)) == FORMAT and str(config.get_value("preparo", "versao", "")) == _version():
		return quality in Array(config.get_value("preparo", "perfis", []))
	# Arquivo da 0.2.0–0.2.2: "FORMATO|versão|perfil|GPU". Vale se versão e perfil batem.
	var parts := str(config.get_value("preparo", "assinatura", "")).split("|")
	return parts.size() >= 3 and parts[1] == _version() and parts[2] == quality


static func mark_prepared(seconds: float, stops: int) -> void:
	var config := ConfigFile.new()
	var profiles: Array = []
	if SafeConfig.read(config, FLAG) == OK and int(config.get_value("preparo", "formato", 0)) == FORMAT \
			and str(config.get_value("preparo", "versao", "")) == _version():
		profiles = Array(config.get_value("preparo", "perfis", []))
	var quality := str(saved_graphics().quality)
	if not quality in profiles: profiles.append(quality)
	config = ConfigFile.new()
	config.set_value("preparo", "formato", FORMAT)
	config.set_value("preparo", "versao", _version())
	config.set_value("preparo", "perfis", profiles)
	config.set_value("preparo", "assinatura", signature())
	config.set_value("preparo", "segundos", snappedf(seconds, 0.1))
	config.set_value("preparo", "paradas", stops)
	var error := SafeConfig.write(config, FLAG)
	if error != OK:
		push_warning("Omega X: não foi possível salvar a instalação de conteúdo (%s)." % error_string(error))


static func forget() -> void:
	for path in [FLAG, FLAG + ".tmp", FLAG + ".bak"]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Abre o mapa do Battle Royale só para preparar (chamado pela abertura).
static func start(tree: SceneTree) -> void:
	tree.set_meta(META, true)
	# 0.2.1: nada do Battle Royale (música, vento, nave) toca durante a instalação.
	var master := AudioServer.get_bus_index("Master")
	if not tree.has_meta("omega_prepare_was_muted"):
		tree.set_meta("omega_prepare_was_muted", AudioServer.is_bus_mute(master))
	AudioServer.set_bus_mute(master, true)
	var graphics := saved_graphics()
	tree.set_meta("graphics_quality", graphics.quality)
	tree.set_meta("view_distance", graphics.view_distance)
	tree.set_meta("grass_quality", graphics.grass_quality)
	var session := tree.root.get_node_or_null("Session")
	if session != null:
		tree.set_meta("omega_prepare_previous_mode", str(session.get("game_mode")))
		if session.has_method("set_game_mode"): session.set_game_mode("battle_royale")
	preload("res://scripts/scene_loader.gd").go(tree, "res://scenes/main.tscn",
		Settings.tr_text("Instalando conteúdo…", "Installing content…"))


## Devolve o som como estava antes da instalação.
static func restore_audio(tree: SceneTree) -> void:
	if not tree.has_meta("omega_prepare_was_muted"): return
	var master := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(master, bool(tree.get_meta("omega_prepare_was_muted", false)))
	if tree.has_meta("omega_prepare_was_muted"): tree.remove_meta("omega_prepare_was_muted")


## Passeio de câmera pelo mundo já carregado (a tela de carregamento cobre tudo).
static func sweep(scene: Node3D, progress: Callable = Callable()) -> int:
	var tree := scene.get_tree()
	var started := Time.get_ticks_msec()
	var master := AudioServer.get_bus_index("Master")
	var was_muted := AudioServer.is_bus_mute(master)
	AudioServer.set_bus_mute(master, true)
	var previous := scene.get_viewport().get_camera_3d()
	var camera := Camera3D.new()
	camera.name = "PrepareCamera020"
	camera.far = 4000.0
	camera.fov = 70.0
	scene.add_child(camera)
	camera.make_current()
	var showcase := _showcase(scene)
	var terrain: Node = scene.get("terrain")
	var stops := _stops(terrain)
	var aerial_nodes: Array = []
	for member in ["forest", "settlements", "world_props", "grass"]:
		var node: Variant = scene.get(member)
		if node is Node and is_instance_valid(node) and node.has_method("set_aerial_view"): aerial_nodes.append(node)
	var index := 0
	for stop in stops:
		index += 1
		for node in aerial_nodes: node.set_aerial_view(bool(stop.aerial))
		camera.global_position = stop.from
		camera.look_at(stop.to, Vector3.UP)
		# Personagens e zumbis na frente da câmera em cada parada do chão.
		showcase.visible = not bool(stop.aerial)
		if showcase.visible:
			var ahead: Vector3 = camera.global_position - camera.global_basis.z * 5.0
			if terrain != null and terrain.has_method("get_height"): ahead.y = float(terrain.get_height(ahead.x, ahead.z))
			showcase.global_position = ahead
			showcase.global_rotation = Vector3(0, camera.global_rotation.y, 0)
		await _drawn_frames(tree, FRAMES_PER_STOP)
		# Só para revisão de desenvolvimento (variável de ambiente): fotos do passeio.
		var shots := OS.get_environment("OMEGAX_PREPARE_SHOTS")
		if not shots.is_empty():
			var overlay := tree.root.get_node_or_null("LoadingOverlay010") as CanvasLayer
			if overlay != null: overlay.visible = false
			await _drawn_frames(tree, 2)
			scene.get_viewport().get_texture().get_image().save_png("%s/parada_%02d.png" % [shots, index])
			if overlay != null: overlay.visible = true
		if progress.is_valid():
			progress.call(Settings.tr_text("Preparando o mapa e os efeitos", "Preparing map and effects"), float(index) / float(stops.size()))
	for node in aerial_nodes: node.set_aerial_view(false)
	# O ambiente guarda o último modo céu/chão; como o passeio mexeu direto nos
	# objetos, a próxima chamada da partida precisa reaplicar tudo.
	var environment: Variant = scene.get("world_environment")
	if environment is Node and is_instance_valid(environment) and "_aerial_key" in environment:
		environment.set("_aerial_key", Vector2i(-1, -1))
	showcase.queue_free()
	camera.queue_free()
	if is_instance_valid(previous): previous.make_current()
	AudioServer.set_bus_mute(master, was_muted)
	mark_prepared(float(Time.get_ticks_msec() - started) / 1000.0, stops.size())
	return stops.size()


static func _drawn_frames(tree: SceneTree, count: int) -> void:
	if DisplayServer.get_name() == "headless":
		for i in count: await tree.process_frame
		return
	for i in count: await RenderingServer.frame_post_draw


static func _stops(terrain: Node) -> Array:
	var height := func(x: float, z: float) -> float:
		return float(terrain.get_height(x, z)) if terrain != null and terrain.has_method("get_height") else 0.0
	var stops: Array = []
	# Do céu: a ilha inteira, como no avião e na queda (LOD aéreo).
	for spec in [[Vector3(0, 430, 300), Vector3.ZERO], [Vector3(-260, 260, -40), Vector3(40, 0, 40)], [Vector3(200, 150, 160), Vector3(-30, 0, -20)], [Vector3(-80, 90, 200), Vector3(-55, 0, 134)]]:
		stops.append({"from": spec[0], "to": spec[1], "aerial": true})
	# No chão: cada local novo, casas, bosques e a costa (LOD próximo, grama, água).
	var targets: Array = []
	for site in Layout.POI_SITES: targets.append(site.at)
	for site in Layout.SITES: targets.append(site.at)
	targets.append_array([Vector2(-180, -10), Vector2(0, 60), Vector2(150, 150), Vector2(-120, -170), Vector2(40, -200)])
	var turn := 0.0
	for at in targets:
		turn += 1.7
		var offset := Vector2(cos(turn), sin(turn)) * 18.0
		var from := Vector3(at.x + offset.x, 0, at.y + offset.y)
		from.y = height.call(from.x, from.z) + 2.4
		var to := Vector3(at.x, height.call(at.x, at.y) + 2.0, at.y)
		stops.append({"from": from, "to": to, "aerial": false})
		# Meia-altura (planando, logo antes de pousar).
		if stops.size() % 3 == 0:
			stops.append({"from": from + Vector3(0, 40, 0) - Vector3(offset.x, 0, offset.y) * 2.0, "to": to, "aerial": false})
	return stops


static func _showcase(scene: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "PrepareShowcase020"
	scene.add_child(root)
	var x := -4.0
	for entry in Cosmetics.SKINS:
		for lite in [false, true]:
			var avatar := SkinAvatar.new()
			root.add_child(avatar)
			if avatar.has_method("set_lite_model"): avatar.set_lite_model(lite)
			avatar.set_skin(str(entry.id))
			avatar.position = Vector3(x, 0, 0)
			x += 0.7
	for corrupted in [false, true]:
		var zombie := ZombieAvatar.new()
		root.add_child(zombie)
		zombie.set_snapshot({"id": 900 + int(corrupted), "position": [0, 0, 0], "yaw": 0.0, "hp": 100, "alive": true, "state": 1, "corrupted": corrupted})
		zombie.set_process(false)
		zombie.position = Vector3(x, 0, 1.0)
		x += 0.9
	return root
