extends SceneTree
## Toques reais, confirmação Equipar, prévia/identidade, música e permissão de horário.
const Profile = preload("res://scripts/profile_009.gd")
const Launcher = preload("res://scripts/launcher.gd")
const Settings = preload("res://scripts/user_settings.gd")
const Loader = preload("res://scripts/scene_loader.gd")
var checks := 0
var failures := 0
var finger := 1500
var lobby: Control
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func frames(count: int = 3) -> void:
	for index in count:
		await process_frame
func tap(button: Control) -> void:
	check(is_instance_valid(button), "O controle solicitado existe.")
	if not is_instance_valid(button): return
	finger += 1
	for pressed in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=finger
		event.position=button.get_global_rect().get_center()
		event.pressed=pressed
		root.push_input(event,true)
	await frames()
func drag_preview(preview: Control) -> void:
	finger += 1
	var origin:=preview.get_global_rect().get_center()
	var down:=InputEventScreenTouch.new()
	down.index=finger
	down.position=origin
	down.pressed=true
	root.push_input(down,true)
	var drag:=InputEventScreenDrag.new()
	drag.index=finger
	drag.position=origin+Vector2(70,0)
	drag.relative=Vector2(70,0)
	root.push_input(drag,true)
	var up:=InputEventScreenTouch.new()
	up.index=finger
	up.position=drag.position
	up.pressed=false
	root.push_input(up,true)
	await frames()
