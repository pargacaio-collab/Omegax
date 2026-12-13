class_name SkinPreview
extends Control
## Prévia 3D real, iluminada em um mundo separado. Arraste para girar 360°.

const AvatarScript = preload("res://scripts/skin_avatar.gd")
const GunScript = preload("res://scripts/simple_gun.gd")
const FlightModels = preload("res://scripts/flight_models_012.gd")
const Palette = preload("res://scripts/glider_palette_015.gd")
const Weapons = preload("res://scripts/weapon_catalog.gd")
const PREVIEW_INTERVAL := 1.0 / 30.0
var avatar: SkinAvatar
var viewport: SubViewport
var _container: SubViewportContainer
var _skin_id := "mr_shadow"
var _emote := ""
var _finger := -99
var _last_point := Vector2.ZERO
var _yaw := 0.0
var _idle_time := 0.0
var auto_rotate := false
var _requested_active := true
var _tick_accumulator := 0.0
var _display_kind := "skin"
var _wrap_id := "classic"
var _melee_id := "classic"
var _world: Node3D
var _item_pivot: Node3D
var _gun: SimpleGun
var _render_ticks := 0
var rotation_enabled := true
var _identity: Label
var _identity_plate: PanelContainer
var _identity_level_badge: Label
var _identity_nick := ""
var _identity_level := 1
var _identity_visible := false
var _camera: Camera3D
const PARTY_SPACING := 1.0
var _glider: Node3D
var _glider_color := "violet"
var _weapon_id := "rifle"
var _item_center := Vector3.ZERO
var _item_scale := 1.0
var _pitch := -0.16
var _zoom := 1.0
var _floor: MeshInstance3D
var _rim: MeshInstance3D
var _thumbnail := false
var _party: Dictionary = {}
var _party_enabled := false
var _party_local_id := 0
var _party_owner_id := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(180, 140)
	_container = SubViewportContainer.new()
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_container.stretch = true
	_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_container)
	viewport = SubViewport.new()
	viewport.name = "SkinPreviewViewport"
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_container.add_child(viewport)
	var world := Node3D.new()
	world.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_world = world
	viewport.add_child(world)
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_CLEAR_COLOR
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color(0.88, 0.91, 1.0)
	settings.ambient_light_energy = 0.75
	# Mesmo tonemap do mundo (Rebirth 0.1.7): o personagem tem a mesma aparência no lobby e na partida.
	settings.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	settings.tonemap_exposure = 1.25
	settings.tonemap_white = 5.0
	environment.environment = settings
	world.add_child(environment)
	for spec in [[Vector3(-35, 145, 0), Color(1.0, 0.97, 0.94), 1.45],
			[Vector3(-20, -30, 0), Color(0.70, 0.77, 1.0), 0.65],
			[Vector3(-15, 10, 0), Color(0.70, 0.45, 1.0), 0.35]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = spec[0]
		light.light_color = spec[1]
		light.light_energy = spec[2]
		light.shadow_enabled = false
		world.add_child(light)
	var stage_floor := MeshInstance3D.new()
	_floor = stage_floor
	var disc := CylinderMesh.new()
	disc.top_radius = 0.66
	disc.bottom_radius = 0.72
	disc.height = 0.055
	disc.radial_segments = 48
	stage_floor.mesh = disc
	stage_floor.position.y = -0.033
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color(0.20, 0.13, 0.35)
	floor_material.roughness = 0.85
	stage_floor.material_override = floor_material
	world.add_child(stage_floor)
	var rim := MeshInstance3D.new()
	_rim = rim
	var ring := TorusMesh.new()
	ring.inner_radius = 0.625
	ring.outer_radius = 0.655
	ring.rings = 32
	ring.ring_segments = 8
	rim.mesh = ring
	rim.position.y = 0.004
	var rim_material := StandardMaterial3D.new()
	rim_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rim_material.albedo_color = Color(0.68, 0.43, 1.0)
	rim.material_override = rim_material
	world.add_child(rim)
	avatar = AvatarScript.new()
	avatar.name = "PreviewAvatar"
	avatar.set_skin(_skin_id)
	world.add_child(avatar)
	if avatar.has_method("set_preview_pose"): avatar.set_preview_pose(true)
	# The single visible preview advances at30Hz; hidden pages have no animation work.
	avatar.animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	avatar.set_process(false)
	if not _emote.is_empty():
		avatar.play_emote(_emote)
	_build_identity_plate()
	var camera := Camera3D.new()
	_camera = camera
	camera.position = Vector3(0, 1.32, -4.25)
	camera.fov = 36
	camera.near = 0.05
	world.add_child(camera)
	camera.look_at(Vector3(0, 1.18, 0), Vector3.UP)
	camera.current = true
	resized.connect(_resize_viewport)
	_resize_viewport()
	gui_input.connect(_on_gui_input)
	_apply_display()
	_apply_active()


func set_skin(id: String) -> void:
	if _skin_id == id:
		return
	_skin_id = id
	if avatar != null:
		avatar.set_skin(id)
		_update_identity()
		_request_render()


func set_rotation_enabled(enabled: bool) -> void:
	rotation_enabled = enabled
	if not enabled:
		reset_front()
		set_zoom(1.0)


func reset_front() -> void:
	_yaw = 0.0
	_finger = -99
	auto_rotate = false
	if avatar != null:
		avatar.rotation.y = 0.0
	_request_render()


func set_identity(nick: String, level: int, enabled: bool = true) -> void:
	_identity_nick = nick.left(20)
	_identity_level = maxi(1, level)
	_identity_visible = enabled
	_update_identity()


func _build_identity_plate() -> void:
	# Crisp UI typography shares the lobby font and stays clear of the ears.
	_identity_plate = PanelContainer.new()
	_identity_plate.name = "PlayerIdentityPlate"
	_identity_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.03, 0.12, 0.96)
	style.border_color = Color(0.54, 0.36, 0.78, 0.7)
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	style.content_margin_left = 12
	style.content_margin_right = 8
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	_identity_plate.add_theme_stylebox_override("panel", style)
	add_child(_identity_plate)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	_identity_plate.add_child(row)
	_identity = Label.new()
	_identity.name = "PlayerIdentity"
	_identity.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_identity.add_theme_font_size_override("font_size", 18)
	_identity.add_theme_color_override("font_color", Color(0.96, 0.94, 1.0))
	row.add_child(_identity)
	_identity_level_badge = Label.new()
	_identity_level_badge.name = "PlayerLevelBadge"
	_identity_level_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_identity_level_badge.add_theme_font_size_override("font_size", 12)
	_identity_level_badge.add_theme_color_override("font_color", Color(1.0, 0.84, 0.43))
	var badge := StyleBoxFlat.new()
	badge.bg_color = Color(0.23, 0.14, 0.34)
	badge.set_corner_radius_all(4)
	badge.content_margin_left = 7
	badge.content_margin_right = 7
	badge.content_margin_top = 4
	badge.content_margin_bottom = 4
	_identity_level_badge.add_theme_stylebox_override("normal", badge)
	row.add_child(_identity_level_badge)
	_update_identity()


