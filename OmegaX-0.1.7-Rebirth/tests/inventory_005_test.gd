extends SceneTree
## Real input-route coverage for persistent inventory, aim latch and melee.

const ControlsScript = preload("res://scripts/mobile_controls.gd")
const HUDScript = preload("res://scripts/game_hud.gd")
var _controls: Control
var _hud: Control
var _checks := 0
var _failures := 0
var _selected: Array = []
var _reorders := 0
var _melee := 0
var _mode_changes := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _touch(id: int, point: Vector2, pressed: bool, canceled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = point
	event.pressed = pressed
	event.canceled = canceled
	root.push_input(event, true)


func _tap(id: int, point: Vector2) -> void:
	_touch(id, point, true)
	_touch(id, point, false)


func _key(pressed: bool, echo: bool = false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_Q
	event.pressed = pressed
	event.echo = echo
	root.push_input(event, true)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	_controls = ControlsScript.new()
	root.add_child(_controls)
	_controls.set_combat_enabled(true)
	_hud = HUDScript.new()
	root.add_child(_hud)
	await process_frame
	await process_frame
	_hud.set_inventory(HUDScript.INVENTORY_IDS, "rifle")
	_hud.set_ammo_reserve(90)
	_hud.set_aim_toggle_enabled(false)
	_controls.set_aim_toggle_enabled(false)
	_hud.weapon_selected.connect(func(id: String): _selected.append(id); _controls.clear_aim())
	_hud.inventory_reordered.connect(func(_order: Array): _reorders += 1)
	_hud.aim_mode_changed.connect(func(enabled: bool): _mode_changes += 1; _controls.set_aim_toggle_enabled(enabled))
	_controls.melee_requested.connect(func(): _melee += 1)
	_check(_hud.get_inventory_order().size() == 6, "Inventário deve guardar seis itens, incluindo melee.")
	for index in range(6):
		var rect: Rect2 = _hud.get_slot_rect(index)
		_check(_controls._inventory_rect.encloses(rect), "Todos os slots devem reservar entrada fora da câmera/tiro.")
		_tap(100 + index, rect.get_center())
		_check(_selected.back() == HUDScript.INVENTORY_IDS[index], "Toque deve selecionar a arma correta do slot.")
		_check(not _controls.fire_held and _controls.look_touch_id == -1,
				"Toque no inventário não pode disparar ou mover a câmera.")
	_check(not _hud.get_inventory_reserved_rect().has_point(_controls._jump_center)
			and not _hud.get_inventory_reserved_rect().has_point(_controls._reload_center)
			and not _hud.get_inventory_reserved_rect().has_point(_controls._fire_center)
			and not _hud.get_inventory_reserved_rect().has_point(_controls._aim_center),
			"Inventário não pode cobrir os controles de combate.")
	_hud.set_selected_weapon("melee")
	_hud.set_ammo(0, true, 3.0)
	_check(_hud._ammo_label.text == "—" and _hud._reload_label.text.is_empty(),
			"Corpo a corpo não pode mostrar pente vazio ou recarga.")
	_hud.set_selected_weapon("rifle")
	_check(_hud._ammo_current == 0 and _hud._ammo_label.text == "↻ 3.0" and _hud._reload_label.text.begins_with("Recarregando"),
			"Voltar a arma deve recuperar o último estado recebido de munição.")
	_hud.configure_room("PUBLIC", 6)
	_check(_hud._room_label.text == "Sala pública" and _hud._count_label.text == "Jogadores: 6 / 32",
			"Sala pública deve ser identificada sem pedir código ao jogador.")
	var before := _selected.size()
	var first_slot: Vector2 = _hud.get_slot_rect(0).get_center()
	_touch(200, first_slot, true)
	_touch(200, first_slot, false, true)
	_touch(201, first_slot, true)
	_touch(201, Vector2(800, 100), false)
	# 0.2.6: a troca acontece ao encostar no espaço (o Android cancela toques na
	# borda de baixo e a troca se perdia). Cancelar ou soltar fora depois não
	# repete a troca nem equipa outra arma.
	_check(_selected.size() == before + 2 and _selected[before] == HUDScript.INVENTORY_IDS[0] and _selected[before + 1] == HUDScript.INVENTORY_IDS[0],
			"Cancelamento ou liberação fora do slot não pode equipar outra arma.")

	_hud.set_selected_weapon("rifle")
	_tap(300, _hud._edit_rect.get_center())
	_check(_hud._inventory_editing, "Ordenar deve abrir controles de reordenação na própria HUD.")
	_tap(301, _hud._left_rect.get_center())
	_check(_hud.get_inventory_order()[0] == "rifle" and _reorders == 1,
			"Mover à esquerda deve trocar slots preservando os seis itens.")
	_tap(302, _hud._left_rect.get_center())
	_check(_reorders == 1, "Primeiro slot não pode sair dos limites do inventário.")
	_tap(303, _hud._right_rect.get_center())
	_check(_hud.get_inventory_order()[1] == "rifle" and _reorders == 2,
			"Mover à direita deve restaurar a ordem sem duplicar armas.")
	_tap(304, _hud._edit_rect.get_center())
	_check(not _hud._inventory_editing, "Pronto deve fechar os botões de edição.")
	_hud.set_inventory(["sniper", "sniper", "invalid", 7], "sniper")
	var clean: Array = _hud.get_inventory_order()
	_check(clean.size() == 6 and clean[0] == "sniper" and not clean.has("invalid"),
			"Dados de inventário inválidos devem ser saneados sem perder itens.")
	clean.clear()
	_check(_hud.get_inventory_order().size() == 6, "Retornar a ordem não pode expor o Array interno mutável.")

	var aim: Vector2 = _controls._aim_center
	_tap(400, aim)
	_check(not _controls.aim_held, "Modo normal deve soltar Mira ao terminar o toque.")
	_tap(401, _hud._aim_option_rect.get_center())
	_check(_controls.aim_toggle_enabled and _mode_changes == 1,
			"Opção visível deve ativar o modo de Mira alternável.")
	_tap(402, aim)
	_check(_controls.aim_held and _controls.aim_touch_id == -1,
			"Mira alternável deve continuar ativa depois de soltar o dedo.")
	_tap(403, aim)
	_check(not _controls.aim_held, "Um segundo toque deve desligar a Mira alternável.")
	_touch(404, aim, true)
	_touch(404, aim, true)
	_check(_controls.aim_held, "Pressão duplicada do mesmo dedo não pode alternar Mira duas vezes.")
	_touch(404, aim, false, true)
	_check(not _controls.aim_held, "Cancelar toque deve liberar a Mira por segurança.")
	_key(true)
	_key(true, true)
	_key(false)
	_check(_controls.aim_held, "Q deve alternar Mira uma vez, ignorando repetição do teclado.")
	_key(true)
	_key(false)
	_check(not _controls.aim_held, "Q novamente deve desligar a Mira.")
	_tap(405, aim)
	_tap(406, first_slot)
	_check(not _controls.aim_held, "Equipar uma arma deve permitir limpar a Mira alternável.")
	_tap(407, aim)
	_controls._notification(Control.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(not _controls.aim_held and _controls.aim_toggle_enabled,
			"Perder foco deve liberar ADS sem apagar a preferência do jogador.")
	_touch(408, _hud._aim_option_rect.get_center(), true)
	_touch(408, _hud._aim_option_rect.get_center(), false, true)
	_check(_mode_changes == 1, "Cancelar a opção não pode alterar a preferência.")

	# The preference survives a new HUD instance (same path used next game launch).
	var second_hud := HUDScript.new()
	root.add_child(second_hud)
	await process_frame
	_check(second_hud.is_aim_toggle_enabled() and second_hud.get_inventory_order()[0] == "sniper",
			"Ordem e modo de Mira precisam persistir entre partidas.")
	second_hud.queue_free()
	await process_frame

	var melee_point: Vector2 = _controls._melee_center
	_touch(500, Vector2(120, 590), true)
	_touch(501, Vector2(900, 300), true)
	_touch(502, melee_point, true)
	_touch(502, melee_point, true)
	_touch(503, melee_point, true)
	_check(_melee == 1 and _controls._melee_touch_id == 502
			and _controls.joystick_touch_id == 500 and _controls.look_touch_id == 501,
			"Melee deve ter dono próprio e coexistir com joystick e câmera.")
	_touch(503, melee_point, false)
	_touch(502, Vector2.ZERO, false, true)
	_check(_melee == 1 and _controls._melee_touch_id == -1,
			"Cancelar melee deve liberar apenas seu dono, sem repetir o ataque.")
	_controls.reset_input()
	_tap(504, melee_point)
	_check(_melee == 2 and not _controls.fire_held, "Novo toque de melee deve atacar sem disparar a arma.")
	_tap(505, aim)
	_controls.set_combat_enabled(false)
	_check(not _controls.aim_held and _controls._melee_touch_id == -1,
			"Desativar combate deve limpar ADS e melee.")
	_controls.size = Vector2(960, 540)
	_hud.size = Vector2(960, 540)
	for index in range(6):
		var slot: Rect2 = _hud.get_slot_rect(index)
		_check(_controls._inventory_rect.encloses(slot), "Perfil econômico deve reservar corretamente os seis slots.")
		_check(not slot.has_point(_controls._reload_center) and not slot.has_point(_controls._jump_center),
				"Perfil econômico não pode sobrepor inventário e combate.")
	_check(_controls._melee_center.y - _controls._melee_radius > _controls._button_rect.end.y,
			"Melee deve permanecer abaixo dos botões superiores no perfil econômico.")
	_check(_controls._aim_center.distance_to(_controls._fire_center) > _controls._aim_radius + _controls._fire_radius,
			"Mira e tiro devem manter áreas distintas na resolução econômica.")
	_hud.set_inventory(HUDScript.INVENTORY_IDS, "rifle")
	_hud.set_aim_toggle_enabled(false)
	_hud.queue_free()
	_controls.queue_free()
	await process_frame
	print("Inventário/controles 0.0.5: %d verificações, %d falhas." % [_checks, _failures])
	quit(0 if _failures == 0 else 1)
