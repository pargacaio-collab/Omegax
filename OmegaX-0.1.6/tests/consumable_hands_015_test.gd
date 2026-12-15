extends SceneTree
const Hands = preload("res://scripts/consumable_hands_015.gd")
const Items = preload("res://scripts/item_models_011.gd")
const Cosmetics = preload("res://scripts/cosmetic_catalog.gd")
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; push_error(label)
func run() -> void:
	var scene := Node3D.new(); root.add_child(scene)
	var camera := Camera3D.new(); scene.add_child(camera)
	camera.position = Vector3(8, 12, -6); camera.rotation = Vector3(0.3, 1.1, 0)
	var guns_before := SimpleGun._live_count
	for skin in Cosmetics.SKINS:
		for item in ["mini_shield", "big_shield", "medkit"]:
			var prop := Items.create_item(item); scene.add_child(prop)
			var hands := Hands.new(); hands.name = "UseHands"; prop.add_child(hands)
			var bounded := true
			for frame in 61:
				hands.update_view(camera, str(skin.id), item, float(frame) / 60.0, true)
				var in_view := camera.global_transform.affine_inverse() * prop.global_transform
				bounded = bounded and in_view.is_finite() and in_view.origin.length() < 1.0
				for node in hands.find_children("*", "MeshInstance3D", true, false):
					bounded = bounded and node.global_transform.is_finite() and node.global_position.distance_to(camera.global_position) < 1.2
			check(bounded, str(skin.id) + " " + item + ": continuous bounded prop-only view throughout start/use/end")
			check(hands.find_children("*", "AudioStreamPlayer", true, false).is_empty() and SimpleGun._live_count == guns_before, "Use hands create no weapon/audio controller")
			check(not hands.visible and hands.get_child_count() == 0, "First person creates no disconnected hands or forearms")
			if item == "medkit":
				check(not prop.get_node("TreatmentDressing").visible and prop.get_node("StoredDressing").visible, "Prop-only medkit never shows unheld floating gauze")
			else:
				check(prop.has_node("ShieldCap"), "Clean view preserves the animated removable cap")
			hands.update_view(camera, str(skin.id), item, 0.5, false)
			check(not hands.visible, "Third person hides view hands")
			prop.free()
			check(not is_instance_valid(hands), "Cancelling the held item atomically deletes view hands")
	scene.free()
	print("Clean consumable view 0.1.5: ", checks - failures, "/", checks)
	quit(1 if failures else 0)
