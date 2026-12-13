extends RefCounted
## Lotes reservados antes de distribuir a floresta. Todos os perfis usam o mesmo mapa.

const MAP_SIZE := 576.0
const MAP_HALF_EXTENT := MAP_SIZE * 0.5

# Única definição dos três bosques usada pela vegetação e pelas figueiras.
const FOREST_NAMES: Array[StringName] = [&"northwest", &"east", &"southwest"]
const FOREST_CENTERS: Array[Vector2] = [Vector2(-116, -94), Vector2(124, 12), Vector2(-108, 132)]
const FOREST_RADII: Array[Vector2] = [Vector2(98, 102), Vector2(94, 120), Vector2(104, 86)]

static func forest_region(point: Vector2, margin: float = 0.0) -> int:
	for index in FOREST_CENTERS.size():
		var radii: Vector2 = FOREST_RADII[index] - Vector2.ONE * margin
		if radii.x > 0.0 and radii.y > 0.0 and ((point - FOREST_CENTERS[index]) / radii).length() < 1.0:
			return index
	return -1

const SITES := [
	{"at": Vector2(1, -49), "size": Vector2(10.0, 8.0), "yaw": 0.12, "style": 0},
	{"at": Vector2(-72, -46), "size": Vector2(11.4, 7.6), "yaw": -0.24, "style": 1},
	{"at": Vector2(-128, -106), "size": Vector2(9.2, 9.0), "yaw": 0.37, "style": 2},
	{"at": Vector2(114, -36), "size": Vector2(10.4, 8.4), "yaw": -0.16, "style": 0},
	{"at": Vector2(151, -20), "size": Vector2(11.0, 7.8), "yaw": -0.41, "style": 1},
	{"at": Vector2(-112, 121), "size": Vector2(9.6, 8.8), "yaw": 0.23, "style": 2},
	{"at": Vector2(76, 137), "size": Vector2(10.6, 8.0), "yaw": -0.31, "style": 0},
	{"at": Vector2(-158, 16), "size": Vector2(11.2, 7.8), "yaw": 0.48, "style": 1},
	{"at": Vector2(130, -96), "size": Vector2(9.8, 8.8), "yaw": -0.17, "style": 2}
]

static func get_building_clearings() -> Array[Rect2]:
	var regions: Array[Rect2] = []
	for site in SITES:
		regions.append(Rect2(site.at - Vector2(32, 32), Vector2(64, 64)))
	return regions
