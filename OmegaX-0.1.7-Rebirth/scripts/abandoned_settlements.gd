class_name AbandonedSettlements
extends Node3D
## 0.0.8: nove casas originais substituem integralmente as antigas casas/cabanas.
## Cada casa é combinada em uma malha; colisores estáticos e materiais são compartilhados.

const Layout = preload("res://scripts/world_layout.gd")
const Ambience = preload("res://scripts/house_ambience.gd")
const SITES = Layout.SITES
const MATERIAL_KEYS := ["facade", "roof", "stone", "trim", "wood", "glass", "metal", "cloth", "dark"]
const VISUAL_DISTANCE := 260.0
const FLOOR_THICKNESS := 0.14
const WINDOW_WIDTH := 1.80
const WINDOW_BOTTOM := 1.00
const WINDOW_TOP := 2.38
## 0.2.1: visual novo das casas comuns (paredes, telhados, portas e janelas com a
## MESMA colisão; o mapa dos bots não muda). Fachadas em tons pastel, telhado de cor
## própria por casa, venezianas, floreiras, calhas, chaminé de pedra com potes,
## porta colorida com almofadas, luminária e placa de número.
const PAINTS := [Color("8FC3D9"), Color("F0D58C"), Color("E59C82"),
	Color("A9D3A0"), Color("C7B3E0"), Color("F3E7C9"),
	Color("9FD1C4"), Color("F2B8A2"), Color("B9C9E8")]
const ROOFS_021 := [Color("A8442F"), Color("2F5D73"), Color("53703E"), Color("6A4E86"), Color("8A5A3B"), Color("3E4A5E")]
const DOORS_021 := [Color("C0392B"), Color("1F6F8B"), Color("2E7D4F"), Color("7D3C98"), Color("D68910"), Color("34495E")]
const SHUTTERS_021 := [Color("2E5E7E"), Color("7A4B2A"), Color("3D6B45"), Color("5E4380"), Color("8E3B32"), Color("44546A")]
const SIDING: Texture2D = preload("res://art/houses/siding.png")
const SIDING_NORMAL: Texture2D = preload("res://art/houses/siding_normal.png")
const TILES: Texture2D = preload("res://art/houses/roof_tiles.png")
const TILES_NORMAL: Texture2D = preload("res://art/houses/roof_tiles_normal.png")
const BRICK: Texture2D = preload("res://art/houses/brick.png")
const BRICK_NORMAL: Texture2D = preload("res://art/houses/brick_normal.png")
const TIMBER: Texture2D = preload("res://art/houses/timber.png")
const TIMBER_NORMAL: Texture2D = preload("res://art/houses/timber_normal.png")

var _terrain: Node3D
var _tree_positions := PackedVector3Array()
var _buildings: Array = []
var _spawn_points: Array = []
var _obstacles: Array = []
var _convex_obstacles: Array = []
var _materials: Dictionary = {}
var _shapes: Dictionary = {}
var _box_arrays: Array
var _buffers: Dictionary = {}
var _built := false
var _triangle_count := 0
## 0.2.4: móveis e objetos de dentro das casas ficam numa malha própria que só
## aparece de perto (INTERIOR_DISTANCE): de longe não se vê pela janela e a GPU
## deixa de desenhá-los. As colisões continuam iguais.
const INTERIOR_DISTANCE := 55.0
var _interior_triangle_count := 0
var _detail_pass := false
var _detail_buffers: Dictionary = {}
var _interior_visuals: Array[MeshInstance3D] = []
var _collision_count := 0
var _quality := "balanced"
var _visuals: Array[MeshInstance3D] = []
var _lamps: Array[OmniLight3D] = []
var _palette: Dictionary = {}
var _audio: Node3D
var _daylight: float = 1.0
var _aerial_view := false
var _aerial_visuals: Array[MeshInstance3D] = []


func _ready() -> void:
	set_process(false)
	set_physics_process(false)


