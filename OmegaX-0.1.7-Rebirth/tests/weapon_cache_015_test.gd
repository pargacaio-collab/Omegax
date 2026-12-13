extends SceneTree
## Detached previews may change equipment after the final live gun released its cache.
const Gun = preload("res://scripts/simple_gun.gd")
const Preview = preload("res://scripts/skin_preview.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, caption: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(caption)

func built(gun: SimpleGun) -> bool:
	var piece := "Blade" if gun.weapon_id == "melee" else "Receiver"
	return gun._model.has_node(piece) and is_instance_valid(gun._muzzle) \
			and not gun.get_weapon_local_bounds().is_empty()

func released(caption: String) -> void:
	check(Gun._live_count == 0 and Gun._shared_meshes.is_empty() \
			and Gun._shared_materials.is_empty() and Gun._shared_view_materials.is_empty() \
			and Gun._shared_sounds.is_empty(), caption)

func run() -> void:
	var gun := Gun.new()
	gun.audio_enabled = false
	root.add_child(gun)
	check(Gun._live_count == 1 and built(gun), "First gun registers and builds real geometry")
	root.remove_child(gun)
	released("Detaching the final gun releases the shared cache")
	gun.set_viewmodel(true)
	check(gun._model.get_node("Receiver").material_override != null, "Detached perspective change restores real materials")
	for id in Gun.WEAPON_IDS:
		gun.set_weapon(id)
		gun.set_skin("martin")
		gun.set_cosmetics("nebula", "circuit")
		check(built(gun), "Detached equipment rebuild remains complete: " + id)
	root.add_child(gun)
	check(Gun._live_count == 1 and built(gun), "Reentering counts an already-ready gun once")
	root.remove_child(gun)
	released("A second exit balances the reentered gun")
	# Reentry must warm the cache even when there was no detached setter call.
	root.add_child(gun)
	check(Gun._live_count == 1 and Gun._shared_meshes.has("rifle") \
			and Gun._shared_sounds.has(gun.weapon_id + "_shot"), "Unchanged reentry restores geometry and sound caches")
	var other := Gun.new()
	other.audio_enabled = false
	root.add_child(other)
	other.set_weapon(gun.weapon_id)
	check(Gun._live_count == 2, "Both live guns register")
	check(gun._model.get_node("Receiver").mesh == other._model.get_node("Receiver").mesh, "Reentered and new guns share the current cached geometry")
	gun.free()
	check(Gun._live_count == 1 and not Gun._shared_meshes.is_empty(), "One exit keeps the surviving gun's cache")
	other.set_weapon("shotgun")
	check(built(other), "The surviving gun still switches weapons")
	other.free()
	released("Freeing the final live gun releases all caches")
	var detached := Gun.new()
	detached.audio_enabled = false
	root.add_child(detached)
	root.remove_child(detached)
	detached.set_weapon("sniper")
	check(built(detached), "Detached setter restores the requested real weapon")
	detached.free()
	released("Freeing a reconfigured detached gun also releases its cache")
	var reparented := Gun.new()
	reparented.audio_enabled = false
	root.add_child(reparented)
	root.remove_child(reparented)
	var mannequin := WhiteMannequin.new()
	mannequin.add_child(reparented)
	root.add_child(mannequin)
	await process_frame
	check(reparented._body == mannequin.get_node("Body") and reparented._arms_owned, "A reused gun binds after its fresh mannequin creates its rig")
	mannequin.free()
	released("The reparented weapon releases its caches with its actor")
	for cycle in 3:
		var preview := Preview.new()
		preview.size = Vector2(480, 360)
		root.add_child(preview)
		for skin in Gun.HAND_PALETTES:
			preview.set_skin(skin)
			for kind in ["skin", "wrap", "melee", "emote", "glider_color", "weapon"]:
				preview.set_equipment(kind, "arctic", "solstice")
				if kind == "weapon":
					for id in Gun.WEAPON_IDS:
						preview.set_weapon(id)
						check(built(preview._gun), "Preview rebuild %d/%s/%s" % [cycle, skin, id])
		await process_frame
		preview.free()
		released("Closing preview cycle %d releases its weapon caches" % cycle)
	print("Weapon cache 0.1.5: ", checks - failures, "/", checks)
	quit(1 if failures else 0)
