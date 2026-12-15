extends RefCounted
## Original tactical knife motion. Time is seconds, never render-frame counts.
## 0.2.1: além dos 3 cortes rápidos, há a estocada forte (HEAVY) e a inspeção
## (INSPECT). Todos os golpes cruzam o plano de contato no seu impact().
const DURATION := 0.44
const IMPACT := 0.13
const ACTIVE_END := 0.23
const VARIANTS := 3
const HEAVY := 3
const INSPECT := 4
const HEAVY_DURATION := 0.78
const HEAVY_IMPACT := 0.26
const HEAVY_ACTIVE_END := 0.36
const INSPECT_DURATION := 2.2

static func duration(variant: int) -> float:
	if variant == HEAVY: return HEAVY_DURATION
	if variant == INSPECT: return INSPECT_DURATION
	return DURATION

static func impact(variant: int) -> float:
	return HEAVY_IMPACT if variant == HEAVY else IMPACT

static func active_end(variant: int) -> float:
	if variant == HEAVY: return HEAVY_ACTIVE_END
	if variant == INSPECT: return -1.0
	return ACTIVE_END

## Variante válida: cortes 0..2, estocada 3, inspeção 4.
static func normalize(variant: int) -> int:
	return variant if variant in [HEAVY, INSPECT] else posmod(variant, VARIANTS)

static func sample(seconds: float, variant: int, first_person: bool) -> Transform3D:
	var scale_factor := 1.0 if first_person else 0.82
	if variant == HEAVY: return _heavy(seconds, scale_factor)
	if variant == INSPECT: return _inspect(seconds, scale_factor)
	var t := clampf(seconds, 0.0, DURATION)
	var windup := smoothstep(0.0, 0.075, t)
	var cut := smoothstep(0.075, IMPACT + 0.045, t)
	var recover := smoothstep(0.215, DURATION, t)
	var position := Vector3.ZERO
	var angles := Vector3.ZERO
	match posmod(variant, VARIANTS):
		0: # Short diagonal forehand: coil, cut across the target, recover.
			position = Vector3(.035,.028,.055) * windup + Vector3(-.155,-.035,-.19) * cut
			angles = Vector3(.22,-.22,-.40) * windup + Vector3(-.52,.80,.86) * cut
		1: # Backhand, with its own shoulder/hip counter-rotation.
			position = Vector3(-.07,.018,.03) * windup + Vector3(.17,-.055,-.165) * cut
			angles = Vector3(.18,.28,.32) * windup + Vector3(-.40,-.90,-.78) * cut
		2: # Compact forward thrust, without a full-arm windmill.
			position = Vector3(.02,-.018,.065) * windup + Vector3(-.025,.03,-.225) * cut
			angles = Vector3(.14,-.13,.05) * windup + Vector3(-.23,.13,-.09) * cut
	return Transform3D(Basis.from_euler(angles * (1.0-recover)), position * ((1.0-recover)*scale_factor))

# Estocada forte: recolhe a faca ao ombro com a ponta para a frente, carrega
# e perfura em linha reta; a recuperação é longa (custo do golpe forte).
static func _heavy(seconds: float, scale_factor: float) -> Transform3D:
	var t := clampf(seconds, 0.0, HEAVY_DURATION)
	var load := smoothstep(0.0, 0.18, t)
	var stab := smoothstep(0.18, HEAVY_IMPACT + 0.03, t)
	var recover := smoothstep(0.42, HEAVY_DURATION, t)
	var position := Vector3(.05,.07,.13) * load + Vector3(-.07,-.07,-.38) * stab
	var angles := Vector3(.55,-.25,-.35) * load + Vector3(-.85,.20,.30) * stab
	return Transform3D(Basis.from_euler(angles * (1.0-recover)), position * ((1.0-recover)*scale_factor))

# Inspeção: levanta a faca, gira a lâmina mostrando os dois lados e volta.
static func _inspect(seconds: float, scale_factor: float) -> Transform3D:
	var t := clampf(seconds, 0.0, INSPECT_DURATION)
	var raise := smoothstep(0.0, 0.35, t) * (1.0 - smoothstep(1.8, INSPECT_DURATION, t))
	var turn := smoothstep(0.45, 1.05, t) - smoothstep(1.15, 1.7, t)
	var flip := sin(clampf((t - 0.3) / 1.4, 0.0, 1.0) * TAU) * 0.25
	var position := Vector3(-.09,.07,-.02) * raise
	var angles := Vector3(.25 * raise, (.6 + turn * 2.2) * raise, (-.35 + flip) * raise)
	return Transform3D(Basis.from_euler(angles), position * scale_factor)

static func torso(seconds: float, variant: int) -> Vector3:
	var total := duration(variant)
	var progress := clampf(seconds / total, 0.0, 1.0)
	var envelope := smoothstep(0.0,.15,progress) * (1.0-smoothstep(.50,1.0,progress))
	if variant == INSPECT: return Vector3(.10, -.06, 0) * envelope
	if variant == HEAVY: return Vector3(-.06, -.16, .03) * envelope
	var side := -1.0 if posmod(variant,VARIANTS) == 1 else 1.0
	return Vector3(-.025, -.11*side, .025*side) * envelope
