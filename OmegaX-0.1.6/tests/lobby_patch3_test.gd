extends SceneTree
## Toque passa pelo viewport real: reproduz a configuração que prendia o PopupMenu.
const Profile = preload("res://scripts/profile_009.gd")
const Launcher = preload("res://scripts/launcher.gd")
const Rules = preload("res://network/pvp_rules_012.gd")
const About = preload("res://scripts/project_x_about_013.gd")
class Room extends Node:
	signal pvp_options_changed(options: Dictionary)
	signal social_updated(data: Dictionary)
	var peer_id := 1
	var room_owner := 1
	var match_running := false
	var options := {"max_players":32,"team_mode":"ffa","team_count":2,"assignments":{}}
	var profiles: Array = []
	func is_in_room() -> bool: return true
	func get_pvp_options() -> Dictionary: return options.duplicate(true)
	func get_player_profiles() -> Array: return profiles.duplicate(true)
	func set_pvp_options(value: Dictionary) -> void:
		options = Rules.clean_options(value)
		pvp_options_changed.emit(options)
	func assign_pvp_team(peer: int, team: int) -> bool:
		if peer_id != room_owner: return false
		options.assignments[peer] = team
		pvp_options_changed.emit(options)
		return true
var checks := 0
var failures := 0
var menu: Control
var finger := 81
var capture := false
func _initialize() -> void: call_deferred("run")
func check(value: bool, caption: String) -> void:
	checks += 1
	if not value: failures += 1; push_error(caption)
func frames(count: int = 3) -> void:
	for index in count: await process_frame
	if capture: await RenderingServer.frame_post_draw
func touch(point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger; event.position = point; event.pressed = pressed
	root.push_input(event,true)
func tap(control: Control) -> void:
	finger += 1
	var point := control.get_global_rect().get_center()
	touch(point,true); touch(point,false)
	await frames()
func swipe(start: Vector2, finish: Vector2) -> void:
	finger += 1; touch(start,true)
	for index in range(1,7):
		var event := InputEventScreenDrag.new()
		event.index = finger; event.position = start.lerp(finish,float(index)/6.0)
		event.relative = (finish-start)/6.0; root.push_input(event,true)
	touch(finish,false); await frames()
func save(name: String) -> void:
	if not capture: return
	await frames(8)
	DirAccess.make_dir_recursive_absolute("res://docs/validacao-patch3-012/lobby")
	root.get_texture().get_image().save_png("res://docs/validacao-patch3-012/lobby/"+name+".png")
func button(caption: String) -> Button:
	for candidate in menu.find_children("*","Button",true,false):
		if candidate.text == caption and candidate.is_visible_in_tree(): return candidate
	return null
func run() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	Input.emulate_mouse_from_touch = false
	if not Profile.has_nick(): Profile.create_nick("LobbyPatch3")
	root.size = Vector2i(640,360) if "--small" in OS.get_cmdline_user_args() else Vector2i(1280,720); root.content_scale_size = root.size
	menu = Launcher.new(); root.add_child(menu); current_scene = menu
	await frames()
	check(not menu.find_child("GameVersion",true,false).text.contains(About.CREATOR),"Autor removido do rodapé do lobby")
	var preview: Control = menu._shared_preview
	var before_clock: float = preview.avatar._clock
	await create_timer(.15).timeout
	check(preview.avatar._clock > before_clock,"Skin inicial continua respirando em idle")
	var emotes: Button = menu.find_child("OpenEmotes",true,false)
	check(emotes.size.x <= 180 and emotes.size_flags_horizontal == Control.SIZE_SHRINK_CENTER,"Emotes compacto e centralizado")
	var preview_size := preview.size
	preview.size = Vector2(820,540); preview._resize_viewport()
	check(preview._container.stretch_shrink == 1,"Prévia larga usa pixels nativos sem queda abrupta para meia resolução")
	preview.size = preview_size; preview._resize_viewport(); await frames()
	await save("01-lobby")
	await tap(menu._mode_buttons.pvp)
	await tap(menu._pvp_settings_button)
	check(menu._modal_kind == "pvp","Configuração PVP abre pelo toque real")
	var panel: Control = menu._modal.find_child("PvpHostSettings012",true,false)
	check(panel != null and panel.find_children("*","PopupMenu",true,false).is_empty(),"Seletores PVP não criam janela popup que prende o toque")
	check(panel._capacity.item_count == 31 and panel._teams.item_count == 15,"Todos os limites de2..32 jogadores e2..16 equipes preservados")
	var room := Room.new(); root.add_child(room)
	for id in range(1,33): room.profiles.append({"id":id,"nick":"Jogador_%d"%id})
	panel.configure(room); await frames()
	await tap(panel._capacity._previous)
	check(int(room.options.max_players) == 31,"Toque no seletor altera capacidade autoritativa proposta")
	await tap(panel._capacity._next)
	check(int(room.options.max_players) == 32,"Capacidade32 continua selecionável sem popup")
	await tap(panel._mode._next)
	check(room.options.team_mode == "auto","Equipes automáticas selecionáveis no modal")
	await tap(panel._mode._next)
	check(room.options.team_mode == "manual" and panel._members.get_child_count() == 32,"Equipes manuais exibem os32 participantes reais")
	var scroll: ScrollContainer = panel.get_parent()
	var area := scroll.get_global_rect()
	await swipe(Vector2(area.position.x+8,area.end.y-12),Vector2(area.position.x+8,area.position.y+10))
	check(scroll.scroll_vertical > 40,"Arrasto vertical rola participantes sem travar a sala")
	await save("02-pvp-manual-scroll")
	await tap(button("CONCLUÍDO"))
	check(menu._modal == null,"Concluído responde após mudar opções e arrastar")
	await tap(menu._tabs.settings)
	check(menu._current_page == "settings","Lobby volta a responder após fechar sala PVP")
	var about_button: Button = menu.find_child("ProjectXAboutButton",true,false)
	menu._menu_scroll.ensure_control_visible(about_button); await frames()
	await tap(about_button)
	check(menu._modal_kind == "about","Sobre a Project X acessível nas configurações")
	var about: Control = menu._modal.find_child("ProjectXAbout013",true,false)
	check(about != null and about.find_child("ProjectXLogo",true,false).texture != null,"Painel exibe logo real da equipe")
	var creator_seen := false
	for label in about.find_children("*","Label",true,false): creator_seen = creator_seen or label.text == About.CREATOR
	check(creator_seen,"Nome do criador aparece na opção Sobre")
	await save("03-project-x-about")
	await tap(button("VOLTAR"))
	check(menu._modal == null,"Sobre fecha por toque")
	menu.queue_free(); room.queue_free(); await frames(4)
	await create_timer(.2).timeout
	print("Lobby Patch3: ",checks-failures,"/",checks)
	quit(1 if failures else 0)
