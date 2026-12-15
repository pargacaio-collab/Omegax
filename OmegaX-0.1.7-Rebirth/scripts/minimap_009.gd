class_name OmegaMinimap
extends Control
## Projeção ortográfica do terreno real: X para leste e -Z para norte.
## A ilha original usa textura instalada; cenários modificados têm cache persistente.

signal marker_requested(position: Vector3)
signal expanded_changed(expanded: bool)
signal marker_cancel_requested
signal close_requested
## Optional: returns true when another HUD button covers this screen point.
## Buttons placed over the collapsed map (HUD editor) keep their tap.
var touch_blocker: Callable

const Settings = preload("res://scripts/user_settings.gd")
const WorldLayout = preload("res://scripts/world_layout.gd")
const TEXTURE_SIZE := 192
const INSTALLED_SIZE := 512
const INSTALLED_MAP := "res://art/minimap_012.png"
const INSTALLED_METADATA := "res://art/minimap_012.json"
const MAP_FORMAT := 5
const Layout = preload("res://scripts/hud_layout.gd")
const StormRules = preload("res://network/storm_rules_012.gd")
const STORM_SHADER: Shader = preload("res://shaders/storm_map_015.gdshader")
const StormForeground = preload("res://scripts/storm_map_foreground_015.gd")
const ZONE_REVEAL_SECONDS := 0.8
const SNAPSHOT_BLEND_SECONDS := 0.1
const MARKER_LIFETIME := 120.0
const WATER_COLOR := Color("3d9ed0")
const BUILD_BUDGET_USEC := 1400
static var _cached_maps: Dictionary = {}
var expanded := false
var _player: Node3D
var _terrain: Node3D
var _world: Node
var _session: Node
var _half_extent := 288.0
var _collapsed_rect := Rect2()
var _image: Image
var _texture: Texture2D
var _next_row := 0
var _trees := PackedVector3Array()
var _buildings: Array = []
var _live_clock := 0.0
var _props: Array = []
var _location_labels_drawn := 0
## Onde cada nome de local foi desenhado no último quadro (usado pelos testes).
var drawn_location_labels := {}
var drawn_house_labels: Array = []
var _poi_footprints: Array = [] # 0.2.0: construções reais dos locais.
var _markers: Dictionary = {}
var _refresh := 0.0
var _time := 0.0
var _finger := -99
var _start := Vector2.ZERO
var _cancelled := false
var _build_cursor := 0
var _cache_key := 0
var _static_bakes := 0
var _layout_signature := ""
var _map_source := ""
var _prefer_installed := true
var _raster_size := TEXTURE_SIZE
var _last_dynamic_signature := 0
var _start_time := 0.0
var _zombie_positions: Array[Vector3] = []
var detection_radius := 80.0
var local_half_extent := 84.0
var _caption := "MAPA"
var _mapping_caption := "Mapeando…"
var _storm_state:Dictionary={}
var _storm_layer: ColorRect
var _storm_material: ShaderMaterial
var _foreground: Control
var _zone_reveal := 0.0
var _zone_visible := false
var _live_signature := 0
var _storm_render_center := Vector2.ZERO
var _storm_render_radius := 0.0
var _storm_from_center := Vector2.ZERO
var _storm_from_radius := 0.0
var _storm_target_center := Vector2.ZERO
var _storm_target_radius := 0.0
var _storm_blend := SNAPSHOT_BLEND_SECONDS
var _has_storm_render := false


func _ready() -> void:
	# OrbitCamera resolves its render pose at priority100. Read it afterwards.
	process_priority = 110
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	visibility_changed.connect(func():
		set_process(is_visible_in_tree())
		if is_visible_in_tree():
			_refresh = 0.1
			queue_redraw())
	set_process(is_visible_in_tree())
	_caption = Settings.tr_text("MAPA", "MAP")
	_mapping_caption = Settings.tr_text("Mapeando…", "Mapping…")
	_storm_material = ShaderMaterial.new()
	_storm_material.shader = STORM_SHADER
	_storm_layer = ColorRect.new()
	_storm_layer.name = "PreciseStormMask"
	_storm_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_storm_layer.material = _storm_material
	_storm_layer.hide()
	add_child(_storm_layer)
	_foreground = StormForeground.new()
	_foreground.name = "MapSymbols"
	_foreground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_foreground.map = self
	add_child(_foreground)


func configure(player: Node3D, terrain: Node3D, world: Node = null, session: Node = null, prefer_installed: bool = true, bake_resolution: int = TEXTURE_SIZE) -> void:
	_prefer_installed = prefer_installed
	_raster_size = clampi(bake_resolution,64,1024)
	_player = player
	_terrain = terrain
	_world = world
	_session = session
	if is_instance_valid(_terrain) and _terrain.has_method("get_map_half_extent"):
		_half_extent = float(_terrain.get_map_half_extent())
	_image = null
	_next_row = 0
	_build_cursor = 0
	_texture = null
	var scene := _terrain.get_parent() if is_instance_valid(_terrain) else null
	if is_instance_valid(scene):
		var forest := scene.get_node_or_null("Forest")
		if is_instance_valid(forest) and forest.has_method("get_tree_positions"):
			_trees = forest.get_tree_positions()
		for node in scene.get_children():
			if node.has_method("get_building_positions"):
				_buildings = node.get_building_positions()
				var records: Variant = node.get("_buildings")
				if records is Array:
					_buildings = records.duplicate(true)
			if node.has_method("get_prop_records"):
				_props = node.get_prop_records()
			if node.has_method("get_poi_footprints"):
				_poi_footprints = node.get_poi_footprints()
	_layout_signature = get_layout_signature()
	_cache_key = hash(_layout_signature)
	_map_source = ""
	if _prefer_installed and _use_installed():
		queue_redraw()
		return
	if _prefer_installed and _cached_maps.has(_cache_key):
		_texture = _cached_maps[_cache_key]
		_raster_size = _texture.get_width()
		_map_source = "memory"
		_next_row = _raster_size
	elif _prefer_installed and not _layout_signature.is_empty() and FileAccess.file_exists(_persistent_map_path()):
		var saved := Image.load_from_file(_persistent_map_path())
		if saved != null and saved.get_size() == Vector2i(_raster_size,_raster_size):
			_texture = ImageTexture.create_from_image(saved)
			_map_source = "saved"
			_next_row = _raster_size
	if _texture == null:
		_image = Image.create(_raster_size,_raster_size,false,Image.FORMAT_RGB8)
		_image.fill(Color("408243"))
	queue_redraw()


