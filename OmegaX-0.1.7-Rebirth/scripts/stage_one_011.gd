class_name StageOne011
extends Node
## Conecta os sistemas existentes ao domínio da Etapa 1. Solo usa a mesma
## autoridade do host; em salas, apenas snapshots do servidor alteram itens.

signal inventory_changed(slots: Array)
signal world_event(data: Dictionary)
signal vitals_changed(health: int, shield: int)
signal action_changed(info: Dictionary)
signal interaction_changed(info: Dictionary)

const Impulse = preload("res://scripts/impulse_grenade_019.gd")
const Authority = preload("res://scripts/stage_authority_011.gd")
const Catalog = preload("res://scripts/item_catalog_011.gd")
const Models = preload("res://scripts/item_models_011.gd")
const UseHands = preload("res://scripts/consumable_hands_015.gd")
const Presentation = preload("res://scripts/loot_world_011.gd")
const LootLayout = preload("res://scripts/loot_layout_012.gd")
const Settings = preload("res://scripts/user_settings.gd")
const AUTO_AMMO_RANGE := 1.8
const AUTO_AMMO_INTERVAL := 0.20
const GRENADE_IDS := ["grenade", "impulse_grenade"]
const HealLoop = preload("res://scripts/heal_loop_022.gd")
var authority: RefCounted
var presentation: Node3D
var _world: Node3D
var _session: Node
var _online: Node
var _player: Node3D
var _controls: Node
var _networked := false
var _actor_id := 1
var _external_battle: Node
var _state: Dictionary = {}
var _local_player_state: Dictionary = {}
var _elapsed := 0.0
var _refresh_clock := 0.0
var _nearest: Dictionary = {}
var _last_inventory_hash := -1
var _last_vitals := Vector2i(-1,-1)
var _last_action_item := ""
var _last_action_key := ""
var _held_item: Node3D
var _use_hands: Node3D
var _retiring_item: Node3D
var _retiring_hands: Node3D
var _retire_tween: Tween
var _retire_info: Dictionary = {}
var _action_visual_duration := 1.0
var _action_visual_elapsed := 0.0
var _transient_left := 0.0
var _notice := ""
var _notice_until := 0.0
# Última granada que o jogador segurou: o botão GRANADA lança esse tipo.
var _grenade_choice := ""
var _last_interaction_hash := -1
var _switching_slot := false
# 0.2.2: troca prevista enquanto a autoridade (servidor/anfitrião) ainda não
# respondeu. Snapshots antigos, que chegam depois do toque mas foram feitos antes
# dele, não podem desfazer a troca (antes a arma "voltava" e parecia não trocar).
var _pending_select := {}
var _external_key: Array = []
var _world_published_at := -INF
const WORLD_REFRESH_SECONDS := 0.3
const PENDING_SELECT_SECONDS := 1.5
var _published_revision := -1
var _auto_ammo_clock := 0.0
var _auto_ammo_pending: Dictionary = {}
var _auto_ammo_retry_at := 0.0
var _state_received_at := 0.0


func configure(world: Node3D, session: Node, online_world: Node) -> void:
	_world = world
	_session = session
	_online = online_world
	_player = world.get("player")
	_controls = world.get("controls")
	_networked = session != null and bool(session.is_in_room())
	presentation = Presentation.new()
	_world.add_child(presentation)
	presentation.configure(world.get("terrain"), _player)
	var points := _chest_points()
	var generator := RandomNumberGenerator.new()
	generator.randomize()
	var match_seed := generator.randi_range(1,2147483646)
	if _networked:
		if session.has_signal("stage_state_received"):
			session.stage_state_received.connect(_on_stage_state)
		if session.has_signal("stage_event_received"):
			session.stage_event_received.connect(_on_stage_event)
		if session.has_method("configure_stage_world"):
			session.configure_stage_world(match_seed, points)
		if session.has_method("get_stage_state"):
			_on_stage_state(session.get_stage_state())
	else:
		authority = Authority.new()
		authority.configure(match_seed, str(session.game_mode) if session != null else "explore", points, _height, _world_collision)
		authority.configure_drop_surface(_drop_surface_valid)
		_local_player_state = {"position":_player.global_position,"health":int(_online.get_health()) if _online.has_method("get_health") else 100,
			"shield":int(_online.get_shield()) if _online.has_method("get_shield") else 0,"alive":true,"damage_revision":0}
		authority.ensure_player(_actor_id,_local_player_state)
		_publish_local()
	set_process(true)


