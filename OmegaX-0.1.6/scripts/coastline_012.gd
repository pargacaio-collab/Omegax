class_name OmegaCoast012
extends RefCounted
## Contorno original compartilhado por terreno, navegação, oceano e exportação.
## As baías esculpem somente a borda; o interior do mapa não é regenerado.
const OCEAN_Y := -2.0
const SEABED_Y := -8.0
const INNER_BLEND := 32.0
const OUTER_BLEND := 12.0
const OVAL := Vector2(282.0, 276.0)
const BAYS := [Vector3(-0.42, 0.21, 13.0), Vector3(2.94, 0.25, 15.0), Vector3(1.28, 0.22, 12.0)]

static func radius(angle: float) -> float:
	var direction := Vector2.from_angle(angle)
	var result := 1.0 / (direction / OVAL).length()
	result += 4.0*sin(angle*3.0+0.2)+3.0*sin(angle*5.0+0.6)+2.0*cos(angle*7.0-0.3)
	for bay: Vector3 in BAYS:
		var delta := angle_difference(bay.x,angle)
		result -= bay.z*exp(-pow(delta/bay.y,2.0))
	return clampf(result,256.0,285.0)

static func signed_distance(x: float,z: float) -> float:
	var point := Vector2(x,z)
	return point.length()-radius(point.angle())

static func contains(x: float,z: float,margin: float = 0.0) -> bool:
	return signed_distance(x,z) <= -maxf(0.0,margin)

static func apply_height(original: float,x: float,z: float) -> float:
	var distance := signed_distance(x,z)
	if distance <= -INNER_BLEND: return original
	if distance <= 0.0:
		return lerpf(original,OCEAN_Y,smoothstep(-INNER_BLEND,0.0,distance))
	return lerpf(OCEAN_Y,SEABED_Y,smoothstep(0.0,OUTER_BLEND,distance))

static func is_ocean(at: Vector3) -> bool:
	if not at.is_finite(): return false
	return (signed_distance(at.x,at.z)>=0.0 and at.y<=OCEAN_Y+0.201) or maxf(absf(at.x),absf(at.z))>900.0 or at.y< -80.0

static func serializable() -> Dictionary:
	return {"version":1,"oval":[OVAL.x,OVAL.y],"ocean_y":OCEAN_Y,"seabed_y":SEABED_Y,
		"inner_blend":INNER_BLEND,"outer_blend":OUTER_BLEND,"bays":[[-0.42,0.21,13.0],[2.94,0.25,15.0],[1.28,0.22,12.0]]}