func _update_identity() -> void:
	if not is_instance_valid(_identity):
		return
	_identity.text = _identity_nick + (" · ANFITRIÃO" if _party_enabled and _party_local_id == _party_owner_id else "")
	_identity_level_badge.text = "LVL " + str(_identity_level)
	_identity_plate.visible = _identity_visible and not _identity_nick.is_empty() and _display_kind in ["skin", "emote"]
	_identity.visible = _identity_plate.visible
	_identity_plate.reset_size()
	_position_identity()
	_request_render()


func _position_identity() -> void:
	if not is_instance_valid(_camera) or not _camera.is_inside_tree() or not is_instance_valid(_identity_plate) or not _identity_plate.visible:
		return
	var head := Vector3(0, 2.22 if _skin_id == "mr_shadow" else 1.98, 0)
	if is_instance_valid(avatar): head += Vector3(avatar.position.x, 0, avatar.position.z)
	var point := _camera.unproject_position(head)
	var viewport_size := Vector2(viewport.size)
	if viewport_size.x > 0 and viewport_size.y > 0:
		point *= size / viewport_size
	var plate_size := _identity_plate.get_combined_minimum_size()
	_identity_plate.position = Vector2(clampf(point.x - plate_size.x * 0.5, 4, maxf(4, size.x - plate_size.x - 4)), maxf(4, point.y - plate_size.y - 18))


func set_emote(id: String) -> void:
	if _emote == id and (avatar == null or avatar.emote_id == id):
		return
	_emote = id
	if not id.is_empty():
		_display_kind = "emote"
	if avatar != null:
		if id.is_empty():
			avatar.stop_emote()
		else:
			avatar.play_emote(id)
		_apply_display()
		_request_render()


func set_equipment(kind: String, wrap_id: String = "classic", melee_id: String = "classic") -> void:
	var next_kind := kind if kind in ["skin", "emote", "wrap", "melee", "weapon", "glider_color"] else "skin"
	if _display_kind == next_kind and _wrap_id == wrap_id and _melee_id == melee_id:
		return
	_display_kind = next_kind
	_wrap_id = wrap_id
	_melee_id = melee_id
	if avatar != null:
		_apply_display()
		_request_render()


