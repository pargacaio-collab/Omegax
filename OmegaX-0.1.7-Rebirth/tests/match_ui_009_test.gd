extends SceneTree
## Exercita toque Android, projeção geográfica e separação chat/feed em PVP.

const UIScript = preload("res://scripts/match_ui_009.gd")
const LayoutScript = preload("res://scripts/hud_layout.gd")
const SettingsScript = preload("res://scripts/user_settings.gd")
const HUDScript = preload("res://scripts/game_hud.gd")

class FakeControls extends Node:
	var input_blocked := false
	func set_input_blocked(value: bool) -> void:
		input_blocked = value

class FakePlayer extends Node3D:
	var controls := FakeControls.new()
	var mannequin := Node3D.new()
	func _ready() -> void:
		add_child(controls)
		add_child(mannequin)

class FakeTerrain extends Node3D:
	func get_map_half_extent() -> float:
		return 288.0
	func get_height(x: float, z: float) -> float:
		return 3.0 + x * 0.01 + z * 0.02
	func get_normal(_x: float, _z: float) -> Vector3:
		return Vector3(-0.01, 1, -0.02).normalized()
	func is_water(x: float, z: float) -> bool:
		return Vector2(x, z).distance_to(Vector2(-95, 75)) < 30

class FakeSession extends Node:
	signal chat_message_received(data: Dictionary)
	signal feed_event(data: Dictionary)
	signal marker_received(data: Dictionary)
	signal squad_invite_received(data: Dictionary)
	signal social_updated(data: Dictionary)
	var peer_id := 1
	var game_mode := "pvp"
	var chat_sent := ""
	var invite_response: Array = []
	var invited := -1
	var profiles: Array = [{"id": 1, "nick": "Local", "squad_id": "alpha"}, {"id": 2, "nick": "Aliado", "squad_id": "alpha", "downed": true}, {"id": 3, "nick": "Convidado", "squad_id": "beta"}]
	func is_in_room() -> bool:
		return true
	func get_player_profiles() -> Array:
		return profiles
	func get_squad_members() -> Array:
		return [profiles[0], profiles[1]]
	func send_chat(message: String) -> void:
		chat_sent = message
		chat_message_received.emit({"nick": "Local", "text": message})
	func invite_squad(id: int) -> void:
		invited = id
	func respond_squad_invite(id: Variant, accept: bool) -> void:
		invite_response = [id, accept]

class FakeWorld extends Node:
	signal match_stats_changed(data: Dictionary)
	signal lifecycle_changed(data: Dictionary)
	var _remotes: Dictionary = {}
	var stats: Dictionary = {"kills": 3, "zombie_kills": 7, "xp": 650, "level": 2, "alive": true, "downed": false}
	func get_match_stats() -> Dictionary:
		return stats

var _checks := 0
var _failures := 0
var _finger := 700
var _marker: Vector3
var _emote := ""
var _respawns := 0
var _spectate := 0
var _revives := -1


func _initialize() -> void:
	call_deferred("_run")


func _check(value: bool, caption: String) -> void:
	_checks += 1
	if not value:
		_failures += 1
		push_error(caption)


func _frames(count: int = 2) -> void:
	for _frame in count:
		await process_frame


func _touch(id: int, point: Vector2, pressed: bool, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = point
	event.pressed = pressed
	event.canceled = canceled
	root.push_input(event, true)


func _tap(point: Vector2) -> void:
	_finger += 1
	_touch(_finger, point, true)
	_touch(_finger, point, false)
	await _frames()


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event, true)
	event = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	root.push_input(event, true)


func _button(node: Node, caption: String) -> BaseButton:
	for candidate in node.find_children("*", "BaseButton", true, false):
		# 0.1.6+: cartões da roda de emotes identificam o nome pela dica.
		if (str(candidate.get("text")) == caption or candidate.tooltip_text == caption) and candidate.is_visible_in_tree():
			return candidate
	return null


