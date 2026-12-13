extends SceneTree
## Native OpenGL of main's real HUD. Fixed authority fixtures, not a natural match.
const Profile = preload("res://scripts/profile_009.gd")
const Items = preload("res://scripts/item_catalog_011.gd")
const OUT := "res://docs/validacao-015-p2/hud"
var world: Node3D
var hud: Control
var battle: Node
func _initialize() -> void: call_deferred("run")
func frames(count: int = 3) -> void:
	for _frame in count: await process_frame
func capture(file: String) -> void:
	await frames(4)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT+"/"+file+".png")
	print("HUD_CAPTURE ", file)
func equipment(actor: int) -> void:
	var inventory: RefCounted = battle.authority.inventories[actor]
	inventory.slots = [Items.make_stack("rifle"), Items.make_stack("melee"), Items.make_stack("sniper"), Items.make_stack("mini_shield", 3), Items.make_stack("medkit", 2), Items.make_stack("grenade", 4)]
	inventory.slots[0].rarity = "epic"
	inventory.slots[0].magazine = 19
	inventory.slots[2].magazine = 5
	inventory.selected = 2
	inventory.reserves = {"medium":60,"heavy":22,"light":40,"shells":8,"belt":0}
	var state: Dictionary = battle.registry.get_state(actor)
	state.health = 73
	state.shield = 41
	state.weapon_id = "sniper"
	state.ammo = 5
	state.reload_until = 0.0
	state.protected_until = 0.0
	state.kills = 2
	battle.rules.actors[actor].kills = 2
func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.size = Vector2i(1280,720); root.content_scale_size = root.size
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	set_meta("graphics_quality","economy"); set_meta("grass_quality",0); set_meta("view_distance",120)
	var session := root.get_node("Session")
	session.set_game_mode("battle_royale")
	if not Profile.has_nick(): Profile.create_nick("OmegaPreview")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world); current_scene = world
	var timeout := Time.get_ticks_msec()+90000
	while not is_instance_valid(world.get("battle")) and Time.get_ticks_msec()<timeout: await process_frame
	assert(is_instance_valid(world.get("battle")))
	await frames(3)
	battle = world.battle
	battle.set_process(false); battle.set_physics_process(false)
	world.flight.set_process(false); world.flight.set_physics_process(false)
	battle.rules.phase = "active"
	var at: Vector3 = world.terrain.get_spawn_position()
	var index := 0
	for id in battle.rules.actors:
		var pos := Vector3(at.x+float(index%6)*8,0,at.z+float(index/6)*8)
		pos.y = world.settlements.get_walkable_height(pos.x,pos.z)
		battle.registry.get_state(int(id)).position = pos
		battle.registry.get_state(int(id)).protected_until = 0.0
		battle.rules.actors[id].flight_state = "ground"
		battle.rules.actors[id].velocity = Vector3.ZERO
		index += 1
	world.player.global_position = at
	world.player.set_flight_state("ground",at)
	world.player.set_physics_process(false)
	hud = world.online_world._hud
	equipment(2); equipment(100001)
	battle.rules.actors[100001].nick = "RafaRush"
	battle.rules.actors[100002].nick = "NexusK7"
	battle._publish()
	world.camera_rig.set_first_person(false)
	await frames(15)
	await capture("01-slots-partida-1280")
	hud._set_inventory_open(true)
	await capture("02-inventario-completo-1280")
	hud._set_inventory_open(false)
	battle.eliminate(2,"combat",100001)
	battle._drain_life_events()
	world.spectator._process(1.2)
	world.spectator._publish()
	await frames(20)
	assert(hud._spectator_read_only and hud._observed_actor == 100001)
	await capture("03-espectador-alvo-real-1280")
	battle.eliminate(100002,"combat",100001)
	battle._drain_life_events()
	world.spectator._publish()
	world.match_ui._elimination_notice._elapsed = 0.22
	world.match_ui._elimination_notice.set_process(false)
	world.match_ui._elimination_notice._process(0.0)
	await capture("04-espectador-eliminacao-real-1280")
	root.size = Vector2i(640,360);root.content_scale_size = root.size
	await capture("05-espectador-640")
	var proof := {"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"source":"actual main scene and authority elimination/inventory fixtures","observed_id":hud._observed_actor,"selected":hud._observed_selected,"real_slots":hud._stage_slots,"no_combat_controls":not world.controls.visible,"notification_confirmed_by_authority":true,"mobile_device_test":false}
	var file := FileAccess.open(OUT+"/render.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(proof,"\t"));file.close()
	world.queue_free();await frames(5)
	quit()