func _use_installed() -> bool:
	if not ResourceLoader.exists(INSTALLED_MAP) or not FileAccess.file_exists(INSTALLED_METADATA): return false
	var metadata: Variant = JSON.parse_string(FileAccess.get_file_as_string(INSTALLED_METADATA))
	if not metadata is Dictionary or int(metadata.get("format",0)) != MAP_FORMAT or str(metadata.get("layout_signature","")) != _layout_signature: return false
	_texture = load(INSTALLED_MAP) as Texture2D
	if _texture == null or _texture.get_size() != Vector2(INSTALLED_SIZE,INSTALLED_SIZE): return false
	_raster_size = INSTALLED_SIZE
	_map_source = "installed"
	_next_row = _raster_size
	return true


func _persistent_map_path() -> String:
	return "user://omega_minimap_%s.png" % _layout_signature


func _quantize(value: float, scale: float = 100.0) -> int:
	return roundi(value*scale)


func _point_signature(point: Vector3) -> Array:
	return [_quantize(point.x),_quantize(point.y),_quantize(point.z)]


func get_layout_signature() -> String:
	# Hash de dados já existentes em RAM: não rasteriza ou consulta 262mil pixels.
	# Coordenadas quantizadas evitam diferenças irrelevantes de float entre CPUs.
	var data: Array = [MAP_FORMAT,INSTALLED_SIZE,_quantize(_half_extent)]
	var terrain_path := str(_terrain.get_script().resource_path) if is_instance_valid(_terrain) and _terrain.get_script() != null else ""
	data.append(terrain_path)
	if is_instance_valid(_terrain):
		var values: Variant = _terrain.get("_heights") if "_heights" in _terrain else null
		var heights: Array[int] = []
		if values is PackedFloat32Array:
			for height in values: heights.append(_quantize(height))
		else:
			# Terrenos externos não podem coincidir com a ilha instalada. Uma
			# consulta mantém o cache da mesma instância sem amostrar a malha.
			data.append(["custom",_terrain.get_instance_id(),_quantize(_terrain.get_height(0,0)),
				_terrain.get_minimap_revision() if _terrain.has_method("get_minimap_revision") else 0])
		data.append(heights)
	for point in _trees: data.append(_point_signature(point))
	for building in _buildings:
		if building is Dictionary and building.get("transform") is Transform3D:
			var at: Transform3D = building.transform
			data.append([_point_signature(at.origin),_point_signature(at.basis.x),_point_signature(at.basis.y),_point_signature(at.basis.z),building.size.x,building.size.y])
		else: data.append(_point_signature(building.get("position",Vector3.ZERO) if building is Dictionary else building))
	for prop in _props:
		if prop is Dictionary and prop.get("position") is Vector3:
			data.append([str(prop.get("type","")),_point_signature(prop.position),_point_signature(prop.get("scale",Vector3.ONE)),_quantize(float(prop.get("yaw",0)),1000),int(prop.get("variant",0))])
	# 0.1.9: os locais nomeados (laboratório, bunker...) também são pintados no mapa.
	for site in WorldLayout.POI_SITES:
		data.append([str(site.id),_quantize(site.at.x),_quantize(site.at.y),_quantize(float(site.radius)),_quantize(float(site.yaw),1000)])
	# 0.2.0: formato real das construções e da Floresta Corrompida.
	data.append(_quantize(WorldLayout.CORRUPTED_ZONE_RADIUS))
	for footprint in _poi_footprints:
		var at: Transform3D = footprint.transform
		data.append([_point_signature(at.origin),_quantize(at.basis.get_euler().y,1000),_quantize(footprint.half.x),_quantize(footprint.half.y)])
	return JSON.stringify(data).sha256_text()


func set_collapsed_rect(rectangle: Rect2) -> void:
	_collapsed_rect = rectangle
	if not expanded:
		position = rectangle.position
		size = rectangle.size


func set_expanded(value: bool) -> void:
	if expanded == value:
		return
	expanded = value
	if expanded:
		var safe := Layout.safe_rect(get_viewport_rect().size)
		var edge := minf(safe.size.y - 58.0,safe.size.x*0.72)
		size = Vector2(edge,edge+44)
		position = safe.get_center()-size*0.5
	else:
		position = _collapsed_rect.position
		size = _collapsed_rect.size
	expanded_changed.emit(expanded)
	queue_redraw()


func toggle_zoom() -> void:
	set_expanded(not expanded)


func _map_rect() -> Rect2:
	var header := _header_size()
	var edge := maxf(1.0, minf(size.x - 8.0, size.y - header - 4.0))
	return Rect2(Vector2((size.x - edge) * 0.5, header), Vector2.ONE * edge)


