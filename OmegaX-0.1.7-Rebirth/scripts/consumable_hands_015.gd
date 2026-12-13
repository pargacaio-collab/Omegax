class_name ConsumableHands015
extends Node3D
## FP presents only the animated item. TP attaches a closed prop to its ordinary hand.
## This helper never owns input, gameplay timing, inventory or healing.
const Models = preload("res://scripts/item_models_011.gd")
const ITEMS := ["mini_shield", "big_shield", "large_shield", "medkit"]

func update_view(camera: Camera3D, _skin: String, item: String, progress: float, first_person: bool) -> void:
	# Disconnected synthetic arms were worse than the original clean item view.
	# Keep this node as the existing view controller without creating fake limbs.
	visible = false
	if not first_person or not is_instance_valid(camera) or item not in ITEMS: return
	var phase := clampf(progress, 0.0, 1.0)
	var handling := smoothstep(0.0, 0.13, phase) * (1.0 - smoothstep(0.91, 1.0, phase))
	var item_rotation: Vector3
	var item_at: Vector3
	var choreography: Dictionary
	if item == "medkit":
		item_rotation = Vector3(-0.30, PI + 0.08, -0.035)
		item_at = Vector3(-0.025, -0.61, -0.70).lerp(Vector3(-0.025, -0.28, -0.68), handling)
		choreography = Models.medkit_choreography(phase)
	else:
		choreography = Models.shield_choreography(item, phase)
		var drinking: float = choreography.drinking
		var size := 0.72 if item == "mini_shield" else 1.0
		var sip := sin(maxf(0.0, phase - 0.35) * TAU * (2.2 if item == "mini_shield" else 4.2)) * 0.022 * drinking
		var tilt := lerpf(-0.08, -0.90 if item == "mini_shield" else -1.02, drinking) + sip
		item_rotation = Vector3(tilt, PI - 0.06, -0.025 * drinking)
		var mouth := Vector3(0.035, -0.08, -0.17)
		var drinking_origin := mouth - Basis.from_euler(item_rotation) * Vector3(0, 0.4215 * size, 0)
		var holding := Vector3(0.18, -0.58, -0.66).lerp(Vector3(0.15, -0.45, -0.57), handling)
		item_at = holding.lerp(drinking_origin, drinking)
	var in_view := Transform3D(Basis.from_euler(item_rotation), item_at)
	(get_parent() as Node3D).global_transform = camera.global_transform * in_view
	top_level = true
	global_transform = camera.global_transform
	# An unheld floating gauze prop would repeat the disconnected-hand problem.
	# FP keeps the dressing stored; TP also uses a closed, held prop.
	choreography["fp_prop_only"] = true
	Models.set_consumption_progress(get_parent(), item, phase, choreography)