func set_glider_color(id: String) -> void:
	_glider_color = Palette.canonical(id)
	if is_instance_valid(_glider): Palette.apply(_glider, _glider_color)
	_request_render()


func set_weapon(id: String) -> void:
	_weapon_id = id if Weapons.is_valid(id) else "rifle"
	if _display_kind == "weapon" and is_instance_valid(avatar): _apply_display()
	_request_render()


func set_zoom(value: float) -> void:
	_zoom = clampf(value, 0.72, 1.55)
	_fit_camera()
	_request_render()


func reset_view() -> void:
	_pitch = -0.16
	set_zoom(1.0)
	reset_front()


func set_thumbnail(enabled: bool) -> void:
	_thumbnail = enabled
	rotation_enabled = not enabled
	if is_instance_valid(_floor): _floor.visible = not enabled
	if is_instance_valid(_rim): _rim.visible = not enabled
	_request_render()


func _apply_display() -> void:
	if avatar == null: return
	_update_identity()
	var show_item := _display_kind in ["wrap", "melee", "weapon", "glider_color"]
	avatar.visible = not show_item
	if show_item and not is_instance_valid(_item_pivot):
		_item_pivot = Node3D.new()
		_item_pivot.name = "CosmeticItemPivot"
		_world.add_child(_item_pivot)
	if show_item and _display_kind != "glider_color" and not is_instance_valid(_gun):
		_gun = GunScript.new()
		_gun.audio_enabled = false
		_item_pivot.add_child(_gun)
	if is_instance_valid(_gun):
		_gun.set_enabled(show_item and _display_kind != "glider_color")
		if show_item and _display_kind != "glider_color":
			_gun.set_weapon("melee" if _display_kind == "melee" else (_weapon_id if _display_kind == "weapon" else "rifle"))
			_gun.set_cosmetics(_wrap_id, _melee_id)
			_gun.set_process(false)
	if show_item and _display_kind == "glider_color" and not is_instance_valid(_glider):
		_glider = FlightModels.glider(_glider_color)
		_glider.name = "PreviewGravityGlider"
		_item_pivot.add_child(_glider)
	if is_instance_valid(_glider):
		_glider.visible = show_item and _display_kind == "glider_color"
		Palette.apply(_glider, _glider_color)
	if show_item:
		_center_equipment(_glider if _display_kind == "glider_color" else _gun._model)
		_place_equipment()
	if is_instance_valid(_floor): _floor.visible = not _thumbnail
	if is_instance_valid(_rim): _rim.visible = not _thumbnail
	_fit_camera()


func _center_equipment(model: Node3D) -> void:
	# Bounds come from the exact meshes used in the match.
	_item_pivot.transform = Transform3D.IDENTITY
	var bounds := AABB()
	var found := false
	for node in model.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null or not node.visible: continue
		var local: Transform3D = _item_pivot.global_transform.affine_inverse() * node.global_transform
		var next: AABB = local * node.get_aabb()
		bounds = bounds.merge(next) if found else next
		found = true
	if not found: bounds = AABB(Vector3(-0.5, 0, -0.5), Vector3.ONE)
	_item_center = bounds.get_center()
	_item_scale = minf(2.35 / maxf(bounds.size.length(), 0.1), 5.0)
	_item_pivot.scale = Vector3.ONE * _item_scale
	_item_pivot.set_meta("model_bounds", bounds)


func _place_equipment() -> void:
	if not is_instance_valid(_item_pivot): return
	var gliding := _display_kind == "glider_color"
	_item_pivot.rotation = Vector3(_pitch - (0.28 if gliding else 0.0), (0.28 if gliding else PI * 0.5) + _yaw, 0.0)
	_item_pivot.scale = Vector3.ONE * _item_scale
	_item_pivot.position = Vector3(0, 1.15, 0) - _item_pivot.basis * _item_center


func _fit_camera() -> void:
	if not is_instance_valid(_camera): return
	var aspect := maxf(size.x / maxf(size.y, 1.0), 0.25)
	# Rebirth 0.1.7: altura e largura são enquadradas separadamente. Antes a
	# mesma extensão de 3,65 m era aplicada à altura quando um amigo entrava,
	# encolhendo todos os personagens. A altura segue uma pessoa (2,6 m com
	# folga) e a largura segue a fila real de jogadores.
	var vertical := 2.60 if _display_kind in ["skin", "emote"] else 2.35
	var horizontal := vertical
	if not _party.is_empty() and _display_kind in ["skin", "emote"]:
		horizontal = PARTY_SPACING * 2.0 * (1.0 if _party.size() > 1 else 0.5) + 1.25
	var distance := maxf(vertical, horizontal / aspect) / (2.0 * tan(deg_to_rad(_camera.fov * 0.5)))
	_camera.position = Vector3(0, 1.32, -maxf(3.1, distance * 1.12) / _zoom)
	_camera.look_at_from_position(_camera.position, Vector3(0, 1.18, 0), Vector3.UP)
	_position_identity()
	_position_party_labels()