func _visible_world() -> Rect2:
	if expanded or not is_instance_valid(_player):
		return Rect2(Vector2.ONE * -_half_extent, Vector2.ONE * _half_extent * 2.0)
	var center := Vector2(_player.global_position.x, _player.global_position.z)
	return Rect2(center - Vector2.ONE * local_half_extent, Vector2.ONE * local_half_extent * 2.0)


func world_to_map(point: Vector3) -> Vector2:
	var bounds := _visible_world()
	var uv := (Vector2(point.x, point.z) - bounds.position) / bounds.size
	var rect := _map_rect()
	return rect.position + uv * rect.size


func map_to_world(point: Vector2) -> Vector3:
	var rect := _map_rect()
	var uv := ((point - rect.position) / rect.size).clamp(Vector2.ZERO, Vector2.ONE)
	var bounds := _visible_world()
	var at := (bounds.position + uv * bounds.size).clamp(Vector2.ONE * -_half_extent, Vector2.ONE * _half_extent)
	var height := float(_terrain.get_height(at.x, at.y)) if is_instance_valid(_terrain) else 0.0
	return Vector3(at.x, height, at.y)


func remove_marker(id: int) -> void:
	_markers.erase(str(id))
	_markers.erase("local")
	queue_redraw()


func get_markers() -> Dictionary:
	return _markers.duplicate(true)


func set_marker(data: Dictionary) -> void:
	if bool(data.get("cancelled", false)):
		remove_marker(int(data.get("peer_id", 0)))
		return
	var point: Variant = data.get("position", Vector3.ZERO)
	if point is Array and point.size() >= 3:
		point = Vector3(float(point[0]), float(point[1]), float(point[2]))
	if not point is Vector3 or not point.is_finite():
		return
	var key := str(data.get("peer_id", "local"))
	_markers[key] = {"position": point, "expires": Time.get_ticks_msec() * 0.001 + MARKER_LIFETIME,
			"nick": str(data.get("nick", "")), "peer_id": data.get("peer_id", 0)}
	queue_redraw()


func _live_interval() -> float:
	if not is_inside_tree(): return 0.0
	return 1.0 / 15.0 if str(get_tree().get_meta("graphics_quality", "balanced")) == "economy" else 0.0


func get_map_half_extent() -> float:
	return _half_extent


func is_map_ready() -> bool:
	return _texture != null


func _process(delta: float) -> void:
	_time = Time.get_ticks_msec() * 0.001
	if _zone_visible and _zone_reveal < 1.0:
		_zone_reveal = minf(1.0, _zone_reveal + delta / ZONE_REVEAL_SECONDS)
		queue_redraw()
	if _has_storm_render and _storm_blend < SNAPSHOT_BLEND_SECONDS:
		_storm_blend = minf(SNAPSHOT_BLEND_SECONDS, _storm_blend + delta)
		var blend := _storm_blend / SNAPSHOT_BLEND_SECONDS
		_storm_render_center = _storm_from_center.lerp(_storm_target_center, blend)
		_storm_render_radius = lerpf(_storm_from_radius, _storm_target_radius, blend)
		queue_redraw()
	# Camera-only turns (notably inside the transport) still update at render rate.
	# 0.1.9: no Mínimo o minimapa redesenha a 15 Hz (casas, zumbis e textos são
	# refeitos a cada redesenho); nos outros perfis segue a taxa de quadros.
	_live_clock += delta
	if _live_clock >= _live_interval():
		var live := hash([_player.global_position if is_instance_valid(_player) else Vector3.ZERO, get_view_yaw(), _ship_transform(), size, expanded, local_half_extent])
		if live != _live_signature:
			_live_signature = live
			_live_clock = 0.0
			queue_redraw()
	if _image != null and _texture == null:
		_build_rows(8)
	_refresh += delta
	if _refresh >= 0.1:
		_refresh = 0.0
		_refresh_zombies()
		for key in _markers.keys():
			if float(_markers[key].expires) < _time:
				_markers.erase(key)
		var signature := _dynamic_signature()
		if signature != _last_dynamic_signature or not _markers.is_empty() or not _zombie_positions.is_empty():
			_last_dynamic_signature = signature
			queue_redraw()


func _dynamic_signature() -> int:
	var state: Array = []
	if is_instance_valid(_player):
		state.append(_player.global_transform)
		var visual: Variant = _player.get("mannequin")
		if visual is Node3D:
			state.append(visual.rotation.y)
	if is_instance_valid(_world):
		var remotes: Variant = _world.get("_remotes")
		if remotes is Dictionary:
			for remote in remotes.values():
				if is_instance_valid(remote) and remote is Node3D:
					state.append(remote.global_transform)
	state.append(_zombie_positions)
	return hash(state)