func configure_quality(profile: String) -> void:
	_quality = profile if profile in ["economy", "balanced", "high", "ultra"] else "balanced"
	for visual in _visuals:
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _quality in ["high", "ultra"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for key in _materials:
		var material: StandardMaterial3D = _materials[key]
		material.normal_enabled = _quality in ["high", "ultra"] and material.normal_texture != null
		material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX if _quality == "economy" else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	set_daylight(_daylight)
	set_aerial_view(_aerial_view)


func set_daylight(value: float) -> void:
	if not is_finite(value):
		return
	_daylight = clampf(value, 0.0, 1.0)
	var darkness: float = 1.0 - smoothstep(0.12, 0.75, _daylight)
	for lamp in _lamps:
		lamp.visible = not _aerial_view and _quality in ["high", "ultra"] and darkness > 0.01
		lamp.light_energy = 0.72 * darkness
	if _materials.has("glass"):
		var glass: StandardMaterial3D = _materials["glass"]
		glass.emission_enabled = darkness > 0.01
		glass.emission = Color(0.50, 0.24, 0.075) * darkness


func set_aerial_view(value: bool) -> void:
	_aerial_view=value
	# 0.2.0 (LOD contínuo): a casa detalhada fica até VISUAL_DISTANCE da câmera e a
	# silhueta simples assume dali em diante, no chão e no céu. Ao cair, cada casa
	# ganha detalhe quando você se aproxima dela, não todas de uma vez.
	for visual in _visuals:
		visual.visible=true
		visual.visibility_range_end=VISUAL_DISTANCE
	for visual in _aerial_visuals:
		visual.visible=true
		visual.visibility_range_begin=VISUAL_DISTANCE
	set_daylight(_daylight)


func get_aerial_triangle_count() -> int:
	return _aerial_visuals.size()*36


func _make_aerial_proxy(group: Node3D,size: Vector2,height: float,pitch: float,number: int) -> void:
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_proxy_box(tool,Vector3(size.x,height,size.y),Transform3D(Basis.IDENTITY,Vector3(0,height*.5,0)),PAINTS[number%PAINTS.size()])
	for side in [-1.0,1.0]:
		var at:=Vector3(side*size.x*.25,height+size.x*.25*tan(pitch)+.06,0)
		_proxy_box(tool,Vector3(size.x*.5/cos(pitch)+.64,.18,size.y+.82),Transform3D(Basis(Vector3.BACK,-side*pitch),at),Color(.24,.28,.32))
	var visual:=MeshInstance3D.new()
	visual.name="AerialHouseProxy"
	visual.mesh=tool.commit()
	var material:=StandardMaterial3D.new()
	material.vertex_color_use_as_albedo=true
	material.shading_mode=BaseMaterial3D.SHADING_MODE_PER_VERTEX
	material.roughness=1.0
	visual.material_override=material
	visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual.visibility_range_end=1800.0
	visual.visible=_aerial_view
	group.add_child(visual)
	_aerial_visuals.append(visual)


static func _proxy_box(tool: SurfaceTool,size: Vector3,transform: Transform3D,tint: Color) -> void:
	var box:=BoxMesh.new()
	box.size=size
	var arrays: Array=box.surface_get_arrays(0)
	var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	for index in arrays[Mesh.ARRAY_INDEX]:
		tool.set_color(tint)
		tool.set_normal((transform.basis*normals[index]).normalized())
		tool.add_vertex(transform*vertices[index])


func configure_player(player: Node3D) -> void:
	if not is_instance_valid(_audio):
		_audio = Ambience.new()
		_audio.name = "HouseAmbience"
		add_child(_audio)
	_audio.configure(player, self)


func setup(terrain: Node3D, forest: Node3D = null) -> void:
	if _built or not is_instance_valid(terrain):
		return
	_terrain = terrain
	if is_instance_valid(forest):
		_tree_positions = forest.get_tree_positions()
	_prepare_materials()
	var unit_box := BoxMesh.new()
	unit_box.size = Vector3.ONE
	_box_arrays = unit_box.surface_get_arrays(0)
	for index in SITES.size():
		var site: Dictionary = SITES[index]
		var size: Vector2 = site.size
		var chosen: Dictionary = _choose_site(site.at, size, float(site.yaw))
		if chosen.is_empty():
			push_warning("Omega X: lote de casa sem terreno adequado: " + str(index))
			continue
		_build_building(chosen, size, int(site.style), index)
	_built = true
	configure_quality(_quality)


func get_building_count() -> int:
	return _buildings.size()


func get_building_positions() -> Array:
	var result: Array = []
	for building in _buildings:
		result.append(building.transform.origin)
	return result


func get_zombie_spawn_points() -> Array:
	var result: Array = []
	for value in _spawn_points:
		var point: Vector3 = get_safe_spawn_position(value)
		if is_spawn_clear(point.x, point.z) and not result.has(point):
			result.append(point)
	return result


func is_spawn_clear(x: float, z: float) -> bool:
	if not is_instance_valid(_terrain) or not _terrain.is_inside_map(x, z, 8.0) \
			or _terrain.is_water(x, z) or float(_terrain.get_normal(x, z).y) < 0.83:
		return false
	for building in _buildings:
		var transform: Transform3D = building.transform
		var local: Vector3 = transform.affine_inverse() * Vector3(x, transform.origin.y, z)
		var size: Vector2 = building.size
		# Reserva casa inteira, varanda e escadas; não apenas as paredes finas.
		if absf(local.x) <= size.x * 0.5 + 2.5 \
				and local.z >= -size.y * 0.5 - 6.0 and local.z <= size.y * 0.5 + 2.5:
			return false
	return true


func get_safe_spawn_position(point: Vector3) -> Vector3:
	if not is_instance_valid(_terrain):
		return point
	if is_spawn_clear(point.x, point.z):
		return Vector3(point.x, _terrain.get_height(point.x, point.z) + 0.08, point.z)
	# Busca determinística e limitada: o host e a partida solo concordam no ponto.
	for ring in range(1, 21):
		for spoke in 24:
			var angle := float(spoke) * TAU / 24.0
			var at := Vector2(point.x, point.z) + Vector2(cos(angle), sin(angle)) * float(ring) * 2.0
			if is_spawn_clear(at.x, at.y):
				return Vector3(at.x, _terrain.get_height(at.x, at.y) + 0.08, at.y)
	return _terrain.get_spawn_position()


func get_obstacle_boxes() -> Array:
	return _obstacles.duplicate(true)


func get_convex_obstacles() -> Array:
	return _convex_obstacles.duplicate(true)


func get_triangle_count() -> int:
	return _triangle_count


## Triângulos dos interiores, desenhados só a menos de INTERIOR_DISTANCE metros.
func get_interior_triangle_count() -> int:
	return _interior_triangle_count


func get_collision_shape_count() -> int:
	return _collision_count


func get_exclusion_regions() -> Array[AABB]:
	var result: Array[AABB] = []
	for building in _buildings:
		var size: Vector2 = building.size
		var local := AABB(Vector3(-size.x * 0.5 - 0.55, -4, -size.y * 0.5 - 4.3), Vector3(size.x + 1.1, 12, size.y + 4.9))
		result.append(building.transform * local)
	return result


func find_interior(point: Vector3) -> int:
	for index in _buildings.size():
		var building: Dictionary = _buildings[index]
		var local: Vector3 = building.transform.affine_inverse() * point
		var size: Vector2 = building.size
		if absf(local.x) < size.x * 0.5 - 0.15 and absf(local.z) < size.y * 0.5 - 0.15 and local.y >= -0.25 and local.y < float(building.wall_height):
			return index
	return -1


## 0.2.1: pisos de outros prédios (laboratório, bunker, usina) informados pelos locais.
var _floor_provider: Callable


func set_floor_provider(provider: Callable) -> void:
	_floor_provider = provider


func get_walkable_height(x: float, z: float) -> float:
	var height: float = float(_terrain.get_height(x, z)) if is_instance_valid(_terrain) else 0.0
	if _floor_provider.is_valid():
		var floor_y := float(_floor_provider.call(x, z))
		if is_finite(floor_y): height = maxf(height, floor_y)
	for building in _buildings:
		var transform: Transform3D = building.transform
		var local: Vector3 = transform.affine_inverse() * Vector3(x, transform.origin.y, z)
		var size: Vector2 = building.size
		if absf(local.x) <= size.x * 0.5 and absf(local.z) <= size.y * 0.5:
			height = maxf(height, transform.origin.y)
		# A varanda tem apoio de madeira e integra a consulta usada pela autoridade.
		if absf(local.x) <= 2.3 and local.z >= -size.y * 0.5 - 1.6 and local.z <= -size.y * 0.5:
			height = maxf(height, transform.origin.y)
		for step in building.steps:
			var region: AABB = step.region
			if local.x >= region.position.x and local.x <= region.end.x and local.z >= region.position.z and local.z <= region.end.z:
				var ratio: float = clampf((local.z - region.position.z) / region.size.z, 0.0, 1.0)
				height = maxf(height, transform.origin.y + lerpf(float(step.low), float(step.high), ratio))
	return height


func _choose_site(preferred: Vector2, footprint: Vector2, yaw: float) -> Dictionary:
	# Busca limitada à clareira reservada. Não muda com perfil ou FPS.
	for ring in 10:
		var count: int = 1 if ring == 0 else 24
		for spoke in count:
			var angle: float = float(spoke) * TAU / float(count)
			var candidate: Vector2 = preferred + Vector2(cos(angle), sin(angle)) * float(ring) * 2.0
			var fit: Dictionary = _check_site(candidate, footprint, yaw)
			if not fit.is_empty():
				return fit
	return {}


func _check_site(point: Vector2, footprint: Vector2, yaw: float) -> Dictionary:
	if point.length() < 28 or not _terrain.is_inside_map(point.x, point.y, 23):
		return {}
	for existing in _buildings:
		var at: Vector3 = existing.transform.origin
		if point.distance_to(Vector2(at.x, at.z)) < 28:
			return {}
	var rotation_basis := Basis(Vector3.UP, yaw)
	var low := INF
	var high := -INF
	for row in [-0.5, 0.0, 0.5]:
		for column in [-0.5, 0.0, 0.5]:
			var offset: Vector3 = rotation_basis * Vector3(float(column) * (footprint.x + 1.4), 0, float(row) * (footprint.y + 4.2) - 1.1)
			var x: float = point.x + offset.x
			var z: float = point.y + offset.z
			if _terrain.is_water(x, z) or float(_terrain.get_normal(x, z).y) < 0.94:
				return {}
			var height: float = float(_terrain.get_height(x, z))
			low = minf(low, height)
			high = maxf(high, height)
	if high - low > 1.45:
		return {}
	for tree in _tree_positions:
		var local: Vector3 = rotation_basis.inverse() * (tree - Vector3(point.x, tree.y, point.y))
		if absf(local.x) < footprint.x * 0.5 + 3.5 and absf(local.z) < footprint.y * 0.5 + 4.5:
			return {}
	return {"transform": Transform3D(rotation_basis, Vector3(point.x, high + 0.08, point.y)), "low": low}


func _prepare_materials() -> void:
	for key in MATERIAL_KEYS:
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.roughness = 0.78
		material.metallic_specular = 0.25
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if key in ["facade", "roof", "stone", "wood"]:
			material.uv1_triplanar = true
			material.uv1_scale = Vector3(0.48, 0.48, 0.48)
			material.uv1_triplanar_sharpness = 8.0
			if key == "facade":
				material.albedo_texture = SIDING
				material.normal_texture = SIDING_NORMAL
			elif key == "roof":
				material.albedo_texture = TILES
				material.normal_texture = TILES_NORMAL
			elif key == "stone":
				material.albedo_texture = BRICK
				material.normal_texture = BRICK_NORMAL
			else:
				material.albedo_texture = TIMBER
				material.normal_texture = TIMBER_NORMAL
			material.normal_scale = 0.42
		if key == "glass":
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.roughness = 0.14
			material.metallic = 0.12
			material.metallic_specular = 0.75
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
		elif key == "metal":
			material.metallic = 0.62
			material.roughness = 0.38
		elif key == "dark":
			material.roughness = 1.0
		_materials[key] = material


func _build_building(site: Dictionary, footprint: Vector2, style: int, number: int) -> void:
	_buffers.clear()
	_detail_buffers.clear()
	for key in MATERIAL_KEYS:
		_buffers[key] = {"vertices": PackedVector3Array(), "normals": PackedVector3Array(), "indices": PackedInt32Array(), "uvs": PackedVector2Array(), "colors": PackedColorArray()}
		_detail_buffers[key] = {"vertices": PackedVector3Array(), "normals": PackedVector3Array(), "indices": PackedInt32Array(), "uvs": PackedVector2Array(), "colors": PackedColorArray()}
	_palette = {"facade": PAINTS[number % PAINTS.size()], "roof": ROOFS_021[number % ROOFS_021.size()],
		"stone": Color(0.66, 0.60, 0.54), "trim": Color(0.97, 0.95, 0.89), "wood": Color(0.62, 0.43, 0.25),
		"glass": Color(0.35, 0.65, 0.85, 0.34), "metal": Color(0.20, 0.23, 0.28), "cloth": Color(0.34, 0.50, 0.66), "dark": Color(0.13, 0.17, 0.20)}
	_palette["shutter"] = SHUTTERS_021[(number + 2) % SHUTTERS_021.size()]
	_palette["door"] = DOORS_021[(number + 4) % DOORS_021.size()]
	var transform: Transform3D = site.transform
	var group := Node3D.new()
	group.name = ["SeasideCottage", "MeadowRanch", "GardenHouse"][style] + str(number + 1)
	group.transform = transform
	add_child(group)
	var body := StaticBody3D.new()
	body.name = "WallsAndRoof"
	body.collision_layer = 1
	body.collision_mask = 0
	group.add_child(body)
	var width: float = footprint.x
	var depth: float = footprint.y
	var wall_height: float = [3.25, 3.10, 3.55][style]
	var wall: float = 0.22
	var floor_body := StaticBody3D.new()
	floor_body.name = "WoodFloor"
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	floor_body.set_meta(&"surface_type", &"wood")
	floor_body.add_to_group(&"wood_floor")
	group.add_child(floor_body)
	_part(floor_body, "WoodenFloor", Vector3(width, FLOOR_THICKNESS, depth), Vector3(0, -FLOOR_THICKNESS * 0.5, 0), "wood", true, false)
	var foundation_height: float = transform.origin.y - float(site.low) + 0.18
	var stone_height: float = maxf(foundation_height - FLOOR_THICKNESS, 0.04)
	_part(body, "Foundation", Vector3(width + 0.10, stone_height, depth + 0.10), Vector3(0, -FLOOR_THICKNESS - stone_height * 0.5, 0), "stone", true, false)
	# Full front facade: two large windows and an unobstructed central doorway.
	var door := 1.85
	var doorway_height := 2.34
	var section: float = (width - door) * 0.5
	for side in [-1.0, 1.0]:
		var center_x: float = side * (door * 0.5 + section * 0.5)
		_window_wall(body, section, wall_height, Vector3(center_x, 0, -depth * 0.5), false, wall)
		_part(body, "DoorJamb", Vector3(0.14, doorway_height + 0.12, 0.14), Vector3(side * (door * 0.5 + 0.035), doorway_height * 0.5, -depth * 0.5 - 0.17), "trim")
	_part(body, "DoorLintel", Vector3(door, wall_height - doorway_height, wall), Vector3(0, (wall_height + doorway_height) * 0.5, -depth * 0.5), "facade", true)
	_part(body, "DoorTrim", Vector3(door + 0.30, 0.15, 0.15), Vector3(0, doorway_height + 0.06, -depth * 0.5 - 0.18), "trim")
	# The open door sits beside the opening, never as an invisible wall in it.
	_part(body, "OpenDoor", Vector3(0.10, 2.22, 1.13), Vector3(-door * 0.5 + 0.03, 1.11, -depth * 0.5 + 0.58), "facade", true)
	_part(body, "DoorHandle", Vector3(0.13, 0.08, 0.10), Vector3(-door * 0.5 + 0.11, 1.02, -depth * 0.5 + 1.0), "metal")
	_window_wall(body, width, wall_height, Vector3(0, 0, depth * 0.5), false, wall)
	for side in [-1.0, 1.0]:
		_window_wall(body, depth, wall_height, Vector3(side * width * 0.5, 0, 0), true, wall)
		# Corner pilasters and plinth give depth to the painted facade.
		for end in [-1.0, 1.0]:
			_part(body, "CornerTrim", Vector3(0.16, wall_height + 0.08, 0.16), Vector3(side * (width * 0.5 + 0.08), wall_height * 0.5, end * (depth * 0.5 + 0.08)), "trim")
		_part(body, "Plinth", Vector3(0.10, 0.20, depth + 0.25), Vector3(side * (width * 0.5 + 0.12), 0.18, 0), "trim")
		_part(body, "EaveSide", Vector3(0.16, 0.17, depth + 0.82), Vector3(side * (width * 0.5 + 0.24), wall_height + 0.04, 0), "trim")
	for end in [-1.0, 1.0]:
		_part(body, "FrontPlinth", Vector3(width + 0.3, 0.18, 0.11), Vector3(0, 0.16, end * (depth * 0.5 + 0.12)), "trim")
	var pitch: float = deg_to_rad([30.0, 24.0, 34.0][style])
	for side in [-1.0, 1.0]:
		var roof_y: float = wall_height + width * 0.25 * tan(pitch) + 0.06
		_part(body, "TiledRoof", Vector3(width * 0.5 / cos(pitch) + 0.64, 0.18, depth + 0.82), Vector3(side * width * 0.25, roof_y, 0), "roof", true, true, Vector3(0, 0, -side * pitch))
		_gable(body, side * depth * 0.5, width, wall_height, width * 0.5 * tan(pitch), wall)
	_part(body, "RidgeCap", Vector3(0.23, 0.16, depth + 0.88), Vector3(0, wall_height + width * 0.5 * tan(pitch) + 0.15, 0), "roof")
	if style == 2:
		# O sótão alto diferencia as casas de jardim das casas térreas.
		var attic := Vector3(0, wall_height + 0.77, -depth * 0.5 - 0.15)
		_part(body, "AtticWindow", Vector3(1.10, 0.88, 0.065), attic, "glass")
		for side in [-1.0, 1.0]:
			_part(body, "AtticWindowFrame", Vector3(0.10, 1.02, 0.10), attic + Vector3(side * 0.57, 0, -0.02), "trim")
			_part(body, "AtticWindowSill", Vector3(1.24, 0.10, 0.10), attic + Vector3(0, side * 0.46, -0.02), "trim")
		_part(body, "AtticWindowCross", Vector3(0.07, 0.85, 0.12), attic + Vector3(0, 0, -0.02), "trim")
	# Chimney, hearth cap and flashing are visible silhouettes rather than paint.
	var chimney_at := Vector3(width * 0.28, wall_height + width * 0.15 * tan(pitch) + 0.67, depth * 0.20)
	_part(body, "BrickChimney", Vector3(0.76, 1.60, 0.76), chimney_at, "stone", true)
	_part(body, "ChimneyCap", Vector3(0.92, 0.16, 0.92), chimney_at + Vector3.UP * 0.82, "trim")
	_part(body, "ChimneyTop", Vector3(0.56, 0.045, 0.56), chimney_at + Vector3.UP * 0.915, "dark")
	_make_porch(body, floor_body, footprint, wall_height, style)
	_make_interior(body, footprint, wall_height, number)
	_make_weathering(body, footprint, number)
	_decorate_021(body, footprint, wall_height, pitch, style, number)
	var steps: Array = _make_steps(body, transform, footprint)
	var visual := MeshInstance3D.new()
	visual.name = "CombinedVisual"
	var mesh := ArrayMesh.new()
	for key in MATERIAL_KEYS:
		var buffer: Dictionary = _buffers[key]
		if (buffer.vertices as PackedVector3Array).is_empty():
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = buffer.vertices
		arrays[Mesh.ARRAY_NORMAL] = buffer.normals
		arrays[Mesh.ARRAY_INDEX] = buffer.indices
		arrays[Mesh.ARRAY_TEX_UV] = buffer.uvs
		arrays[Mesh.ARRAY_COLOR] = buffer.colors
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _materials[key])
		_triangle_count += (buffer.indices as PackedInt32Array).size() / 3
	visual.mesh = mesh
	visual.visibility_range_end = VISUAL_DISTANCE
	visual.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	group.add_child(visual)
	_visuals.append(visual)
	var interior_mesh := ArrayMesh.new()
	for key in MATERIAL_KEYS:
		var buffer: Dictionary = _detail_buffers[key]
		if (buffer.vertices as PackedVector3Array).is_empty():
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = buffer.vertices
		arrays[Mesh.ARRAY_NORMAL] = buffer.normals
		arrays[Mesh.ARRAY_INDEX] = buffer.indices
		arrays[Mesh.ARRAY_TEX_UV] = buffer.uvs
		arrays[Mesh.ARRAY_COLOR] = buffer.colors
		interior_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		interior_mesh.surface_set_material(interior_mesh.get_surface_count() - 1, _materials[key])
		_interior_triangle_count += (buffer.indices as PackedInt32Array).size() / 3
	if interior_mesh.get_surface_count() > 0:
		var interior := MeshInstance3D.new()
		interior.name = "InteriorVisual"
		interior.mesh = interior_mesh
		interior.visibility_range_end = INTERIOR_DISTANCE
		interior.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		interior.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		group.add_child(interior)
		_interior_visuals.append(interior)
	_make_aerial_proxy(group,footprint,wall_height,pitch,number)
	# Warm interior lighting is only enabled in the high graphics profiles.
	var lamp := OmniLight3D.new()
	lamp.name = "InteriorLamp"
	lamp.position = Vector3(0, 2.55, -0.6)
	lamp.light_color = Color(1.0, 0.72, 0.40)
	lamp.light_energy = 0.72
	lamp.omni_range = 6.5
	lamp.shadow_enabled = false
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 28.0
	lamp.distance_fade_length = 10.0
	group.add_child(lamp)
	_lamps.append(lamp)
	_buildings.append({"transform": transform, "size": footprint, "steps": steps, "node": group, "house": true, "style": style, "wall_height": wall_height, "pitch": pitch})
	_add_spawns(transform, footprint)