func _run() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	Input.emulate_mouse_from_touch = false
	Input.emulate_touch_from_mouse = false
	SettingsScript.set_value("language", "pt")
	var player := FakePlayer.new()
	var terrain := FakeTerrain.new()
	var session := FakeSession.new()
	var world := FakeWorld.new()
	root.add_child(player)
	root.add_child(terrain)
	root.add_child(session)
	root.add_child(world)
	var ui := UIScript.new()
	root.add_child(ui)
	await _frames()
	var layout := LayoutScript.new()
	ui.configure(player, terrain, world, session, layout)
	ui.marker_requested.connect(func(at: Vector3):
		_marker = at
		session.marker_received.emit({"position":at,"peer_id":1,"nick":"Local"}))
	ui.emote_requested.connect(func(id: String): _emote = id)
	ui.respawn_requested.connect(func(): _respawns += 1)
	ui.spectate_requested.connect(func(direction: int): _spectate = direction)
	ui.revive_requested.connect(func(id: int): _revives = id)
	for _build in range(180):
		if ui.minimap.is_map_ready():
			break
		await _frames(1)
	_check(ui.minimap.is_map_ready(), "A textura do minimapa termina sem bloquear um único frame com todas as amostras.")
	_check(is_equal_approx(ui.minimap.get_map_half_extent(), 288.0), "O mapa usa os limites do terreno real de 576m.")
	ui.minimap.set_expanded(true)
	for at in [Vector3.ZERO, Vector3(-288, 0, -288), Vector3(288, 0, 288), Vector3(-95, 0, 75)]:
		var restored: Vector3 = ui.minimap.map_to_world(ui.minimap.world_to_map(at))
		_check(Vector2(at.x, at.z).distance_to(Vector2(restored.x, restored.z)) < 0.001,
				"A projeção de coordenadas preserva a posição real: %s" % at)
		_check(is_equal_approx(restored.y, terrain.get_height(at.x, at.z)), "Marcar usa a altura do terreno amostrado.")
	ui.minimap.set_expanded(false)
	_check(layout.has_element("minimap") and layout.has_element("chat") and layout.has_element("emote_button"), "Os novos elementos entram no mesmo editor de HUD.")
	_check(not layout.has_element("kill_feed"), "O kill feed obrigatório não oferece opção para ocultá-lo.")
	_check(ui._stats_label.text.contains("3") and int(ui._stats.xp)==650 and int(ui._stats.level)==2, "O contador compacto usa kills reais e preserva XP/nível no estado da partida.")

	await _tap(ui.minimap.get_global_rect().get_center())
	_check(ui.minimap.expanded and player.controls.input_blocked, "Um toque amplia o mapa e bloqueia o combate durante a marcação.")
	var marker_point: Vector2 = ui.minimap.global_position + ui.minimap.world_to_map(Vector3(-95, 0, 75))
	await _tap(marker_point)
	_check(Vector2(_marker.x, _marker.z).distance_to(Vector2(-95, 75)) < 0.001, "Um toque no mapa ampliado emite a posição exata para aliados e marcador 3D.")
	_check(not ui.minimap._markers.is_empty(), "A confirmação da autoridade aparece no minimapa sem duplicar o marcador local.")
	session.marker_received.emit({"position": Vector3(80, 4, -120), "peer_id": 2, "nick": "Aliado"})
	_check(ui.minimap._markers.has("2"), "O minimapa recebe marcadores dos aliados pela sessão.")
	await _tap(ui.minimap.global_position + Vector2(40, 14))
	_check(not ui.minimap.expanded and not player.controls.input_blocked, "Tocar o título fecha o mapa e devolve os controles.")

	session.feed_event.emit({"kind": "kill", "killer": "Local", "victim": "Rival", "text": "Local eliminou Rival"})
	session.feed_event.emit({"kind": "join", "nick": "Amigo", "text": "Amigo entrou na partida"})
	await _tap(ui._chat_toggle.get_global_rect().get_center())
	_check(ui._chat_panel.visible, "O botão CHAT abre o painel sem emulação de mouse.")
	await _tap(ui._chat_input.get_global_rect().get_center())
	_check(ui._chat_input.has_focus() and player.controls.input_blocked,
			"Um toque no campo de mensagem dá foco e bloqueia ações durante a digitação.")
	var hud := HUDScript.new()
	root.add_child(hud)
	await _frames()
	_key(KEY_H)
	_key(KEY_I)
	_key(KEY_TAB)
	_check(not is_instance_valid(hud._editor) and not hud._inventory_editing and not paused,
			"Digitar H, Tab ou I no chat não abre editor ou inventário atrás da mensagem.")
	hud.queue_free()
	await _frames()
	ui._chat_input.text = "Olá, equipe!"
	var send := _button(ui, "Enviar")
	await _tap(send.get_global_rect().get_center())
	_check(session.chat_sent == "Olá, equipe!" and ui._chat_messages.text.contains("Local: Olá, equipe!"), "Enviar usa a sessão e exibe mensagens recebidas.")
	await _tap(ui._chat_toggle.get_global_rect().get_center())
	_check(not ui._chat_panel.visible and ui._feed_panel.visible, "Ocultar o chat mantém o kill feed visível.")
	_check(ui._feed_label.text.contains("Rival") and ui._feed_label.text.contains("Amigo"), "Kills e entradas do servidor aparecem no feed obrigatório.")

	await _tap(ui._widgets.emote_button.get_global_rect().get_center())
	_check(ui._emote_panel.visible and player.controls.input_blocked, "O seletor de emotes abre e bloqueia disparos por baixo.")
	await _tap(ui._chat_toggle.get_global_rect().get_center())
	_check(not ui._chat_panel.visible and ui._emote_panel.visible,
			"Tocar um botão atrás do seletor modal não abre outro painel.")
	_key(KEY_M)
	_check(not ui.minimap.expanded, "M não abre o mapa por cima do seletor de emotes.")
	await _tap(_button(ui, "Passinho Turbo").get_global_rect().get_center())
	_check(_emote == "shuffle_011" and not ui._emote_panel.visible and not player.controls.input_blocked, "Um toque escolhe o emote original e retorna à partida.")
	session.squad_invite_received.emit({"id": "invite_1", "from": 3, "nick": "Convidado"})
	await _frames()
	_check(ui._invite_panel.visible and player.controls.input_blocked, "Um convite de equipe precisa ser aceito pelo destinatário.")
	await _tap(_button(ui, "Aceitar").get_global_rect().get_center())
	_check(session.invite_response == ["invite_1", true] and not ui._invite_panel.visible, "Aceitar encaminha o convite correto ao servidor.")
	await _tap(ui._widgets.squad_button.get_global_rect().get_center())
	_check(ui._squad_panel.visible, "O painel de equipe abre por toque nativo.")
	await _tap(_button(ui, "Reviver (perto do aliado)").get_global_rect().get_center())
	_check(_revives == 2, "Reviver identifica o aliado caído sem alterar a autoridade de rede.")
	ui._squad_open = false
	ui._squad_panel.hide()
	ui._update_input_block()

	world.stats.alive = false
	ui.set_match_stats(world.stats)
	_check(ui._death_panel.visible and not ui._respawn_button.disabled, "A morte oferece escolha de espectar ou renascer.")
	await _frames(10)
	_check(_respawns == 0, "Passar tempo sem tocar no botão nunca solicita respawn automático.")
	await _tap(ui._next_button.get_global_rect().get_center())
	_check(_spectate == 1, "Próximo solicita espectar outro jogador.")
	await _tap(ui._respawn_button.get_global_rect().get_center())
	_check(_respawns == 1, "Renascer só é solicitado ao tocar no botão.")
	world.stats.downed = true
	world.stats.downed_remaining = 18.0
	ui.set_match_stats(world.stats)
	_check(not ui._respawn_button.visible and ui._death_detail.text.contains("18"), "Um jogador caído aguarda o resgate com tempo limitado, sem botão de respawn.")
	world.stats.alive = true
	world.stats.downed = false
	ui.set_match_stats(world.stats)
	_check(not ui._death_panel.visible and not player.controls.input_blocked, "Reviver devolve a interface e os controles de jogo.")
	paused = true
	await _frames()
	_check(not ui.minimap.visible and not ui._chat_toggle.visible and ui._feed_panel.visible,
			"Na pausa, os controles cedem a camada ao editor e o feed obrigatório permanece visível.")
	paused = false
	await _frames()
	_check(ui.minimap.visible and ui._chat_toggle.visible and not player.controls.input_blocked,
			"Retomar restaura os controles sem deixar captura ou bloqueio presos.")
	var modal_hud := HUDScript.new()
	root.add_child(modal_hud)
	await _frames()
	ui._on_invite({"id": "pending_2", "from": 3, "nick": "Convidado"})
	modal_hud.open_hud_editor()
	await _frames()
	modal_hud.close_active_overlay()
	_check(ui._invite_panel.visible and player.controls.input_blocked,
			"Fechar o editor restaura imediatamente um convite pendente sem liberar o combate por um quadro.")
	ui._respond_invite(false)
	modal_hud.queue_free()
	await _frames()

	layout.update("minimap", {"center": Vector2(0.8, 0.3), "scale": 1.25, "opacity": 0.65})
	_check(ui.minimap.get_global_rect().is_equal_approx(layout.get_rect("minimap", ui.size)) and is_equal_approx(ui.minimap.modulate.a, 0.65), "Posição, tamanho e opacidade do mapa seguem o editor existente.")
	layout.update("chat", {"visible": false})
	ui.set_chat_visible(true)
	_check(not ui._chat_panel.visible and ui._feed_panel.visible, "Ocultar mensagens pelo editor ainda preserva o kill feed.")
	_check(not ui.get_reserved_rects().is_empty(), "A interface expõe os retângulos para evitar disparos sob botões.")

	root.size = Vector2i(960, 540)
	root.content_scale_size = root.size
	await _frames()
	_check(Rect2(Vector2.ZERO, root.size).encloses(ui.minimap.get_global_rect()), "O minimapa continua dentro da tela menor em paisagem.")
	await _tap(ui._widgets.emote_button.get_global_rect().get_center())
	_check(ui._emote_panel.visible, "O botão de emotes continua tocável em 960×540.")
	ui._emote_open = false
	ui._emote_panel.hide()
	SettingsScript.set_value("language", "en")
	var english_hud := HUDScript.new()
	root.add_child(english_hud)
	await _frames()
	english_hud.configure_room("ENGLISH", 20)
	english_hud.set_health(80)
	english_hud.set_selected_weapon("shotgun")
	english_hud.set_ammo(2, true, 1.5)
	english_hud.set_zombie_status(2, 3, 4, 5, "zombies")
	_check(english_hud._health_label.text == "HEALTH  80 / 100" and english_hud._count_label.text == "Players: 20 / 32",
			"O idioma inglês aplica vida e lotação real de 32 jogadores.")
	_check(english_hud._weapon_label.text == "Shotgun" and english_hud._reload_label.text.begins_with("Reloading"),
			"O idioma inglês aplica nomes de armas e estado de recarga.")
	_check(english_hud._zombie_full_text.begins_with("WAVE 2") and english_hud._zombie_compact_text.contains("remaining"),
			"As ondas e os contadores também respeitam o idioma selecionado.")
	var actual_session := root.get_node_or_null("Session")
	if actual_session != null:
		var previous_mode: Variant = actual_session.get("game_mode")
		actual_session.set("game_mode", "pvp")
		english_hud.configure_room("DUEL", 2)
		_check(english_hud._count_label.text == "Players: 2 / 2", "A sala X1 informa seu limite real de dois jogadores.")
		actual_session.set("game_mode", previous_mode)
	english_hud.queue_free()
	SettingsScript.set_value("language", "pt")
	ui.queue_free()
	player.queue_free()
	terrain.queue_free()
	session.queue_free()
	world.queue_free()
	await _frames()
	print("Partida/minimapa 0.0.9: ", _checks - _failures, "/", _checks, " verificações aprovadas.")
	quit(1 if _failures > 0 else 0)