func bind_external_battle(controller: Node, registry: RefCounted, stage: RefCounted, actor_id: int = 2) -> void:
	_external_battle = controller
	_actor_id = actor_id
	authority = stage
	_local_player_state = registry.get_state(actor_id)
	_last_inventory_hash = -1
	_last_vitals = Vector2i(-1,-1)
	_publish_local()


func publish_external_state(periodic := false) -> void:
	# 0.2.7: a partida solo chamava isto 10 vezes por segundo e refazia o estado
	# de todos os baús e itens do chão mesmo sem mudança (~2 ms no PC, ~10 ms no
	# celular, a cada 0,1 s). Só republica quando algo do jogador ou do mundo mudou;
	# usos e granadas em andamento continuam atualizando sempre.
	if authority != null and authority.actions.is_empty() and authority.grenades.is_empty():
		var key := _external_state_key()
		if key == _external_key: return
		# Só o mundo mudou (bots pegando itens/abrindo baús longe): basta 0,3 s.
		# O que é do jogador (vida, escudo, inventário, seleção) segue na hora.
		if periodic and _external_key.size() == key.size() and key.slice(1) == _external_key.slice(1) \
				and _elapsed - _world_published_at < WORLD_REFRESH_SECONDS:
			return
		_external_key = key
	else:
		_external_key = []
	_world_published_at = _elapsed
	_publish_local()


func _external_state_key() -> Array:
	var inventory: RefCounted = authority.inventories.get(_actor_id)
	var player: Dictionary = authority.states.get(_actor_id, {})
	if inventory == null: return [int(authority.revision)]
	return [int(authority.revision), int(player.get("health", 100)), int(player.get("shield", 0)), bool(player.get("alive", true)),
		int(inventory.selected), hash(inventory.slots), hash(inventory.reserves)]


func get_slots() -> Array:
	if authority != null: return authority.inventories[_actor_id].snapshot()
	return (_state.get("inventory",[]) as Array).duplicate(true)


func get_selected_slot() -> int:
	return int(_state.get("selected",1))


func get_selected_item_id() -> String:
	var slots: Array = authority.inventories[_actor_id].slots if authority != null else _state.get("inventory",[])
	var selected := get_selected_slot()
	return str(slots[selected].get("id","")) if selected >= 0 and selected < slots.size() else ""


func select_slot(index: int) -> bool:
	var slots := get_slots()
	if index < 0 or index >= slots.size() or (slots[index] as Dictionary).is_empty(): return false
	record_magazine(str(_online.get("_weapon_id")),int(_online.get("_ammo")))
	if not _request({"type":"select","slot":index}): return false
	# A seleção visual é prevista, sem conceder posse ou munição. O servidor
	# valida a propriedade antes do tiro e corrige o próximo snapshot.
	_state.selected = index
	_pending_select = {"slot": index, "id": str(slots[index].get("id","")), "until": _elapsed + PENDING_SELECT_SECONDS}
	var id := str(slots[index].get("id",""))
	if id in GRENADE_IDS: _grenade_choice = id
	if Catalog.is_weapon(id) and _online.has_method("select_weapon"):
		_switching_slot = true
		_online.select_weapon(id)
		_switching_slot = false
	inventory_changed.emit(get_slots())
	return true


func is_switching_slot() -> bool:
	return _switching_slot


func use_slot(index: int = -1) -> bool:
	if index < 0: index = get_selected_slot()
	var slots := get_slots()
	if index < 0 or index >= slots.size() or (slots[index] as Dictionary).is_empty(): return false
	var id := str(slots[index].get("id",""))
	if id in GRENADE_IDS:
		_grenade_choice = id
		return throw_grenade(id)
	if Catalog.is_weapon(id): return select_slot(index)
	return _request({"type":"use","slot":index})


func move_slot(from: int, to: int) -> bool:
	return _request({"type":"move","from":from,"to":to})


func drop_slot(index: int) -> bool:
	return _request({"type":"drop","slot":index})


func interact_nearest() -> bool:
	_detect_interaction()
	if _nearest.is_empty(): return false
	if str(_nearest.kind) == "chest": return _request({"type":"open_chest","id":int(_nearest.id)})
	return _request({"type":"pickup","id":int(_nearest.id)})