func run() -> void:
	root.size=Vector2i(1280,720)
	Input.emulate_mouse_from_touch=false
	Input.emulate_touch_from_mouse=false
	if not Profile.has_nick(): Profile.create_nick("Lobby_011")
	Profile.set_selected("skin","mr_shadow")
	Profile.set_selected("music","original")
	Profile.add_xp(750)
	Settings.set_value("language","pt")
	var session:=root.get_node("Session")
	session.set_game_mode("explore")
	lobby=Launcher.new()
	root.add_child(lobby)
	current_scene=lobby
	await frames(5)
	var preview:Control=lobby._shared_preview
	check(lobby._previews.size()==1,"A prévia é compartilhada sem criar vários mundos3D.")
	check(not preview.rotation_enabled and preview._identity.visible,"O lobby bloqueia a rotação e mostra a identidade acima da cabeça.")
	check(preview._identity.text==Profile.get_nick() and preview._identity_level_badge.text=="LVL "+str(Profile.get_level()),"O texto acima da cabeça usa nick e nível reais.")
	check(not lobby._skin_title.is_visible_in_tree() and not lobby._skin_subtitle.is_visible_in_tree(),"O lobby não exibe o nome/raridade da skin.")
	await drag_preview(preview)
	check(is_zero_approx(preview._yaw),"Arrastar no lobby não gira o personagem.")
	await tap(lobby._tabs.locker)
	check(lobby._locker_tabs.size()==7 and lobby._locker_pages.size()==7,"O armário preserva as categorias e inclui armas e cores de planador.")
	check(preview.rotation_enabled and not preview._identity.visible,"O armário permite rotação360 sem sobrepor a identidade.")
	check(lobby._skin_buttons.size()==5,"Os cinco personagens têm cartão normal de inventário.")
	for id in ["mr_shadow","tuneco","martin","kuro","maino"]:
		var before:=Profile.get_selected("skin")
		await tap(lobby._skin_buttons[id])
		check(preview.avatar.skin_id==id and preview.avatar._model_loaded,"O cartão apresenta o modelo real de "+id)
		check(Profile.get_selected("skin")==before,"A prévia de "+id+" não altera o equipamento salvo.")
		if id!=before: await tap(lobby._equip_button)
		check(Profile.get_selected("skin")==id and lobby._equip_button.disabled,"Equipar confirma e identifica "+id)
	await drag_preview(preview)
	check(absf(preview._yaw)>0.1,"Arrastar no armário gira a prévia.")
	await tap(lobby._tabs.play)
	check(is_zero_approx(preview._yaw) and not preview.rotation_enabled and preview.avatar.skin_id==Profile.get_selected("skin"),"Voltar ao lobby restaura a frente e a skin equipada.")
	await tap(lobby._tabs.locker)
	await tap(lobby._locker_tabs.emote)
	check(lobby._cosmetic_buttons.emote.size()==8,"A aba exibe as oito danças adquiridas.")
	await tap(lobby._cosmetic_buttons.emote.robot_011)
	check(preview.avatar.emote_id=="robot_011","A dança selecionada funciona na prévia da skin equipada.")
	lobby._wheel_slot.value=6
	var assign:=lobby.find_child("AssignEmoteWheel",true,false)
	await tap(assign)
	check(Profile.get_emote_wheel()[6]=="robot_011","A posição selecionada da roda é salva.")
	await tap(lobby._stop_emote_button)
	check(preview.avatar.emote_id.is_empty(),"Parar libera a animação da prévia.")
	await tap(lobby._locker_tabs.music)
	check(lobby._cosmetic_buttons.music.size()==2,"As faixas Clássica e Remix têm cartões próprios.")
	await tap(lobby._cosmetic_buttons.music.remix)
	check(lobby._cosmetic_status.modulate==Color("2997FF") and lobby._cosmetic_status.get_theme_color("font_color")==Color.WHITE,"O nome de um item raro mantém azul sem multiplicação por outra cor.")
	await create_timer(0.5,true).timeout
	check(Profile.get_selected("music")=="original" and lobby._audio.get_music_id()=="remix","Ouvir o Remix não altera a preferência padrão.")
	await tap(lobby._equip_button)
	check(Profile.get_selected("music")=="remix" and not lobby._audio.is_previewing(),"O Remix só fica equipado após confirmação manual.")
	await tap(lobby._tabs.settings)
	lobby._select_mode("zombies")
	check(not lobby.time_option.buttons[0].disabled and not lobby.cycle_option.buttons[0].disabled,"O modo Zumbi offline mantém os controles de horário.")
	lobby.time_option.select(4)
	var saved:=ConfigFile.new()
	saved.load("user://graphics.cfg")
	check(is_equal_approx(float(saved.get_value("world","zombie_time_of_day")),22.0),"A escolha noturna do modo Zumbi é salva.")
	lobby._select_mode("pvp")
	check(lobby.time_option.buttons[0].disabled and lobby._time_notice.visible,"O PVP bloqueia horário com explicação legível.")
	lobby.time_option.select(0)
	saved.load("user://graphics.cfg")
	check(is_equal_approx(float(saved.get_value("world","zombie_time_of_day")),22.0),"Alterações fora do Zumbi não sobrescrevem a preferência dele.")
	lobby._select_mode("zombies")
	session.room_code="UI_TEST_011"
	lobby._update_time_permission()
	check(lobby.time_option.buttons[0].disabled,"Uma sala online bloqueia a seleção mesmo no modo Zumbi.")
	session.room_code=""
	lobby._update_time_permission()
	check(not lobby.time_option.buttons[0].disabled,"Ao voltar ao offline Zumbi, a escolha manual funciona novamente.")
	var weak_preview:WeakRef=weakref(preview)
	var weak_audio:WeakRef=weakref(lobby._audio)
	lobby._suspend_lobby()
	check(not lobby._audio._music.playing,"Começar a transição interrompe a música.")
	check(Loader.go(self,"res://tests/fixtures/lobby_cleanup_target_010.tscn")==OK,"A saída usa o carregador existente.")
	for attempt in 180:
		await process_frame
		if current_scene!=null and current_scene.name=="AfterLobby" and not root.has_node("LoadingOverlay010"): break
	check(weak_preview.get_ref()==null and weak_audio.get_ref()==null,"A partida não retém palco nem leitores de música do lobby.")
	if current_scene!=null:current_scene.queue_free()
	await frames()
	await create_timer(0.3,true).timeout
	print("Lobby/interface0.1.1: ",checks-failures,"/",checks," verificações aprovadas.")
	quit(1 if failures else 0)
