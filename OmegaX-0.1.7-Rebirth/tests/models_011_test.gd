extends SceneTree
## Real weighted GLBs, runtime rig integration, secondary motion and animation contracts.
const Avatar = preload("res://scripts/skin_avatar.gd")
const Catalog = preload("res://scripts/cosmetic_catalog.gd")
var _checks := 0
var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)

func _mesh(avatar: Node) -> MeshInstance3D:
	for node in avatar.find_children("*", "MeshInstance3D", true, false):
		if node.skin != null:
			return node
	return null

func _skinned_points(avatar: SkinAvatar, mesh: MeshInstance3D, posed: bool) -> PackedVector3Array:
	var arrays := mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var stride := weights.size() / vertices.size()
	var matrices: Array[Transform3D] = []
	for bind in mesh.skin.get_bind_count():
		var index := avatar._skeleton.find_bone(mesh.skin.get_bind_name(bind))
		matrices.append((avatar._last_poses[index] if posed else avatar._bone_rests[index]) * mesh.skin.get_bind_pose(bind))
	var points := PackedVector3Array()
	points.resize(vertices.size())
	for index in vertices.size():
		var point := Vector3.ZERO
		for influence in stride:
			var slot := index * stride + influence
			if weights[slot] > 0:
				point += (matrices[bones[slot]] * vertices[index]) * weights[slot]
		points[index] = point
	return points

func _finite_poses(avatar: SkinAvatar) -> bool:
	for pose in avatar._last_poses:
		if not pose.is_finite() or absf(pose.basis.determinant()) < 0.01:
			return false
	return true