func replace_with_nearest(slot: int) -> bool:
	_detect_interaction()
	return _request({"type":"pickup","id":int(_nearest.id),"slot":slot}) if str(_nearest.get("kind","")) == "drop" else false


## Tipo que o botão GRANADA lança agora: a granada na mão, senão a última
## escolhida, senão a primeira disponível (comum antes da de impulso).
func grenade_choice() -> String:
	var slots := get_slots()
	var selected := get_selected_slot()
	if selected >= 0 and selected < slots.size():
		var held := str((slots[selected] as Dictionary).get("id",""))
		if held in GRENADE_IDS and int((slots[selected] as Dictionary).get("count",0)) > 0: return held
	var available: Array = []
	for item in slots:
		var id := str((item as Dictionary).get("id",""))
		if id in GRENADE_IDS and int((item as Dictionary).get("count",0)) > 0 and id not in available: available.append(id)
	if _grenade_choice in available: return _grenade_choice
	for id in GRENADE_IDS:
		if id in available: return id
	return ""


func grenade_count(id: String) -> int:
	var total := 0
	for item in get_slots():
		if str((item as Dictionary).get("id","")) == id: total += int((item as Dictionary).get("count",0))
	return total


func throw_grenade(item: String = "") -> bool:
	if not is_instance_valid(_player): return false
	var camera := _world.get_viewport().get_camera_3d()
	if camera == null: return false
	if item.is_empty(): item = grenade_choice()
	if item.is_empty(): return false
	var direction := -camera.global_basis.z.normalized()
	return _request({"type":"throw_grenade","item":item,"direction":[direction.x,direction.y,direction.z]})


func active_action() -> Dictionary:
	return (_state.get("action",{}) as Dictionary).duplicate(true)


func is_busy() -> bool:
	return not (_state.get("action",{}) as Dictionary).is_empty() or _transient_left > 0.0


func cancel_action() -> void:
	if not (_state.get("action",{}) as Dictionary).is_empty(): _request({"type":"cancel_use"})
	_transient_left = 0.0
	_state.action = {}
	_clear_action_visuals()
	action_changed.emit({})


func absorb_damage(amount: int) -> bool:
	if _networked or authority == null: return false
	var result: Dictionary = authority.apply_damage(_actor_id,amount)
	if bool(result.get("shield_broken",false)):
		presentation.play_event({"kind":"shield_broken"},_player.global_position)
	_publish_local()
	return true


func reset_player() -> void:
	if is_instance_valid(_external_battle): return
	if authority != null:
		authority.reset_player(_actor_id,false)
		_publish_local()
	_clear_action_visuals()


func has_weapon(id: String) -> bool:
	if id == "melee" and not (str(_session.game_mode) == "battle_royale"): return true
	for stack in get_slots():
		if str(stack.get("id","")) == id: return true
	return false


func take_reload_ammo(weapon: String, needed: int) -> int:
	if _networked or authority == null: return 0
	var amount: int = authority.take_ammo(_actor_id,weapon,needed)
	_publish_local()
	return amount


func get_ammo_reserve(weapon: String) -> int:
	var caliber := Catalog.ammo_for_weapon(weapon)
	return int((_state.get("reserves",{}) as Dictionary).get(caliber,0))


func get_weapon_magazine(weapon: String) -> int:
	var slots := get_slots()
	var selected := get_selected_slot()
	if selected >= 0 and selected < slots.size() and str(slots[selected].get("id","")) == weapon:
		return int(slots[selected].get("magazine",0))
	for stack in slots:
		if str(stack.get("id","")) == weapon: return int(stack.get("magazine",0))
	return 0


func record_magazine(weapon: String, ammo: int) -> void:
	if authority == null or is_instance_valid(_external_battle) or not Catalog.is_weapon(weapon): return
	var inventory: RefCounted = authority.inventories[_actor_id]
	var index: int = int(inventory.selected)
	if index < 0 or index >= inventory.slots.size() or str(inventory.slots[index].get("id","")) != weapon:
		index = inventory.find_item(weapon)
	if index >= 0:
		inventory.slots[index].magazine = clampi(ammo,0,int(Catalog.get_item(weapon).get("capacity",0)))