func _build_rows(count: int) -> void:
	# Limita trabalho por quadro. O mapa pode levar mais quadros para ficar pronto,
	# sem executar milhares de consultas de relevo antes de devolver o controle.
	var stop := mini(_raster_size * _raster_size, _build_cursor + maxi(1, count) * _raster_size)
	var started := Time.get_ticks_usec()
	var light := Vector3(-0.45, 0.8, -0.35).normalized()
	while _build_cursor < stop:
		var column := _build_cursor % _raster_size
		var row := _build_cursor / _raster_size
		var at := (Vector2(column + 0.5, row + 0.5) / _raster_size - Vector2.ONE * 0.5) * _half_extent * 2.0
		var color := Color("72a854")
		if is_instance_valid(_terrain):
			var height := float(_terrain.get_height(at.x, at.y))
			var normal: Vector3 = _terrain.get_normal(at.x, at.y) if _terrain.has_method("get_normal") else Vector3.UP
			var slope := 1.0 - normal.y
			var shade := clampf(normal.dot(light), 0.35, 1.0)
			color = Color("8ab75a").lerp(Color("c3ba89"), clampf((height - 14.0) / 50.0, 0.0, 0.6))
			color = color.lerp(Color("9ca1a3"), smoothstep(0.13, 0.35, slope)) * (0.65 + shade * 0.35)
			if _terrain.has_method("is_water") and _terrain.is_water(at.x, at.y):
				color = WATER_COLOR
		_image.set_pixel(column, row, color)
		_build_cursor += 1
		if _build_cursor % 32 == 0 and Time.get_ticks_usec() - started >= BUILD_BUDGET_USEC:
			break
	_next_row = _build_cursor / _raster_size
	if _build_cursor == _raster_size * _raster_size:
		_bake_static_features()
		_texture = ImageTexture.create_from_image(_image)
		if _cached_maps.size() >= 2:
			_cached_maps.erase(_cached_maps.keys()[0])
		_cached_maps[_cache_key] = _texture
		if _prefer_installed and not _layout_signature.is_empty(): _image.save_png(_persistent_map_path())
		_map_source = "generated"
		_image = null
	queue_redraw()


func _texture_point(at: Vector3) -> Vector2:
	return (Vector2(at.x, at.z) / (_half_extent * 2.0) + Vector2.ONE * 0.5) * (_raster_size - 1)


func _paint_pixel(x: int, y: int, color: Color) -> void:
	if x >= 0 and y >= 0 and x < _raster_size and y < _raster_size:
		_image.set_pixel(x, y, _image.get_pixel(x, y).lerp(color, color.a))


func _paint_disc(at: Vector2, radius: int, color: Color) -> void:
	for y in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			if x * x + y * y <= radius * radius:
				_paint_pixel(roundi(at.x) + x, roundi(at.y) + y, color)


func _paint_polygon(points: PackedVector2Array, color: Color) -> void:
	if points.size() < 3:
		return
	var low := _raster_size - 1
	var high := 0
	for point in points:
		low = mini(low, floori(point.y))
		high = maxi(high, ceili(point.y))
	for y in range(maxi(0, low), mini(_raster_size - 1, high) + 1):
		var intersections: Array[float] = []
		for index in points.size():
			var first := points[index]
			var second := points[(index + 1) % points.size()]
			if (first.y <= y and second.y > y) or (second.y <= y and first.y > y):
				intersections.append(first.x + (y - first.y) * (second.x - first.x) / (second.y - first.y))
		intersections.sort()
		for pair in range(0, intersections.size() - 1, 2):
			for x in range(maxi(0, floori(intersections[pair])), mini(_raster_size - 1, ceili(intersections[pair + 1])) + 1):
				_paint_pixel(x, y, color)


func _bake_static_features() -> void:
	# Árvores, casas e props viram pixels uma única vez, não 900 comandos a cada atualização.
	_static_bakes += 1
	for tree in _trees:
		_paint_disc(_texture_point(tree), 1, Color(0.12, 0.31, 0.17, 0.65))
	for building in _buildings:
		if building is Dictionary and building.get("transform") is Transform3D and building.get("size") is Vector2:
			var transform: Transform3D = building.transform
			var footprint: Vector2 = building.size
			var corners := PackedVector2Array()
			for corner in [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)]:
				corners.append(_texture_point(transform * (corner * Vector3(footprint.x, 1, footprint.y))))
			_paint_polygon(corners, Color("d7a487"))
		else:
			var point: Variant = building.get("position", Vector3.ZERO) if building is Dictionary else building
			if point is Vector3:
				_paint_disc(_texture_point(point), 1, Color("e0b89a"))
	# 0.2.0: a Floresta Corrompida aparece com a borda irregular real, em roxo, e
	# cada construção dos locais com o seu retângulo de verdade (sem quadrado genérico).
	var zone := PackedVector2Array()
	var center := WorldLayout.corrupted_center()
	for index in 72:
		var angle := TAU * float(index) / 72.0
		var radius := WorldLayout.corrupted_radius_at(angle)
		zone.append(_texture_point(Vector3(center.x + cos(angle) * radius, 0, center.y + sin(angle) * radius)))
	_paint_polygon(zone, Color(0.36, 0.16, 0.52, 0.55))
	for tree in _trees:
		if WorldLayout.in_corrupted_zone(Vector2(tree.x, tree.z)):
			_paint_disc(_texture_point(tree), 1, Color(0.62, 0.30, 0.86, 0.9))
	for footprint in _poi_footprints:
		var at: Transform3D = footprint.transform
		var half: Vector2 = footprint.half
		var corners := PackedVector2Array()
		for corner in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]:
			corners.append(_texture_point(at * (corner * Vector3(half.x, 0, half.y))))
		var inside := WorldLayout.in_corrupted_zone(Vector2(at.origin.x, at.origin.z))
		_paint_polygon(corners, Color("8a6aa8") if inside else Color("b4b8c2"))
	for prop in _props:
		if prop is Dictionary and prop.get("position") is Vector3 and str(prop.get("type", "")) in ["rock", "car"]:
			_paint_disc(_texture_point(prop.position), 1, Color("a4a4a0") if str(prop.type) == "rock" else Color("d89d6d"))


func _header_size() -> float:
	return minf(44.0 if expanded else 32.0,size.x*0.28)


func get_close_rect() -> Rect2:
	var edge := _header_size()
	return Rect2(Vector2(size.x - edge, 0), Vector2.ONE * edge)


