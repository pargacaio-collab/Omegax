class_name ImpulseGrenade019
extends RefCounted
## 0.1.9: Granada de Impulso. Não causa dano; lança para longe do centro quem
## estiver no raio, sem parede no meio. A mesma conta é usada pelo cliente
## (para se empurrar) e pelas autoridades (para liberar o deslocamento extra).

const RADIUS := 6.0
const IMPULSE := 17.0
const FUSE := 1.2
## Por quanto tempo o servidor aceita a velocidade do empurrão.
const GRACE_SECONDS := 2.6
const GRACE_SPEED := 19.0


static func is_impulse(event: Dictionary) -> bool:
	return float(event.get("impulse", 0.0)) > 0.0


static func push_for(center: Vector3, body: Vector3, radius: float = RADIUS, impulse: float = IMPULSE) -> Vector3:
	var offset := body - center
	var distance := offset.length()
	if not offset.is_finite() or distance >= radius: return Vector3.ZERO
	var falloff := 1.0 - 0.5 * distance / radius
	var flat := Vector3(offset.x, 0.0, offset.z)
	# Em cima da granada: empurra para cima e um pouco para frente de quem está.
	var away := flat.normalized() if flat.length() > 0.25 else Vector3.ZERO
	return away * impulse * falloff + Vector3.UP * (6.5 + 4.0 * falloff)