func set_active(enabled: bool) -> void:
	_requested_active = enabled
	if viewport != null:
		_apply_active()


func is_active() -> bool:
	return _requested_active and is_visible_in_tree()


func _apply_active() -> void:
	var active := is_active()
	set_process(active)
	set_process_input(active)
	viewport.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if active else SubViewport.UPDATE_DISABLED
	if not active:
		_finger = -99
		_tick_accumulator = 0.0


func _request_render() -> void:
	if viewport != null and is_active():
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _resize_viewport() -> void:
	if _container != null:
		# A largura do palco podia exceder640px por poucos pixels e reduzir toda
		# a skin à metade da resolução, ampliada novamente pelo container.
		# Uma única prévia visível usa pixels nativos até1200x1440, a30Hz.
		_container.stretch_shrink = maxi(1, ceili(maxf(size.x / 1200.0, size.y / 1440.0)))
		_fit_camera()
		_request_render()


func _process(delta: float) -> void:
	if avatar == null or not is_active() or _thumbnail:
		return
	_tick_accumulator += minf(delta, 0.1)
	if _tick_accumulator + 0.000001 < PREVIEW_INTERVAL:
		return
	var elapsed := minf(_tick_accumulator, 0.1)
	_tick_accumulator = 0.0
	_idle_time += elapsed
	if auto_rotate and rotation_enabled and _finger == -99:
		_yaw += elapsed * 0.18
	if avatar.visible:
		avatar.rotation.y = _yaw
		avatar.set_motion(0.0)
		avatar.animation_player.advance(elapsed)
		avatar._process(elapsed)
	elif is_instance_valid(_item_pivot):
		_place_equipment()
	for entry in _party.values():
		var peer_avatar: SkinAvatar = entry.avatar
		peer_avatar.set_motion(0.0)
		peer_avatar.animation_player.advance(elapsed)
		peer_avatar._process(elapsed)
	_position_identity()
	_position_party_labels()
	_render_ticks += 1
	_request_render()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not rotation_enabled:
		return
	if event is InputEventScreenTouch:
		if event.pressed and _over_preview_controls(event.position): return
		var point: Vector2 = get_global_transform().affine_inverse() * event.position
		if event.pressed and not event.canceled and _finger == -99 and Rect2(Vector2.ZERO, size).has_point(point):
			_finger = event.index
			_last_point = point
			get_viewport().set_input_as_handled()
		elif event.index == _finger and (not event.pressed or event.canceled):
			_finger = -99
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == _finger:
		var point: Vector2 = get_global_transform().affine_inverse() * event.position
		_rotate_drag(point - _last_point)
		_last_point = point
		get_viewport().set_input_as_handled()


func _on_gui_input(event: InputEvent) -> void:
	if not rotation_enabled:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		set_zoom(_zoom + (0.10 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -0.10))
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		_finger = -2 if event.pressed else -99
		_last_point = event.position
		accept_event()
	elif event is InputEventMouseMotion and _finger == -2:
		_rotate_drag(event.position - _last_point)
		_last_point = event.position
		accept_event()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_finger = -99
	elif what == NOTIFICATION_VISIBILITY_CHANGED and viewport != null:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if is_visible_in_tree() else SubViewport.UPDATE_DISABLED


func _rotate_drag(movement: Vector2) -> void:
	_yaw += movement.x / maxf(size.x, 1) * TAU
	if _display_kind in ["wrap", "melee", "weapon", "glider_color"]:
		_pitch = clampf(_pitch + movement.y / maxf(size.y, 1) * PI, -1.15, 1.15)
		_place_equipment()
	elif is_instance_valid(avatar): avatar.rotation.y = _yaw
	_request_render()


func _over_preview_controls(point: Vector2) -> bool:
	# Overlay controls receive the same physical touch as native GUI buttons.
	var overlay := get_parent().get_node_or_null("PreviewZoomControls") as Control
	return is_instance_valid(overlay) and overlay.is_visible_in_tree() and overlay.get_global_rect().has_point(point)