func get_cancel_rect() -> Rect2:
	if not expanded: return Rect2()
	var edge := _header_size()
	return Rect2(Vector2(size.x - edge * 3, 0), Vector2.ONE * edge)


func get_expand_rect() -> Rect2:
	var edge := _header_size()
	return Rect2(Vector2(size.x - edge * 2, 0), Vector2.ONE * edge)


func _draw() -> void:
	if size.x<32.0 or size.y<48.0: return
	var font := ThemeDB.fallback_font
	var rect := _map_rect()
	# Moldura de vidro arredondada; cabeçalho sem caixas, só texto e ícones redondos.
	HudStyle.panel(self, Rect2(Vector2.ZERO,size), Color(0.03,0.04,0.065,0.96 if expanded else 0.42), 14.0, Color(1,1,1,0.16), 1)
	var header := _header_size()
	draw_string(font,Vector2(10,header*0.64),_caption,HORIZONTAL_ALIGNMENT_LEFT,maxf(12,size.x-get_close_rect().size.x*(3 if expanded else 2)-12),11 if not expanded else 13,HudStyle.TEXT_DIM)
	if expanded:
		var cancel := get_cancel_rect()
		HudStyle.pill(self, cancel.grow(-6), HudStyle.GLASS, HudStyle.EDGE)
		HudStyle.text_centered(self, font, cancel.get_center(), Settings.tr_text("LIMPAR","CLEAR"), 9, HudStyle.TEXT, cancel.size.x - 14)
	var close := get_close_rect()
	_header_icon(font, close, "×", Color(1.0,0.36,0.34,0.30))
	var expand := get_expand_rect()
	_header_icon(font, expand, "−" if expanded else "+", Color(1,1,1,0.10))
	if _texture != null:
		var bounds := _visible_world()
		var source := Rect2((bounds.position / (_half_extent * 2.0) + Vector2.ONE * 0.5) * _raster_size, bounds.size / (_half_extent * 2.0) * _raster_size)
		var clipped := source.intersection(Rect2(0, 0, _raster_size, _raster_size))
		draw_rect(rect, WATER_COLOR)
		if clipped.has_area():
			var destination := Rect2(rect.position + (clipped.position - source.position) / source.size * rect.size, clipped.size / source.size * rect.size)
			draw_texture_rect_region(_texture, destination, clipped)
	else:
		draw_rect(rect, WATER_COLOR)
		draw_string(font, rect.get_center() + Vector2(-44, 0), _mapping_caption, HORIZONTAL_ALIGNMENT_LEFT, 100, 12)
	draw_rect(rect, Color(1,1,1,0.18), false, 1)
	if expanded:
		for grid in range(1,5):
			var amount := float(grid)/5.0
			draw_line(rect.position+Vector2(rect.size.x*amount,0),rect.position+Vector2(rect.size.x*amount,rect.size.y),Color(1,1,1,0.10))
			draw_line(rect.position+Vector2(0,rect.size.y*amount),rect.position+Vector2(rect.size.x,rect.size.y*amount),Color(1,1,1,0.10))
	if expanded:
		for index in 5:
			draw_string(font, rect.position + Vector2((index + 0.5) * rect.size.x / 5, 13), char(65 + index), HORIZONTAL_ALIGNMENT_CENTER, 20, 10, Color.WHITE)
	_draw_storm(rect)
	if is_instance_valid(_foreground): _foreground.queue_redraw()


func _header_icon(font: Font, rect: Rect2, glyph: String, fill: Color) -> void:
	var radius := minf(rect.size.x, rect.size.y) * 0.34
	var center := rect.get_center()
	draw_circle(center, radius, fill)
	draw_arc(center, radius, 0, TAU, 32, Color(1,1,1,0.22), 1.0, true)
	HudStyle.text_centered(self, font, center, glyph, maxi(10, roundi(radius * 1.25)), HudStyle.TEXT)


func draw_map_symbols() -> void:
	if size.x < 32.0 or size.y < 48.0 or not is_instance_valid(_foreground): return
	var font := ThemeDB.fallback_font
	var rect := _map_rect()
	_draw_locations(font, rect)
	_draw_zombies(rect)
	_draw_allies()
	_draw_safe_direction(rect)
	_draw_ship(rect)
	if is_instance_valid(_player):
		_draw_arrow(world_to_map(_player.global_position), get_view_yaw(), Color.WHITE, 7.5 if expanded else 5.5)
	for marker in _markers.values():
		var point := world_to_map(marker.position).clamp(rect.position + Vector2.ONE * 9, rect.end - Vector2.ONE * 9)
		var pulse := 1.0 + sin(_time * 4.0) * 0.2
		_foreground.draw_circle(point, 8.0 * pulse, Color(0.10, 0.65, 1, 0.22))
		_foreground.draw_colored_polygon(PackedVector2Array([point + Vector2(0, -7), point + Vector2(5, 0), point + Vector2(0, 7), point + Vector2(-5, 0)]), Color("45bdff"))
		if expanded and is_instance_valid(_player):
			_foreground.draw_string(font, point + Vector2(8, 4), "%d m" % roundi(_player.global_position.distance_to(marker.position)), HORIZONTAL_ALIGNMENT_LEFT, 80, 12)
	for direction in [["N", Vector2(0.5, 0.04)], ["S", Vector2(0.5, 0.97)], ["W", Vector2(0.03, 0.5)], ["E", Vector2(0.94, 0.5)]]:
		_foreground.draw_string(font, rect.position + Vector2(direction[1]) * rect.size + Vector2(-4, 5), str(direction[0]), HORIZONTAL_ALIGNMENT_LEFT, 20, 12, Color.WHITE)
	if expanded:
		_foreground.draw_string(font, rect.position + Vector2(10, rect.size.y - 10), Settings.tr_text("Toque para marcar · LIMPAR remove sua marca", "Tap to mark · CLEAR removes your marker"), HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 20, 12, Color.WHITE)