func _request(request: Dictionary) -> bool:
	if is_instance_valid(_external_battle): return bool(_external_battle.stage_action(request))
	if _networked:
		return bool(_session.request_stage_action(request)) if _session != null and _session.has_method("request_stage_action") else false
	if authority == null: return false
	authority.set_position(_actor_id,_player.global_position)
	var result: Dictionary = authority.action(_actor_id,request,_elapsed)
	if not bool(result.ok):
		_notice = str(result.get("error",""))
		_notice_until = _elapsed+2.0
		_detect_interaction()
		return false
	for event in result.get("events",[]): _on_stage_event(event)
	_publish_local()
	return true


func _process(delta: float) -> void:
	_elapsed += delta
	_transient_left = maxf(0,_transient_left-delta)
	if authority != null and is_instance_valid(_player) and not is_instance_valid(_external_battle):
		authority.set_position(_actor_id,_player.global_position)
		if _online.has_method("is_local_alive"):
			_local_player_state.alive = bool(_online.is_local_alive())
		var before := int(authority.revision)
		for event in authority.step(delta,_elapsed): _on_stage_event(event)
		if int(authority.revision) != before: _publish_local()
	_refresh_clock += delta
	if _refresh_clock >= 0.10:
		_refresh_clock = 0.0
		# 0.2.7: na partida solo contra bots quem publica é a partida (publish_external_state),
		# com o ritmo certo. Antes este relógio publicava de novo a cada mudança de
		# qualquer bot no mapa, em dobro e sem economia.
		if authority != null and not is_instance_valid(_external_battle) and (int(authority.revision) != _published_revision or not authority.actions.is_empty() or not authority.grenades.is_empty()):
			_publish_local()
		_detect_interaction()
	_auto_ammo_clock += delta
	if _auto_ammo_clock >= AUTO_AMMO_INTERVAL:
		_auto_ammo_clock = 0.0
		_collect_nearby_ammo()
	_update_held_item(delta)
	if _transient_left <= 0 and str(_last_action_item) == "grenade": _clear_action_visuals()


func _publish_local() -> void:
	if authority != null:
		_published_revision = int(authority.revision)
		# O snapshot da autoridade local já é uma cópia nova; não precisa de outra.
		_on_stage_state(authority.snapshot(_actor_id), true)


func _on_stage_state(data: Dictionary, owned := false) -> void:
	if data.is_empty() or not data.get("inventory") is Array: return
	if not _state.is_empty() and int(data.get("seed", -1)) == int(_state.get("seed", -1)) and int(data.get("revision", 0)) < int(_state.get("revision", 0)): return
	# A pickup event followed by its authoritative snapshot completes the request.
	# Until then, stale snapshots cannot enqueue another pickup of the same pile.
	if bool(_auto_ammo_pending.get("resolved", false)) or int(data.get("seed", -1)) != int(_state.get("seed", -1)) or not bool(data.get("alive", true)):
		_auto_ammo_pending.clear()
	_state = data if owned else data.duplicate(true)
	_keep_pending_select()
	_state_received_at = _elapsed
	presentation.apply_state(_state)
	var signature := hash([_state.inventory,_state.get("selected",1)])
	if signature != _last_inventory_hash:
		_last_inventory_hash = signature
		inventory_changed.emit(get_slots())
	var vitals := Vector2i(clampi(int(_state.get("health",100)),0,100),clampi(int(_state.get("shield",0)),0,100))
	if vitals != _last_vitals:
		_last_vitals = vitals
		if _online.has_method("apply_stage_vitals"): _online.apply_stage_vitals(vitals.x,vitals.y)
		vitals_changed.emit(vitals.x,vitals.y)
	var use: Dictionary = _state.get("action",{})
	var item := str(use.get("item",""))
	var action_key := "%s:%s:%s" % [item, str(use.get("started", "")), str(use.get("slot", ""))]
	if not item.is_empty() and action_key != _last_action_key:
		_start_action_visuals(item, float(use.get("remaining", use.get("duration", 1.0))), float(use.get("duration", 1.0)))
		_last_action_key = action_key
	elif item.is_empty() and not _last_action_item.is_empty() and _transient_left <= 0:
		_clear_action_visuals()
	if not item.is_empty() and use.has("remaining"):
		_action_visual_duration = maxf(0.08, float(use.get("duration", _action_visual_duration)))
		_action_visual_elapsed = clampf(_action_visual_duration - float(use.remaining), 0.0, _action_visual_duration)
	action_changed.emit(use.duplicate(true))
	if _online.has_method("sync_owned_weapon"): _online.sync_owned_weapon()
	# If an equipped weapon was replaced/dropped, return to an owned tool.
	var selected_weapon := str(_online.get("_weapon_id"))
	if not selected_weapon.is_empty() and not has_weapon(selected_weapon):
		var replacement := get_selected_item_id()
		if Catalog.is_weapon(replacement): _online.select_weapon(replacement)


