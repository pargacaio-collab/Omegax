extends Node3D

const SettlementsScript = preload("res://scripts/abandoned_settlements.gd")
const ZombieWorldScript = preload("res://scripts/zombie_world.gd")
const PropsScript = preload("res://scripts/world_props_009.gd")
const MatchUIScript = preload("res://scripts/match_ui_009.gd")
const SafeConfig = preload("res://scripts/safe_config_023.gd")
const PauseScript = preload("res://scripts/pause_menu_009.gd")
const MarkerScript = preload("res://scripts/world_marker_009.gd")
const EventAudio015 = preload("res://scripts/event_audio_014.gd")
const Settings = preload("res://scripts/user_settings.gd")
const Profile = preload("res://scripts/profile_009.gd")
const Loader = preload("res://scripts/scene_loader.gd")
const SpectatorController = preload("res://scripts/battle_spectator_012.gd")
const ControlledLayout = preload("res://scripts/controlled_layout_012.gd")
const WorldRules = preload("res://scripts/world_rules_012.gd")
const WorldEnvironment012 = preload("res://scripts/world_environment_012.gd")
const MAX_GRASS_QUALITY_ECONOMY := 2
const TERRAIN_SHADER: Shader = preload("res://art/grass_ground.gdshader")
const TERRAIN_SHADER_LITE: Shader = preload("res://art/grass_ground_lite.gdshader")
const FlightPresentation012 = preload("res://scripts/flight_presentation_012.gd")
const Rewards012 = preload("res://scripts/match_rewards_012.gd")
const TimeRules = preload("res://scripts/time_rules_011.gd")
const StormRain013 = preload("res://scripts/storm_rain_013.gd")
var settlements: Node3D
var zombie_world: Node3D
var world_props: Node3D
var match_ui: Control
var _pause_menu: Control
var _pause_previous := false
var _marker_nodes: Dictionary = {}
var _spectate_index := -1
var _was_alive := true
var _settings_clock := 0.0
var _settings_revision := -1
var _settlement_daylight := -1.0
var stage_one: Node
var _clock_sync_timer := 0.0
var world_environment: Node3D
var world_rules: RefCounted
var battle: Node
var flight: Node3D
var spectator: Node
var storm_presentation: Node3D
var storm_rain: Node
var _personal_result: Dictionary = {}
var _reward_receipt: Dictionary = {}
var _result: Dictionary = {}
var _world_clock := 0.0
var _world_elapsed := 0.0
var _world_revision := -1
var _preparation_nodes: Array[Dictionary] = []
var _prepared_for_gameplay := false
var _transitioning := false
## Mundo 0.1.0: efeitos e qualidade preservados com atualizações limitadas a mudanças.

@export_range(0.5, 1.0, 0.05) var render_scale: float = 0.75
var graphics_overrides: Dictionary = {}
@export var terrain_material: Material
@export_range(120.0, 480.0, 20.0) var view_distance: float = 220.0
var graphics_profile: String = "balanced"
var graphics_level: int = 1

@onready var player: FlatPlayer = $Player
@onready var camera_rig: OrbitCamera = $CameraRig
@onready var controls: MobileControls = $HUD/MobileControls
@onready var terrain: CartoonTerrain = $Terrain
@onready var forest: CartoonForest = $Forest
@onready var grass: GrassField = $Grass
@onready var water: CartoonWater = $Water
@onready var atmosphere: CartoonAtmosphere = $Atmosphere
@onready var movement_audio: MovementAudio = $MovementAudio
@onready var online_world: OnlineWorld = $OnlineWorld
var _resume_was_running: bool = true
var _app_suspended: bool = false


func _enter_tree() -> void:
	Settings.apply_audio()
	Settings.apply_display()
	var profiles := ["economy", "balanced", "high", "ultra"]
	graphics_profile = str(get_tree().get_meta("graphics_quality", "balanced"))
	if not graphics_profile in profiles:
		graphics_profile = "balanced"
	graphics_level = profiles.find(graphics_profile)
	get_tree().set_meta("graphics_quality", graphics_profile)
	# O pool e a densidade são configurados antes do _ready dos filhos.
	# 0.1.9: no Mínimo a grama vai no máximo a 48 m (cada passo além disso multiplica
	# os chunks desenhados); os outros perfis respeitam a escolha do jogador.
	var grass_choice := clampi(int(get_tree().get_meta("grass_quality", 1)), 0, 5)
	$Grass.distance_quality = mini(grass_choice, MAX_GRASS_QUALITY_ECONOMY) if graphics_profile == "economy" else grass_choice
	$Grass.blades_per_side = [4, 8, 10, 12][graphics_level]
	for component in [$Grass, $Forest, $Atmosphere]:
		if component.has_method("configure_quality"):
			component.configure_quality(graphics_profile)
	if graphics_level == 0:
		render_scale = 0.5
		$Forest.near_distance = 30.0
	else:
		render_scale = 1.0 if graphics_level >= 2 else 0.75
		$Forest.near_distance = [30.0, 55.0, 80.0, 105.0][graphics_level]
	var default_distance: float = 120.0 if graphics_level == 0 else view_distance
	view_distance = clampf(float(get_tree().get_meta("view_distance", default_distance)), 120.0, 480.0)
	# LOD de árvores/objetos continua em view_distance; céu e tempestade
	# precisam de um plano de corte independente para não desaparecer à frente.
	$CameraRig/SpringArm3D/Camera3D.far = OrbitCamera.WORLD_CLIP_FAR
	$Forest.far_distance = view_distance