func _window_wall(body: StaticBody3D, span: float, height: float, at: Vector3, lateral: bool, thickness: float) -> void:
	var opening: float = minf(WINDOW_WIDTH, span - 0.7)
	var edge: float = (span - opening) * 0.5
	for side in [-1.0, 1.0]:
		var center: Vector3 = at + (Vector3(0, height * 0.5, side * (opening + edge) * 0.5) if lateral else Vector3(side * (opening + edge) * 0.5, height * 0.5, 0))
		var size := Vector3(thickness, height, edge) if lateral else Vector3(edge, height, thickness)
		_part(body, "WindowPier", size, center, "facade", true)
	for upper in [false, true]:
		var amount: float = height - WINDOW_TOP if upper else WINDOW_BOTTOM
		var center_y: float = (height + WINDOW_TOP) * 0.5 if upper else WINDOW_BOTTOM * 0.5
		var size := Vector3(thickness, amount, opening) if lateral else Vector3(opening, amount, thickness)
		_part(body, "WindowSpandrel", size, at + Vector3.UP * center_y, "facade", true)
	# 0.1.9: casas abandonadas têm o vidro quebrado. Sobram cacos presos nos cantos
	# (só visuais) e o vão fica livre: dá para pular pela janela e atirar por ela,
	# igual no cliente e no servidor (o vão não entra mais nos obstáculos).
	var half_open: float = opening * 0.5
	var shard_spots := [[-1.0, 1.0, 0.30, 0.34, 0.6], [1.0, 1.0, 0.24, 0.28, -0.7], [-1.0, -1.0, 0.20, 0.18, -0.5], [1.0, -1.0, 0.32, 0.22, 0.8]]
	for spot in shard_spots:
		var along: float = float(spot[0]) * (half_open - float(spot[2]) * 0.35)
		var height_at: float = (WINDOW_TOP - 0.10 - float(spot[3]) * 0.3) if float(spot[1]) > 0.0 else (WINDOW_BOTTOM + 0.10 + float(spot[3]) * 0.3)
		var shard_size := Vector3(0.02, float(spot[3]), float(spot[2])) if lateral else Vector3(float(spot[2]), float(spot[3]), 0.02)
		var shard_at := at + (Vector3(0, height_at, along) if lateral else Vector3(along, height_at, 0))
		var tilt := Vector3(float(spot[4]), 0, 0) if lateral else Vector3(0, 0, float(spot[4]))
		_part(body, "WindowGlassShard", shard_size, shard_at, "glass", false, false, tilt)
	for side in [-1.0, 1.0]:
		var sill_size := Vector3(thickness + 0.17, 0.13, opening + 0.30) if lateral else Vector3(opening + 0.30, 0.13, thickness + 0.17)
		_part(body, "WindowSill", sill_size, at + Vector3.UP * (WINDOW_BOTTOM if side < 0 else WINDOW_TOP), "trim")
		var jamb_size := Vector3(thickness + 0.14, WINDOW_TOP - WINDOW_BOTTOM, 0.11) if lateral else Vector3(0.11, WINDOW_TOP - WINDOW_BOTTOM, thickness + 0.14)
		var offset := Vector3(0, (WINDOW_TOP + WINDOW_BOTTOM) * 0.5, side * (opening * 0.5 + 0.03)) if lateral else Vector3(side * (opening * 0.5 + 0.03), (WINDOW_TOP + WINDOW_BOTTOM) * 0.5, 0)
		_part(body, "WindowFrame", jamb_size, at + offset, "trim")
	var cross := Vector3(thickness + 0.06, 0.07, opening) if lateral else Vector3(opening, 0.07, thickness + 0.06)
	_part(body, "WindowMullion", cross, at + Vector3.UP * (WINDOW_BOTTOM + WINDOW_TOP) * 0.5, "trim")
	cross = Vector3(thickness + 0.06, WINDOW_TOP - WINDOW_BOTTOM, 0.065) if lateral else Vector3(0.065, WINDOW_TOP - WINDOW_BOTTOM, thickness + 0.06)
	_part(body, "WindowMullion", cross, at + Vector3.UP * (WINDOW_BOTTOM + WINDOW_TOP) * 0.5, "trim")
	_window_dress_021(body, opening, at, lateral, thickness)


