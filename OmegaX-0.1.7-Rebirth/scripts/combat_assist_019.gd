class_name CombatAssist019
extends RefCounted

## 0.1.9: regras puras de dano de queda e assistência de mira (sem estado).

const FALL_SAFE_SPEED := 11.5
const FALL_DAMAGE_PER_MS := 6.5
const AIM_ASSIST_MAX_DEGREES := 6.0
const AIM_ASSIST_BLEND := 0.75


## Até ~4,8 m de queda não machuca; acima disso cresce com a velocidade do impacto (máx. 100).
static func fall_damage_for(impact_speed: float) -> int:
	if not is_finite(impact_speed) or impact_speed <= FALL_SAFE_SPEED:
		return 0
	return mini(100, roundi((impact_speed - FALL_SAFE_SPEED) * FALL_DAMAGE_PER_MS))


## Puxa levemente a direção do tiro para o alvo mais próximo do centro da mira,
## só dentro de um cone pequeno. `visible` (opcional) recusa alvos atrás de paredes.
static func assisted_direction(origin: Vector3, direction: Vector3, max_range: float, strength: float, targets: Array, visible := Callable()) -> Vector3:
	if not is_finite(strength) or strength <= 0.01 or direction.length_squared() < 0.5:
		return direction
	var cone := deg_to_rad(AIM_ASSIST_MAX_DEGREES * clampf(strength, 0.0, 1.0))
	var best := Vector3.ZERO
	var best_angle := cone
	for point in targets:
		if not point is Vector3 or not (point as Vector3).is_finite():
			continue
		var to_target: Vector3 = point - origin
		var distance := to_target.length()
		if distance < 0.5 or distance > max_range:
			continue
		var angle := direction.angle_to(to_target / distance)
		if angle >= best_angle:
			continue
		if visible.is_valid() and not bool(visible.call(origin, point)):
			continue
		best_angle = angle
		best = to_target / distance
	if best == Vector3.ZERO:
		return direction
	return direction.slerp(best, AIM_ASSIST_BLEND).normalized()