func _ready() -> void:
	if bool(get_tree().get_meta("omega_prepare_world",false)): set_meta("loading_visuals",true)
	get_tree().quit_on_go_back = false
	get_tree().auto_accept_quit = false
	Settings.apply_display()
	# OpenGL Compatibility é o renderizador fixo, inclusive no Android padrão.
	var window: Window = get_tree().root
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	window.content_scale_size = Vector2i(960, 540) if graphics_level == 0 else Vector2i(1280, 720)
	# 0.1.9: opções individuais (Sombras, Resolução, Antisserrilhado, Efeitos, Água); "auto" = preset.
	graphics_overrides = GraphicsOverrides019.resolve(graphics_level)
	get_viewport().msaa_3d = int(graphics_overrides.msaa)
	get_viewport().scaling_3d_scale = float(graphics_overrides.scale)
	atmosphere.configure_overrides(bool(graphics_overrides.shadows), bool(graphics_overrides.effects))
	RenderingServer.directional_shadow_atlas_set_size(2048 if graphics_level == 3 else (1024 if graphics_level >= 1 else 512), true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM if graphics_level >= 2 or bool(graphics_overrides.shadows) else RenderingServer.SHADOW_QUALITY_HARD)
	if terrain_material is ShaderMaterial:
		# 0.1.9: o Mínimo usa a variante leve (mesmos parâmetros, menos leituras e luz Lambert).
		# O material é da cena (compartilhado entre partidas): escolher sempre, nos dois sentidos.
		terrain_material.shader = TERRAIN_SHADER_LITE if graphics_level == 0 else TERRAIN_SHADER
		terrain_material.set_shader_parameter("quality_level", float(graphics_level))
	terrain.setup(terrain_material)
	_set_geometry_shadows(terrain, bool(graphics_overrides.shadows))
	water.setup(terrain)
	if water.get("_material") is ShaderMaterial:
		water._material.set_shader_parameter("quality_level", float(graphics_overrides.water_quality))
	atmosphere.setup($Sun, $WorldEnvironment)
	if atmosphere.has_method("bind_water_material"):
		atmosphere.bind_water_material(water._material)
	if atmosphere.has_method("bind_scene_material") and terrain_material is ShaderMaterial:
		atmosphere.bind_scene_material(terrain_material)
	_configure_match_clock()
	forest.setup(terrain)
	forest.configure(player)
	settlements = SettlementsScript.new()
	settlements.name = "AbandonedSettlements"
	if settlements.has_method("configure_quality"):
		settlements.configure_quality(graphics_profile)
	add_child(settlements)
	settlements.setup(terrain, forest)
	settlements.set_daylight(atmosphere.get_daylight())
	_settlement_daylight = atmosphere.get_daylight()
	world_props = PropsScript.new()
	world_props.name = "WorldProps009"
	world_props.configure_quality(graphics_profile)
	add_child(world_props)
	world_props.setup(terrain, settlements, forest)
	atmosphere.time_updated.connect(_on_time_updated)
	if grass.has_method("set_exclusion_regions") and settlements.has_method("get_exclusion_regions"):
		var exclusions: Array = settlements.get_exclusion_regions()
		exclusions.append_array(world_props.get_exclusion_regions())
		grass.set_exclusion_regions(exclusions)
	player.global_position = terrain.get_spawn_position()
	player.configure(controls, camera_rig, terrain)
	player.apply_cosmetics(Profile.get_selected("skin"), Profile.get_selected("wrap"), Profile.get_selected("melee"))
	camera_rig.configure(player, terrain)
	controls.look_dragged.connect(camera_rig.add_look)
	# 0.1.9: folhas/poeira levadas pelo vento (desligado no preset Mínimo).
	var wind_particles := WindParticles019.new()
	add_child(wind_particles)
	wind_particles.configure($CameraRig/SpringArm3D/Camera3D, graphics_level)
	controls.one_hand_changed.connect(camera_rig.set_one_hand)
	camera_rig.set_one_hand(controls.one_hand_enabled)
	grass.configure(player, terrain)
	movement_audio.configure(player, terrain)
	if settlements.has_method("configure_player"):
		settlements.configure_player(player)
	Settings.apply_audio()
	Session.set_local_profile(Profile.data())
	online_world.configure(player, terrain, camera_rig, controls, $HUD)
	_set_geometry_shadows(player, bool(graphics_overrides.shadows))
	Session.configure_zombies(Session.game_mode, settlements.get_zombie_spawn_points(), settlements.get_walkable_height, world_props.is_spawn_clear)
	Session.configure_direct_world(terrain, forest)
	zombie_world = ZombieWorldScript.new()
	zombie_world.name = "ZombieWorld"
	add_child(zombie_world)
	zombie_world.configure(terrain, settlements, player, online_world, world_props.is_spawn_clear)
	_set_geometry_shadows(zombie_world, bool(graphics_overrides.shadows))
	match_ui = MatchUIScript.new()
	match_ui.name = "MatchUI009"
	$HUD.add_child(match_ui)
	match_ui.configure(player, terrain, online_world, Session, online_world._hud.hud_layout)
	match_ui.emote_requested.connect(_on_emote_requested)
	match_ui.respawn_requested.connect(func(): online_world.request_respawn())
	match_ui.spectate_requested.connect(_spectate)
	match_ui.lobby_requested.connect(_return_to_lobby)
	match_ui.replay_requested.connect(_replay_match)
	match_ui.death_overlay_opened.connect(_close_game_overlays)
	match_ui.marker_requested.connect(_on_marker_requested)
	if match_ui.has_signal("marker_cancel_requested"):
		match_ui.marker_cancel_requested.connect(_on_marker_cancelled)
	match_ui.revive_requested.connect(func(peer: int): Session.request_revive(peer))
	Session.marker_received.connect(_show_world_marker)
	online_world._hud._update_reserved_rects()
	var stage_script: Script = load("res://scripts/stage_one_011.gd")
	stage_one = stage_script.new()
	stage_one.name = "StageOne011"
	add_child(stage_one)
	stage_one.configure(self, Session, online_world)
	online_world.bind_stage_one(stage_one)
	_configure_stage_two()
	if Session.has_signal("stage_event_received"):
		Session.stage_event_received.connect(online_world.handle_stage_event)
	_update_settings()

	if bool(get_tree().get_meta("omega_prepare_world",false)): _begin_loading_preparation()