func _keep_pending_select() -> void:
	if _pending_select.is_empty(): return
	var slot := int(_pending_select.slot)
	var inventory: Array = _state.get("inventory", [])
	var still_there := slot >= 0 and slot < inventory.size() and inventory[slot] is Dictionary and str(inventory[slot].get("id","")) == str(_pending_select.id)
	if int(_state.get("selected", -1)) == slot or _elapsed > float(_pending_select.until) or not still_there or not bool(_state.get("alive", true)):
		_pending_select.clear()
		return
	_state.selected = slot


func _on_stage_event(event: Dictionary) -> void:
	if not _auto_ammo_pending.is_empty():
		var local_actor := int(_session.get("peer_id")) if _networked else _actor_id
		if str(event.get("kind", "")) == "action_rejected":
			_auto_ammo_pending.resolved = true
			_auto_ammo_retry_at = _elapsed + 1.0
		elif str(event.get("kind", "")) == "pickup" and int(event.get("player", 0)) == local_actor and str(event.get("item", "")) == str(_auto_ammo_pending.item):
			_auto_ammo_pending.resolved = true
	world_event.emit(event)
	if str(event.get("kind", "")) == "explosion" and Impulse.is_impulse(event): _apply_local_impulse(event)
	if presentation == null: return
	var kind := str(event.get("kind",""))
	var local_id := int(_session.get("peer_id")) if _networked else _actor_id
	var actor := int(event.get("player",event.get("owner",0)))
	# Do not replay another player's private pickup/use sound at our location.
	var heard_value: Variant = _online.get("_spectating_peer")
	var heard_id := int(heard_value) if heard_value is int else 0
	var point := _player.global_position
	if kind in ["pickup","drop","consume_started","consume_completed","action_cancelled"] and actor != local_id:
		if actor != heard_id: return
		var flight: Node = _world.get("flight")
		var observed: Node3D = flight.get_actor(actor) if is_instance_valid(flight) and flight.has_method("get_actor") else null
		if not is_instance_valid(observed): return
		point = observed.global_position
	presentation.play_event(event,point)
	if kind == "grenade_thrown" and actor == local_id:
		_transient_left = 0.48
		_start_action_visuals("grenade",0.48)
	elif kind in ["consume_completed","action_cancelled"] and actor == local_id:
		_clear_action_visuals()
	if kind == "explosion" and int(event.get("damage", 100)) > 0 and not _networked and not is_instance_valid(_external_battle):
		var at := _vector(event.get("position",[]))
		var radius := float(event.get("radius",7.5))
		var damage := int(event.get("damage",100))
		var zombies: Node = _world.get("zombie_world")
		if is_instance_valid(zombies) and zombies.has_method("apply_explosion"):
			zombies.apply_explosion(at,radius,damage,int(event.get("owner",1)))
		var distance := _player.global_position.distance_to(at)
		if distance < radius and _world_collision(at+Vector3.UP*0.15,_player.global_position+Vector3.UP*0.85).is_empty():
			_online.apply_enemy_damage(maxi(1,roundi(damage*(1.0-distance/radius))))


## 0.1.9: cada cliente empurra o próprio personagem; a autoridade libera o deslocamento.
func _apply_local_impulse(event: Dictionary) -> void:
	if not is_instance_valid(_player) or not _player.has_method("apply_impulse"): return
	if _online.get("_alive") == false: return
	var at := _vector(event.get("position", []))
	if not at.is_finite(): return
	var body := _player.global_position + Vector3.UP * 0.9
	var push := Impulse.push_for(at, body, float(event.get("radius", Impulse.RADIUS)), float(event.get("impulse", Impulse.IMPULSE)))
	if push == Vector3.ZERO or not _world_collision(at + Vector3.UP * 0.15, body).is_empty(): return
	_player.apply_impulse(push)