func _draw_allies() -> void:
	if not is_instance_valid(_world) or not is_instance_valid(_session) or not _session.has_method("get_squad_members"):
		return
	var ids: Array = []
	for profile in _session.get_squad_members():
		if profile is Dictionary:
			ids.append(int(profile.get("id", -1)))
	var remotes: Variant = _world.get("_remotes")
	if remotes is Dictionary:
		for id in remotes:
			var actor: Variant = remotes[id]
			if int(id) in ids and is_instance_valid(actor) and actor is Node3D:
				_draw_arrow(world_to_map(actor.global_position), -actor.global_rotation.y, Color("63f4d1"), 5.0)


func _draw_arrow(point: Vector2, yaw: float, color: Color, radius: float) -> void:
	if not _map_rect().grow(-radius).has_point(point):
		return
	var vertices := PackedVector2Array()
	for delta in [Vector2(0, -radius), Vector2(radius * 0.7, radius), Vector2(0, radius * 0.45), Vector2(-radius * 0.7, radius)]:
		vertices.append(point + delta.rotated(yaw))
	_foreground.draw_colored_polygon(vertices, color)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or get_tree().paused:
		return
	var point := Vector2.ZERO
	var id := -99
	var pressed := false
	var released := false
	if event is InputEventScreenTouch:
		point = event.position
		id = event.index
		pressed = event.pressed and not event.canceled
		released = not pressed
		if event.canceled:
			_cancelled = true
	elif event is InputEventScreenDrag:
		point = event.position
		id = event.index
		if id == _finger and point.distance_to(_start) > 16.0:
			_cancelled = true
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		point = event.position
		id = -2
		pressed = event.pressed
		released = not pressed
	else:
		return
	if pressed and not expanded and touch_blocker.is_valid() and bool(touch_blocker.call(point)):
		return
	if pressed and get_global_rect().has_point(point) and _finger == -99:
		_finger = id
		_start = point
		_start_time = Time.get_ticks_msec() * 0.001
		_cancelled = false
		get_viewport().set_input_as_handled()
	elif id == _finger:
		if released:
			get_viewport().set_input_as_handled()
			_finger = -99
			if not _cancelled and point.distance_to(_start) < 16.0 and get_global_rect().has_point(point):
				var local := point - global_position
				if get_close_rect().has_point(local):
					get_viewport().set_input_as_handled()
					set_expanded(false)
					close_requested.emit()
					return
				elif get_cancel_rect().has_point(local):
					marker_cancel_requested.emit()
				elif get_expand_rect().has_point(local):
					toggle_zoom()
				elif (expanded or Time.get_ticks_msec() * 0.001 - _start_time >= 0.4) and _map_rect().has_point(local):
					var at := map_to_world(local)
					marker_requested.emit(at)
				else:
					toggle_zoom()


func _refresh_zombies() -> void:
	_zombie_positions.clear()
	detection_radius = clampf(float(Settings.get_value("zombie_detection_radius", 80.0)), 0.0, 180.0)
	if not is_instance_valid(_player) or not is_instance_valid(_world) or not _world.has_method("get_zombie_positions") or detection_radius <= 0:
		return
	var positions: Variant = _world.get_zombie_positions()
	if not positions is Array and not positions is PackedVector3Array:
		return
	for entry in positions:
		var at: Variant = entry.get("position", Vector3.INF) if entry is Dictionary else entry
		if at is Vector3 and at.is_finite() and _player.global_position.distance_squared_to(at) <= detection_radius * detection_radius:
			_zombie_positions.append(at)
			if _zombie_positions.size() >= 128:
				break


func _draw_zombies(rect: Rect2) -> void:
	var occupied := {}
	for at in _zombie_positions:
		var point := world_to_map(at)
		if not rect.grow(-4).has_point(point):
			continue
		var cell := Vector2i(point / 6.0)
		if occupied.has(cell):
			continue
		occupied[cell] = true
		_foreground.draw_circle(point, 3.6 if expanded else 2.6, Color("ff454e"))
		_foreground.draw_arc(point, 4.5 if expanded else 3.5, 0, TAU, 12, Color(0.22, 0.015, 0.03), 1.0)


func get_location_labels_drawn() -> int:
	return _location_labels_drawn