func _begin_loading_preparation() -> void:
	set_meta("loading_visuals",true)
	controls.reset_input()
	controls.set_input_blocked(true)
	if not Session.is_in_room() and _preparation_nodes.is_empty():
		# Preparação inicial não é pausa de uma partida em andamento.
		for node in [player,battle,zombie_world,stage_one]:
			if not is_instance_valid(node): continue
			_preparation_nodes.append({"node":node,"process":node.is_processing(),"physics":node.is_physics_processing()})
			node.set_process(false)
			node.set_physics_process(false)


func prepare_for_gameplay(progress: Callable = Callable()) -> void:
	_begin_loading_preparation()
	# Geometria, colisões, casas, árvores e objetos já foram construídos no ready.
	# Concluir a textura real do minimapa antes de mostrar o HUD.
	while not match_ui.minimap.is_map_ready():
		match_ui.minimap._build_rows(16)
		if progress.is_valid(): progress.call("Minimapa",0.15*float(match_ui.minimap._build_cursor)/float(match_ui.minimap.TEXTURE_SIZE*match_ui.minimap.TEXTURE_SIZE))
		await get_tree().process_frame
	await grass.prepare_initial_data(func(value: float):
		if progress.is_valid(): progress.call("Preparando partida",0.15+value*0.85))
	_prepared_for_gameplay = true
	if progress.is_valid(): progress.call("Pronto",1.0)


func finish_preparing_gameplay() -> void:
	for record in _preparation_nodes:
		var node: Node = record.node
		if not is_instance_valid(node): continue
		if node == player and not online_world.is_local_alive(): continue
		node.set_process(bool(record.process))
		node.set_physics_process(bool(record.physics))
	_preparation_nodes.clear()
	get_tree().set_meta("omega_prepare_world",false)
	set_meta("loading_visuals",false)
	if is_instance_valid(match_ui): match_ui.refresh_input_block()