## 0.2.1: venezianas abertas dos dois lados e floreira (só visual, sem colisão).
func _window_dress_021(body: StaticBody3D, opening: float, at: Vector3, lateral: bool, thickness: float) -> void:
	var outward := Vector3(signf(at.x), 0, 0) if lateral else Vector3(0, 0, signf(at.z) if absf(at.z) > 0.01 else -1.0)
	var along := Vector3(0, 0, 1) if lateral else Vector3(1, 0, 0)
	var shutter: Color = _palette.get("shutter", Color("2E5E7E"))
	var tall := WINDOW_TOP - WINDOW_BOTTOM + 0.08
	var mid_y := (WINDOW_TOP + WINDOW_BOTTOM) * 0.5
	for side in [-1.0, 1.0]:
		var center: Vector3 = at + along * side * (opening * 0.5 + 0.30) + outward * (thickness * 0.5 + 0.045) + Vector3.UP * mid_y
		var panel := Vector3(0.05, tall, 0.46) if lateral else Vector3(0.46, tall, 0.05)
		_part(body, "Shutter", panel, center, "trim", false, false, Vector3.ZERO, shutter)
		for slat in 2:
			var slat_size := Vector3(0.03, 0.08, 0.38) if lateral else Vector3(0.38, 0.08, 0.03)
			_part(body, "ShutterSlat", slat_size, center + outward * 0.03 + Vector3.UP * (-tall * 0.22 + float(slat) * tall * 0.44), "trim", false, false, Vector3.ZERO, shutter.darkened(0.22))
	if not lateral and at.z < 0.0:
		return   # a frente já tem as floreiras da varanda
	var box_center := at + outward * (thickness * 0.5 + 0.20) + Vector3.UP * (WINDOW_BOTTOM - 0.16)
	var box_size := Vector3(0.26, 0.24, opening * 0.9) if lateral else Vector3(opening * 0.9, 0.24, 0.26)
	_part(body, "WindowBox", box_size, box_center, "wood", false, false)
	var petals := [Color("E74C6F"), Color("F5D547"), Color("F4F1EA"), Color("B07CE8")]
	var leaves_size := Vector3(0.24, 0.16, opening * 0.86) if lateral else Vector3(opening * 0.86, 0.16, 0.24)
	_part(body, "BoxLeaves", leaves_size, box_center + Vector3.UP * 0.17, "cloth", false, false, Vector3.ZERO, Color("3F7A3A"))
	for k in 4:
		var spot := box_center + along * (float(k) - 1.5) * opening * 0.22 + Vector3.UP * 0.29
		_part(body, "BoxFlower", Vector3(0.13, 0.12, 0.13), spot, "cloth", false, false, Vector3(0, float(k) * 0.7, 0), petals[k % petals.size()])