func _draw_locations(font: Font, rect: Rect2) -> void:
	# Labels describe real building footprints; no separate fictional map is used.
	_location_labels_drawn = 0
	drawn_location_labels.clear()
	drawn_house_labels.clear()
	var occupied := {}
	# 0.2.1: a escolha de qual casa recebe o rótulo usa uma grade fixa no MUNDO.
	# Antes a grade era da tela; com o mapa rolando junto com o jogador a casa
	# escolhida mudava e o nome parecia andar.
	var bounds := _visible_world()
	var world_cell := float(58 if expanded else 52) * bounds.size.x / maxf(1.0, rect.size.x)
	for building in _buildings:
		var at: Variant = building.get("position", Vector3.ZERO) if building is Dictionary else building
		if building is Dictionary and building.get("transform") is Transform3D:
			at = building.transform.origin
		if not at is Vector3:
			continue
		var point := world_to_map(at)
		if not rect.grow(-20).has_point(point):
			continue
		var cell := Vector2i(floori(at.x / world_cell), floori(at.z / world_cell))
		if occupied.has(cell):
			continue
		occupied[cell] = true
		drawn_house_labels.append(at)
		var title := Settings.tr_text("Casas", "Houses")
		_foreground.draw_string_outline(font, point + Vector2(-14, -5), title, HORIZONTAL_ALIGNMENT_LEFT, 60, 10, 3, Color(0.03, 0.05, 0.08, 0.9))
		_foreground.draw_string(font, point + Vector2(-14, -5), title, HORIZONTAL_ALIGNMENT_LEFT, 60, 10, Color(0.95, 0.98, 1.0))
	# 0.1.9: nomes dos locais novos. No mapa pequeno só o marcador, no grande o nome.
	for site in WorldLayout.POI_SITES:
		var point := world_to_map(Vector3(site.at.x, 0, site.at.y))
		if not rect.grow(-6).has_point(point):
			continue
		_foreground.draw_circle(point, 4.5 if expanded else 3.0, Color(0.05, 0.03, 0.10, 0.85))
		_foreground.draw_circle(point, 3.0 if expanded else 2.0, Color("d9a8ff"))
		# 0.2.0: no mapa pequeno o nome também aparece quando o local entra na vista.
		var size_px := 11 if expanded else 10
		var name := Settings.tr_text(str(site.name), str(site.name_en))
		var width := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		# 0.2.1: o nome fica preso ao local. Antes era empurrado para dentro da borda
		# e deslizava junto com o mapa; agora, se não couber inteiro, só o ponto aparece.
		var at := point + Vector2(-width * 0.5, -8)
		if not Rect2(rect.position + Vector2(2, 12), rect.size - Vector2(4, 14)).encloses(Rect2(at - Vector2(0, size_px), Vector2(width, size_px + 4))):
			continue
		_foreground.draw_string_outline(font, at, name, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 3, Color(0.05, 0.02, 0.10, 0.92))
		_foreground.draw_string(font, at, name, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color("f0dcff"))
		drawn_location_labels[str(site.name)] = {"label": at, "point": point}
		_location_labels_drawn += 1


func set_storm_state(state: Dictionary) -> void:
	var was_visible := _zone_visible
	_storm_state = state.duplicate(true)
	_zone_visible = StormRules.has_formed_zone(state)
	if not _zone_visible:
		_zone_reveal = 0.0
		_has_storm_render = false
	elif not was_visible:
		_zone_reveal = clampf(float(state.get("reveal_progress", 0.0)), 0.0, 1.0)
	var center := _storm_center(state.get("center", [0,0]))
	var radius := maxf(0.0, float(state.get("current_radius", state.get("radius", 300.0))))
	_storm_from_center = _storm_render_center
	_storm_from_radius = _storm_render_radius
	_storm_target_center = center
	_storm_target_radius = radius
	_storm_blend = 0.0
	if not _has_storm_render:
		_storm_render_center = center
		_storm_render_radius = radius
		_storm_from_center = center
		_storm_from_radius = radius
		_has_storm_render = _zone_visible
	queue_redraw()


func _draw_storm(rect: Rect2) -> void:
	if not is_instance_valid(_storm_layer): return
	_storm_layer.visible = _zone_visible and rect.has_area()
	if not _storm_layer.visible: return
	_storm_layer.position = rect.position
	_storm_layer.size = rect.size
	var bounds := _visible_world()
	var scale_pixels := rect.size / bounds.size
	var center := world_to_map(Vector3(_storm_render_center.x, 0, _storm_render_center.y)) - rect.position
	var next := _storm_center(_storm_state.get("next_center", _storm_state.get("center", [0,0])))
	var next_at := world_to_map(Vector3(next.x, 0, next.y)) - rect.position
	# One signed distance drives the dark edge AND its purple outline. No polygons,
	# scanlines, arc joins or independent rounding can open gaps between them.
	_storm_material.set_shader_parameter("canvas_size", rect.size)
	_storm_material.set_shader_parameter("zone_center", center)
	_storm_material.set_shader_parameter("zone_radius", _storm_render_radius * scale_pixels.x)
	_storm_material.set_shader_parameter("next_center", next_at)
	_storm_material.set_shader_parameter("next_radius", maxf(0.0, float(_storm_state.get("next_radius", _storm_render_radius))) * scale_pixels.x)
	_storm_material.set_shader_parameter("show_next", 1.0 if next.distance_to(_storm_target_center) > 0.001 or absf(float(_storm_state.get("next_radius",_storm_target_radius)) - _storm_target_radius) > 0.001 else 0.0)
	_storm_material.set_shader_parameter("reveal", smoothstep(0.0, 1.0, _zone_reveal))


func nearest_safe_point(at: Vector2) -> Vector2:
	var center := _storm_center(_storm_state.get("next_center", _storm_state.get("center", [0,0])))
	var radius := maxf(0.0, float(_storm_state.get("next_radius", _storm_state.get("current_radius", 0.0))))
	var distance := at.distance_to(center)
	if radius <= 0.01 or distance <= radius or distance < 0.00001: return at
	return center + (at - center) * (radius / distance)


func _draw_safe_direction(rect: Rect2) -> void:
	if not _zone_visible or not is_instance_valid(_player): return
	var at := Vector2(_player.global_position.x, _player.global_position.z)
	var target := nearest_safe_point(at)
	if target.distance_squared_to(at) < 0.0001: return
	_storm_line(world_to_map(_player.global_position), world_to_map(Vector3(target.x, 0, target.y)), Color(1,1,1, smoothstep(0.0, 1.0, _zone_reveal)), rect)


func get_view_yaw() -> float:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if is_instance_valid(camera):
		var forward := -camera.global_basis.z
		if Vector2(forward.x, forward.z).length_squared() > 0.000001:
			return atan2(forward.x, -forward.z)
		# Looking straight down must retain yaw rather than flicker at atan2(0,0).
		var right := camera.global_basis.x
		return atan2(right.z, right.x)
	return -_player.global_rotation.y if is_instance_valid(_player) else 0.0