func warm_up_visuals() -> Node3D:
	# Pool temporário: prepara os materiais e os dez glifos sem consumir os
	# efeitos reais de spawn, alterar o combate ou reproduzir sons de teste.
	var effects := CombatFeedback009.new()
	effects.name = "VisualWarmup010"
	add_child(effects)
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var at := camera.global_position - camera.global_basis.z * 3.0
		effects.emit_damage(at - camera.global_basis.x * 0.5, 1234567890)
		effects.emit_damage(at + camera.global_basis.x * 0.5, 1234567890, true)
		effects.emit_lifecycle(at - Vector3.UP * 0.6, "spawn")
		effects.emit_lifecycle(at - Vector3.UP * 0.6, "death")
		# Prepare first-use loot/equipped shader variants behind the existing loading
		# overlay, rather than compiling them on a kill/drop/pickup frame.
		var weapon_models = preload("res://scripts/weapon_models_015.gd")
		var item_models = preload("res://scripts/item_models_011.gd")
		for weapon_id in preload("res://scripts/weapon_catalog.gd").IDS:
			var loot_model: Node3D = weapon_models.create_weapon(weapon_id)
			effects.add_child(loot_model)
			loot_model.global_position = at
			var held := preload("res://scripts/simple_gun.gd").new()
			held.audio_enabled = false
			effects.add_child(held)
			held.set_weapon(weapon_id)
			held.set_process(false)
			held.global_position = at
		for item_id in ["mini_shield", "big_shield", "medkit", "grenade", "impulse_grenade", "ammo_light", "ammo_medium", "ammo_shells", "ammo_heavy", "ammo_belt"]:
			var model: Node3D = item_models.create_item(item_id)
			effects.add_child(model)
			model.global_position = at
		if grass.enabled and is_instance_valid(grass._mesh):
			var warm := MultiMeshInstance3D.new()
			var instances := MultiMesh.new()
			instances.transform_format = MultiMesh.TRANSFORM_3D
			instances.use_custom_data = true
			instances.mesh = grass._mesh
			instances.instance_count = 1
			instances.set_instance_transform(0,Transform3D.IDENTITY)
			instances.set_instance_custom_data(0,Color(0.5,0.5,0,1))
			warm.multimesh = instances
			warm.material_override = grass._material
			warm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			effects.add_child(warm)
			warm.global_position = at
	return effects


func _on_time_updated(_hours: float, daylight: float) -> void:
	if is_instance_valid(settlements) and not is_equal_approx(daylight, _settlement_daylight):
		_settlement_daylight = daylight
		settlements.set_daylight(daylight)


func _set_geometry_shadows(parent: Node, active: bool) -> void:
	# Partículas, números de dano e sprites já declaram SHADOW_OFF. A recursão
	# não deve reativar sombras nesses efeitos transparentes durante o setup.
	if parent is CombatFeedback009 or parent is Label3D or parent is GPUParticles3D or parent is CPUParticles3D \
			or bool(parent.get_meta("no_geometry_shadows", false)) \
			or str(parent.name) in ["ZombieBlood", "ContactShadow", "Flash", "MuzzleFlash", "FirstPersonWeapon", "WeaponEffects"]:
		return
	if parent is GeometryInstance3D:
		parent.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if active else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in parent.get_children():
		_set_geometry_shadows(child, active)


func _physics_process(_delta: float) -> void:
	if bool(get_meta("loading_visuals",false)) and not Session.is_in_room(): return
	# Rede de segurança para quedas causadas por edição/debug fora dos limites.
	if online_world.is_local_alive() and WorldRules.is_ocean(player.global_position):
		online_world.eliminate_local("ocean")
	if Session.game_mode != "battle_royale" and online_world.is_local_alive() and player.position.y < -24.0 and not WorldRules.is_ocean(player.global_position):
		player.stop()
		player.global_position = terrain.get_spawn_position()
		controls.reset_input()
		camera_rig.configure(player, terrain)
	controls.set_equipped_weapon(str(online_world.get("_weapon_id")))
	var alive := online_world.is_local_alive()
	if alive != _was_alive:
		_was_alive = alive
		if alive:
			_spectate_index = -1
			camera_rig.configure(player, terrain)
		else:
			if Session.game_mode == "pvp" and Session.is_in_room() and not online_world.is_authority_spectating():
				_spectate(1)
	_settings_clock += _delta
	if _settings_clock >= 0.3:
		_settings_clock = 0
		_update_settings()
		if not alive and _spectate_index >= 0 and not camera_rig.is_spectating():
			_spectate(1)
	_tick_world(_delta)
	if Session.is_in_room():
		_clock_sync_timer += _delta
		if _clock_sync_timer >= 0.5:
			_clock_sync_timer = 0.0
			_sync_match_clock()


func _update_settings() -> void:
	var revision := Settings.get_revision()
	if revision == _settings_revision:
		return
	_settings_revision = revision
	camera_rig.camera_sensitivity = float(Settings.get_value("camera_sensitivity", 1.0))
	camera_rig.aim_sensitivity = float(Settings.get_value("aim_sensitivity", 0.65))
	for key in ["camera_sensitivity_x", "camera_sensitivity_y", "aim_sensitivity_x", "aim_sensitivity_y"]:
		if key in camera_rig:
			camera_rig.set(key, float(Settings.get_value(key, 1.0 if key.begins_with("camera") else 0.65)))
	controls.set_aim_toggle_enabled(str(Settings.get_value("aim_mode", "hold")) == "toggle")


func _on_emote_requested(id: String) -> void:
	if not online_world.is_local_alive():
		return
	Profile.set_selected("emote", id)
	online_world.play_emote(id)


func _spectate(direction: int) -> void:
	if Session.game_mode == "pvp" and Session.is_in_room() and not online_world.is_local_alive():
		online_world.spectate_next(direction)


