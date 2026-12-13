class_name FlightMotion012
extends RefCounted
## O mesmo integrador no jogador e na autoridade evita correções em sentidos
## opostos: a antiga autoridade mudava a velocidade horizontal instantaneamente.
static func advance(previous: Vector3, steering: Vector2, gliding: bool, delta: float, config: Dictionary) -> Vector3:
	# Local physics and authority packets use the same finite, bounded step.
	# Invalid input must never contaminate a CharacterBody transform.
	delta = clampf(delta, 0.0, 0.25) if is_finite(delta) else 0.0
	if not previous.is_finite(): previous = Vector3.ZERO
	if not steering.is_finite(): steering = Vector2.ZERO
	var speed := float(config.get("glide_horizontal",16.0) if gliding else config.get("fall_horizontal",10.0))
	var accel := maxf(0.1,float(config.get("horizontal_accel",14.0)))
	var brake := maxf(0.1,float(config.get("glide_brake",18.0)))
	var direction := steering.limit_length()
	return Vector3(move_toward(previous.x,direction.x*speed,accel*delta),
		move_toward(previous.y,-float(config.get("glide_descend",3.0)),brake*delta) if gliding else maxf(-float(config.get("fall_max",18.0)),previous.y-float(config.get("gravity",10.0))*delta),
		move_toward(previous.z,direction.y*speed,accel*delta))
