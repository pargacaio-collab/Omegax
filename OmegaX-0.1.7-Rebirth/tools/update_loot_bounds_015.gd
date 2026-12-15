extends SceneTree
## Rebuild both authority assets after editing closed item or weapon geometry.
## godot --headless --path . --script tools/update_loot_bounds_015.gd
const Weapons = preload("res://scripts/weapon_models_015.gd")
const Models = preload("res://scripts/item_models_011.gd")
const WEAPONS := ["melee", "rifle", "smg", "shotgun", "sniper", "heavy", "dmr", "tactical_shotgun", "compact_smg"]
const ITEMS := ["mini_shield", "big_shield", "medkit", "grenade", "impulse_grenade", "ammo_light", "ammo_medium", "ammo_shells", "ammo_heavy", "ammo_belt"]

func _initialize() -> void:
	var items: Dictionary = {}
	for item: String in WEAPONS + ITEMS:
		var node: Node3D = Weapons.create_weapon(item) if item in WEAPONS else Models.create_item(item)
		var roll := PI * 0.5 if item in WEAPONS else 0.0
		var measured := _measure(node, Transform3D(Basis(Vector3.BACK, roll), Vector3.ZERO))
		node.free()
		if not measured.found:
			push_error("No visible loot mesh: " + item)
			quit(1)
			return
		var bounds: AABB = measured.bounds
		items[item] = {"min": _array(bounds.position), "size": _array(bounds.size), "roll": roll}
	var data := {"version": 1, "source": "WeaponModels015.create_weapon / ItemModels011.create_item; exact visible closed mesh vertices in resting roll; units metres", "items": items}
	var encoded := JSON.stringify(data, "  ") + "\n"
	for path: String in ["res://art/loot_ground_bounds_015.json", "res://server_backend/loot_ground_bounds_015.json"]:
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			push_error("Cannot write loot bounds: " + path)
			quit(1)
			return
		file.store_string(encoded)
		file.close()
	print("Updated both loot authority assets for ", items.size(), " real item models")
	quit()

func _measure(node: Node3D, pose: Transform3D) -> Dictionary:
	var result := {"found": false, "bounds": AABB()}
	if not node.visible: return result
	if node is MeshInstance3D and node.mesh != null:
		for surface in node.mesh.get_surface_count():
			for point: Vector3 in node.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				var vertex := pose * point
				result.bounds = result.bounds.expand(vertex) if result.found else AABB(vertex, Vector3.ZERO)
				result.found = true
	for child in node.get_children():
		if not child is Node3D: continue
		var next := _measure(child, pose * child.transform)
		if not next.found: continue
		result.bounds = result.bounds.merge(next.bounds) if result.found else next.bounds
		result.found = true
	return result

func _array(value: Vector3) -> Array:
	return [value.x, value.y, value.z]