func _on_marker_requested(at: Vector3) -> void:
	if not at.is_finite():
		return
	if is_instance_valid(settlements):
		at.y = settlements.get_walkable_height(at.x, at.z)
	if Session.is_in_room():
		Session.send_marker(at)
	else:
		var data := {"peer_id": 1, "nick": Profile.get_nick(), "position": [at.x, at.y, at.z]}
		match_ui.minimap.set_marker(data)
		_show_world_marker(data)


func _on_marker_cancelled() -> void:
	if Session.is_in_room():
		Session.cancel_marker()
	else:
		var data := {"peer_id": 1, "cancelled": true}
		match_ui.minimap.set_marker(data)
		_show_world_marker(data)


func _show_world_marker(data: Dictionary) -> void:
	var id := int(data.get("peer_id", 0))
	var marker: Node3D = _marker_nodes.get(id)
	if bool(data.get("cancelled", false)):
		if is_instance_valid(marker):
			marker.queue_free()
		_marker_nodes.erase(id)
		return
	if not is_instance_valid(marker):
		marker = MarkerScript.new()
		_marker_nodes[id] = marker
		add_child(marker)
	marker.configure(data, terrain, player)
	var feedback := online_world.get_node_or_null("CombatFeedback009")
	if feedback != null and not Session.is_in_room():
		feedback.play_cue("marker")


func _open_pause() -> void:
	if is_instance_valid(_pause_menu) or not _result.is_empty():
		return
	var hud := $HUD.get_node_or_null("GameHUD")
	if hud != null:
		hud.close_active_overlay()
	_pause_previous = get_tree().paused
	controls.reset_input()
	controls.set_input_blocked(true)
	player.stop()
	if TimeRules.can_pause_simulation(Session.game_mode, Session.is_in_room()):
		get_tree().paused = true
	_pause_menu = PauseScript.new()
	_pause_menu.name = "PauseMenu009"
	$HUD.add_child(_pause_menu)
	_pause_menu.resume_requested.connect(_close_pause)
	_pause_menu.hud_requested.connect(func(): _close_pause(); online_world._hud.open_hud_editor())
	_pause_menu.lobby_requested.connect(func():
		_close_pause()
		if Session.is_in_room():
			Session.leave_room()
		get_tree().paused = false
		Loader.go(get_tree(), "res://scenes/launcher.tscn", Settings.tr_text("Voltando ao lobby…", "Returning to lobby…")))


func _close_pause() -> void:
	if not is_instance_valid(_pause_menu):
		return
	_pause_menu.queue_free()
	_pause_menu = null
	get_tree().paused = _pause_previous
	controls.set_input_blocked(false)
	controls.reset_input()
	if is_instance_valid(match_ui) and match_ui.has_method("refresh_input_block"):
		match_ui.refresh_input_block()
	_update_settings()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_open_pause()
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if not is_node_ready():
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if not _app_suspended:
			_resume_was_running = not get_tree().paused
			_app_suspended = true
		_open_pause()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED:
		_app_suspended = false
	elif what in [NOTIFICATION_WM_GO_BACK_REQUEST, NOTIFICATION_WM_CLOSE_REQUEST]:
		if is_instance_valid(_pause_menu):
			_close_pause()
		else:
			_open_pause()


func _exit_tree() -> void:
	if is_instance_valid(Session):
		Session.release_direct_world()


func _configure_match_clock() -> void:
	atmosphere.cycle_duration_seconds = TimeRules.cycle_seconds_for(Session.game_mode)
	var in_room := Session.is_in_room()
	var clock: Dictionary = Session.get_match_clock() if Session.has_method("get_match_clock") and in_room else {}
	var saved := ConfigFile.new()
	SafeConfig.read(saved, "user://graphics.cfg")
	var saved_hour := TimeRules.saved_time(Session.game_mode, saved)
	atmosphere.set_time_of_day(TimeRules.initial_hours(Session.game_mode, in_room, saved_hour, clock))
	if in_room:
		atmosphere.apply_network_clock(clock)
	else:
		atmosphere.set_cycle_enabled(TimeRules.saved_cycle(Session.game_mode, saved) if TimeRules.can_choose_time(Session.game_mode, false) else true)
	if Session.has_signal("match_clock_updated") and not Session.match_clock_updated.is_connected(_on_match_clock_updated):
		Session.match_clock_updated.connect(_on_match_clock_updated)


func _on_match_clock_updated(clock: Dictionary) -> void:
	if is_instance_valid(atmosphere) and Session.is_in_room():
		atmosphere.apply_network_clock(clock)


func _sync_match_clock() -> void:
	if Session.has_method("get_match_clock"):
		atmosphere.apply_network_clock(Session.get_match_clock())


func set_manual_time(hours: float) -> bool:
	var in_room := Session.is_in_room()
	var is_host := Session.peer_id == Session.room_owner
	if not TimeRules.can_choose_time(Session.game_mode, in_room, is_host) or not is_finite(hours):
		return false
	if in_room:
		return bool(Session.call("request_match_clock", {"hours": hours})) if Session.has_method("request_match_clock") else false
	atmosphere.set_time_of_day(hours)
	TimeRules.save_time(Session.game_mode, hours)
	return true


