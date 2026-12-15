extends SceneTree
const Fixture = preload("res://tests/session_fixture.gd")
## Integração de snapshots reais do domínio com o mundo, sem socket UDP.

var checks := 0
var failures := 0
var session: Node


func _initialize() -> void:
	call_deferred("run")


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func publish_life_events(rules: RoomRegistry) -> void:
	# O transporte envia o feed autoritativo separado do snapshot e do tiro.
	for event in rules.life_events:
		session.feed_event.emit({"kind": str(event.kind), "victim_id": int(event.target),
				"actor_id": int(event.shooter)})
	rules.life_events.clear()


func run() -> void:
	session = root.get_node("Session")
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	game.online_world.set_process(false)
	var rules := RoomRegistry.new()
	rules.configure(game.terrain.get_height)
	var code: String = rules.create_room(2, 0.0).code
	rules.join_room(3, code, 0.0)
	rules.join_room(4, code, 0.0)
	session.peer_id = 2
	session.room_code = code
	session._apply_states(Fixture.states(rules.snapshot(code, 2.0)))
	check(game.online_world._remotes.size() == 2, "Dois amigos devem criar exatamente dois avatares remotos.")
	check(game.online_world._hud._count_label.text.contains("3 / 32"), "HUD deve mostrar os três jogadores e a capacidade ampliada da sala.")
	check(game.online_world._hud._room_label.text.contains(code), "HUD deve mostrar o código compartilhável.")
	var cameras: Array = game.find_children("*", "Camera3D", true, false)
	check(cameras.size() == 1, "Remotos não podem criar câmeras locais extras.")
	check(game.controls.combat_enabled and game.online_world._gun.visible, "O jogador deve ter arma e controles de tiro.")
	check(game.controls._in_online_hud(game.online_world._hud._room_panel.get_global_rect().get_center())
			and game.controls._in_online_hud(game.online_world._hud._leave_button.get_global_rect().get_center()),
			"Os retângulos reais da sala e saída reservam o toque também com o HUD escalado.")
	var target_direction: Vector3 = (rules.get_state(2).position - rules.get_state(3).position).normalized()
	for index in 4:
		var event := rules.shoot(3, target_direction, index, 2.0 + float(index) * 0.4)
		session.shot_received.emit(event)
	publish_life_events(rules)
	session._apply_states(Fixture.states(rules.snapshot(code, 3.3)))
	check(not game.player.is_physics_processing() and not game.online_world._gun.visible
			and not game.online_world._view_gun.visible and not game.player.contact_shadow.visible,
			"A morte bloqueia movimento, armas e sombra imediatamente.")
	check(game.player.mannequin.visible and game.player.is_lifecycle_playing(),
			"O corpo permanece visível para a animação autoritativa de eliminação.")
	check(game.match_ui._death_panel.visible and game.online_world._hud._health_label.text.contains("0 / 100")
			and not game.match_ui._spectate_row.visible,
			"Morte na exploração mostra vida zero e Renascer, sem espectador.")
	await create_timer(0.30).timeout
	check(game.player.mannequin.visible and game.player.mannequin.scale.x < 1.0,
			"A animação recolhe progressivamente o corpo antes de ocultá-lo.")
	await create_timer(0.65).timeout
	check(not game.player.mannequin.visible and not game.player.is_lifecycle_playing(),
			"O corpo fica oculto quando a animação termina, mantendo o movimento bloqueado.")
	rules.tick(6.3)
	publish_life_events(rules)
	session._apply_states(Fixture.states(rules.snapshot(code, 6.3)))
	check(game.player.is_physics_processing() and game.player.mannequin.visible,
			"Respawn deve reativar o mesmo jogador e sua própria câmera.")
	check(game.online_world._generation == 1 and game.online_world._hud._health_label.text.contains("100 / 100"),
			"Respawn deve aplicar nova geração e vida cheia.")
	rules.leave_room(4)
	session._apply_states(Fixture.states(rules.snapshot(code, 6.4)))
	check(game.online_world._remotes.size() == 1, "Desconectar deve remover só o avatar do jogador que saiu.")
	game.online_world._leaving = true
	session.leave_room()
	game.queue_free()
	await process_frame
	await create_timer(0.12).timeout
	var lobby = load("res://scenes/lobby.tscn").instantiate()
	lobby.initial_mode = "online"
	# 0.1.6+: o painel online vive embutido no launcher; a cena solta só redireciona.
	lobby.embedded = true
	root.add_child(lobby)
	await process_frame
	# 0.1.6+: o launcher roteia toques para os campos de texto; o painel embutido
	# não altera a emulação global de mouse definida no projeto.
	check(Input.emulate_mouse_from_touch == bool(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch")),
			"O painel embutido não altera a entrada global; o launcher trata o toque nos campos.")
	# Digitação real: cada tecla passa pela normalização (o campo limita a 6).
	lobby.code_input.text = ""
	for character in "ab?12cd":
		lobby.code_input.text += character
		lobby._on_code_changed(lobby.code_input.text)
	check(lobby.code_input.text == "AB12CD", "O campo deve normalizar códigos alfanuméricos.")
	check(lobby.public_button != null and lobby.direct_section != null and not lobby.direct_section.visible, "Lobby preserva sala pública e mantém IP/VPN em uma aba opcional.")
	# Deixa o mixer consumir o início da trilha antes de verificar a saída da cena.
	await create_timer(0.12).timeout
	lobby.queue_free()
	await process_frame
	await create_timer(0.12).timeout
	check(not Input.emulate_mouse_from_touch, "Sair da sala deve restaurar o multitoque do jogo.")
	print("Mundo online e UI: ", checks - failures, "/", checks, " verificações aprovadas (sem UDP).")
	quit(1 if failures > 0 else 0)