func _start_action_visuals(item: String, duration: float, total_duration: float = -1.0) -> void:
	_clear_action_visuals(false)
	_last_action_item = item
	_action_visual_duration = maxf(0.08, total_duration if total_duration > 0.0 else duration)
	_action_visual_elapsed = clampf(_action_visual_duration - duration, 0.0, _action_visual_duration)
	if _online.has_method("stop_emote"): _online.stop_emote()
	if _player.has_method("cancel_autorun"): _player.cancel_autorun()
	if _player.has_method("play_action"):
		_player.play_action("large_shield" if item == "big_shield" else item,duration)
	# Keep movement available; walking, jumping, firing or taking damage cancels
	# a drink/kit at the authority instead of trapping the player in a pose.
	_held_item = Models.create_item(item)
	_world.add_child(_held_item)
	# 0.2.2: som de cura/escudo enquanto o item está sendo usado.
	HealLoop.attach_local(_held_item, item)
	if item in UseHands.ITEMS:
		_use_hands = UseHands.new()
		_use_hands.name = "UseHands"
		_held_item.add_child(_use_hands)
	_update_held_item(0.0)


func _clear_action_visuals(smooth: bool = true) -> void:
	# Gameplay references and controls clear immediately. At most one old
	# visual finishes a short camera-following lower, owned by this stage.
	if is_instance_valid(_held_item):
		HealLoop.stop(_held_item)
		_finish_retiring_visual()
		var view: Node = _world.get("camera_rig") if is_instance_valid(_world) else null
		var first_person := is_instance_valid(view) and view.has_method("is_first_person") and bool(view.is_first_person())
		# 0.2.2: a 3ª pessoa tem animação simples no corpo; o item some junto com ela.
		if smooth and first_person and is_instance_valid(_use_hands) and is_instance_valid(_player):
			_retiring_item = _held_item
			_retiring_hands = _use_hands
			var avatar: Node3D = _player.get("mannequin")
			var tp_frame := avatar.global_transform.affine_inverse()*_held_item.global_transform if is_instance_valid(avatar) else Transform3D.IDENTITY
			if is_instance_valid(avatar) and avatar.has_method("get_action_item_transform"):
				tp_frame = avatar.global_transform.affine_inverse()*avatar.get_action_item_transform(_last_action_item)
			_retire_info = {"item":_last_action_item,"phase":_action_visual_elapsed/_action_visual_duration,
				"skin":str(avatar.get_skin_id()) if is_instance_valid(avatar) else "mr_shadow","tp_frame":tp_frame}
			_retire_tween = create_tween()
			_retire_tween.tween_method(_update_retiring_visual,0.0,1.0,0.12)
			_retire_tween.tween_callback(_finish_retiring_visual)
		else:
			_held_item.queue_free()
	elif not smooth:
		_finish_retiring_visual()
	_held_item = null
	_use_hands = null
	_action_visual_elapsed = 0.0
	_action_visual_duration = 1.0
	_last_action_item = ""
	_last_action_key = ""
	if is_instance_valid(_player):
		if _player.has_method("play_action"): _player.play_action("",0.0)
		if _player.has_method("set_action_blocked"): _player.set_action_blocked(false)


func _update_retiring_visual(progress: float) -> void:
	if not is_instance_valid(_retiring_item) or not is_instance_valid(_player): return
	# A resumed gun has its own view hands / skeletal grip. Do not display
	# a second pair or a detached old prop over an interrupting shot.
	if is_instance_valid(_online) and _online.has_method("_active_gun"):
		var restored: Node3D = _online._active_gun()
		if is_instance_valid(restored) and restored.is_visible_in_tree():
			_finish_retiring_visual()
			return
	var camera := _world.get_viewport().get_camera_3d() if is_instance_valid(_world) else null
	var rig: Node = _world.get("camera_rig") if is_instance_valid(_world) else null
	var fp := is_instance_valid(camera) and is_instance_valid(rig) and rig.has_method("is_first_person") and bool(rig.is_first_person())
	var down := smoothstep(0.0,1.0,progress)
	if is_instance_valid(_retiring_hands):
		_retiring_hands.update_view(camera,str(_retire_info.skin),str(_retire_info.item),float(_retire_info.phase),fp)
	if fp:
		var offset: Vector3 = camera.global_basis*Vector3(0,-0.26*down,0.06*down)
		_retiring_item.global_position += offset
		if is_instance_valid(_retiring_hands): _retiring_hands.global_position += offset
	else:
		var avatar: Node3D = _player.get("mannequin")
		if is_instance_valid(avatar):
			_retiring_item.global_transform = avatar.global_transform*_retire_info.tp_frame
			_retiring_item.global_position += avatar.global_basis*Vector3.DOWN*0.12*down