func set_manual_cycle(enabled: bool) -> bool:
	var in_room := Session.is_in_room()
	var is_host := Session.peer_id == Session.room_owner
	if not TimeRules.can_choose_time(Session.game_mode, in_room, is_host):
		return false
	if in_room:
		return bool(Session.call("request_match_clock", {"cycle_enabled": enabled})) if Session.has_method("request_match_clock") else false
	# Atmosphere retains its exact hour when processing is paused/resumed.
	atmosphere.set_cycle_enabled(enabled)
	TimeRules.save_cycle(Session.game_mode, enabled)
	return true


func _configure_stage_two() -> void:
	if Session.game_mode == "battle_royale":
		spectator = SpectatorController.new()
		spectator.name = "BattleSpectator012"
		add_child(spectator)
		spectator.configure(self,Session,online_world)
	world_environment = WorldEnvironment012.new()
	world_environment.name = "WorldEnvironment012"
	add_child(world_environment)
	world_environment.configure(self)
	stage_one.world_event.connect(_on_environment_stage_event)
	world_environment.ocean_contact.connect(func(body: Node3D):
		if body == player: online_world.eliminate_local("ocean"))
	if Session.is_in_room():
		Session.world_state_received.connect(world_environment.apply_state)
		world_environment.apply_state(Session.get_world_state())
		Session.match_result_received.connect(_show_match_result)
		var pending: Dictionary = Session.get_match_result()
		if not pending.is_empty(): _show_match_result.call_deferred(pending)
	else:
		world_rules = WorldRules.new()
		world_rules.configure(settlements.get_walkable_height, _world_safe, _blocked_distance, ControlledLayout.build_figs(terrain,settlements,forest,world_props))
		world_environment.apply_state(world_rules.snapshot())
		world_revision_changed()
		zombie_world.wave_completed.connect(_on_wave_completed)
		zombie_world.enemy_eliminated.connect(_on_zombie_loot)
		zombie_world.match_finished.connect(_show_match_result)
		online_world.lifecycle_changed.connect(_on_local_lifecycle)
		online_world.local_attack.connect(_on_environment_attack)
	if Session.game_mode == "battle_royale":
		flight = FlightPresentation012.new()
		flight.name = "FlightPresentation012"
		add_child(flight)
		flight.configure(self,Session,online_world)
		var storm_path := "res://scripts/storm_presentation_012.gd"
		if ResourceLoader.exists(storm_path):
			storm_presentation = load(storm_path).new()
			storm_presentation.name = "StormPresentation012"
			add_child(storm_presentation)
			storm_presentation.configure(self)
		storm_rain = StormRain013.new()
		storm_rain.name = "StormRain013"
		add_child(storm_rain)
		storm_rain.configure(self)
		if not Session.is_in_room():
			var bridge_script: Script = load("res://scripts/battle_local_012.gd")
			battle = bridge_script.new()
			battle.name = "BattleLocal012"
			add_child(battle)
			online_world.bind_battle(battle)
			battle.snapshot_changed.connect(_apply_local_battle)
			battle.shot_received.connect(_on_battle_shot)
			battle.stage_event.connect(_on_battle_stage_event)
			battle.match_finished.connect(_show_match_result)
			battle.feed_event.connect(_on_battle_feed)
			flight.action_requested.connect(battle.send_battle_action)
			online_world.local_attack.connect(func(_weapon: String,_origin: Vector3,direction: Vector3,sequence: int,_range: float,melee: bool): battle.attack(direction,sequence,melee,melee and bool(online_world.last_knife_heavy)))
			battle.configure(self,stage_one,online_world)
			battle.bind_zombies(zombie_world)
		else:
			Session.battle_state_received.connect(_apply_battle_state)
			_apply_battle_state(Session.get_battle_state())
	_update_settings()


func world_revision_changed() -> void:
	_world_revision = int(world_rules.revision) if world_rules != null else -1


func _world_safe(x: float,z: float) -> bool:
	return absf(x)<265 and absf(z)<265 and not terrain.is_water(x,z) and terrain.get_normal(x,z).y>0.8 and settlements.is_spawn_clear(x,z) and world_props.is_spawn_clear(x,z)


func _blocked_distance(origin: Vector3,end: Vector3) -> float:
	var hit: Dictionary = stage_one._world_collision(origin,end)
	return origin.distance_to(hit.position) if not hit.is_empty() else origin.distance_to(end)