func _make_porch(body: StaticBody3D, floor_body: StaticBody3D, size: Vector2, height: float, style: int) -> void:
	var front: float = -size.y * 0.5
	# Hotfix 0.2.1: a varanda encosta no piso da casa sem entrar nele (sem faces no mesmo plano).
	_part(floor_body, "PorchDeck", Vector3(4.6, FLOOR_THICKNESS, 1.6), Vector3(0, -FLOOR_THICKNESS * 0.5, front - 0.80), "wood", true, false)
	_part(body, "PorchSkirt", Vector3(4.70, 0.23, 0.13), Vector3(0, -0.17, front - 1.56), "trim")
	var canopy_height: float = minf(height - 0.40, 2.80)
	for side in [-1.0, 1.0]:
		_part(body, "PorchColumn", Vector3(0.18, canopy_height, 0.18), Vector3(side * 2.08, canopy_height * 0.5, front - 1.38), "trim", true)
		_part(body, "ColumnFoot", Vector3(0.32, 0.25, 0.32), Vector3(side * 2.08, 0.13, front - 1.38), "stone")
		_part(body, "PorchRail", Vector3(0.10, 0.11, 1.45), Vector3(side * 2.16, 0.88, front - 0.73), "trim", true)
		for spindle in 4:
			_part(body, "RailSpindle", Vector3(0.065, 0.72, 0.065), Vector3(side * 2.16, 0.42, front - 0.20 - float(spindle) * 0.34), "trim")
	_part(body, "PorchBeam", Vector3(4.65, 0.20, 0.20), Vector3(0, canopy_height - 0.08, front - 1.38), "trim")
	if style == 2:
		var porch_pitch: float = deg_to_rad(24)
		for side in [-1.0, 1.0]:
			_part(body, "GabledPorchRoof", Vector3(2.475 / cos(porch_pitch) + 0.12, 0.14, 1.94), Vector3(side * 1.2375, canopy_height + 1.2375 * tan(porch_pitch), front - 0.76), "roof", true, true, Vector3(0, 0, -side * porch_pitch))
		_gable(body, front - 1.58, 4.75, canopy_height, 2.375 * tan(porch_pitch), 0.12)
		_part(body, "PorchPedimentTrim", Vector3(4.86, 0.11, 0.16), Vector3(0, canopy_height, front - 1.64), "trim")
	else:
		_part(body, "PorchCanopy", Vector3(4.95, 0.16, 1.94), Vector3(0, canopy_height + 0.08, front - 0.76), "roof", true, true, Vector3(-0.10, 0, 0))
	# Flower boxes and foliage use solid low-poly geometry and no transparent cards.
	for side in [-1.0, 1.0]:
		var box_at := Vector3(side * (size.x * 0.30), 0.70, front - 0.27)
		_part(body, "WindowPlanter", Vector3(1.22, 0.25, 0.34), box_at, "wood")
		for flower in 4:
			_part(body, "PlanterLeaves", Vector3(0.22, 0.23, 0.23), box_at + Vector3(float(flower) * 0.24 - 0.36, 0.20, 0), "cloth", false, false, Vector3(0.1, float(flower) * 0.6, 0.1), Color(0.25, 0.47, 0.22))
			_part(body, "PlanterFlower", Vector3(0.13, 0.12, 0.13), box_at + Vector3(float(flower) * 0.24 - 0.36, 0.34, 0), "cloth", false, false, Vector3(0, 0.5, 0), Color(0.90, 0.46 + float(style) * 0.12, 0.25))


func _make_interior(body: StaticBody3D, size: Vector2, height: float, number: int) -> void:
	# Um forro claro fecha a cobertura e esconde a base da chaminé no interior.
	_part(body, "Ceiling", Vector3(size.x - 0.22, 0.12, size.y - 0.22), Vector3(0, height - 0.06, 0), "trim", true, false)
	var partition_z: float = size.y * 0.16
	var opening_left := -0.48
	var opening_right := 1.43
	var left_width: float = size.x * 0.5 + opening_left
	var right_width: float = size.x * 0.5 - opening_right
	_part(body, "RoomPartition", Vector3(left_width, height - 0.10, 0.14), Vector3(-size.x * 0.5 + left_width * 0.5, (height - 0.10) * 0.5, partition_z), "facade", true)
	_part(body, "RoomPartition", Vector3(right_width, height - 0.10, 0.14), Vector3(opening_right + right_width * 0.5, (height - 0.10) * 0.5, partition_z), "facade", true)
	_part(body, "InteriorLintel", Vector3(opening_right - opening_left, height - 2.23, 0.15), Vector3((opening_right + opening_left) * 0.5, (height + 2.23) * 0.5, partition_z), "trim", true)
	# Furnished rooms retain broad routes from porch to the rear bedroom.
	_detail_pass = true
	var sofa := Vector3(-size.x * 0.31, 0, -size.y * 0.18)
	_part(body, "SofaSeat", Vector3(1.84, 0.44, 0.83), sofa + Vector3.UP * 0.32, "cloth", true)
	_part(body, "SofaBack", Vector3(1.84, 0.87, 0.18), sofa + Vector3(0, 0.64, 0.37), "cloth", true)
	for side in [-1.0, 1.0]:
		_part(body, "SofaArm", Vector3(0.22, 0.62, 0.83), sofa + Vector3(side * 0.90, 0.49, 0), "cloth")
	var table := Vector3(size.x * 0.29, 0, -size.y * 0.17)
	_part(body, "TableTop", Vector3(1.40, 0.12, 1.0), table + Vector3.UP * 0.77, "wood", true)
	for x in [-0.53, 0.53]:
		for z in [-0.34, 0.34]:
			_part(body, "TableLeg", Vector3(0.11, 0.71, 0.11), table + Vector3(x, 0.36, z), "wood")
	_part(body, "Rug", Vector3(2.1, 0.012, 1.5), Vector3(-size.x * 0.28, 0.009, -size.y * 0.25), "cloth", false, false, Vector3.ZERO, Color(0.73, 0.44 + (number % 3) * 0.08, 0.28))
	var bed := Vector3(size.x * 0.27, 0, size.y * 0.33)
	_part(body, "BedFrame", Vector3(1.65, 0.33, 2.05), bed + Vector3.UP * 0.22, "wood", true)
	_part(body, "Mattress", Vector3(1.60, 0.22, 2.0), bed + Vector3.UP * 0.48, "cloth")
	_part(body, "Pillow", Vector3(1.14, 0.18, 0.43), bed + Vector3(0, 0.66, 0.68), "trim")
	_part(body, "Headboard", Vector3(1.76, 0.98, 0.13), bed + Vector3(0, 0.62, 1.02), "wood")
	var kitchen := Vector3(-size.x * 0.31, 0.45, size.y * 0.36)
	_part(body, "KitchenCabinet", Vector3(2.05, 0.9, 0.66), kitchen, "facade", true)
	_part(body, "CounterTop", Vector3(2.14, 0.09, 0.76), kitchen + Vector3.UP * 0.49, "trim")
	for drawer in 3:
		_part(body, "CabinetHandle", Vector3(0.29, 0.045, 0.06), kitchen + Vector3(float(drawer) * 0.62 - 0.62, 0.23, -0.37), "metal")
	_part(body, "Sink", Vector3(0.66, 0.026, 0.42), kitchen + Vector3(0.39, 0.55, 0), "metal")
	_furnish_024(body, size, height, number, partition_z, left_width, opening_right, right_width, sofa, table, bed, kitchen)
	_part(body, "LampShade", Vector3(0.42, 0.25, 0.42), Vector3(0, 2.67, -0.6), "trim")
	_part(body, "LampStem", Vector3(0.05, maxf(height - 2.8, 0.05), 0.05), Vector3(0, (height + 2.8) * 0.5, -0.6), "metal")
	_detail_pass = false


