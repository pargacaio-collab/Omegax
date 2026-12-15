extends SceneTree
## Integração real de cena/controlador/HUD/câmera, sem rede externa.
const Catalog = preload("res://scripts/weapon_catalog.gd")
const Items = preload("res://scripts/item_catalog_011.gd")
var checks := 0
var failures := 0
var session: Node
var game: Node3D
var world: Node3D
var camera_rig: OrbitCamera
var original_order: Array = []
var original_aim_mode: bool = false


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func _initialize() -> void:
	call_deferred("run")


func steps(count: int = 60) -> void:
	for tick in count:
		world._process(1.0 / 60.0)
		camera_rig._process(1.0 / 60.0)
		world._gun._process(1.0 / 60.0)
		world._view_gun._process(1.0 / 60.0)


func run() -> void:
	session = root.get_node("Session")
	set_meta("graphics_quality", "economy")
	set_meta("view_distance", 220.0)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for tick in 5:
		await physics_frame
	await process_frame
	world = game.get("online_world")
	if world == null:
		push_error("Cena não iniciou: verificar erros de compilação acima.")
		quit(1)
		return
	camera_rig = game.camera_rig
	world.set_process(false)
	camera_rig.set_process(false)
	game.player.set_physics_process(false)
	# Esta fixture cobre o arsenal inteiro. No jogo, os quatro slots restantes
	# começam vazios e essas armas precisam ser obtidas através do loot.
	# 0.1.9: o arsenal tem 9 armas, mas o inventário só comporta seis itens;
	# esta fixture continua cobrindo as seis originais (as novas estão em weapons_019).
	var inventory: RefCounted = game.stage_one.authority.inventories[1]
	for id in ["rifle", "smg", "shotgun", "sniper", "heavy", "melee"]:
		if not inventory.has_weapon(id):
			check(bool(inventory.add_item(Items.make_stack(id)).ok), "Fixture concede a arma real para testar: " + str(id))
	game.stage_one._publish_local()
	original_order = world._hud.get_inventory_order()
	original_aim_mode = world._hud.is_aim_toggle_enabled()
	world._hud.set_aim_toggle_enabled(false)
	world._on_aim_mode_changed(false)
	_test_inventory_and_reload()
	_test_views_and_aim()
	_test_melee_and_effects()
	_test_online_guards()
	world._hud.set_inventory(original_order, "rifle")
	world._hud.set_aim_toggle_enabled(original_aim_mode)
	world._leaving = true
	session.leave_room()
	game.queue_free()
	await process_frame
	await create_timer(0.3).timeout
	print("Integração 0.0.5: ", checks - failures, "/", checks, " verificações aprovadas (cena real; sem sockets).")
	quit(1 if failures > 0 else 0)


func _test_inventory_and_reload() -> void:
	check(world._weapon_id == "rifle" and world._ammo == 30, "Solo começa com rifle carregado.")
	check(_stage_order().size() == 6 and _stage_order().has("melee"), "A fixture fornece os seis itens reais ao inventário da HUD.")
	check(world._try_fire() and world._ammo == 29, "Rifle solo dispara e atualiza munição.")
	world.select_weapon("smg")
	check(world._weapon_id == "smg" and world._ammo == 35, "SMG tem carregador próprio.")
	check(world._try_fire() and world._ammo == 34, "SMG dispara com a própria munição.")
	world.request_reload()
	check(world._reloading and is_equal_approx(world._reload_remaining, 2.0), "SMG usa tempo próprio de recarga.")
	world._tick_reload(0.3)
	world.select_weapon("rifle")
	check(world._ammo == 29 and not world._reloading and world._reload_sound_delay < 0.0,
			"Trocar durante recarga cancela ação e preserva munição do rifle.")
	world.select_weapon("smg")
	check(world._ammo == 34 and not world._reloading, "Recarga cancelada da SMG não completa seu carregador.")
	world.request_reload()
	world._tick_reload(2.1)
	check(world._ammo == 35 and not world._reloading and game.stage_one.get_ammo_reserve("smg") == 104,
			"A recarga da SMG retira somente a bala necessária da reserva finita após o prazo.")
	for id in ["shotgun", "sniper", "heavy"]:
		world.select_weapon(id)
		check(world._ammo == int(Catalog.get_weapon(id).capacity), "Cada arma usa o carregador esperado: " + id)
		check(world._try_fire(), "Arma equipada dispara em solo: " + id)
		check(world._ammo == int(Catalog.get_weapon(id).capacity) - 1, "Disparo consome uma unidade do carregador: " + id)
	world.select_weapon("shotgun")
	world._ammo = 1
	check(world._try_fire() and world._ammo == 0 and world._reloading, "Último cartucho da escopeta inicia recarga automática.")
	world._tick_reload(3.1)
	check(world._ammo == 0 and world._reloading, "Recarga da escopeta não termina antes de3.2s.")
	world._tick_reload(0.11)
	check(world._ammo == 6 and not world._reloading, "Escopeta termina recarga lenta com seis cartuchos.")
	world.select_weapon("rifle")
	var before: Array = _stage_order()
	var index: int = before.find("rifle")
	var step: int = 1 if index < before.size() - 1 else -1
	world._hud.move_selected_slot(step)
	var after: Array = _stage_order()
	check(after.find("rifle") == index + step and after.size() == 6, "Botões de inventário reorganizam sem perder armas.")
	check(world._weapon_id == "rifle" and world._ammo == 29, "Reordenar não troca arma nem repõe munição.")
	world.select_weapon("invalid")
	check(world._weapon_id == "rifle", "Arma inexistente não pode ser selecionada.")


