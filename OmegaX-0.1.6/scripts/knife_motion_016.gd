extends RefCounted
## Original tactical knife motion. Time is seconds, never render-frame counts.
## All variants cross the contact plane at IMPACT; damage is requested there.
const DURATION := 0.44
const IMPACT := 0.13
const ACTIVE_END := 0.23
const VARIANTS := 3

static func sample(seconds: float, variant: int, first_person: bool) -> Transform3D:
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
	var scale_factor := 1.0 if first_person else 0.82
	return Transform3D(Basis.from_euler(angles * (1.0-recover)), position * ((1.0-recover)*scale_factor))

static func torso(seconds: float, variant: int) -> Vector3:
	var progress := clampf(seconds / DURATION, 0.0, 1.0)
	var envelope := smoothstep(0.0,.15,progress) * (1.0-smoothstep(.50,1.0,progress))
	var side := -1.0 if posmod(variant,VARIANTS) == 1 else 1.0
	return Vector3(-.025, -.11*side, .025*side) * envelope