func _run() -> void:
	# 0.1.7 added void, zero, raven and vex to the original five.
	_check(Catalog.SKINS.size() == 9, "There are exactly nine playable skins.")
	var identifiers := []
	for item in Catalog.SKINS:
		identifiers.append(str(item.id))
	_check(identifiers.has("mr_shadow") and identifiers.has("tuneco") and identifiers.has("martin"), "The three original identities remain available.")
	_check(identifiers.has("kuro") and identifiers.has("maino"), "Kuro and Maino are separate playable entries.")
	for id in identifiers:
		var avatar := Avatar.new()
		avatar.set_skin(id)
		root.add_child(avatar)
		avatar.animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		avatar.set_process(false)
		avatar.animation_player.advance(0)
		avatar._process(0)
		var mesh := _mesh(avatar)
		_check(avatar._skeleton != null and avatar._skeleton.get_bone_count() >= 28, id + ": real humanoid skeleton exists.")
		_check(mesh != null and mesh.skin != null and mesh.mesh.get_surface_count() == 1, id + ": one actual skinned surface replaces rigid limb meshes.")
		if mesh == null:
			avatar.free()
			continue
		var arrays := mesh.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var stride := weights.size() / vertices.size()
		var normalized := true
		var mixed := 0
		for vertex in vertices.size():
			var total := 0.0
			var influences := 0
			for influence in stride:
				var slot := vertex * stride + influence
				normalized = normalized and bones[slot] < mesh.skin.get_bind_count() and weights[slot] >= 0
				total += weights[slot]
				if weights[slot] > 0.01:
					influences += 1
			normalized = normalized and absf(total - 1) < 0.0001
			mixed += 1 if influences > 1 else 0
		_check(normalized and mixed > 100, id + ": normalized real weights blend anatomical joints.")
		var rest := _skinned_points(avatar, mesh, false)
		var bind_error := 0.0
		for vertex in rest.size():
			bind_error = maxf(bind_error, rest[vertex].distance_to(vertices[vertex]))
		_check(bind_error < 0.0001, id + ": inverse bind matrices preserve the authored rest anatomy.")
		avatar.get_node("Body/LeftShoulder/Elbow").rotation.x = 0.9
		avatar._sync_skeleton()
		var bent := _skinned_points(avatar, mesh, true)
		var changed := 0
		for vertex in bent.size():
			if rest[vertex].distance_to(bent[vertex]) > 0.03:
				changed += 1
		_check(changed > 100 and _finite_poses(avatar), id + ": elbow rotation actually deforms weighted vertices.")
		_check(avatar.has_node("Body/LeftShoulder/Elbow/Hand") and avatar.has_node("Body/RightHip/Knee/Foot"), id + ": existing weapon and floor sockets are preserved.")
		avatar.animation_player.play("crouch_idle", 0)
		avatar.animation_player.seek(0.4, true)
		avatar.animation_player.advance(0.3)
		avatar.animation_player.advance(0.0)
		avatar._sync_skeleton()
		var feet_good := true
		for side in ["Left", "Right"]:
			var foot := avatar._skeleton.find_bone(side + "Foot")
			feet_good = feet_good and absf(avatar._last_poses[foot].origin.y - 0.045) < 0.012
		_check(feet_good, id + ": crouch keeps ankle support on the floor.")
		var head_before: Transform3D = avatar._last_poses[avatar._skeleton.find_bone("Head")]
		avatar.set_skin("kuro" if id != "kuro" else "maino")
		var head_after: Transform3D = avatar._last_poses[avatar._skeleton.find_bone("Head")]
		_check(head_after.origin.distance_to(head_before.origin) < 0.001, id + ": switching skin preserves an active crouch pose.")
		avatar.set_skin(id)
		avatar.animation_player.play("idle", 0)
		avatar.animation_player.seek(0, true)
		avatar._process(0)
		for emote in Avatar.EMOTE_IDS:
			avatar.play_emote(emote)
			avatar.animation_player.seek(1.15, true)
			avatar.animation_player.advance(0.3)
			avatar.animation_player.advance(0.0)
			avatar._process(0.0334)
			var animation := avatar.animation_player.get_animation("emote_" + emote)
			var closed := true
			for track in animation.get_track_count():
				var count := animation.track_get_key_count(track)
				if count > 1:
					var first: Variant = animation.track_get_key_value(track, 0)
					var last: Variant = animation.track_get_key_value(track, count - 1)
					if first is Vector3:
						closed = closed and first.distance_to(last) < 0.001
			_check(avatar.emote_id == emote and _finite_poses(avatar) and closed, id + ": original emote is a finite closed loop: " + emote)
		avatar.set_motion(2.0)
		_check(not avatar.is_emoting(), id + ": movement interrupts emotes.")
		avatar.set_motion(0)
		avatar.animation_player.play("idle", 0)
		avatar.animation_player.seek(0, true)
		avatar.play_action("drink", 1.0)
		for _step in 5:
			avatar._process(0.1)
		var bottle_cap: Vector3 = avatar.get_action_item_transform("mini_shield") * Vector3(0, 0.43 * 0.72, 0)
		# Since 0.1.6 third-person consumables keep the ordinary body pose and a
		# closed prop held by the real right hand (no drink-to-mouth clip).
		var hand_at: Vector3 = avatar.get_hand_transform("Right").origin
		var item_at: Vector3 = avatar.get_action_item_transform("mini_shield").origin
		_check(bottle_cap.is_finite() and bottle_cap.y > hand_at.y and item_at.distance_to(hand_at) < 0.3, id + ": consume animation keeps the closed bottle in the actual right hand.")
		avatar.play_action("", 0)
		_check(avatar._action.is_empty() and avatar._action_remaining == 0, id + ": cancellation immediately releases the action controller.")
		var actions_good := true
		for action in ["heal", "hurt", "grenade", "reload", "recoil", "land", "death"]:
			avatar.play_action(action, 0.6)
			avatar._process(0.1)
			actions_good = actions_good and not avatar._action.is_empty() and _finite_poses(avatar)
		_check(actions_good, id + ": combat, consumables, grenade and lifecycle action poses share the rig.")
		avatar.play_action("", 0)
		avatar.set_sliding(true)
		avatar.set_motion(6, false, true, true)
		_check(avatar.animation_player.current_animation == "slide", id + ": slide takes priority over crouch walking.")
		avatar.set_sliding(false)
		avatar.set_motion(6, true)
		for _step in 6:
			avatar._process(0.1)
		avatar.set_motion(6, true)
		_check(avatar.get_ground_jump_phase() == "fall", id + ": physical ground-jump descent transitions to the falling phase.")
		var springs_good := avatar._accessories.size() == (2 if id == "mr_shadow" else 4)
		for record in avatar._accessories:
			var angle: Vector2 = record.angle
			springs_good = springs_good and angle.is_finite() and angle.abs().x <= 0.2201 and angle.abs().y <= 0.2001
		_check(springs_good, id + ": independently damped hair/ears remain bounded in air and actions.")
		var clock := avatar._clock
		avatar.hide()
		avatar._process(0.1)
		_check(avatar._clock == clock, id + ": hidden actors skip secondary simulation.")
		avatar.free()
	_check(Avatar._skin_scenes.size() <= Catalog.SKINS.size() and Avatar._toon_materials.size() == 1, "Mesh and cel material caches stay bounded to the skin collection.")
	await process_frame
	print("Modelos 0.1.1: ", _checks - _failures, "/", _checks, " verificações aprovadas.")
	quit(1 if _failures else 0)
