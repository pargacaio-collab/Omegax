extends SceneTree
## Real rigs, physical ground-jump phases, shared clips and per-actor weapon ownership.
const Avatar = preload("res://scripts/skin_avatar.gd")
const Catalog = preload("res://scripts/cosmetic_catalog.gd")
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1; push_error(label)
func tick(actor: SkinAvatar, delta: float) -> void:
	var frames := maxi(1,ceili(delta*60.0))
	for frame in frames:
		actor.animation_player.advance(delta/frames); actor._process(delta/frames)
func rigid(actor: SkinAvatar) -> bool:
	for pose in actor._last_poses:
		if not pose.is_finite() or absf(pose.basis.determinant()-1.0)>0.002: return false
	for side in ["Left","Right"]:
		for pair in [["UpperArm","LowerArm"],["LowerArm","Hand"],["UpperLeg","LowerLeg"],["LowerLeg","Foot"]]:
			var a: int = actor._bone_ids[side+pair[0]]; var b: int = actor._bone_ids[side+pair[1]]
			if absf(actor._last_poses[a].origin.distance_to(actor._last_poses[b].origin)-actor._bone_rests[a].origin.distance_to(actor._bone_rests[b].origin))>0.004: return false
	return true
func make_actor(id: String) -> SkinAvatar:
	var actor := Avatar.new(); actor.set_skin(id); root.add_child(actor); actor.set_process(false)
	actor.animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	return actor
func run() -> void:
	for skin in Catalog.SKINS:
		var actor := make_actor(str(skin.id)); var before := actor.transform
		actor.set_ground_motion(true,0,0); actor.set_motion(0); tick(actor,.2)
		actor.prepare_ground_jump(); tick(actor,1.0/60.0)
		var phases := {actor.get_ground_jump_phase():true}; var stable := true
		actor.set_ground_motion(false,6.8,0); actor.set_motion(3,true)
		for frame in 46:
			var t := float(frame)/60.0
			actor.set_ground_motion(false,6.8-18.0*t,maxf(0,6.8*t-9.0*t*t))
			actor.set_motion(3,true); tick(actor,1.0/60.0)
			phases[actor.get_ground_jump_phase()] = true
			stable = stable and rigid(actor) and actor.transform.is_equal_approx(before)
		actor.set_ground_motion(true,0,0); actor.set_motion(0)
		for frame in 18:
			tick(actor,1.0/60.0); phases[actor.get_ground_jump_phase()] = true
			stable = stable and rigid(actor) and actor.transform.is_equal_approx(before)
		for phase in ["anticipation","takeoff","tuck","apex","fall","contact","recovery","ground"]:
			check(phases.has(phase),str(skin.id)+": physical jump visits "+phase)
		check(stable,str(skin.id)+": every phase preserves rigid limb lengths and avatar root")
		actor.set_preview_pose(true); tick(actor,.2)
		check(rigid(actor),str(skin.id)+": preview pose preserves authored bone lengths and scale")
		actor.free()
	var unarmed := make_actor("kuro"); var armed := make_actor("mr_shadow")
	check(unarmed.animation_player.get_animation_library("") == armed.animation_player.get_animation_library(""),"actors share immutable animation resources")
	var gun := SimpleGun.new(); gun.audio_enabled = false; armed.add_child(gun); gun.set_enabled(true)
	var enabled := true
	for name in unarmed.animation_player.get_animation_list():
		var clip := unarmed.animation_player.get_animation(name)
		for track in clip.get_track_count(): enabled = enabled and clip.track_is_enabled(track)
	check(enabled,"equipping one actor never disables shared animation tracks")
	unarmed.play_emote("festival_011"); tick(unarmed,.5)
	var shoulder: Node3D = unarmed.get_node("Body/RightShoulder"); var old := shoulder.rotation
	var moved := 0.0
	for step in 12:
		tick(unarmed,.1); moved = maxf(moved,shoulder.rotation.distance_to(old))
	check(moved>.01,"an armed peer cannot freeze an unarmed actor's emote")
	gun.set_aiming(true); armed.set_motion(0,false,true)
	for frame in 30:
		armed.animation_player.advance(1.0/60.0); gun._process(1.0/60.0); armed._process(1.0/60.0)
	var wrist: Node3D = armed.get_node("Body/RightShoulder/Elbow/Hand")
	check(armed.get_hand_transform().origin.distance_to(wrist.global_position)<.002 and rigid(armed),"priority-ordered IK owns this actor's final aiming grip")
	gun.set_enabled(false); gun.free(); unarmed.free(); armed.free()
	print("Avatar patch 0.1.5: ",checks-failures,"/",checks); quit(1 if failures else 0)