func _tick_world(delta: float) -> void:
	if world_rules == null or not _result.is_empty(): return
	_world_elapsed += delta
	_world_clock += delta
	if _world_clock < 0.1: return
	var step := minf(_world_clock,0.25)
	_world_clock = 0.0
	var states: Dictionary = {}
	if is_instance_valid(battle):
		for id in battle.registry.members_for(2): states[int(id)] = battle.registry.get_state(id)
	else:
		states[1] = stage_one._local_player_state
	var storm_state: Dictionary = battle.rules.storm.snapshot(float(battle.elapsed)) if is_instance_valid(battle) and battle.rules != null else {}
	for event in world_rules.step(step,states,_world_elapsed,storm_state):
		var id := int(event.get("target",0))
		if str(event.kind) == "environment_heal" and states.has(id):
			states[id].health = mini(100,int(states[id].health)+int(event.amount))
			if id == online_world.local_actor_id(): stage_one.publish_external_state()
		elif str(event.kind) == "environment_damage":
			if is_instance_valid(battle): battle.registry.damage_player(id,int(event.damage),float(battle.elapsed))
			else: online_world.apply_enemy_damage(int(event.damage))
	if int(world_rules.revision) != _world_revision:
		world_environment.apply_state(world_rules.snapshot())
		world_revision_changed()


func _on_environment_attack(weapon: String,origin: Vector3,direction: Vector3,_sequence: int,distance: float,_melee: bool) -> void:
	if world_rules == null or is_instance_valid(battle): return
	var end := origin + direction * distance
	var hit: Dictionary = stage_one._world_collision(origin,end)
	if not hit.is_empty(): end = hit.position + direction * 0.05
	world_rules.damage_ray(origin,end,int(WeaponCatalog.get_weapon(weapon).damage),_world_elapsed)


func _apply_local_battle(data: Dictionary) -> void:
	flight.apply_snapshot(data)
	_apply_battle_state(data)


func _apply_battle_state(data: Dictionary) -> void:
	if data.is_empty(): return
	online_world.apply_battle_snapshot(data)
	if is_instance_valid(spectator): spectator.apply_snapshot(data)
	if data.get("storm") is Dictionary:
		var storm_state: Dictionary = data.storm.duplicate(true)
		var viewer_flight := StormRain013.actor_flight_state(player)
		for actor in data.get("participants", []):
			if int(actor.get("id", 0)) == online_world.local_actor_id():
				viewer_flight = str(actor.get("flight_state", viewer_flight))
				break
		storm_state.viewer_flight_state = viewer_flight
		storm_state.outside = online_world.is_local_alive() and StormRain013.is_storm_exposed(player.global_position, storm_state, "battle_royale", viewer_flight)
		match_ui.set_storm_state(storm_state)
		if is_instance_valid(storm_presentation): storm_presentation.apply_snapshot(storm_state)
		if is_instance_valid(storm_rain): storm_rain.apply_snapshot(storm_state)
	var current: Dictionary = data.get("result",{})
	if bool(current.get("finished",false)) and current.has("xp"):
		_show_match_result(current)
	elif is_instance_valid(spectator) and not online_world.is_local_alive() and not spectator.active and _result.is_empty():
		var death := {"mode":"battle_royale","match_id":str(data.get("match_id","")),"finished":true,"global_finished":false,"won":false}
		for actor in data.get("participants",[]):
			if int(actor.get("id",0)) == online_world.local_actor_id():
				death.merge(actor,true)
				break
		_close_game_overlays()
		spectator.begin(death)


func _on_battle_shot(event: Dictionary) -> void:
	online_world._on_shot(event)
	if is_instance_valid(flight): flight.battle_actors.play_event(event)
	if world_rules != null and event.get("origin") is Vector3 and event.get("end") is Vector3:
		world_rules.damage_ray(event.origin,event.end+Vector3(event.end-event.origin).normalized()*0.05,int(WeaponCatalog.get_weapon(str(event.get("weapon_id","rifle"))).damage),_world_elapsed)


func _on_battle_stage_event(event: Dictionary) -> void:
	if str(event.get("kind",""))=="storm_damage" and int(event.get("target",0))==online_world.local_actor_id() and int(event.get("damage",0))>0:
		EventAudio015.play_ui(self, &"storm_hit")
	stage_one._on_stage_event(event)
	online_world.handle_stage_event(event)


func _on_environment_stage_event(event: Dictionary) -> void:
	if world_rules == null or str(event.get("kind","")) != "explosion" or int(event.get("damage",100)) <= 0: return
	world_rules.damage_radius(_event_point(event),float(event.get("radius",7.5)),int(event.get("damage",100)),_world_elapsed)


func _on_battle_feed(data: Dictionary) -> void:
	online_world._on_feed_event(data)
	if match_ui.has_method("_on_feed"): match_ui._on_feed(data)


func _on_wave_completed(event: Dictionary) -> void:
	if stage_one.authority == null: return
	for item in stage_one.authority.on_wave_completed(event,_world_elapsed):
		stage_one._on_stage_event(item)
	stage_one.publish_external_state()


func _on_zombie_loot(event: Dictionary) -> void:
	if stage_one.authority == null: return
	for item in stage_one.authority.on_zombie_killed(event,str(online_world._weapon_id),1): stage_one._on_stage_event(item)
	stage_one.publish_external_state()


func _on_local_lifecycle(data: Dictionary) -> void:
	if not bool(data.get("alive",true)) and not bool(data.get("can_respawn",true)) and Session.game_mode == "zombies":
		zombie_world.finish_attempt.call_deferred(false)