func _finish_retiring_visual() -> void:
	if is_instance_valid(_retire_tween): _retire_tween.kill()
	_retire_tween = null
	if is_instance_valid(_retiring_item): _retiring_item.queue_free()
	_retiring_item = null
	_retiring_hands = null
	_retire_info.clear()


func _update_held_item(delta: float) -> void:
	if not is_instance_valid(_held_item) or not is_instance_valid(_player): return
	_action_visual_elapsed = minf(_action_visual_duration, _action_visual_elapsed + maxf(0.0, delta))
	var camera_rig: Node = _world.get("camera_rig")
	var camera := _world.get_viewport().get_camera_3d()
	var first_person: bool = is_instance_valid(camera) and is_instance_valid(camera_rig) and camera_rig.has_method("is_first_person") and bool(camera_rig.is_first_person())
	var avatar: Node = _player.get("mannequin")
	if is_instance_valid(avatar) and avatar.has_method("set_consumable_visual_progress"):
		avatar.set_consumable_visual_progress(_last_action_item, _action_visual_elapsed / _action_visual_duration)
	if is_instance_valid(_use_hands):
		var skin := str(avatar.get_skin_id()) if is_instance_valid(avatar) and avatar.has_method("get_skin_id") else "mr_shadow"
		_use_hands.update_view(camera, skin, _last_action_item, _action_visual_elapsed / _action_visual_duration, first_person)
		if first_person: return
	if first_person:
		var offset := Vector3(0.19,-0.29,-0.43) if _last_action_item != "medkit" else Vector3(0,-0.31,-0.45)
		var basis := camera.global_basis*Basis(Vector3.RIGHT,-0.25+sin(_elapsed*5.0)*0.10)
		_held_item.global_transform = Transform3D(basis,camera.global_transform*offset)
	else:
		if is_instance_valid(avatar) and avatar.has_method("get_action_item_transform"):
			_held_item.global_transform = avatar.get_action_item_transform(_last_action_item)
		elif is_instance_valid(avatar) and avatar.has_method("get_hand_transform"):
			_held_item.global_transform = avatar.get_hand_transform("Right")
			_held_item.translate_object_local(Vector3(0,-0.02,-0.045))
		else:
			_held_item.global_position = _player.global_position+Vector3(0.2,1.2,-0.3)

	if not first_person:
		Models.set_held_item_closed(_held_item, _last_action_item)


func _collect_nearby_ammo() -> void:
	if not bool(Settings.get_value("auto_pickup_ammo", true)) or not _auto_ammo_pending.is_empty() or _elapsed < _auto_ammo_retry_at: return
	if not is_instance_valid(_player) or not bool(_state.get("alive", true)) or is_busy(): return
	if is_instance_valid(_controls) and bool(_controls.get("input_blocked")): return
	var flight: Variant = _player.get("flight_state")
	if flight != null and str(flight) != "ground": return
	if is_instance_valid(_online):
		if _online.has_method("is_local_alive") and not bool(_online.is_local_alive()): return
		var watched: Variant = _online.get("_spectating_peer")
		if _online.get("_downed") == true or (watched is int and int(watched) > 0): return
		var result: Variant = _online.get("_terminal_result")
		if result is Dictionary and not result.is_empty(): return
	var spectator: Variant = _state.get("spectator", {})
	if spectator is Dictionary and bool(spectator.get("active", false)): return
	var nearest: Dictionary = {}
	var distance := AUTO_AMMO_RANGE * AUTO_AMMO_RANGE
	var reserves: Dictionary = _state.get("reserves", {})
	var now := float(_state.get("now", 0.0)) + maxf(0.0, _elapsed - _state_received_at)
	for drop in _state.get("drops", []):
		if not drop is Dictionary or int(drop.get("id", 0)) <= 0 or int(drop.get("count", 0)) <= 0: continue
		var item := Catalog.get_item(str(drop.get("item", "")))
		if str(item.get("kind", "")) != "ammo": continue
		if int(reserves.get(str(item.caliber), 0)) >= int(item.stack): continue
		# Wait for the visible drop to land; the authority still owns range, line
		# of sight, capacity and the exact accepted/remainder counts.
		if now - float(drop.get("born", 0.0)) < maxf(0.35, float(drop.get("duration", 0.35))): continue
		var point := _vector(drop.get("position", []))
		var test := _player.global_position.distance_squared_to(point)
		if test > distance or not _world_collision(_player.global_position + Vector3.UP * 0.9, point + Vector3.UP * 0.35).is_empty(): continue
		distance = test
		nearest = drop
	if nearest.is_empty(): return
	_auto_ammo_pending = {"id": int(nearest.id), "item": str(nearest.item), "resolved": false}
	if not _request({"type": "pickup", "id": int(nearest.id)}):
		_auto_ammo_pending.clear()
		_auto_ammo_retry_at = _elapsed + 1.0


