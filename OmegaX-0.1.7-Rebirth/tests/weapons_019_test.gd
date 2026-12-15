extends SceneTree
## 0.1.9: 3 armas novas + Granada de Impulso, nas autoridades GDScript, no visual e no som.
const BR = preload("res://network/battle_royale_rules_012.gd")
const Rooms = preload("res://network/room_registry.gd")
const Stage = preload("res://scripts/stage_authority_011.gd")
const Items = preload("res://scripts/item_catalog_011.gd")
const Weapons = preload("res://scripts/weapon_catalog.gd")
const Gun = preload("res://scripts/simple_gun.gd")
const WeaponModels = preload("res://scripts/weapon_models_015.gd")
const ItemModels = preload("res://scripts/item_models_011.gd")
const Audio = preload("res://scripts/audio_catalog_014.gd")
const Impulse = preload("res://scripts/impulse_grenade_019.gd")
const NEW := ["dmr", "tactical_shotgun", "compact_smg"]
var checks := 0
var failures := 0

func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func _part_names(id: String) -> Array:
	Gun._prepare_resources()
	var names: Array = []
	for part in Gun._shared_meshes[id]: names.append(str(part[0]))
	return names

func run() -> void:
	for id in NEW:
		var data := Weapons.get_weapon(id)
		check(Weapons.is_valid(id) and id in Weapons.IDS and data.name != Weapons.get_weapon(Weapons.archetype(id)).name, id + ": no catálogo com nome próprio")
		check(Items.ammo_for_weapon(id) == Items.ammo_for_weapon(Weapons.archetype(id)), id + ": usa a munição da família")
		check(Weapons.damage_at_distance(id, 1.0) == int(data.damage) and Weapons.damage_at_distance(id, float(data.range) + 1.0) == 0, id + ": curva de dano coerente")
		check(Items.WEAPON_WEIGHTS.has(id) and Items.CHEST_WEIGHTS.has(id), id + ": aparece nos baús")
		check(Audio.weapon_stream(id, "shot") != null and Audio.weapon_stream(id, "reload") != null and Audio.weapon_stream(id, "empty") != null and Audio.weapon_stream(id, "equip") != null, id + ": 4 sons próprios")
		var loot: Node3D = WeaponModels.create_weapon(id)
		check(loot.get_child_count() == 1, id + ": modelo de chão")
		loot.free()
	# Números: semiautomática de precisão entre fuzil e sniper; compacta mais rápida que a SMG.
	check(Weapons.WEAPONS.dmr.damage > Weapons.WEAPONS.rifle.damage and Weapons.WEAPONS.dmr.damage < Weapons.WEAPONS.sniper.damage, "Rifle de precisão entre fuzil e sniper")
	check(Weapons.WEAPONS.tactical_shotgun.interval < Weapons.WEAPONS.shotgun.interval and Weapons.WEAPONS.tactical_shotgun.capacity > Weapons.WEAPONS.shotgun.capacity, "Escopeta tática dispara mais rápido e carrega mais")
	check(Weapons.WEAPONS.compact_smg.interval < Weapons.WEAPONS.smg.interval and Weapons.WEAPONS.compact_smg.range < Weapons.WEAPONS.smg.range, "SMG compacta: mais cadência, menos alcance")
	# Silhuetas próprias.
	var dmr := _part_names("dmr")
	check("ScopeTube" in dmr and "BarrelExtension" in dmr and not "FrontSight" in dmr, "Rifle de precisão: luneta e cano longo, sem alça de mira")
	var tactical := _part_names("tactical_shotgun")
	check("Magazine" in tactical and not "ShellTube" in tactical, "Escopeta tática: carregador destacável no lugar do tubo")
	var compact := _part_names("compact_smg")
	check("ForeGrip" in compact and "Suppressor" in compact and not "Stock" in compact, "SMG compacta: sem coronha, com punho frontal")
	var held := Gun.new()
	held.audio_enabled = false
	root.add_child(held)
	for id in NEW:
		held.set_weapon(id)
		check(held.weapon_id == id, id + ": equipa na mão")
	held.queue_free()
	# Granada de Impulso.
	var impulse := Items.get_item("impulse_grenade")
	check(str(impulse.kind) == "grenade" and int(impulse.damage) == 0 and Items.CHEST_WEIGHTS.has("impulse_grenade"), "Granada de Impulso: sem dano e no saque")
	var model := ItemModels.create_item("impulse_grenade")
	check(model.mesh != null, "Granada de Impulso tem modelo")
	model.free()
	var push := Impulse.push_for(Vector3.ZERO, Vector3(3, 0.9, 0))
	check(push.x > 8.0 and push.y > 6.0 and absf(push.z) < 0.001, "Empurra para longe do centro e para cima")
	check(Impulse.push_for(Vector3.ZERO, Vector3(9, 0, 0)) == Vector3.ZERO, "Fora do raio não empurra")
	# Autoridade: lança, explode sem dano e lança o bot.
	var rooms: RefCounted = Rooms.new()
	rooms.configure(func(_x, _z): return 0.0, func(a, b): return a.distance_to(b))
	var room: Dictionary = rooms.create_room(2, 0.0)
	var stage: RefCounted = Stage.new()
	stage.configure(137, "battle_royale", [Vector3(30, 0, 0)], func(_x, _z): return 0.0)
	var rules: RefCounted = BR.new()
	rules.configure(rooms, stage, str(room.code), 137, "normal", {"height": func(_x, _z): return 0.0, "blocked": func(a, b): return a.distance_to(b)})
	rules.start(0.0, [2], 1)
	for id in rules.actors: rules.actors[id].flight_state = "ground"
	var bot := 100001
	rooms.get_state(bot).position = Vector3(2, 0.05, 0)
	rooms.get_state(2).position = Vector3(0, 0.05, 0)
	stage.chests.clear()
	stage.inventories[2].slots[0] = Items.make_stack("grenade", 1)
	stage.inventories[2].slots[1] = Items.make_stack("impulse_grenade", 1)
	stage.inventories[2].selected = 1
	var thrown: Dictionary = stage.action(2, {"type": "throw_grenade", "direction": [0, 0, -1]}, 1.0)
	check(bool(thrown.ok) and stage.inventories[2].find_item("impulse_grenade") < 0 and stage.inventories[2].find_item("grenade") >= 0, "Lança a granada selecionada (impulso), não a comum")
	var events: Array = []
	for step in 20: events.append_array(stage.step(0.1, 1.0 + 0.1 * (step + 1)))
	var blast: Dictionary = {}
	for event in events: if str(event.kind) == "explosion": blast = event
	check(not blast.is_empty() and int(blast.damage) == 0 and float(blast.impulse) > 0.0, "Explode em ~1,2 s com impulso e dano zero")
	var health_before := int(rooms.get_state(2).health)
	var raw: Array = blast.get("position", [0, 0, 0])
	var center := Vector3(float(raw[0]), float(raw[1]), float(raw[2]))
	rooms.get_state(bot).position = Vector3(center.x + 2.0, 0.05, center.z)
	var pushed: int = rules.apply_impulse(center, 6.0, 17.0)
	check(pushed == 1 and str(rules.actors[bot].flight_state) == "fall" and bool(rules.actors[bot].ground_fall) and (rules.actors[bot].velocity as Vector3).x > 5.0, "Bot no raio é lançado numa queda curta")
	check(int(rooms.get_state(2).health) == health_before, "Ninguém perde vida")
	# O servidor aceita o deslocamento rápido só depois do impulso.
	var state: Dictionary = rooms.get_state(2)
	state.position = Vector3(0, 0.05, 0)
	state.last_move = 5.0
	state.move_budget = 0.0
	var fast := Vector3(6.0, 0.05, 0)
	check(not rooms.movement(2, fast, 0.0, 3, int(state.generation), 5.4), "Sem impulso, 6 m em 0,4 s é recusado")
	state.last_move = 5.0
	state.move_budget = 0.0
	rooms.grant_impulse(2, 5.0)
	check(rooms.movement(2, fast, 0.0, 3, int(state.generation), 5.4), "Com impulso, o mesmo deslocamento é aceito")
	rules.cleanup()
	print("weapons_019: %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
