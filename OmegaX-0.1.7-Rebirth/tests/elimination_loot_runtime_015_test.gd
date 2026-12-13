extends SceneTree
const Authority = preload("res://scripts/stage_authority_011.gd")
const Presentation = preload("res://scripts/loot_world_011.gd")
const Catalog = preload("res://scripts/item_catalog_011.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, caption: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(caption)

func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var viewer := Node3D.new()
	world.add_child(viewer)
	var presentation := Presentation.new()
	world.add_child(presentation)
	presentation.configure(null, viewer)
	presentation.set_process(false)
	var authority := Authority.new()
	authority.configure(15015,"battle_royale",[Vector3.ZERO],func(_x,_z): return 0.0)
	authority.ensure_player(3,{"alive":false,"position":Vector3(0,80,0)})
	authority.inventories[3].slots[0] = {"id":"rifle","count":1,"magazine":5,"rarity":"legendary"}
	authority.on_player_eliminated(3,0,10,"runtime")
	var state: Dictionary = authority.snapshot(3)
	presentation.apply_state(state)
	check(presentation._drops.size() == 1 and presentation._moving_drops.size() == 1, "Authoritative snapshot creates a real model with a bounded launch")
	var id: int = authority.drops.keys()[0]
	var model: Node3D = presentation._drops[id]
	check(model.name == "LootWeapon_rifle" and model.has_node("WeaponSurface"), "Ground weapon uses the shared equipped weapon geometry")
	var mesh: MeshInstance3D = model.get_node("WeaponSurface")
	check(mesh.mesh.get_surface_count() > 0 and model.get_child_count() == 1, "Ground geometry is a single static batch without controllers or audio")
	presentation._process(2.0)
	var midair: Vector3 = model.position
	check(midair.y > 10 and midair.y < 80, "Client reconstructs gravity from the authoritative launch fields")
	# Final match state can repeat while authoritative gameplay stepping stops.
	presentation.apply_state(state)
	presentation._process(3.0)
	check(presentation._moving_drops.is_empty(), "Repeated final snapshots cannot rewind the falling item indefinitely")
	var rest: Transform3D = model.transform
	check(is_equal_approx((model.transform * mesh.mesh.get_aabb()).position.y, 0.025), "Actual rotated weapon mesh rests on the final surface rather than its grip origin")
	presentation._process(10.0)
	check(model.transform == rest, "Resting drop transforms stop updating instead of spinning forever")
	var reconnect := Presentation.new()
	world.add_child(reconnect)
	reconnect.configure(null,viewer)
	reconnect.set_process(false)
	reconnect.apply_state(authority.snapshot(3,30))
	check(reconnect._moving_drops.is_empty() and reconnect._drops[id].transform == rest, "Late join or reconnect reconstructs the identical resting item from one snapshot")
	authority.ensure_player(4,{"alive":true,"position":authority.drops[id].position})
	check(authority.action(4,{"type":"pickup","id":id},31).ok, "The displayed model belongs to a functional authoritative pickup")
	reconnect.apply_state(authority.snapshot(4,31))
	check(reconnect._drops.is_empty() and reconnect._drop_data.is_empty(), "Next authoritative state removes a collected model even when pickup events were lost")
	var crowd := Authority.new()
	crowd.configure(15016,"battle_royale",[Vector3.ZERO],func(_x,_z): return 0.0)
	var weapon_ids := ["melee","rifle","smg","shotgun","sniper","heavy"]
	for actor in range(1,33):
		crowd.ensure_player(actor,{"alive":false,"position":Vector3(float(actor%6),0,float(actor/6))})
		for index in 6: crowd.inventories[actor].slots[index] = Catalog.make_stack(weapon_ids[index])
		crowd.inventories[actor].reserves = {"light":17,"medium":29,"shells":11,"heavy":7,"belt":41}
		crowd.on_player_eliminated(actor,0,10)
	reconnect.apply_state(crowd.snapshot(1,20))
	check(crowd.drops.size() == 352 and reconnect._drops.size() == 352, "A full 32-player elimination retains every one of 352 functional world items")
	check(reconnect._glows.multimesh.visible_instance_count == Presentation.MAX_DROPS and reconnect._moving_drops.is_empty(), "Rarity batch stays within its 128-instance bounds while every resting item remains visible")
	var retained: Transform3D = reconnect._drops[352].transform
	reconnect._process(30)
	check(reconnect._drops[352].transform == retained, "Items beyond the rarity effect budget also remain static and functional")
	world.queue_free()
	await process_frame
	print("Elimination loot runtime 0.1.5: %d/%d passed" % [checks-failures,checks])
	quit(0 if failures == 0 else 1)
