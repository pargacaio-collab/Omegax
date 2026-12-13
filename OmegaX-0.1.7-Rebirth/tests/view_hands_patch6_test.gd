extends SceneTree
const Gun = preload("res://scripts/simple_gun.gd")
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
 checks += 1
 if not ok: failures += 1; push_error(label)
func run() -> void:
 root.size = Vector2i(1280,720)
 var world := Node3D.new(); root.add_child(world)
 var camera := Camera3D.new(); camera.fov = 75; camera.near = .025; world.add_child(camera); camera.make_current()
 var gun := Gun.new(); camera.add_child(gun); gun.set_viewmodel(true); gun.audio_enabled = false
 for skin in Gun.HAND_PALETTES:
  gun.set_skin(skin)
  for weapon in Gun.WEAPON_IDS:
   gun.set_weapon(weapon)
   for side in ["Right", "Left"]:
    var hand: MeshInstance3D = gun._hands.get_node(side+"Hand")
    var forearm: MeshInstance3D = gun._hands.get_node(side+"Forearm")
    var label: String = skin+"/"+weapon+"/"+side
    check(hand.get_node("Wrist") != null and hand.has_node("Finger0A") and hand.has_node("Finger0B") and hand.has_node("Finger1A") and hand.has_node("Finger1B") and hand.has_node("Finger2A") and hand.has_node("Finger2B") and hand.has_node("Finger3A") and hand.has_node("Finger3B"), label+": palm, wrist and four articulated fingers")
    check(hand.has_node("ThumbA") and hand.has_node("ThumbB"), label+": separate bent thumb")
    check(forearm.mesh.get_aabb().size.x >= .125 and forearm.mesh.get_aabb().size.z >= .105, label+": anatomical forearm muscle width")
    var wrist: Vector3 = hand.position + gun._view_wrist_offset(side)
    var forearm_end: Vector3 = forearm.transform * Vector3(0, -.17, 0)
    check(wrist.distance_to(forearm_end) < .001, label+": tapered wrist meets palm heel")
    check((hand.material_override as StandardMaterial3D).albedo_color.is_equal_approx(Gun.HAND_PALETTES[skin].hand), label+": skin hand colour")
    check((forearm.material_override as StandardMaterial3D).albedo_color.is_equal_approx(Gun.HAND_PALETTES[skin].arm), label+": skin sleeve colour")
    check(hand.visible == (side == "Right" or weapon != "melee"), label+": melee hides support hand")
    for aim in [false, true]:
     gun.set_aiming(aim)
     for i in 50: gun._process(1.0/60.0)
     var bounds: AABB = gun._model.transform * (forearm.transform * forearm.mesh.get_aabb())
     # A faca esconde o braço de apoio; só um braço visível pode cobrir o retículo.
     check(not (forearm.visible and hand.visible) or bounds.end.y < -.16, label+": arm leaves reticle clear in hip/ADS")
    gun.set_reload_progress(.5)
    check((forearm.transform * Vector3(0,-.17,0)).distance_to(hand.position+gun._view_wrist_offset(side)) < .001, label+": reload preserves wrist attachment")
    gun.set_reload_progress(0)
   gun.set_aiming(false)
   for i in 50: gun._process(1.0/60.0)
   for side in ["Right", "Left"]:
    var visible_hand: MeshInstance3D = gun._hands.get_node(side+"Hand")
    if visible_hand.visible:
     check(camera.is_position_in_frustum(visible_hand.to_global(visible_hand.mesh.get_aabb().get_center())), skin+"/"+weapon+"/"+side+": palm is visible in the gameplay frame")
   var right: MeshInstance3D = gun._hands.get_node("RightHand")
   check(right.mesh.get_aabb().position.x > .025, skin+"/"+weapon+": palm outside solid grip, fingers curl around it")
   var left: MeshInstance3D = gun._hands.get_node("LeftHand")
   check(left.get_node("Finger0A").position.x > left.mesh.get_aabb().get_center().x, skin+"/"+weapon+": support fingers wrap from underside toward opposite rail")
 var other := Gun.new(); world.add_child(other); other.set_skin("tuneco")
 var original: Material = other._hands.get_node("RightForearm").material_override
 gun.set_skin("maino")
 check((original as StandardMaterial3D).albedo_color.is_equal_approx(Gun.HAND_PALETTES.tuneco.arm), "instance colour isolation")
 world.queue_free(); await process_frame
 print("PATCH6_HANDS ", checks-failures, "/", checks)
 quit(1 if failures else 0)
