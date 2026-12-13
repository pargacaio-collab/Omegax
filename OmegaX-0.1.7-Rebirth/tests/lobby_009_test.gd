extends SceneTree
## Perfil, lobby, armário e toque nativo sem emulação global.
const Profile = preload("res://scripts/profile_009.gd")
const Settings = preload("res://scripts/user_settings.gd")
const Launcher = preload("res://scripts/launcher.gd")
const Loader = preload("res://scripts/scene_loader.gd")
var _checks := 0
var _failures := 0
var _finger := 800
var _lobby: Control
var _backups: Dictionary = {}

func _initialize() -> void:
 call_deferred("_run")
func _check(value: bool, message: String) -> void:
 _checks += 1
 if not value:
  _failures += 1
  push_error(message)
func _frames() -> void:
 await process_frame
 await process_frame
func _touch(id: int, point: Vector2, pressed: bool, canceled := false) -> void:
 var event := InputEventScreenTouch.new()
 event.index=id
 event.position=point
 event.pressed=pressed
 event.canceled=canceled
 root.push_input(event,true)
func _tap(control: Control) -> void:
 var ancestor:=control.get_parent()
 while ancestor!=null:
  if ancestor is ScrollContainer:
   ancestor.ensure_control_visible(control)
   await _frames()
   break
  ancestor=ancestor.get_parent()
 _finger+=1
 var point:=control.get_global_rect().get_center()
 _touch(_finger,point,true)
 _touch(_finger,point,false)
 await _frames()
func _swipe(start: Vector2, finish: Vector2) -> void:
 _finger+=1
 _touch(_finger,start,true)
 var previous:=start
 for step in range(1,7):
  var point:=start.lerp(finish,float(step)/6.0)
  var event:=InputEventScreenDrag.new()
  event.index=_finger
  event.position=point
  event.relative=point-previous
  root.push_input(event,true)
  previous=point
 _touch(_finger,finish,false)
 await _frames()
func _button(caption: String) -> BaseButton:
 for control in _lobby.find_children("*","BaseButton",true,false):
  if str(control.get("text"))==caption and control.is_visible_in_tree():return control
 return null