func _stage_order() -> Array:
	var order: Array = []
	for stack in game.stage_one.get_slots():
		order.append(str(stack.get("id", "")))
	return order


func _test_views_and_aim() -> void:
	camera_rig.set_first_person(true)
	steps()
	check(world._view_gun.visible and not world._gun.visible and not game.player.mannequin.visible,
			"Primeira pessoa mostra só a arma local de visão.")
	check(world._view_gun.get_parent() == camera_rig.camera, "Arma de visão segue a lente.")
	for id in ["rifle", "smg", "shotgun", "sniper", "heavy"]:
		world.select_weapon(id)
		game.controls._begin_aim(71)
		steps()
		check(absf(camera_rig.camera.fov - float(Catalog.get_weapon(id).aim_fov_fp)) < 0.03,
				"ADS de primeira pessoa usa zoom próprio: " + id)
		check(world._view_gun.get_muzzle_global_position().is_finite(), "Cano de primeira pessoa permanece válido: " + id)
		game.controls._end_touch(71, game.controls._aim_center, false)
		steps()
		check(not camera_rig.is_aiming() and absf(camera_rig.camera.fov - 74.0) < 0.03,
				"Modo segurar libera mira ao soltar: " + id)
	world.select_weapon("sniper")
	world._on_aim_mode_changed(true)
	game.controls._begin_aim(72)
	game.controls._end_touch(72, game.controls._aim_center, false)
	steps()
	check(camera_rig.is_aiming() and absf(camera_rig.camera.fov - 18.0) < 0.03, "Mira automática continua presa após soltar botão.")
	camera_rig.set_first_person(false)
	steps()
	check(camera_rig.is_aiming() and absf(camera_rig.camera.fov - 28.0) < 0.03 and world._gun.visible,
			"Trocar perspectiva preserva ADS e adapta zoom da sniper.")
	game.controls._begin_aim(73)
	game.controls._end_touch(73, game.controls._aim_center, false)
	steps()
	check(not camera_rig.is_aiming(), "Segundo toque libera mira automática.")
	game.controls._begin_aim(74)
	game.controls._end_touch(74, game.controls._aim_center, false)
	world.select_weapon("smg")
	steps()
	check(not game.controls.aim_held and not camera_rig.is_aiming(), "Troca de arma remove mira presa anterior.")
	world._on_aim_mode_changed(false)
	# 0.1.5: plano de corte fixo (OrbitCamera.WORLD_CLIP_FAR) para nuvens/tempestade não serem cortadas;
	# a distância do menu controla só o orçamento de LOD. O contrato é o plano ficar estável.
	check(absf(camera_rig.camera.far - OrbitCamera.WORLD_CLIP_FAR) < 0.01, "Armas e zoom preservam distância de renderização escolhida.")
	check(game.find_children("*", "Camera3D", true, false).size() == 1, "Troca de perspectivas não cria câmera adicional.")


