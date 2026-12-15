class_name KnifeCombat021
extends RefCounted
## 0.2.1: combate de faca refeito (inspirado no estilo tático, números próprios).
## Mesmos valores em server_backend/knife021.mjs — o servidor decide o dano.
##  • Golpe rápido: 40 de dano; golpes seguidos (combo) 25; pelas costas 90.
##  • Golpe forte: mais lento e curto, 65 de dano; pelas costas 180.
##  • Correr com a faca na mão é um pouco mais rápido.
const LIGHT_DAMAGE := 40
const LIGHT_COMBO_DAMAGE := 25
const LIGHT_BACK_DAMAGE := 90
const LIGHT_INTERVAL := 0.42
const LIGHT_RANGE := 2.25
const COMBO_WINDOW := 1.0
const HEAVY_DAMAGE := 65
const HEAVY_BACK_DAMAGE := 180
const HEAVY_INTERVAL := 1.0
const HEAVY_RANGE := 1.9
## Ângulo das costas: a vítima olha para o mesmo lado do golpe.
const BACK_DOT := 0.5
const RUN_MULTIPLIER := 1.12
const SPRINT_MULTIPLIER := 1.04

static func interval(heavy: bool) -> float:
	return HEAVY_INTERVAL if heavy else LIGHT_INTERVAL

static func reach(heavy: bool) -> float:
	return HEAVY_RANGE if heavy else LIGHT_RANGE

static func damage(heavy: bool, backstab: bool, combo: bool) -> int:
	if heavy: return HEAVY_BACK_DAMAGE if backstab else HEAVY_DAMAGE
	if backstab: return LIGHT_BACK_DAMAGE
	return LIGHT_COMBO_DAMAGE if combo else LIGHT_DAMAGE

## yaw do corpo da vítima (0 = olhando para -Z). Só o plano horizontal conta.
static func is_backstab(attacker: Vector3, victim: Vector3, victim_yaw: float) -> bool:
	var toward := Vector3(victim.x - attacker.x, 0.0, victim.z - attacker.z)
	if toward.length_squared() < 0.0001 or not is_finite(victim_yaw): return false
	var facing := Vector3(-sin(victim_yaw), 0.0, -cos(victim_yaw))
	return facing.dot(toward.normalized()) > BACK_DOT
