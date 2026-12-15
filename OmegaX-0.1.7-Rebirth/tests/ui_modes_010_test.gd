extends SceneTree
## Fluxos de toque reais e mapa estático reutilizado da 0.1.0.
const UI = preload("res://scripts/match_ui_009.gd")
const Layout = preload("res://scripts/hud_layout.gd")
const Cosmetics = preload("res://scripts/cosmetic_catalog.gd")
const Profile = preload("res://scripts/profile_009.gd")
const HUD = preload("res://scripts/game_hud.gd")

class Controls extends Node:
	var input_blocked := false
	var transitions := 0
	func set_input_blocked(value: bool) -> void:
		input_blocked = value
		transitions += 1
class Player extends Node3D:
	var controls := Controls.new()
	var mannequin := Node3D.new()
	func _ready() -> void:
		add_child(controls)
		add_child(mannequin)
class Terrain extends Node3D:
	var queries := 0
	func get_map_half_extent() -> float: return 288.0
	func get_height(x: float, z: float) -> float:
		queries += 1
		return 3.0 + x * 0.01 + z * 0.02
	func get_normal(_x: float, _z: float) -> Vector3: return Vector3(-0.01, 1, -0.02).normalized()
	func is_water(x: float, z: float) -> bool: return Vector2(x, z).distance_to(Vector2(-95, 75)) < 30
class Forest extends Node3D:
	func get_tree_positions() -> PackedVector3Array:
		var trees := PackedVector3Array()
		for i in 780:
			trees.append(Vector3((i % 30) * 8 - 120, 0, (i / 30) * 8 - 100))
		return trees
class Houses extends Node3D:
	func get_building_positions() -> Array: return [Vector3(40, 0, 35)]
class SessionFake extends Node:
	signal chat_message_received(data: Dictionary)
	signal feed_event(data: Dictionary)
	signal marker_received(data: Dictionary)
	signal squad_invite_received(data: Dictionary)
	signal social_updated(data: Dictionary)
	signal game_mode_changed(mode: String)
	var game_mode := "explore"
	var in_room := false
	var peer_id := 1
	var replied: Array = []
	func is_in_room() -> bool: return in_room
	func get_player_profiles() -> Array:
		return [{"id": 1, "squad_id": 1, "nick": "Local"}, {"id": 2, "squad_id": 1, "nick": "Aliado"}]
	func get_squad_members() -> Array: return get_player_profiles()
	func respond_squad_invite(id: Variant, accepted: bool) -> void: replied = [id, accepted]
class World extends Node:
	signal match_stats_changed(data: Dictionary)
	signal lifecycle_changed(data: Dictionary)
	var _remotes: Dictionary = {}
	var queries := 0
	func get_match_stats() -> Dictionary:
		queries += 1
		return {"alive": true, "downed": false, "kills": 0, "zombie_kills": 2, "xp": 50, "level": 1, "respawn_remaining": 0.0}