## 0.2.4: detalhes só visuais (sem colisão nem obstáculo): almofadas, cadeiras,
## louça, cobertor, criado-mudo, armário alto, fogão, quadro e estante com livros.
func _furnish_024(body: StaticBody3D, size: Vector2, height: float, number: int, partition_z: float, left_width: float,
		opening_right: float, right_width: float, sofa: Vector3, table: Vector3, bed: Vector3, kitchen: Vector3) -> void:
	var accent := [Color(0.80, 0.36, 0.30), Color(0.30, 0.52, 0.72), Color(0.42, 0.62, 0.36), Color(0.86, 0.68, 0.30)]
	var tone: Color = accent[number % accent.size()]
	for side in [-1.0, 1.0]:
		_part(body, "Cushion", Vector3(0.62, 0.42, 0.16), sofa + Vector3(side * 0.48, 0.74, 0.22), "cloth", false, false, Vector3(-0.2, 0, side * 0.08), tone)
	for side in [-1.0, 1.0]:
		var chair := table + Vector3(0, 0, side * 0.78)
		_part(body, "ChairSeat", Vector3(0.46, 0.06, 0.44), chair + Vector3.UP * 0.47, "wood")
		_part(body, "ChairBack", Vector3(0.46, 0.52, 0.06), chair + Vector3(0, 0.76, side * 0.2), "wood")
		for x in [-0.19, 0.19]:
			for z in [-0.17, 0.17]:
				_part(body, "ChairLeg", Vector3(0.05, 0.45, 0.05), chair + Vector3(x, 0.22, z), "wood")
	for plate in [-0.35, 0.35]:
		_part(body, "Plate", Vector3(0.26, 0.02, 0.26), table + Vector3(plate, 0.84, 0.1), "trim", false, false, Vector3.ZERO, Color(0.92, 0.92, 0.88))
	_part(body, "Vase", Vector3(0.14, 0.28, 0.14), table + Vector3(0, 0.97, -0.18), "glass", false, false, Vector3.ZERO, Color(0.55, 0.75, 0.8))
	_part(body, "Flower", Vector3(0.18, 0.12, 0.18), table + Vector3(0, 1.17, -0.18), "cloth", false, false, Vector3.ZERO, tone.lightened(0.2))
	_part(body, "Blanket", Vector3(1.66, 0.06, 1.3), bed + Vector3(0, 0.6, -0.32), "cloth", false, false, Vector3.ZERO, tone.darkened(0.1))
	_part(body, "BlanketFold", Vector3(1.66, 0.08, 0.2), bed + Vector3(0, 0.63, 0.3), "trim")
	var nightstand := bed + Vector3(-1.2, 0, 0.75)
	_part(body, "Nightstand", Vector3(0.5, 0.55, 0.45), nightstand + Vector3.UP * 0.28, "wood")
	_part(body, "NightstandKnob", Vector3(0.06, 0.06, 0.04), nightstand + Vector3(0, 0.38, -0.24), "metal")
	_part(body, "BedLampBase", Vector3(0.14, 0.24, 0.14), nightstand + Vector3(0, 0.68, 0), "metal")
	_part(body, "BedLampShade", Vector3(0.3, 0.22, 0.3), nightstand + Vector3(0, 0.88, 0), "trim", false, false, Vector3.ZERO, Color(0.98, 0.9, 0.7))
	_part(body, "WallCabinet", Vector3(2.0, 0.62, 0.36), kitchen + Vector3(0, 1.42, 0.16), "facade")
	for door in 3:
		_part(body, "WallCabinetHandle", Vector3(0.05, 0.16, 0.04), kitchen + Vector3(float(door) * 0.62 - 0.4, 1.3, -0.04), "metal")
	_part(body, "Stove", Vector3(0.62, 0.03, 0.5), kitchen + Vector3(-0.55, 0.555, 0), "dark")
	for burner in [Vector2(-0.14, -0.11), Vector2(0.14, -0.11), Vector2(-0.14, 0.11), Vector2(0.14, 0.11)]:
		_part(body, "Burner", Vector3(0.16, 0.02, 0.16), kitchen + Vector3(-0.55 + burner.x, 0.58, burner.y), "metal")
	_part(body, "Faucet", Vector3(0.05, 0.28, 0.05), kitchen + Vector3(0.39, 0.68, 0.2), "metal")
	_part(body, "FaucetSpout", Vector3(0.05, 0.05, 0.22), kitchen + Vector3(0.39, 0.8, 0.11), "metal")
	# Quadro na divisória (lado da sala) e estante com livros do outro lado.
	var picture := Vector3(-size.x * 0.5 + left_width * 0.5, 1.65, partition_z - 0.09)
	_part(body, "PictureFrame", Vector3(1.0, 0.72, 0.04), picture, "wood")
	_part(body, "PictureCanvas", Vector3(0.86, 0.58, 0.02), picture + Vector3(0, 0, -0.02), "cloth", false, false, Vector3.ZERO, accent[(number + 1) % accent.size()].lightened(0.15))
	_part(body, "PictureSun", Vector3(0.18, 0.18, 0.02), picture + Vector3(0.22, 0.12, -0.03), "cloth", false, false, Vector3.ZERO, Color(0.98, 0.86, 0.35))
	if right_width > 1.2:
		var shelf := Vector3(opening_right + right_width * 0.5, 1.45, partition_z - 0.2)
		_part(body, "WallShelf", Vector3(minf(right_width - 0.3, 1.4), 0.05, 0.26), shelf, "wood")
		for book in 6:
			var book_height := 0.22 + 0.05 * float((book * 7 + number) % 3)
			_part(body, "Book", Vector3(0.09, book_height, 0.2), shelf + Vector3(-0.45 + book * 0.12, 0.025 + book_height * 0.5, 0), "cloth",
					false, false, Vector3(0, 0, 0.12 if book == 5 else 0.0), accent[(book + number) % accent.size()].darkened(0.1 * float(book % 2)))