func _close_game_overlays() -> void:
	_close_pause()
	if is_instance_valid(online_world._hud): online_world._hud.close_active_overlay()
	get_tree().paused = false


func _show_match_result(data: Dictionary) -> void:
	if data.is_empty() or not _result.is_empty(): return
	var display: Dictionary = data.duplicate(true)
	var is_br := str(display.get("mode",Session.game_mode)) == "battle_royale"
	var is_pvp := str(display.get("mode",Session.game_mode)) == "pvp"
	var global_done := bool(display.get("global_finished",not is_br))
	if is_br and is_instance_valid(battle): global_done = str(battle.rules.phase) == "finished"
	if is_br and Session.is_in_room() and not display.has("global_finished"):
		global_done = str(Session.get_battle_state().get("phase","")) == "finished"
	_close_game_overlays()
	if _reward_receipt.is_empty() and display.has("xp"):
		_reward_receipt = Profile.award_match_result(display)
		# 0.1.9: estatísticas/histórico/missões contam o mesmo resultado final uma vez.
		if bool(_reward_receipt.get("applied", false)):
			var missions := PlayerStats019.record_match(display, -1, func(xp: int): Profile.add_xp(xp))
			display.missions_completed = missions.get("completed", [])
	display.receipt = _reward_receipt.duplicate(true)
	display.can_replay = not Session.is_in_room()
	if is_br and not bool(display.get("won",false)) and not global_done:
		_personal_result = display
		if is_instance_valid(spectator):
			if not spectator.active: spectator.begin(display)
			else: spectator.result = display
		return
	if is_pvp and Session.is_in_room() and not bool(display.get("won",false)) and not global_done:
		_personal_result = display
		# The stage snapshot supplies the authority-approved observed inventory.
		online_world._on_stage_spectator_state(Session.get_stage_state())
		return
	_result = display
	if is_instance_valid(spectator): spectator.finish()
	online_world.set_match_finished(_result)
	match_ui.show_match_result(_result)

func _return_to_lobby() -> void:
	if _transitioning: return
	_transitioning = true
	_close_game_overlays()
	online_world._leaving = true
	if Session.is_in_room():
		get_tree().set_meta("omega_return_tab", "online")
		Session.leave_room()
	Loader.go(get_tree(),"res://scenes/launcher.tscn",Settings.tr_text("Voltando ao lobby…","Returning to lobby…"))


func _replay_match() -> void:
	if _transitioning or Session.is_in_room(): return
	_transitioning = true
	_close_game_overlays()
	online_world._leaving = true
	Loader.go(get_tree(),"res://scenes/main.tscn",Settings.tr_text("Preparando partida…","Preparing match…"))


static func _event_point(event: Dictionary) -> Vector3:
	var raw: Variant = event.get("position",Vector3.ZERO)
	return raw if raw is Vector3 else (Vector3(float(raw[0]),float(raw[1]),float(raw[2])) if raw is Array and raw.size() >= 3 else Vector3.ZERO)


func is_mortal_ocean(at: Vector3) -> bool:
	return WorldRules.is_ocean(at)


func get_bot_navigation_points() -> Array:
	var points: Array = []
	for building in settlements.get("_buildings"):
		var transform: Transform3D = building.transform
		var size: Vector2 = building.size
		var local_points: Array[Vector3] = [Vector3(0,0,-size.y*0.5-4.2),Vector3(0,0,-size.y*0.5-1.0),Vector3(0,0,-size.y*0.5+1.2),Vector3(0.475,0,size.y*0.16-1.1),Vector3(0.475,0,size.y*0.16),Vector3(0.475,0,size.y*0.16+1.1),Vector3(0,0,size.y*0.30)]
		# Public indoor lanes and outside corners lead around the actual room
		# partition and furniture, instead of asking a centre ray to cross walls.
		for side in [-1.0,1.0]:
			for z in [-size.y*0.28,size.y*0.33]:
				local_points.append(Vector3(side*(size.x*0.5-1.1),0,z))
			for z in [-size.y*0.5-1.3,size.y*0.5+1.3]:
				local_points.append(Vector3(side*(size.x*0.5+1.1),0,z))
		for local in local_points:
			var at: Vector3 = transform * local
			at.y = settlements.get_walkable_height(at.x,at.z) + 0.05
			points.append(at)
	points.append_array(get_poi_navigation_points())
	return points


## 0.2.1: mapeamento dos locais novos (ver WorldProps009.get_poi_navigation_points).
func get_poi_navigation_points() -> Array:
	return world_props.get_poi_navigation_points() if is_instance_valid(world_props) else []


## 0.2.1: a malha de pontos dos bots não usa pontos dentro das construções novas.
func is_bot_navigation_blocked(x: float, z: float) -> bool:
	return is_instance_valid(world_props) and is_instance_valid(world_props.poi_sites) and world_props.poi_sites.blocks(x, z, 0.6)