func _ship_node() -> Node3D:
	if not is_instance_valid(_world): return null
	var flight: Variant = _world.get("flight")
	if not is_instance_valid(flight): return null
	var ship: Variant = flight.get("ship")
	return ship if ship is Node3D and ship.is_visible_in_tree() else null


func _ship_transform() -> Transform3D:
	var ship := _ship_node()
	return ship.global_transform if is_instance_valid(ship) else Transform3D.IDENTITY


func _draw_ship(rect: Rect2) -> void:
	var ship := _ship_node()
	if not is_instance_valid(ship): return
	var point := world_to_map(ship.global_position)
	if not rect.grow(-9.0).has_point(point): return
	var yaw := -ship.global_rotation.y
	var points := PackedVector2Array()
	for vertex in [Vector2(0,-9),Vector2(3,-2),Vector2(8,2),Vector2(8,4),Vector2(2,3),Vector2(2,8),Vector2(-2,8),Vector2(-2,3),Vector2(-8,4),Vector2(-8,2),Vector2(-3,-2)]:
		points.append(point + vertex.rotated(yaw))
	_foreground.draw_colored_polygon(points, Color("c498ff"))
	_foreground.draw_polyline(points + PackedVector2Array([points[0]]), Color("2d173e"), 1.0, true)


func _storm_ring(center:Vector2,radius:float,color:Color,dashed:bool,rect:Rect2)->void:
	var segments := storm_ring_segments(center,radius,dashed,rect)
	if not segments.is_empty():
		draw_multiline(segments,color,1.5,true)


func storm_ring_segments(center:Vector2,radius:float,dashed:bool,rect:Rect2)->PackedVector2Array:
	var segments := PackedVector2Array()
	if radius <= 0.0 or not is_finite(radius) or not center.is_finite() or not rect.has_area():return segments
	var at := world_to_map(Vector3(center.x,0,center.y))
	var map_radius := radius / _visible_world().size.x * rect.size.x
	# Split at exact circle/rectangle intersections before tessellating. Never join
	# separate visible arcs across an offscreen stretch of the circumference.
	var angles: Array[float] = [0.0,TAU]
	for edge in [rect.position.x,rect.end.x]:
		var offset: float = (edge-at.x)/map_radius
		if absf(offset)<1.0:
			var angle := acos(offset)
			angles.append(angle)
			angles.append(TAU-angle)
	for edge in [rect.position.y,rect.end.y]:
		var offset: float = (edge-at.y)/map_radius
		if absf(offset)<1.0:
			var angle := asin(offset)
			angles.append(fposmod(angle,TAU))
			angles.append(fposmod(PI-angle,TAU))
	if dashed:
		for index in range(1,48):angles.append(float(index)*TAU/48.0)
	angles.sort()
	# A fixed 96-sided polygon becomes visibly angular when the local map zooms
	# into a large ring. Bound the error of every visible chord to 0.15 pixels.
	var max_step := maxf(0.000001,2.0*acos(clampf(1.0-0.15/map_radius,-1.0,1.0)))
	for index in range(angles.size()-1):
		var first := angles[index]
		var last := angles[index+1]
		if last-first<0.00000001:continue
		var middle := (first+last)*0.5
		if dashed and int(floor(middle/TAU*96.0))%4>=2:continue
		if not rect.grow(0.0001).has_point(at+Vector2.from_angle(middle)*map_radius):continue
		var steps := maxi(1,ceili((last-first)/max_step))
		var a := at+Vector2.from_angle(first)*map_radius
		for step in range(1,steps+1):
			var b := at+Vector2.from_angle(lerpf(first,last,float(step)/steps))*map_radius
			segments.append_array(_clip_storm_segment(a,b,rect))
			a = b
	return segments


func storm_perimeter_to_map(center:Vector2,radius:float,angle:float)->Vector2:
	# Use the same X/Z projection as actors, markers and the actual world cylinder.
	var point:=center+Vector2.from_angle(angle)*maxf(0.0,radius)
	return world_to_map(Vector3(point.x,0,point.y))


func _storm_line(a:Vector2,b:Vector2,color:Color,rect:Rect2)->void:
	var segment := _clip_storm_segment(a,b,rect)
	if not segment.is_empty():_foreground.draw_line(segment[0],segment[1],color,1.5,true)


static func _clip_storm_segment(a:Vector2,b:Vector2,rect:Rect2)->PackedVector2Array:
	# Liang-Barsky clipping keeps rings and direction lines inside the map.
	var delta:=b-a
	var begin:=0.0
	var end:=1.0
	var p:=[-delta.x,delta.x,-delta.y,delta.y]
	var q:=[a.x-rect.position.x,rect.end.x-a.x,a.y-rect.position.y,rect.end.y-a.y]
	for index in 4:
		if absf(p[index])<0.00001:
			if q[index]<0:return PackedVector2Array()
		else:
			var ratio:float=q[index]/p[index]
			if p[index]<0:begin=maxf(begin,ratio)
			else:end=minf(end,ratio)
	if begin<=end:return PackedVector2Array([a+delta*begin,a+delta*end])
	return PackedVector2Array()


static func _storm_center(value:Variant)->Vector2:
	if value is Vector2:return value
	if value is Array and value.size()>=2:return Vector2(float(value[0]),float(value[1]))
	return Vector2.ZERO


func set_observer_target(target: Node3D) -> void:
	if is_instance_valid(target): _player = target
