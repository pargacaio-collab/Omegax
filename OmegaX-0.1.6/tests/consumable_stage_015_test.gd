extends SceneTree
## Real StageOne inventory use/cancel, real player and real first-person helper.
const Stage = preload("res://scripts/stage_one_011.gd")
const Catalog = preload("res://scripts/item_catalog_011.gd")
const PlayerScene = preload("res://scenes/player.tscn")
const Controls = preload("res://scripts/mobile_controls.gd")
class LocalSession extends Node:
	var game_mode := "zombies"
	func is_in_room() -> bool: return false
class FlatTerrain extends Node3D:
	func get_height(_x: float, _z: float) -> float: return 0.0
	func is_water(_x: float, _z: float) -> bool: return false
class ViewRig extends Node3D:
	var first_person := true
	func is_first_person() -> bool: return first_person
class Combat extends Node:
	var _weapon_id := "rifle"
	var _ammo := 30
	var health := 50
	var shield := 0
	func get_health() -> int: return health
	func get_shield() -> int: return shield
	func apply_stage_vitals(hp: int, armor: int) -> void: health = hp; shield = armor
	func select_weapon(id: String) -> void: _weapon_id = id
	func stop_emote() -> void: pass
class World extends Node3D:
	var player: Node3D
	var controls: Node
	var terrain: Node3D
	var settlements: Node
	var zombie_world: Node
	var camera_rig: Node
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; push_error(label)
func run() -> void:
	var world := World.new(); root.add_child(world)
	world.terrain = FlatTerrain.new(); world.add_child(world.terrain)
	world.controls = Controls.new(); root.add_child(world.controls)
	world.player = PlayerScene.instantiate(); world.add_child(world.player)
	world.player.set_physics_process(false)
	world.player.controls = world.controls
	world.player._crouching = true
	world.player._set_capsule_height(world.player.crouch_height)
	world.player.mannequin.set_motion(0, false, true, false)
	world.player.mannequin.animation_player.advance(0.4)
	var height: float = world.player.get_stance_height()
	var view := ViewRig.new(); world.add_child(view); world.camera_rig = view
	var camera := Camera3D.new(); view.add_child(camera); camera.position.y = 1.0; camera.make_current()
	var online := Combat.new(); world.add_child(online)
	var session := LocalSession.new(); world.add_child(session)
	var stage := Stage.new(); world.add_child(stage); stage.configure(world, session, online); stage.set_process(false)
	var guns_before := SimpleGun._live_count
	for item in ["mini_shield", "big_shield", "medkit"]:
		stage.authority.states[1].health = 50; stage.authority.states[1].shield = 0
		stage.authority.inventories[1].slots[2] = Catalog.make_stack(item, 2)
		stage._publish_local()
		check(stage.use_slot(2), item + ": real inventory starts use")
		var held: Node3D = stage._held_item
		var hands: Node3D = stage._use_hands
		check(is_instance_valid(hands) and hands.get_parent() == held, item + ": actual stage creates helper under held item")
		stage._update_held_item(0.7)
		var in_view: Transform3D = camera.global_transform.affine_inverse() * held.global_transform
		check(not hands.visible and hands.get_child_count() == 0 and held.visible and in_view.origin.z < -camera.near and SimpleGun._live_count == guns_before, item + ": real first-person use shows only the animated prop ahead of the camera")
		var helper_id := hands.get_instance_id()
		stage._publish_local()
		check(stage._use_hands.get_instance_id() == helper_id, item + ": snapshot refresh never rebuilds or restarts hands")
		view.first_person = false; stage._update_held_item(0)
		check(not hands.visible and held.global_transform.is_equal_approx(world.player.mannequin.get_action_item_transform(item)), item + ": switching view restores exact third-person palm attachment")
		view.first_person = true; stage._update_held_item(0.1)
		check(not hands.visible and hands.get_child_count() == 0 and held.visible and stage._use_hands.get_instance_id() == helper_id, item + ": returning to first-person reuses the clean bounded prop presentation")
		stage.cancel_action()
		check(stage._held_item == null and stage._use_hands == null and not stage.is_busy(), item + ": cancel clears actual stage object/action references")
		check(world.player.mannequin._action.is_empty() and not world.player._action_blocked and not world.controls.input_blocked, item + ": cancel restores pose and movement/fire controls")
		check(world.player.is_crouching() and is_equal_approx(world.player.get_stance_height(), height) and int(stage.get_slots()[2].count) == 2, item + ": cancel preserves crouch and inventory stack")
		await create_timer(0.16).timeout
		check(not is_instance_valid(held) and not is_instance_valid(hands), item + ": bounded cancellation lower frees the prop and all first-person hands together")
	view.first_person = false
	stage.authority.states[1].health = 50
	stage.authority.inventories[1].slots[2] = Catalog.make_stack("medkit", 2)
	stage._publish_local()
	check(stage.use_slot(2), "Third-person use starts through the same authority")
	var closed_case: Node3D = stage._held_item
	stage._update_held_item(0.7)
	check(is_zero_approx(closed_case.get_node("MedkitLid").rotation.x) and not closed_case.get_node("TreatmentDressing").visible, "Actual third-person stage keeps the held case closed")
	stage.cancel_action()
	await process_frame
	check(not is_instance_valid(closed_case) and not is_instance_valid(stage._retiring_item), "Third-person cancellation immediately removes the prop without a floating exit")
	world.controls.queue_free(); world.queue_free(); await process_frame
	var audio := root.get_node_or_null("EventAudio014")
	if is_instance_valid(audio): audio.clear()
	await create_timer(0.12).timeout
	print("Consumable stage 0.1.5: ", checks - failures, "/", checks)
	quit(1 if failures else 0)
