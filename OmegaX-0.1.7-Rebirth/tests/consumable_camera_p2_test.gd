extends SceneTree
## Geometry-space regression: the drinking bottle must not cross its camera.
const Models = preload("res://scripts/item_models_011.gd")
const Hands = preload("res://scripts/consumable_hands_015.gd")
const SKINS := ["tuneco", "mr_shadow", "martin", "maino", "kuro"]
var checks := 0
var failures := 0

func _initialize() -> void: call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok: failures += 1; push_error(message)

func count_nodes(node: Node) -> int:
	var count := 1
	for child in node.get_children(): count += count_nodes(child)
	return count

func in_front(camera: Camera3D, mesh: MeshInstance3D) -> bool:
	if not mesh.visible: return true
	var to_view := camera.global_transform.affine_inverse()*mesh.global_transform
	for surface in mesh.mesh.get_surface_count():
		var vertices: PackedVector3Array = mesh.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		for vertex in vertices:
			if (to_view*vertex).z > -camera.near: return false
	return true

func run() -> void:
	var scene := Node3D.new(); root.add_child(scene)
	var camera := Camera3D.new(); camera.near = 0.035; scene.add_child(camera)
	camera.position = Vector3(5,8,-3); camera.rotation = Vector3(0.3,1.1,0.1)
	for skin in SKINS:
		for item in ["mini_shield", "big_shield"]:
			var prop := Models.create_item(item); scene.add_child(prop)
			var hands := Hands.new(); prop.add_child(hands)
			hands.update_view(camera,skin,item,0.0,true)
			var initial_count := count_nodes(prop)
			var camera_clear := true
			var reused := true
			for frame in 61:
				var progress := float(frame)/60.0
				hands.update_view(camera,skin,item,progress,true)
				Models.set_consumption_progress(prop,item,progress)
				camera_clear = camera_clear and in_front(camera,prop) and in_front(camera,prop.get_node("ShieldCap"))
				reused = reused and count_nodes(prop) == initial_count
			check(camera_clear,skin+" "+item+": real bottle vertices stay ahead of camera throughout raise/drink/lower")
			check(reused,skin+" "+item+": clean prop animation allocates no extra meshes")
			Models.set_consumption_progress(prop,item,0.13)
			var cap := prop.get_node("ShieldCap")
			check(cap.visible,"The actual cap is visible during unfastening")
			Models.set_consumption_progress(prop,item,0.5)
			check(not cap.visible,"The actual cap is absent while drinking")
			prop.free()
			check(not is_instance_valid(cap) and not is_instance_valid(hands),"Cancel owns the prop, cap and both hands atomically")
			var ground_item := Models.create_item(item)
			check(ground_item.get_node("ShieldCap").visible,"A new loot bottle keeps its own intact cap")
			ground_item.free()
	scene.free()
	print("Consumable camera P2: ",checks-failures,"/",checks)
	quit(1 if failures else 0)
