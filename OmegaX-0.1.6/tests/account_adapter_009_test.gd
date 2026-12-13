extends SceneTree
## Contrato opcional de contas: validação de respostas, sem serviço ou login fictício no produto.
const Accounts=preload("res://scripts/account_service_009.gd")
var checks:=0
var failures:=0
var errors:Array[String]=[]
var signed_profiles:Array[Dictionary]=[]
var authorization_count:=0
func _initialize() -> void:call_deferred("run")
func check(value:bool,message:String)->void:
 checks+=1
 if not value:
  failures+=1
  push_error(message)
func respond(service:Node,action:String,status:int,data:Dictionary)->void:
 service._action=action
 service._on_response(HTTPRequest.RESULT_SUCCESS,status,PackedStringArray(),JSON.stringify(data).to_utf8_buffer())
func run()->void:
 var service:=Accounts.new()
 root.add_child(service)
 service.set_process(false)
 service.request_failed.connect(func(action:String,message:String):errors.append(action+":"+message))
 service.signed_in.connect(func(profile:Dictionary):signed_profiles.append(profile))
 service.google_authorization_required.connect(func(_details:Dictionary):authorization_count+=1)
 check(not service.is_configured(),"A configuração padrão não presume um serviço publicado.")
 check(service.probe()==ERR_UNCONFIGURED and not service.is_signed_in(),"Sem configuração, consultar o serviço falha e não autentica.")
 check(service.begin_google_sign_in()==ERR_UNAVAILABLE,"Google permanece indisponível sem suporte confirmado.")
 check(service.fetch_profile()==ERR_UNAUTHORIZED,"Perfil remoto exige uma sessão autenticada real.")
 service.base_url="http://accounts.example.invalid"
 check(not service.is_configured(),"HTTP remoto sem TLS é recusado.")
 service.base_url="https://user:password@example.invalid"
 check(not service.is_configured(),"Credenciais na URL são recusadas.")
 service.base_url="http://127.0.0.1:8765"
 check(not service.is_configured(),"HTTP local também exige opção explícita de desenvolvimento.")
 service.allow_local_http=true
 check(service.is_configured(),"HTTP loopback só funciona com permissão de desenvolvimento.")
 service.base_url="https://accounts.example.invalid"
 service.google_client_id="public-client-id"
 check(service.is_configured() and not service.can_google_sign_in(),"Uma URL e client ID não simulam capacidade Google.")
 respond(service,"capabilities",200,{"api_version":2,"capabilities":{"google_browser":true}})
 check(service.get_capabilities().is_empty(),"Protocolos incompatíveis não habilitam funcionalidades.")
 respond(service,"capabilities",200,{"api_version":1,"capabilities":{"google_browser":true,"friends":true,"profile":true}})
 check(service.can_google_sign_in() and service.supports("friends"),"A versão e as capacidades válidas habilitam somente o suporte declarado.")
 respond(service,"google_start",200,{"authorization_url":"javascript:alert(1)","session_id":"invalid"})
 check(authorization_count==0 and not service.is_signed_in(),"Uma URL de autorização insegura não pode abrir o navegador.")
 respond(service,"google_start",200,{"authorization_url":"https://accounts.example.invalid/authorize","session_id":"random-session-id","expires_in":180,"poll_interval":3})
 check(authorization_count==1 and not service.is_signed_in(),"Uma autorização iniciada aguarda confirmação; ela ainda não é um login.")
 respond(service,"google_poll",200,{"status":"pending"})
 check(signed_profiles.is_empty() and not service.is_signed_in(),"Polling pendente não fabrica uma conta autenticada.")
 respond(service,"google_poll",200,{"status":"complete","access_token":"test-token","profile":{}})
 check(signed_profiles.is_empty() and not service.is_signed_in(),"Resposta sem perfil é recusada mesmo se houver token.")
 respond(service,"google_poll",200,{"status":"complete","access_token":"test-token","profile":{"profile_id":"verified-id","nick":"VerifiedNick"}})
 check(signed_profiles.size()==1 and service.is_signed_in(),"O adaptador só entrega a sessão após resposta completa e válida.")
 check(not FileAccess.file_exists(Accounts.CONFIG_PATH),"O token não é gravado no arquivo de configuração.")
 service.logout()
 check(not service.is_signed_in() and service._session_id.is_empty(),"Sair apaga token e autorização em memória.")
 respond(service,"friends",401,{"message":"Sessão expirada"})
 check(not service.is_signed_in() and errors[-1].contains("Sessão expirada"),"O erro de autenticação real não é convertido em sucesso.")
 service.queue_free()
 await process_frame
 print("Account adapter 0.0.9: ",checks-failures,"/",checks," verificações aprovadas.")
 quit(1 if failures else 0)