func _test_melee_and_effects() -> void:
	world._fire_clock = 0.0
	var sequence: int = world._sequence
	world.request_melee()
	# Desde a faca da 0.1.6 o corte aparece na hora, mas o golpe (sequência/dano) só é
	# pedido no quadro de contato KnifeMotion.IMPACT (0,13 s).
	world._tick_knife_contact(0.2)
	check(world._weapon_id == "melee" and world._sequence == sequence + 1, "Botão melee equipa e ataca com um toque em solo.")
	check(world._ammo == 0 and not world._reloading and not world._try_fire(), "Melee não utiliza balas nem recarga.")
	world.request_melee()
	world._tick_knife_contact(0.2)
	check(world._sequence == sequence + 1, "Botão melee respeita sua cadência local.")
	world._process(0.8)
	world.request_melee()
	world._tick_knife_contact(0.2)
	check(world._sequence == sequence + 2, "Novo melee fica disponível após cooldown.")
	var effects: Node3D = world._effects
	var node_count: int = effects.get_child_count()
	for index in 100:
		effects.play_shot(Vector3(0, 2, 0), Vector3(0, 2, -10), "heavy", true, Vector3.BACK)
	check(effects.get_child_count() == node_count and node_count == effects.get_pool_size(),
			"Rajada usa pools fixos de efeitos, sem alocar nós ao disparar.")
	check(effects.is_processing(), "Efeitos visuais ativam processamento somente durante ação.")
	effects._process(0.8)
	check(not effects.is_processing(), "Pools deixam de processar após todos os efeitos expirarem.")
	world.select_weapon("rifle")


func _test_online_guards() -> void:
	# Simula apenas entrada/estado já autenticados; não abre transporte nem envia ao servidor.
	session.room_code = "TESTXX"
	session.peer_id = 2
	session.local_weapon_generation = 0
	session.local_weapon_sequence = 102
	session.local_equip_revision = world._equip_request_revision
	session.local_weapon_id = "rifle"
	world._generation = 0
	world._pending_shots.assign([101, 102, 103])
	world._on_weapon_state(28, false, 0.0)
	check(world._ammo == 27 and world._pending_shots.size() == 1, "ACK parcial mantém tiro ainda em trânsito descontado.")
	world._equipment_pending = true
	world._equip_request_revision = 2
	session.local_equip_revision = 1
	world._on_weapon_state(30, false, 0.0)
	check(world._ammo == 27 and world._equipment_pending, "ACK antigo de mesma arma não confirma nova troca A-B-A.")
	session.local_equip_revision = 2
	session.local_weapon_id = "sniper"
	world._on_weapon_state(5, false, 0.0)
	check(world._ammo == 27 and world._equipment_pending, "Estado de outra arma não muda munição nem confirma equipamento.")
	session.local_weapon_id = "rifle"
	session.local_weapon_generation = -1
	world._on_weapon_state(30, false, 0.0)
	check(world._ammo == 27 and world._equipment_pending, "Estado de geração antiga não altera arma nem libera equipamento.")
	session.local_weapon_generation = 0
	world._equipment_pending = false
	world._pending_shots.clear()
	world._reload_pending = true
	world._reloading = true
	world._reload_remaining = 0.01
	world._tick_reload(10.0)
	check(world._reloading and world._ammo == 27, "Relógio local não completa recarga online sem confirmação.")
	world._reload_pending = false
	world._on_weapon_state(30, false, 0.0)
	check(not world._reloading and world._ammo == 30, "Servidor confirma conclusão autoritativa da recarga.")
	world._fire_clock = 0.0
	var sequence: int = world._sequence
	world.request_melee()
	check(world._weapon_id == "melee" and world._melee_queued and world._sequence == sequence,
			"Primeiro toque de melee online aguarda confirmação de equipamento sem perder o ataque.")
	session.local_weapon_id = "melee"
	session.local_equip_revision = world._equip_request_revision
	world._on_weapon_state(0, false, 0.0)
	world._tick_knife_contact(0.2)
	check(not world._melee_queued and world._sequence == sequence + 1,
			"ACK correto executa exatamente um melee que estava aguardando equipamento.")
	world._on_weapon_state(0, false, 0.0)
	check(world._sequence == sequence + 1, "Repetir estado de arma não repete melee já consumido.")
	_test_respawn_equipment_rejection()
	session.room_code = ""
	world._equipment_pending = false