func _make_steps(body: StaticBody3D, transform: Transform3D, footprint: Vector2) -> Array:
	var near_z: float = -footprint.y * 0.5 - 1.50
	var far_z: float = near_z - 2.65
	var landing_z: float = near_z - 0.42
	var far_world: Vector3 = transform * Vector3(0, 0, far_z)
	var low: float = float(_terrain.get_height(far_world.x, far_world.z)) - transform.origin.y - 0.025
	var high := 0.006
	# Visible stairs sit below a smooth convex collision ramp, no capsule jitter.
	for index in 5:
		var tread: float = (landing_z - far_z) / 5.0
		var center_z: float = far_z + (float(index) + 0.5) * tread
		var ratio: float = clampf((center_z - far_z) / (landing_z - far_z), 0, 1)
		var top: float = lerpf(low, high, ratio) - 0.016
		_part(body, "EntranceStep", Vector3(1.96, 0.24, tread + 0.02), Vector3(0, top - 0.12, center_z), "stone")
	var ramp := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	var bottom: float = minf(low - 0.24, -0.24)
	for x in [-1.04, 1.04]:
		points.append(Vector3(x, low, far_z))
		points.append(Vector3(x, high, landing_z))
		points.append(Vector3(x, high, near_z))
		points.append(Vector3(x, bottom, far_z))
		points.append(Vector3(x, bottom, near_z))
	ramp.points = points
	var collision := CollisionShape3D.new()
	collision.name = "WalkableEntranceRamp"
	collision.shape = ramp
	body.add_child(collision)
	_collision_count += 1
	return [{"region": AABB(Vector3(-1.04, 0, far_z), Vector3(2.08, 0.1, landing_z - far_z)), "low": low, "high": high},
		{"region": AABB(Vector3(-1.04, 0, landing_z), Vector3(2.08, 0.1, near_z - landing_z)), "low": high, "high": high}]


func _add_spawns(transform: Transform3D, footprint: Vector2) -> void:
	for side in [-1.0, 1.0]:
		for back in [-1.0, 1.0]:
			var point: Vector3 = transform * Vector3(side * (footprint.x * 0.5 + 5.0), 0, back * (footprint.y * 0.5 + 5.0))
			if not _terrain.is_water(point.x, point.z) and float(_terrain.get_normal(point.x, point.z).y) > 0.70:
				point.y = float(_terrain.get_height(point.x, point.z)) + 0.05
				_spawn_points.append(point)


func _part(body: StaticBody3D, node_name: String, size: Vector3, at: Vector3, material_key: String,
		collide: bool = false, obstacle: bool = true, rotation_angles: Vector3 = Vector3.ZERO, tint: Color = Color(-1, -1, -1)) -> void:
	var local := Transform3D(Basis.from_euler(rotation_angles), at)
	_append_box(size, local, material_key, tint)
	if not collide:
		return
	var signature := str(size)
	if not _shapes.has(signature):
		var shape := BoxShape3D.new()
		shape.size = size
		_shapes[signature] = shape
	var collision := CollisionShape3D.new()
	collision.name = node_name + str(_collision_count)
	collision.shape = _shapes[signature]
	collision.transform = local
	body.add_child(collision)
	_collision_count += 1
	if obstacle:
		var world: Transform3D = body.get_parent().global_transform * local
		_obstacles.append({"transform": world, "size": size, "aabb": world * AABB(-size * 0.5, size)})


func _append_box(size: Vector3, local: Transform3D, material_key: String, tint: Color) -> void:
	var buffer: Dictionary = _detail_buffers[material_key] if _detail_pass else _buffers[material_key]
	var vertices: PackedVector3Array = buffer.vertices
	var normals: PackedVector3Array = buffer.normals
	var indices: PackedInt32Array = buffer.indices
	var uvs: PackedVector2Array = buffer.uvs
	var colors: PackedColorArray = buffer.colors
	_release_buffer(buffer)
	var color: Color = _palette[material_key] if tint.r < 0 else tint
	var base: int = vertices.size()
	var box_vertices: PackedVector3Array = _box_arrays[Mesh.ARRAY_VERTEX]
	var box_normals: PackedVector3Array = _box_arrays[Mesh.ARRAY_NORMAL]
	var box_uvs: PackedVector2Array = _box_arrays[Mesh.ARRAY_TEX_UV]
	var box_indices: PackedInt32Array = _box_arrays[Mesh.ARRAY_INDEX]
	for index in box_vertices.size():
		vertices.append(local * (box_vertices[index] * size))
		normals.append(local.basis * box_normals[index])
		uvs.append(box_uvs[index])
		var aged:=color
		var vertex:Vector3=local*(box_vertices[index]*size)
		if material_key in ["facade","trim","wood","roof","stone"]:
			var dirt:=clampf(1.0-vertex.y/1.4,0.0,1.0)*.19
			var faded:=.025*(1.0+sin(vertex.x*4.7+vertex.z*3.3))
			aged=aged.lerp(Color(.23,.25,.17),dirt).lightened(faded)
		colors.append(aged)
	for index in box_indices:
		indices.append(base + index)
	buffer.vertices = vertices
	buffer.normals = normals
	buffer.indices = indices
	buffer.uvs = uvs
	buffer.colors = colors
	(_detail_buffers if _detail_pass else _buffers)[material_key] = buffer


func _gable(body: StaticBody3D, z: float, width: float, base_y: float, height: float, thickness: float) -> void:
	var profile: Array[Vector3] = [Vector3(-width * 0.5, base_y, 0), Vector3(0, base_y + height, 0), Vector3(width * 0.5, base_y, 0)]
	for side in [-1.0, 1.0]:
		var face: Array[Vector3] = []
		for point in profile:
			face.append(point + Vector3(0, 0, z + side * thickness * 0.5))
		_append_facade_face(face, Vector3(0, 0, side))
	for index in 3:
		var first: Vector3 = profile[index]
		var second: Vector3 = profile[(index + 1) % 3]
		var edge: Vector3 = second - first
		var normal := Vector3(-edge.y, edge.x, 0).normalized()
		var face: Array[Vector3] = [first + Vector3(0, 0, z - thickness * 0.5), second + Vector3(0, 0, z - thickness * 0.5),
			second + Vector3(0, 0, z + thickness * 0.5), first + Vector3(0, 0, z + thickness * 0.5)]
		_append_facade_face(face, normal)
	var signature := "gable:%f:%f:%f" % [width, height, thickness]
	if not _shapes.has(signature):
		var shape := ConvexPolygonShape3D.new()
		var points := PackedVector3Array()
		for side in [-1.0, 1.0]:
			for point in profile:
				points.append(Vector3(point.x, point.y - base_y, side * thickness * 0.5))
		shape.points = points
		_shapes[signature] = shape
	var collision := CollisionShape3D.new()
	collision.name = "Gable" + str(_collision_count)
	collision.position = Vector3(0, base_y, z)
	collision.shape = _shapes[signature]
	body.add_child(collision)
	_collision_count += 1
	var world: Transform3D = body.get_parent().global_transform * collision.transform
	_convex_obstacles.append({"transform": world, "points": (collision.shape as ConvexPolygonShape3D).points.duplicate()})


## 0.2.4: tira o array do dicionário antes de crescer (evita cópia do lote inteiro
## a cada peça: os arrays empacotados copiam na escrita quando há duas referências).
static func _release_buffer(buffer: Dictionary) -> void:
	for key in ["vertices", "normals", "indices", "uvs", "colors"]:
		if buffer.has(key): buffer[key] = _empty_like(buffer[key])


static func _empty_like(value: Variant) -> Variant:
	match typeof(value):
		TYPE_PACKED_VECTOR3_ARRAY: return PackedVector3Array()
		TYPE_PACKED_VECTOR2_ARRAY: return PackedVector2Array()
		TYPE_PACKED_INT32_ARRAY: return PackedInt32Array()
		TYPE_PACKED_COLOR_ARRAY: return PackedColorArray()
	return value


func _append_facade_face(points: Array[Vector3], normal: Vector3) -> void:
	var buffer: Dictionary = _buffers.facade
	var vertices: PackedVector3Array = buffer.vertices
	var normals: PackedVector3Array = buffer.normals
	var indices: PackedInt32Array = buffer.indices
	var uvs: PackedVector2Array = buffer.uvs
	var colors: PackedColorArray = buffer.colors
	_release_buffer(buffer)
	var base: int = vertices.size()
	for point in points:
		vertices.append(point)
		normals.append(normal)
		uvs.append(Vector2(point.x, point.y) * 0.5)
		colors.append(_palette.facade)
	for index in range(1, points.size() - 1):
		var winding: float = (points[index] - points[0]).cross(points[index + 1] - points[0]).dot(normal)
		indices.append_array(PackedInt32Array([base, base + index + 1, base + index]) if winding > 0 else PackedInt32Array([base, base + index, base + index + 1]))
	buffer.vertices = vertices
	buffer.normals = normals
	buffer.indices = indices
	buffer.uvs = uvs
	buffer.colors = colors
	_buffers.facade = buffer


