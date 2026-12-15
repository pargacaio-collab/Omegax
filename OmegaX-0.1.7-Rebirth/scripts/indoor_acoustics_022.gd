extends RefCounted
## 0.2.2: acústica simples de interiores (casas comuns e prédios dos locais).
##
## Com o jogador dentro de uma construção, sons de fora (zumbis) não atravessam as
## paredes: só são ouvidos se a fonte estiver dentro da mesma construção ou bem
## perto da porta dela (aí soam um pouco abafados). Fora de construções nada muda.

const DOOR_RADIUS := 4.5        # fonte a até 4,5 m da porta ainda é ouvida
const DOOR_MUFFLE_DB := -5.0    # abafamento leve de quem está na porta
const ROOM_MARGIN := 0.05
const MUTED := -INF

var _rooms: Array = []
var _built_for := -1


## Lê as construções do mundo uma vez (elas não mudam durante a partida).
func refresh(world: Node) -> void:
	_rooms.clear()
	_built_for = -1
	if not is_instance_valid(world): return
	var settlements: Node = world.get("settlements") if "settlements" in world else null
	if is_instance_valid(settlements) and "_buildings" in settlements:
		for building in settlements.get("_buildings"):
			var transform: Transform3D = building.transform
			var size: Vector2 = building.size
			var height := float(building.get("wall_height", 3.0))
			# A porta fica no centro da fachada da frente (z local negativo).
			var door: Vector3 = transform * Vector3(0, 0.0, -size.y * 0.5)
			_rooms.append({"inverse": transform.affine_inverse(), "half": size * 0.5,
				"y0": -0.6, "y1": height + 0.4, "local_y": true, "doors": [door]})
	var props: Node = world.get("world_props") if "world_props" in world else null
	var poi: Node = props.get("poi_sites") if is_instance_valid(props) and "poi_sites" in props else null
	if is_instance_valid(poi) and poi.has_method("get_floors"):
		var entrances: Array = poi.get_entrances() if poi.has_method("get_entrances") else []
		for item in poi.get_floors():
			if item.has("y_end"): continue # rampas são caminho, não sala
			var transform: Transform3D = item.transform
			var half: Vector2 = item.half
			var inverse := transform.affine_inverse()
			var doors: Array = []
			for entrance in entrances:
				var outside: Vector3 = entrance.outside
				var inside: Vector3 = entrance.inside
				var door := outside.lerp(inside, 3.2 / 5.2)
				var local := inverse * Vector3(door.x, transform.origin.y, door.z)
				if absf(local.x) <= half.x + 1.0 and absf(local.z) <= half.y + 1.0:
					doors.append(door)
			var floor_y := float(item.y)
			_rooms.append({"inverse": inverse, "half": half, "y0": floor_y - 0.6, "y1": floor_y + 5.5,
				"local_y": false, "doors": doors})
	_built_for = world.get_instance_id()


func is_ready_for(world: Node) -> bool:
	return is_instance_valid(world) and _built_for == world.get_instance_id() and not _rooms.is_empty()


func room_count() -> int:
	return _rooms.size()


## Índice da construção que contém o ponto, ou -1 ao ar livre.
func room_at(point: Vector3) -> int:
	if not point.is_finite(): return -1
	for index in _rooms.size():
		var room: Dictionary = _rooms[index]
		var local: Vector3 = (room.inverse as Transform3D) * point
		var half: Vector2 = room.half
		if absf(local.x) >= half.x - ROOM_MARGIN or absf(local.z) >= half.y - ROOM_MARGIN: continue
		var y := local.y if bool(room.local_y) else point.y
		if y >= float(room.y0) and y < float(room.y1):
			return index
	return -1


## Ganho extra (dB) de uma fonte ouvida pelo jogador. MUTED = não ouve.
func gain_db(listener: Vector3, source: Vector3) -> float:
	var inside := room_at(listener)
	if inside < 0: return 0.0
	if room_at(source) == inside: return 0.0
	var flat := Vector2(source.x, source.z)
	for door in _rooms[inside].doors:
		if flat.distance_to(Vector2(door.x, door.z)) <= DOOR_RADIUS and absf(source.y - door.y) < 3.5:
			return DOOR_MUFFLE_DB
	return MUTED