func set_party(profiles: Array, local_id: int, owner_id: int) -> void:
	# At most two remote characters share the existing viewport/world/lights.
	# Full room membership stays in the compact list, never 32 rendered avatars.
	var wanted: Array = []
	for profile in profiles:
		if not profile is Dictionary or int(profile.get("id", 0)) == local_id: continue
		wanted.append(profile)
	wanted.sort_custom(func(a: Dictionary, b: Dictionary): return int(a.get("id", 0)) < int(b.get("id", 0)))
	wanted = wanted.slice(0, 2)
	_party_enabled = not profiles.is_empty()
	_party_local_id = local_id
	_party_owner_id = owner_id
	var keep: Dictionary = {}
	for index in wanted.size():
		var profile: Dictionary = wanted[index]
		var id := int(profile.get("id", 0))
		keep[id] = true
		if not _party.has(id) and is_instance_valid(_world):
			var peer_avatar := AvatarScript.new()
			peer_avatar.name = "PartyAvatar_" + str(id)
			peer_avatar.set_skin(str(profile.get("skin", "mr_shadow")))
			_world.add_child(peer_avatar)
			peer_avatar.set_preview_pose(true)
			peer_avatar.animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			peer_avatar.set_process(false)
			var platform := Node3D.new()
			platform.name = "PartyPlatform_" + str(id)
			_world.add_child(platform)
			for source in [_floor, _rim]:
				var part := MeshInstance3D.new()
				part.mesh = source.mesh
				part.material_override = source.material_override
				part.position = source.position
				platform.add_child(part)
			var label := Label.new()
			label.name = "PartyIdentity_" + str(id)
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			label.add_theme_font_size_override("font_size", 12)
			label.add_theme_color_override("font_shadow_color", Color(.02, .01, .06))
			label.add_theme_constant_override("shadow_outline_size", 3)
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			add_child(label)
			_party[id] = {"avatar": peer_avatar, "platform": platform, "label": label}
		if not _party.has(id): continue
		var entry: Dictionary = _party[id]
		var peer_avatar: SkinAvatar = entry.avatar
		peer_avatar.set_skin(str(profile.get("skin", "mr_shadow")))
		var emote := str(profile.get("active_emote", ""))
		var emote_revision := int(profile.get("emote_revision", 0))
		if peer_avatar.emote_id != emote or int(entry.get("emote_revision", -1)) != emote_revision:
			if emote.is_empty(): peer_avatar.stop_emote()
			else:
				if peer_avatar.emote_id == emote: peer_avatar.stop_emote(true)
				peer_avatar.play_emote(emote)
			entry.emote_revision = emote_revision
		# Fila centralizada: com um amigo os dois dividem o centro; com dois,
		# o jogador local fica ao meio, à frente, como nos lobbies de BR.
		var at := Vector3(PARTY_SPACING * 0.5, 0, .25) if wanted.size() == 1 else Vector3(-PARTY_SPACING if index == 0 else PARTY_SPACING, 0, .38)
		peer_avatar.position = at
		entry.platform.position = at
		entry.label.text = "%s · Nv.%d%s" % [str(profile.get("nick", "Jogador")).left(20), maxi(1, int(profile.get("level", 1))), "\nANFITRIÃO" if id == owner_id else ""]
	for id in _party.keys():
		if keep.has(id): continue
		for node in [_party[id].avatar, _party[id].platform, _party[id].label]:
			node.get_parent().remove_child(node)
			node.queue_free()
		_party.erase(id)
	if is_instance_valid(avatar):
		avatar.position = Vector3.ZERO if wanted.is_empty() else (Vector3(-PARTY_SPACING * 0.5, 0, 0) if wanted.size() == 1 else Vector3(0, 0, -.14))
	_update_identity()
	_fit_camera()
	_request_render()


func _position_party_labels() -> void:
	if not is_instance_valid(_camera) or not _camera.is_inside_tree() or viewport == null or not viewport.is_inside_tree(): return
	if size.x < 2 or size.y < 2 or viewport.get_visible_rect().size.x < 2 or viewport.get_visible_rect().size.y < 2: return
	var dimensions := Vector2(viewport.size)
	if dimensions.x <= 0 or dimensions.y <= 0: return
	for entry in _party.values():
		var peer_avatar: SkinAvatar = entry.avatar
		var point := _camera.unproject_position(peer_avatar.position + Vector3(0, 2.22 if str(peer_avatar.get("skin_id")) == "mr_shadow" else 1.98, 0))
		point *= size / dimensions
		var label: Label = entry.label
		label.reset_size()
		label.position = Vector2(clampf(point.x - label.size.x * .5, 2, maxf(2, size.x - label.size.x - 2)), maxf(2, point.y - label.size.y - 8))