func _detect_interaction() -> void:
	if not is_instance_valid(_player): return
	_nearest = {}
	var distance := Authority.INTERACT_RANGE+0.001
	for kind in ["chests","drops"]:
		for value in _state.get(kind,[]):
			if not value is Dictionary or (kind == "chests" and bool(value.get("opened",false))): continue
			var point := _vector(value.get("position",[]))
			var test := _player.global_position.distance_to(point)
			if test < distance:
				var hit := _world_collision(_player.global_position+Vector3.UP*0.9,point+Vector3.UP*0.35)
				if not hit.is_empty() and not (kind == "chests" and int(hit.get("chest_id",0)) == int(value.get("id",0))): continue
				distance = test
				_nearest = {"kind":"chest" if kind == "chests" else "drop","id":int(value.get("id",0)),
					"label":"Abrir Baú Místico" if kind == "chests" else (Catalog.display_name(str(value.get("item","")))+" ×"+str(value.get("count",1))),"distance":distance}
	var info := _nearest.duplicate()
	if _elapsed < _notice_until:
		if info.is_empty(): info = {"kind":"notice","label":_notice}
		else: info.notice = _notice
	var signature := hash(info)
	if signature != _last_interaction_hash:
		_last_interaction_hash = signature
		interaction_changed.emit(info)


func _chest_points() -> Array:
	var settlements: Node = _world.get("settlements")
	if is_instance_valid(settlements) and settlements.has_method("get_building_count"):
		return LootLayout.build(_world.get("terrain"), settlements, _world.get("forest"), _world.get("world_props"))
	var points: Array = []
	var terrain: Node = _world.get("terrain")
	for source in Authority.FALLBACK_POINTS:
		var point: Vector3 = source
		if terrain != null and terrain.has_method("is_water") and terrain.is_water(point.x,point.z): continue
		point.y = _height(point.x,point.z)
		points.append(point)
	return points


func _height(x: float, z: float) -> float:
	var settlements: Node = _world.get("settlements")
	if is_instance_valid(settlements) and settlements.has_method("get_walkable_height"):
		return float(settlements.get_walkable_height(x,z))
	var terrain: Node = _world.get("terrain")
	return float(terrain.get_height(x,z)) if is_instance_valid(terrain) else 0.0


func _drop_surface_valid(x: float, z: float) -> bool:
	if absf(x) > 267.0 or absf(z) > 267.0: return false
	var y := _height(x, z)
	if _world.has_method("is_mortal_ocean") and _world.is_mortal_ocean(Vector3(x, y, z)): return false
	var terrain: Node = _world.get("terrain")
	if is_instance_valid(terrain) and terrain.has_method("get_normal"):
		return y > float(terrain.get_height(x, z)) + 0.04 or (terrain.get_normal(x, z) as Vector3).y >= 0.55
	return true


func _world_collision(from: Vector3, to: Vector3) -> Dictionary:
	if not is_instance_valid(_world) or not _world.is_inside_tree(): return {}
	var query := PhysicsRayQueryParameters3D.create(from,to,1)
	query.collide_with_areas = false
	query.hit_from_inside = true
	var hit := _world.get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and is_instance_valid(hit.get("collider")):
		hit.chest_id = int(hit.collider.get_meta("loot_chest_id",0))
	return hit


static func _vector(value: Variant) -> Vector3:
	if value is Vector3: return value
	if value is Array and value.size() >= 3: return Vector3(float(value[0]),float(value[1]),float(value[2]))
	return Vector3.ZERO


func _exit_tree() -> void:
	_finish_retiring_visual()
	if is_instance_valid(_held_item): _held_item.queue_free()