func _make_weathering(body: StaticBody3D, footprint:Vector2, number:int) -> void:
	# Detalhes assados na mesma malha/material: zero nós, texturas ou colisores extras.
	for side in [-1.0,1.0]:
		var z:float=side*(footprint.y*.5+.122)
		for index in 4:
			var x:float=-footprint.x*.42+index*footprint.x*.27
			var height:float=.18+fmod(float(index*7+number*3),5.0)*.045
			_part(body,"DampPatch",Vector3(.58,height,.012),Vector3(x,.24+index*.035,z),"dark",false,true,Vector3.ZERO,Color("4E5844"))
		# Rachaduras estreitas somente em paredes sólidas, sem bloquear entrada/janelas.
		var crack_x:float=side*(footprint.x*.5-.36)
		for segment in 3:
			_part(body,"WallCrack",Vector3(.027,.27,.012),Vector3(crack_x+sin(segment*2.0)*.045,.65+segment*.24,z),"dark",false,true,Vector3(0,0,.22 if segment%2==0 else -.28),Color("3D4041"))
		_part(body,"PeelingPaint",Vector3(.31,.36,.015),Vector3(crack_x-.18,1.27,z),"stone",false,true,Vector3(0,0,.1),Color("BDB79A"))
		# Hera sobe num canto lateral e conserva portas/passagens livres.
		var x:float=side*(footprint.x*.5+.125)
		for index in 5:
			var at:=Vector3(x,.32+index*.29,footprint.y*.34+sin(index*1.7+number)*.16)
			_part(body,"ClimbingIvy",Vector3(.055,.32,.28),at,"cloth",false,true,Vector3(.18,0,.12),Color("3D6744").lightened(index*.012))
		# Trinca do vidro representada dentro do lote existente.
		var window_x:float=side*(footprint.x+1.85)*.25
		for segment in 2:
			_part(body,"CrackedPane",Vector3(.025,.40,.018),Vector3(window_x+segment*.08,1.45+segment*.33,-footprint.y*.5-.028),"dark",false,true,Vector3(0,0,.34 if segment==0 else -.25),Color("65747A"))


## 0.2.1: detalhes novos do exterior (só visuais; nenhuma colisão nova).
func _decorate_021(body: StaticBody3D, size: Vector2, wall_height: float, pitch: float, style: int, number: int) -> void:
	var width := size.x
	var depth := size.y
	var trim: Color = _palette.trim
	var door_color: Color = _palette.door
	# Testeiras (bargeboards) acompanhando a inclinação do telhado nas duas empenas.
	for end in [-1.0, 1.0]:
		for side in [-1.0, 1.0]:
			var length := width * 0.5 / cos(pitch) + 0.62
			var center: Vector3 = Vector3(side * width * 0.25, wall_height + width * 0.25 * tan(pitch) - 0.02, end * (depth * 0.5 + 0.43))
			_part(body, "Bargeboard", Vector3(length, 0.22, 0.08), center, "trim", false, false, Vector3(0, 0, -side * pitch), trim)
	# Calhas nos beirais e canos de descida nos cantos.
	var gutter_color := Color("6F7A85")
	for side in [-1.0, 1.0]:
		var eave_x: float = side * (width * 0.5 + 0.34 + 0.32 * cos(pitch))
		_part(body, "Gutter", Vector3(0.15, 0.13, depth + 0.86), Vector3(eave_x, wall_height - 0.10, 0), "metal", false, false, Vector3.ZERO, gutter_color)
		for end in [1.0]:
			_part(body, "Downpipe", Vector3(0.09, wall_height + 0.25, 0.09), Vector3(side * (width * 0.5 + 0.30), (wall_height - 0.25) * 0.5, end * (depth * 0.5 + 0.30)), "metal", false, false, Vector3.ZERO, gutter_color)
	# Chaminé de pedra: faixa clara e dois potes de barro no topo.
	var chimney_at := Vector3(width * 0.28, wall_height + width * 0.15 * tan(pitch) + 0.67, depth * 0.20)
	_part(body, "ChimneyBand", Vector3(0.82, 0.12, 0.82), chimney_at + Vector3.UP * 0.55, "trim", false, false, Vector3.ZERO, trim)
	for k in 2:
		_part(body, "ChimneyPot", Vector3(0.17, 0.34, 0.17), chimney_at + Vector3(-0.14 + float(k) * 0.28, 1.10, 0), "stone", false, false, Vector3.ZERO, Color("B5603F"))
	# Porta colorida (cobre a folha aberta) com almofadas e visor.
	var door_center := Vector3(-0.925 + 0.03, 1.11, -depth * 0.5 + 0.58)
	_part(body, "DoorSkin", Vector3(0.12, 2.20, 1.11), door_center, "trim", false, false, Vector3.ZERO, door_color)
	for face in [-1.0, 1.0]:
		for y in [0.55, 1.25]:
			_part(body, "DoorPanel", Vector3(0.02, 0.55, 0.78), door_center + Vector3(face * 0.065, y - 1.11, 0), "trim", false, false, Vector3.ZERO, door_color.lightened(0.18))
		_part(body, "DoorWindow", Vector3(0.02, 0.36, 0.62), door_center + Vector3(face * 0.065, 0.72, 0), "glass", false, false)
	# Luminária de parede e placa com o número da casa ao lado da porta.
	var lamp_at := Vector3(1.32, 2.05, -depth * 0.5 - 0.17)
	_part(body, "WallLampArm", Vector3(0.06, 0.06, 0.20), lamp_at + Vector3(0, 0.12, 0.02), "metal", false, false, Vector3.ZERO, Color("2B2F36"))
	_part(body, "WallLampGlass", Vector3(0.16, 0.24, 0.16), lamp_at + Vector3(0, 0, -0.06), "trim", false, false, Vector3.ZERO, Color("FFE3A1"))
	_part(body, "WallLampCap", Vector3(0.22, 0.05, 0.22), lamp_at + Vector3(0, 0.14, -0.06), "metal", false, false, Vector3.ZERO, Color("2B2F36"))
	_part(body, "HousePlaque", Vector3(0.34, 0.22, 0.03), Vector3(1.32, 1.62, -depth * 0.5 - 0.13), "trim", false, false, Vector3.ZERO, door_color.darkened(0.1))
	for digit in 2:
		_part(body, "PlaqueDigit", Vector3(0.05, 0.13, 0.012), Vector3(1.26 + float(digit) * 0.12, 1.62, -depth * 0.5 - 0.15), "trim", false, false, Vector3(0, 0, 0.15 * float((number + digit) % 3 - 1)), trim)
	# Água-furtada (janela no telhado) nas casas térreas, de um lado do telhado.
	if style != 2:
		var roof_side: float = -1.0 if number % 2 == 0 else 1.0
		var run := width * 0.22
		var dormer := Vector3(roof_side * run, wall_height + (width * 0.5 - run) * tan(pitch) + 0.30, -depth * 0.12)
		_part(body, "DormerWall", Vector3(0.95, 0.95, 1.25), dormer, "facade", false, false)
		_part(body, "DormerWindow", Vector3(0.03, 0.55, 0.70), dormer + Vector3(roof_side * 0.49, 0.02, 0), "glass", false, false)
		_part(body, "DormerFrame", Vector3(0.05, 0.68, 0.84), dormer + Vector3(roof_side * 0.475, 0.02, 0), "trim", false, false, Vector3.ZERO, trim)
		for k in [-1.0, 1.0]:
			_part(body, "DormerRoof", Vector3(1.20, 0.10, 0.78), dormer + Vector3(roof_side * 0.12, 0.60, k * 0.33), "roof", false, false, Vector3(k * 0.55, 0, 0))
