extends SceneTree
## Caminho real do Project X até o lobby, passando pelo carregador por thread.
const Profile=preload("res://scripts/profile_009.gd")
const Prepare=preload("res://scripts/game_prepare_020.gd")
var checks:=0
var failures:=0
var backup:Variant
func _initialize()->void:call_deferred("run")
func check(value:bool,message:String)->void:
 checks+=1
 if not value:
  failures+=1
  push_error(message)
func run()->void:
 backup=FileAccess.get_file_as_bytes(Profile.PATH) if FileAccess.file_exists(Profile.PATH) else null
 if backup!=null:DirAccess.remove_absolute(ProjectSettings.globalize_path(Profile.PATH))
 Profile.reload()
 # A preparação da primeira abertura (0.2.0) tem teste próprio; aqui o caminho é o de quem já preparou.
 var prep_backup:Variant=FileAccess.get_file_as_bytes(Prepare.FLAG) if FileAccess.file_exists(Prepare.FLAG) else null
 Prepare.mark_prepared(0.0,0)
 root.size=Vector2i(1280,720)
 root.content_scale_size=root.size
 var boot:Control=load("res://scenes/boot.tscn").instantiate()
 root.add_child(boot)
 current_scene=boot
 await process_frame
 var copyright_found:=false
 var creator_found:=false
 for label in boot.find_children("*","Label",true,false):
  copyright_found=copyright_found or "Project X" in label.text
  creator_found=creator_found or preload("res://scripts/project_x_about_013.gd").CREATOR in label.text
 check(copyright_found and not creator_found,"A tela inicial exibe Project X sem o nome do criador fora da opção Sobre.")
 var deadline:=Time.get_ticks_msec()+10000
 var saw_loading:=false
 var reached_lobby:=false
 while Time.get_ticks_msec()<deadline:
  await process_frame
  if current_scene==null:continue
  saw_loading=saw_loading or current_scene.scene_file_path=="res://scenes/loading.tscn"
  if current_scene.scene_file_path=="res://scenes/launcher.tscn":
   reached_lobby=true
   break
 check(saw_loading,"A abertura passa por uma tela de carregamento real.")
 check(reached_lobby,"O preload por thread conclui a transição até o lobby.")
 if reached_lobby:
  await process_frame
  await process_frame
  check(current_scene._modal_kind=="nick","O novo perfil continua exigindo nick depois da abertura completa.")
  check(not quit_on_go_back and not auto_accept_quit,"A abertura não restaura a saída automática do Android.")
 if current_scene!=null:
  current_scene.queue_free()
  current_scene=null
 await process_frame
 await create_timer(.1).timeout
 if backup==null:
  DirAccess.remove_absolute(ProjectSettings.globalize_path(Profile.PATH))
 else:
  var f:=FileAccess.open(Profile.PATH,FileAccess.WRITE)
  f.store_buffer(backup)
 Profile.reload()
 if prep_backup==null:
  Prepare.forget()
 else:
  var pf:=FileAccess.open(Prepare.FLAG,FileAccess.WRITE)
  pf.store_buffer(prep_backup)
 print("Boot/loading 0.0.9: ",checks-failures,"/",checks," verificações aprovadas.")
 quit(1 if failures else 0)
