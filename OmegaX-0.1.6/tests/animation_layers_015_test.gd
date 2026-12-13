extends SceneTree
## Actual weighted rigs: stance + consume, rigid limbs, interruption and flight ownership.
const Avatar = preload("res://scripts/skin_avatar.gd")
const Catalog = preload("res://scripts/cosmetic_catalog.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func step(avatar: SkinAvatar, seconds: float) -> void:
	for _frame in ceili(seconds * 60.0):
		avatar.animation_player.advance(1.0 / 60.0)
		avatar._process(1.0 / 60.0)

func bone(avatar: SkinAvatar, name: String) -> Transform3D:
	return avatar._last_poses[avatar._skeleton.find_bone(name)]

func rigid(avatar: SkinAvatar) -> bool:
	for pose in avatar._last_poses:
		if not pose.is_finite() or absf(pose.basis.determinant() - 1.0) > 0.002:
			return false
		if pose.basis.get_scale().distance_to(Vector3.ONE) > 0.002:
			return false
	for side in ["Left", "Right"]:
		for pair in [["UpperArm", "LowerArm"], ["LowerArm", "Hand"], ["UpperLeg", "LowerLeg"], ["LowerLeg", "Foot"]]:
			var first := avatar._skeleton.find_bone(side + pair[0])
			var second := avatar._skeleton.find_bone(side + pair[1])
			var original := avatar._bone_rests[first].origin.distance_to(avatar._bone_rests[second].origin)
			if absf(avatar._last_poses[first].origin.distance_to(avatar._last_poses[second].origin) - original) > 0.006:
				return false
	return true

func run() -> void:
	for skin in Catalog.SKINS:
		var holder := Node3D.new()
		root.add_child(holder)
		holder.position = Vector3(5, 12, -8)
		var avatar := Avatar.new()
		avatar.set_skin(str(skin.id))
		holder.add_child(avatar)
		avatar.set_process(false)
		avatar.animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		avatar.set_motion(0.0, false, true, false)
		step(avatar, 0.5)
		var crouch_body: Transform3D = avatar.get_node("Body").transform
		var lower := {}
		for name in ["Hips", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot"]:
			lower[name] = bone(avatar, name)
		for action in ["mini_shield", "large_shield", "medkit"]:
			avatar.play_action(action, 3.0)
			var stable := true
			for _frame in 100:
				step(avatar, 1.0 / 60.0)
				stable = stable and rigid(avatar)
				for name in lower:
					stable = stable and bone(avatar, name).origin.distance_to(lower[name].origin) < 0.002
			check(stable, str(skin.id) + ": crouch + " + action + " preserves every limb length and planted lower body")
			if action != "medkit":
				# Authored face landmarks from build_skins_015 / rabbit_head;
				# the old generic point was above the lips and outside the face.
				var lips := {"mr_shadow":Vector3(0,-0.107,-0.114), "tuneco":Vector3(0,-0.081,-0.063),
					"martin":Vector3(0,-0.081,-0.060), "kuro":Vector3(0,-0.079,-0.057), "maino":Vector3(0,-0.079,-0.058)}
				var head_index := avatar._skeleton.find_bone("Head")
				var head_rest: Transform3D = avatar._bone_rests[head_index]
				var mouth: Vector3 = avatar._skeleton.global_transform * (bone(avatar,"Head") * head_rest.affine_inverse() * (head_rest.origin + lips[str(skin.id)]))
				var item := "mini_shield" if action == "mini_shield" else "big_shield"
				var neck := avatar.get_action_item_transform(item) * Vector3(0, 0.4215 * (0.72 if item == "mini_shield" else 1.0), 0)
				check(neck.distance_to(mouth) < 0.015, str(skin.id) + ": open bottle neck reaches the authored crouched lips")
			avatar.play_action("", 0.0)
			check(avatar._action.is_empty() and avatar._action_remaining == 0.0, str(skin.id) + ": cancellation releases action immediately")
			step(avatar, 0.35)
			check(avatar.get_node("Body").transform.is_equal_approx(crouch_body) and rigid(avatar), str(skin.id) + ": cancel restores crouch without body scale or rotation changes")
		# Real gun IK runs before the compositor, as it does during gameplay.
		# An upper-body action must replace it once without stretching the rig,
		# and cancelling must hand the wrists back to the current gun grip.
		var gun := SimpleGun.new()
		gun.name = "Gun"
		gun.audio_enabled = false
		avatar.add_child(gun)
		gun.set_enabled(true)
		gun.set_aiming(true)
		gun.set_aim_pitch(0.45)
		for action in ["mini_shield", "large_shield", "medkit"]:
			avatar.play_action(action, 2.0)
			var stable := true
			for frame in 60:
				avatar.animation_player.advance(1.0 / 60.0)
				gun._process(1.0 / 60.0)
				avatar._process(1.0 / 60.0)
				stable = stable and rigid(avatar)
			check(stable, str(skin.id) + ": armed crouch + " + action + " has one rigid final arm pose")
			avatar.play_action("", 0)
			gun._update_pose()
			avatar._sync_skeleton()
			var proxy := avatar.get_node("Body/RightShoulder/Elbow/Hand") as Node3D
			check(avatar.get_hand_transform("Right").origin.distance_to(proxy.global_position) < 0.002, str(skin.id) + ": cancel restores the current aiming grip")
		gun.set_enabled(false)
		gun.free()
		avatar.set_motion(0.0)
		step(avatar, 0.35)
		var fingerprints := {}
		for id in Avatar.EMOTE_IDS:
			avatar.play_emote(id)
			check(avatar._emote_phase == "enter", str(skin.id) + ": emote has entrance " + id)
			step(avatar, 0.5)
			check(avatar._emote_phase == "loop" and avatar.animation_player.current_animation == "emote_" + id, str(skin.id) + ": entrance transitions to loop " + id)
			var clip := avatar.animation_player.get_animation("emote_" + id)
			var signature := ""
			for path in ["Body:position", "Body:rotation", "Body/LeftShoulder:rotation", "Body/RightHip:rotation"]:
				var track := clip.find_track(NodePath(path), Animation.TYPE_VALUE)
				signature += str(clip.track_get_key_value(track, 22))
			fingerprints[signature] = true
			for quarter in 4:
				step(avatar, clip.length * 0.25)
				check(rigid(avatar), str(skin.id) + ": emote stays rigid " + id)
			avatar.stop_emote()
			check(avatar._emote_phase == "exit", str(skin.id) + ": emote has exit " + id)
			step(avatar, 0.4)
		check(fingerprints.size() == 8, str(skin.id) + ": all eight choreographies have distinct core and limb motion")
		avatar.play_emote("festival_011")
		step(avatar, 0.3)
		avatar.set_motion(2.2)
		check(not avatar.is_emoting() and avatar.animation_player.current_animation == "walk", str(skin.id) + ": movement interrupts emote")
		avatar.animation_player.advance(0.25)
		var phase := avatar.animation_player.current_animation_position
		for _frame in 10:
			avatar.set_motion(2.2)
		check(is_equal_approx(avatar.animation_player.current_animation_position, phase), str(skin.id) + ": repeated locomotion input never restarts the clip")
		for direction in [Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
			avatar.set_motion_direction(direction * 2.2)
			avatar.set_motion(2.2)
			avatar.animation_player.advance(0.18)
			phase = avatar.animation_player.current_animation_position
			avatar.set_motion(2.2)
			check(is_equal_approx(avatar.animation_player.current_animation_position, phase), str(skin.id) + ": directional locomotion preserves phase")
		avatar.play_emote("robot_011")
		avatar.play_action("mini_shield", 2.0)
		check(not avatar.is_emoting() and avatar._action == "mini_shield", str(skin.id) + ": action interrupts emote")
		var world_before := holder.global_transform
		var avatar_before := avatar.transform
		for state in ["fall", "glide", "fall", "glide"]:
			avatar.set_air_pose(state)
			avatar.set_motion(0.0, true)
			step(avatar, 0.8)
			check(rigid(avatar) and holder.global_transform.is_equal_approx(world_before) and avatar.transform.is_equal_approx(avatar_before), str(skin.id) + ": " + state + " changes visual bones without physics/root motion")
			check(avatar._action.is_empty() and not avatar.is_emoting(), str(skin.id) + ": flight clears conflicting actions")
		avatar.set_air_pose("")
		holder.free()
	print("Animation layers 0.1.5: ", checks - failures, "/", checks)
	quit(1 if failures else 0)
