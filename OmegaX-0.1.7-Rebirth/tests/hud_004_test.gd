extends SceneTree
## godot --headless --path . --script res://tests/hud_004_test.gd

const HUDScript = preload("res://scripts/game_hud.gd")
const ControlsScript = preload("res://scripts/mobile_controls.gd")

var _checks := 0
var _failures := 0
var _leaves := 0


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


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var controls := ControlsScript.new()
	root.add_child(controls)
	controls.set_combat_enabled(true)
	var hud := HUDScript.new()
	root.add_child(hud)
	hud.leave_requested.connect(func(): _leaves += 1)
	await process_frame
	await process_frame
	hud.set_ammo_reserve(90)
	_check(hud._ammo_label.text == "30 / 90", "A HUD deve começar com carregador cheio e reserva finita.")
	_check(hud._reload_label.text == "Reserva 90", "Estado inicial não pode indicar recarga.")
	_check(not hud._room_panel.visible and hud._ammo_label.is_visible_in_tree(),
			"Munição deve aparecer também no modo solo, sem painel de sala.")
	_check(hud.get_reserved_rect().size.y < 150.0,
			"O cabeçalho compacto reserva somente vida e sala; a munição tem área própria.")
	var ammo_panel: Control = hud.get_node("AmmoPanel")
	var ammo_rect := ammo_panel.get_global_rect()
	_check(ammo_rect.position.x > 640 and ammo_rect.position.y > 360,
			"O painel de munição deve ficar acima do inventário, no canto inferior direito da tela.")
	_check(not ammo_rect.intersects(hud.get_reserved_rect())
			and not ammo_rect.intersects(controls._camera_rect)
			and not ammo_rect.has_point(controls._jump_center)
			and not ammo_rect.has_point(controls._reload_center)
			and not ammo_rect.has_point(controls._fire_center)
			and not ammo_rect.has_point(controls._aim_center),
			"Munição não pode encobrir vida, sala ou os botões de visão e combate.")
	_check(ammo_panel.mouse_filter == Control.MOUSE_FILTER_IGNORE
			and hud._ammo_label.mouse_filter == Control.MOUSE_FILTER_IGNORE
			and hud._reload_label.mouse_filter == Control.MOUSE_FILTER_IGNORE,
			"O painel de munição não deve interceptar gestos para olhar.")

	hud.set_ammo(25)
	_check(hud._ammo_label.text == "25 / 90" and hud._reload_label.text == "Reserva 90",
			"Tiros devem atualizar somente o carregador, preservando a reserva finita.")
	hud.set_ammo(0, true, 1.25)
	_check(hud._ammo_current == 0 and hud._ammo_label.text.begins_with("↻ ") and hud._reload_label.text.begins_with("Recarregando")
			and hud._reload_label.text.contains("1.2"),
			"Recarga deve mostrar munição e tempo restante arredondado a uma casa.")
	hud.set_ammo(0, true, -1.0)
	_check(hud._reload_label.text.ends_with("0.0 s"), "Tempo de recarga nunca pode ser negativo.")
	hud.set_ammo(-5)
	_check(hud._ammo_label.text == "0 / 90", "Munição exibida nunca pode ser negativa.")
	hud.set_ammo(30)
	_check(hud._ammo_label.text == "30 / 90" and not hud._reload_label.text.begins_with("Recarregando"),
			"Concluir a recarga deve restaurar o carregador e limpar o status.")
	_check(not hud.is_processing(), "Atualizar munição não deve ativar processamento por quadro.")
	var nodes_before := get_node_count()
	for value in range(100):
		hud.set_ammo(value % 31, value % 2 == 0, float(value) / 20.0)
	_check(get_node_count() == nodes_before, "Atualizações frequentes de munição não podem criar nós.")
	hud.configure_room("ABC123", 4)
	_check(hud._room_panel.visible and hud._count_label.text == "Jogadores: 4 / 32",
			"O painel de sala deve continuar funcionando junto à munição.")
	hud.set_ammo(7, true, 0.8)
	hud.set_health(0, false, 2.0)
	_check(hud._respawn_label.visible and hud._ammo_current == 7 and hud._ammo_label.text.begins_with("↻ ")
			and hud._reload_label.text.begins_with("Recarregando"),
			"Vida/respawn e munição devem receber estados independentes da sessão.")
	hud.set_health(100, true)
	hud.set_ammo(30)
	await process_frame
	var leave_center: Vector2 = hud._leave_button.get_global_rect().get_center()
	_touch(101, leave_center, true)
	_touch(101, leave_center, false)
	_check(_leaves == 1, "Sair da sala por toque deve continuar emitindo uma única ação.")
	_touch(102, leave_center, true)
	_touch(102, leave_center, false, true)
	_check(_leaves == 1, "Cancelar toque em Sair não pode deixar a sala.")
	hud.configure_room("", 1)
	_check(not hud._room_panel.visible and hud._ammo_label.is_visible_in_tree(),
			"Sair da sala não pode ocultar a munição do modo solo.")
	hud.queue_free()
	controls.queue_free()
	await process_frame
	if _failures == 0:
		print("HUD 0.0.4: ", _checks, " verificações aprovadas.")
	else:
		push_error("HUD 0.0.4: %d falhas em %d verificações." % [_failures, _checks])
	quit(0 if _failures == 0 else 1)