var _checks := 0
var _failed := 0
var _finger := 1100
var _respawns := 0
var _emotes: Array[String] = []
func _initialize() -> void: call_deferred("run")
func check(ok: bool, caption: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		push_error(caption)
func frames(count := 2) -> void:
	for i in count: await process_frame
func tap(point: Vector2) -> void:
	_finger += 1
	var event := InputEventScreenTouch.new()
	event.index = _finger
	event.position = point
	event.pressed = true
	root.push_input(event, true)
	event = InputEventScreenTouch.new()
	event.index = _finger
	event.position = point
	root.push_input(event, true)
	await frames()
func button(node: Node, caption: String) -> BaseButton:
	for candidate in node.find_children("*", "BaseButton", true, false):
		if candidate.is_visible_in_tree() and (str(candidate.text) == caption or candidate.tooltip_text == caption): return candidate
	return null
func change_mode(ui: Control, session: SessionFake, mode: String, room: bool) -> void:
	session.game_mode = mode
	session.in_room = room
	ui._place()
	ui._stats_signature = ""
	ui.set_match_stats(ui._stats)
## O minimapa guarda um PNG em user:// pela assinatura do layout; a assinatura
## do terreno falso se repete entre execuções, então o cache é limpo para medir
## o bake de verdade (o jogo recria o cache quando precisa).
func clear_minimap_cache() -> void:
	for file in DirAccess.get_files_at("user://"):
		if file.begins_with("omega_minimap_") and file.ends_with(".png"):
			DirAccess.remove_absolute("user://" + file)
func run() -> void:
	clear_minimap_cache()
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size
	Input.emulate_mouse_from_touch = false
	Input.emulate_touch_from_mouse = false
	var stage := Node3D.new()
	root.add_child(stage)
	var terrain := Terrain.new()
	stage.add_child(terrain)
	var forest := Forest.new()
	forest.name = "Forest"
	stage.add_child(forest)
	stage.add_child(Houses.new())
	var player := Player.new()
	stage.add_child(player)
	var session := SessionFake.new()
	root.add_child(session)
	var world := World.new()
	root.add_child(world)
	var ui := UI.new()
	ui.name = "MatchUI009"
	root.add_child(ui)
	await frames()
	var layout := Layout.new()
	ui.configure(player, terrain, world, session, layout)
	ui.respawn_requested.connect(func(): _respawns += 1)
	ui.emote_requested.connect(func(id: String): _emotes.append(id))
	for i in 240:
		if ui.minimap.is_map_ready(): break
		await frames(1)
	check(ui.minimap.is_map_ready(), "O mapa termina em pequenas fatias e permanece funcional.")
	check(ui.minimap._static_bakes == 1, "A floresta e as casas são rasterizadas uma vez no fundo estático.")
	var baked: Image = ui.minimap._texture.get_image()
	check(not baked.is_empty() and baked.get_width() == 192, "Terreno e decoração permanecem numa textura do mapa real.")
	var texture_before: Texture2D = ui.minimap._texture
	var terrain_queries := terrain.queries
	var stats_queries := world.queries
	var transitions := player.controls.transitions
	for i in 100: ui.set_match_stats(ui._stats)
	await frames(30)
	check(terrain.queries == terrain_queries and ui.minimap._static_bakes == 1, "Atualizar jogadores não refaz relevo, casas ou árvores.")
	check(world.queries == stats_queries, "HUD usa sinais da partida e não copia progresso repetidamente por polling.")
	check(player.controls.transitions == transitions, "Estatísticas idênticas não reiniciam os controles de entrada.")
	check(not ui._chat_toggle.visible and not ui._feed_panel.visible and not ui._widgets.squad_button.visible, "Exploração solo não tem chat, feed nem equipe fictícia.")
	session.feed_event.emit({"kind": "kill", "killer": "Local", "victim": "Zumbi"})
	session.chat_message_received.emit({"nick": "Outro", "text": "Oi"})
	ui.set_chat_visible(true)
	check(ui._feed.is_empty() and ui._chat_history.is_empty() and not ui._chat_panel.visible, "Eventos de chat/feed são ignorados visualmente em Exploração.")
	ui.set_match_stats({"alive": false, "downed": false, "respawn_remaining": 0.0})
	check(ui._death_panel.visible and not ui._previous_button.visible and not ui._next_button.visible, "Morte em Exploração oferece renascimento sem tela de espectador.")
	check(not ui._death_detail.text.to_lower().contains("espect"), "O texto de morte não manda espectar no modo solo.")
	# O jogador só toca depois que a tela de morte foi posicionada e desenhada.
	await frames()
	await tap(ui._respawn_button.get_global_rect().get_center())
	await tap(ui._respawn_button.get_global_rect().get_center())
	check(_respawns == 2 and not ui._respawn_button.disabled, "Um pedido sem confirmação não prende RENASCER desativado para sempre.")
	ui.set_match_stats({"respawn_remaining": 3.0})
	check(ui._respawn_button.disabled, "O botão respeita apenas a espera autoritativa real.")
	ui.set_match_stats({"respawn_remaining": 0.0})
	check(not ui._respawn_button.disabled, "Fim da espera torna RENASCER tocável novamente.")
	ui.set_match_stats({"alive": true})
	change_mode(ui, session, "zombies", true)
	# 0.1.2+: toda sala online tem chat (ver ui_results_012); o feed segue competitivo.
	check(ui._chat_toggle.visible and not ui._feed_panel.visible and ui._widgets.squad_button.visible, "Sobrevivência em coop mantém resgate/convites e chat da sala, sem feed competitivo.")
	ui._on_invite({"id": 8, "nick": "Aliado"})
	await frames()
	await tap(button(ui, "Aceitar").get_global_rect().get_center())
	check(session.replied == [8, true], "O minimapa não captura o toque no botão Aceitar de um convite.")
	ui.set_match_stats({"alive": false, "downed": false})
	check(not ui._previous_button.visible and not ui._next_button.visible, "Sobrevivência também não mostra seleção de espectadores.")
	ui.set_match_stats({"alive": true})
	change_mode(ui, session, "pvp", true)
	check(ui._chat_toggle.visible, "PVP conectado preserva chat e informações de combate.")
	session.feed_event.emit({"kind": "kill", "killer": "Local", "victim": "Rival"})
	check(ui._feed_panel.visible and ui._feed_label.text.contains("Rival"), "PVP mantém o feed de eliminações independente do chat.")
	ui.set_chat_visible(false)
	check(ui._feed_panel.visible, "Ocultar o chat em PVP não oculta seu feed.")
	ui.set_match_stats({"alive": false, "downed": false})
	check(ui._previous_button.visible and ui._next_button.visible, "Apenas PVP conectado oferece espectadores.")
	ui.set_match_stats({"alive": true})
	var hud := HUD.new()
	root.add_child(hud)
	await frames()
	hud.hud_layout.set_option("room_mode", 2)
	hud.configure_room("", 1)
	check(not hud._room_panel.visible and hud._count_label.text.is_empty(), "Preferência antiga não força contagem de jogadores no solo.")
	hud.configure_room("TEST", 2)
	check(hud._room_panel.visible, "Informação de jogadores permanece disponível numa sala real.")
	hud.queue_free()
	await frames()
	var map_rect: Rect2 = ui.minimap.get_global_rect()
	check(map_rect.position.x>ui.size.x*0.68 and map_rect.position.y<ui.size.y*0.1 and not map_rect.intersects(Layout.default_rect("camera",ui.size)), "O minimapa fica no canto superior direito e libera o botão real da câmera.")
	await tap(ui.minimap.global_position + ui.minimap.get_close_rect().get_center())
	check(not ui.minimap.visible and ui._map_toggle.visible, "X destacado fecha o minimapa e mantém um botão para reabrir.")
	await tap(ui._map_toggle.get_global_rect().get_center())
	check(ui.minimap.visible and not ui.minimap.expanded, "MAPA + reabre o minimapa sem perder suas informações.")
	await tap(ui._map_toggle.get_global_rect().get_center())
	check(ui.minimap.expanded and player.controls.input_blocked, "O botão permite ampliar o mapa e marcar sem disparos por baixo.")
	var exact := Vector3(123, 0, -88)
	var restored: Vector3 = ui.minimap.map_to_world(ui.minimap.world_to_map(exact))
	check(Vector2(exact.x, exact.z).distance_to(Vector2(restored.x, restored.z)) < 0.001, "Fechar/ampliar conserva escala e coordenadas exatas.")
	await tap(ui.minimap.global_position + ui.minimap.get_close_rect().get_center())
	check(not ui.minimap.visible and not player.controls.input_blocked, "X também fecha o mapa ampliado e devolve o controle.")
	# 0.1.6+: a partida usa a roda de 8 favoritos (escolhidos no armário).
	var expected_emotes: Array[String] = []
	for wheel_id in Profile.get_emote_wheel():
		var entry: Dictionary = Cosmetics.get_emote(str(wheel_id))
		await tap(ui._widgets.emote_button.get_global_rect().get_center())
		var chosen := button(ui, str(entry.name))
		check(is_instance_valid(chosen), "A roda permite escolher o favorito: %s." % entry.name)
		if is_instance_valid(chosen): await tap(chosen.get_global_rect().get_center())
		expected_emotes.append(str(entry.id))
	await tap(ui._widgets.emote_button.get_global_rect().get_center())
	await tap(button(ui, "PARAR").get_global_rect().get_center())
	expected_emotes.append("")
	check(expected_emotes.size() == 9 and _emotes == expected_emotes, "Os oito favoritos da roda podem ser alternados e interrompidos.")
	var second := UI.new()
	root.add_child(second)
	await frames()
	terrain_queries = terrain.queries
	second.configure(player, terrain, world, session, Layout.new())
	check(second.minimap.is_map_ready() and second.minimap._texture == texture_before and terrain.queries <= terrain_queries + 1, "Nova interface reutiliza o mesmo mapa pronto sem repetir dezenas de milhares de amostras.")
	second.queue_free()
	ui.queue_free()
	world.queue_free()
	session.queue_free()
	stage.queue_free()
	await frames()
	print("HUD e modos 0.1.0: ", _checks - _failed, "/", _checks, " verificações aprovadas.")
	clear_minimap_cache()
	quit(1 if _failed else 0)