func _test_respawn_equipment_rejection() -> void:
	# Caminho JSON real: o servidor aceita rifle, a troca seguinte fica em trânsito
	# e é recusada devido à morte. A nova geração continua com rifle.
	world.select_weapon("rifle")
	var accepted_revision: int = world._equip_request_revision
	session._apply_weapon({"weapon_id": "rifle", "ammo": 30, "generation": 0,
		"equip_revision": accepted_revision, "sequence": world._sequence, "reloading": false})
	world.select_weapon("smg")
	check(world._weapon_id == "smg" and world._equipment_pending, "Troca de SMG fica pendente enquanto o servidor ainda usa rifle.")
	var serial_before: int = session._equip_request_serial
	var at: Vector3 = game.player.global_position
	var local_state := {"id": 2, "position": [at.x, at.y, at.z], "yaw": 0.0,
		"motion": 0, "health": 0, "alive": false, "generation": 0,
		"respawn_remaining": 2.0, "weapon_id": "rifle", "pitch": 0.0, "aiming": false}
	var dead_packet: Dictionary = JSON.parse_string(JSON.stringify({"type": "snapshot", "states": [local_state]}))
	session._handle_message(dead_packet)
	check(not world._alive and world._ammo == 0 and not world._reloading, "Snapshot JSON de morte cancela estado previsto da arma.")
	local_state.health = 100
	local_state.alive = true
	local_state.generation = 1
	local_state.respawn_remaining = 0.0
	var respawn_packet: Dictionary = JSON.parse_string(JSON.stringify({"type": "snapshot", "states": [local_state]}))
	session._handle_message(respawn_packet)
	game.player.set_physics_process(false)
	check(world._alive and world._generation == 1 and world._weapon_id == "rifle",
		"Nova geração adota arma realmente equipada pelo servidor após troca recusada.")
	check(world._ammo == 30 and not world._equipment_pending and world._stats().capacity == 30,
		"Respawn usa carregador e estatísticas do rifle autoritativo, sem pendência de SMG.")
	check(world._gun.weapon_id == "rifle" and world._view_gun.weapon_id == "rifle"
		and world._hud._selected_weapon == "rifle" and world._hud._ammo_label.text == "30 / 90",
		"Respawn alinha modelos das duas visões, seleção do inventário e HUD com rifle.")
	check(session._equip_request_serial == serial_before, "Correção autoritativa do respawn não envia uma troca extra ao servidor.")
	session._apply_weapon({"weapon_id": "rifle", "ammo": 30, "generation": 1,
		"equip_revision": accepted_revision, "sequence": world._sequence, "reloading": false})
	check(world._ammo == 30 and world._weapon_id == "rifle" and not world._equipment_pending,
		"Estado autoritativo de munição da nova geração confirma rifle sem travar o equipamento.")
	var stale_accepted: bool = session._apply_weapon({"weapon_id": "smg", "ammo": 35, "generation": 0,
		"equip_revision": serial_before, "sequence": world._sequence + 10, "reloading": false})
	check(not stale_accepted and world._weapon_id == "rifle" and world._ammo == 30,
		"ACK atrasado da SMG anterior à morte não restaura arma nem munição da geração antiga.")
	world._hud._hit_time = 0.0
	world._effects.clear()
	var multi_hit := {"type": "shot", "event": {"shooter": 2, "weapon_id": "shotgun", "damage": 0,
		"hits": [{"target": 3, "damage": 0}, {"target": 4, "damage": 20}],
		"origin": [at.x, at.y + 1.35, at.z], "end": [at.x, at.y + 1.35, at.z - 3.0]}}
	session._handle_message(JSON.parse_string(JSON.stringify(multi_hit)))
	check(world._hud._hit_time > 0.0, "Acerto de escopeta confirma dano de qualquer alvo mesmo com primeiro alvo protegido.")
	# Contrato mais novo (water_impacts_008): a confirmação do próprio tiro repete só marcador e
	# números de dano; o impacto visual já foi previsto no disparo local e não é duplicado.
	check(not world._effects.is_processing(), "Dano online confirmado mostra impacto local além do rastro previsto.")