func _run() -> void:
 for path in [Profile.PATH,Settings.PATH,"user://graphics.cfg"]:
  _backups[path]=FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null
  if FileAccess.file_exists(path):DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
 Profile.reload()
 Settings._cache.clear()
 Input.emulate_mouse_from_touch=false
 Input.emulate_touch_from_mouse=false
 root.size=Vector2i(1280,720)
 root.content_scale_size=root.size
 await _frames()
 var initial_id:=Profile.get_user_id()
 _check(initial_id.begins_with("local_") and initial_id.length()>32,"O perfil possui identificador aleatório permanente.")
 _check(not Profile.has_nick(),"Um perfil novo exige a criação do nick.")
 _check(not Profile.create_nick("ab").ok and not Profile.create_nick("nome com espaço").ok,"Nicks curtos e inválidos são recusados.")
 _lobby=Launcher.new()
 root.add_child(_lobby)
 await _frames()
 _check(_lobby._modal_kind=="nick","O lobby bloqueia o primeiro acesso com a criação do nick.")
 var old_page:String=_lobby._current_page
 await _tap(_lobby._tabs.locker)
 _check(_lobby._current_page==old_page,"O diálogo de nick impede acionar abas ao fundo.")
 _lobby._nick_input.text="João_009"
 await _tap(_button("CONFIRMAR NICK PERMANENTE"))
 # 0.1.7: a criação mostra uma camada "CARREGANDO" de ~0,6 s que segura o toque.
 for _wait in 240:
  if not _lobby._nick_loading:break
  await process_frame
 await _frames()
 _check(Profile.has_nick() and Profile.get_nick()=="João_009" and _lobby._modal==null,"Um toque confirma e salva o nick permanente.")
 _check(not Profile.create_nick("OutroNick").ok,"O nick não pode ser alterado depois da criação.")
 Profile.reload()
 _check(Profile.get_user_id()==initial_id and Profile.get_nick()=="João_009","Nick e identificador sobrevivem à recarga do perfil.")
 var data:Dictionary=Profile.add_xp(650)
 _check(int(data.level)==2 and int(data.xp)==650,"Experiência acumulada sobe o nível a cada 500 XP.")
 _lobby._update_profile()
 _check(_lobby._level_label.text.contains("2") and _lobby._xp_bar.value==150,"Cabeçalho e progresso exibem o nível real do perfil.")
 await _tap(_lobby._tabs.locker)
 _check(_lobby._current_page=="locker" and _lobby._pages.locker.visible,"O armário abre por toque nativo.")
 await _tap(_lobby._skin_buttons.martin)
 await _tap(_lobby._equip_button)
 _check(Profile.get_selected("skin")=="martin" and _lobby._cosmetic_status.text.to_upper().contains("MARTIN"),"Confirmar Equipar aplica a skin ao perfil e à prévia.")
 await _tap(_lobby._locker_tabs.emote)
 await _tap(_lobby._cosmetic_buttons.emote.fusion_011)
 await _tap(_lobby._equip_button)
 _check(Profile.get_selected("emote")=="fusion_011","Um emote original pode ser equipado por toque.")
 _lobby._equip("wrap","nebula")
 _lobby._equip("melee","circuit")
 Profile.reload()
 _check(Profile.get_selected("wrap")=="nebula" and Profile.get_selected("melee")=="circuit","Envelope e ferramenta equipados persistem.")
 _check(_lobby._previews.size()==1 and _lobby._previews[0].has_method("set_skin"),"O lobby e o armário compartilham uma única prévia 3D.")
 await _tap(_lobby._tabs.play)
 await _tap(_lobby._mode_buttons.pvp)
 _check(_lobby._next_game_mode=="pvp" and _lobby.start_button.text=="ENCONTRAR SALA","PVP X1 encaminha para salas e informa a exigência de outro jogador.")
 await _tap(_lobby._mode_buttons.zombies)
 _check(_lobby._next_game_mode=="zombies","O modo de zumbis pode ser selecionado sem iniciar acidentalmente.")
 await _tap(_lobby._tabs.settings)
 _check(_lobby._current_page=="settings","Todas as configurações possuem aba própria.")
 var fps:BaseButton=_button("Mostrar FPS")
 _lobby._menu_scroll.ensure_control_visible(fps)
 await _frames()
 await _tap(fps)
 _check(bool(Settings.get_value("show_fps",false)),"Mostrar FPS responde ao toque e salva a preferência.")
 var sliders:Array=_lobby._pages.settings.find_children("*","HSlider",true,false)
 var camera_slider:HSlider=sliders[0]
 _lobby._menu_scroll.ensure_control_visible(camera_slider)
 await _frames()
 var rect:=camera_slider.get_global_rect()
 await _swipe(rect.position+Vector2(rect.size.x*.25,rect.size.y*.5),rect.position+Vector2(rect.size.x*.65,rect.size.y*.5))
 _check(float(Settings.get_value("camera_sensitivity_x",1.0))>1.7,"Arrastar horizontalmente ajusta a sensibilidade da câmera.")
 var old_value:float=camera_slider.value
 var old_scroll:int=_lobby._menu_scroll.scroll_vertical
 rect=camera_slider.get_global_rect()
 var point:=rect.position+Vector2(rect.size.x*.5,rect.size.y*.5)
 await _swipe(point,point+Vector2(0,-135))
 _check(_lobby._menu_scroll.scroll_vertical>old_scroll and is_equal_approx(camera_slider.value,old_value),"Arrastar verticalmente sobre um ajuste rola a lista e preserva seu valor.")
 _lobby._menu_scroll.ensure_control_visible(_lobby.quality_option.buttons[2])
 await _frames()
 await _tap(_lobby.quality_option.buttons[2])
 _check(str(get_meta("graphics_quality",""))=="high","O perfil gráfico escolhido é aplicado à próxima partida.")
 var quality_file:=ConfigFile.new()
 quality_file.load("user://graphics.cfg")
 _check(quality_file.get_value("graphics","quality","")=="high" and not quality_file.has_section_key("graphics","renderer"),"A configuração gráfica salva não introduz seleção de renderizador.")
 var google:=_button("LOGIN GOOGLE · EM PREPARAÇÃO")
 _check(google!=null and google.disabled,"Login Google não simula autenticação sem serviço configurado.")
 _lobby._notification(Control.NOTIFICATION_WM_GO_BACK_REQUEST)
 await _frames()
 _check(_lobby._modal_kind=="pause" and not quit_on_go_back,"Voltar do Android abre o menu rápido e não encerra o jogo.")
 await _tap(_button("CONTINUAR"))
 _check(_lobby._modal==null,"Continuar fecha o menu rápido por toque.")
 _lobby._notification(Control.NOTIFICATION_APPLICATION_PAUSED)
 _lobby._notification(Control.NOTIFICATION_APPLICATION_RESUMED)
 await _frames()
 _check(_lobby._modal_kind=="pause","Ao voltar da suspensão, o lobby apresenta o menu rápido.")
 _lobby._close_modal()
 await _frames()
 await _tap(_lobby._tabs.friends)
 _lobby._chat_input.text="Teste offline"
 await _tap(_button("ENVIAR"))
 _check(_lobby._chat_log.text.contains("Entre em uma sala"),"O chat informa quando ainda não existe uma conexão real.")
 Profile.add_friend("local_outro","Amigo")
 _check(Profile.get_friends().size()==1,"Amigos locais podem ser persistidos por identificador.")
 _check(Profile.add_friend("local_outro","Amigo")==OK and Profile.get_friends().size()==1,"Adicionar novamente não duplica um amigo.")
 _check(Loader.go(self,"res://nao_existe.tscn")==ERR_FILE_NOT_FOUND,"O carregador recusa cenas inexistentes sem mudar de tela.")
 var music:AudioStream=load("res://audio/menu/project_x_night.ogg")
 _check(music!=null and music.get_length()>40,"A trilha original possui áudio real com mais de 40 segundos.")
 _check(not Input.emulate_mouse_from_touch and not Input.emulate_touch_from_mouse,"O lobby mantém a emulação global de toque e mouse desligada.")
 _lobby.queue_free()
 await _frames()
 # O mixer de áudio tem seu próprio relógio, mesmo no driver Dummy.
 await create_timer(0.3).timeout
 for path in _backups:
  if _backups[path]==null:
   DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
  else:
   var file:=FileAccess.open(path,FileAccess.WRITE)
   file.store_buffer(_backups[path])
 Profile.reload()
 Settings._cache.clear()
 print("Lobby 0.0.9: ",_checks-_failures,"/",_checks," verificações aprovadas.")
 quit(1 if _failures else 0)
