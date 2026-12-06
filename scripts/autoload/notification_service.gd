extends Node
## Interface única de notificações do sistema.
## Implementação: plugin Android "SunTimeUsb" (Build 2), que também publica
## notificações locais (NotificationCompat). Sem o plugin (Build 1 ou desktop),
## enviar() retorna false e o app usa só o banner em primeiro plano.
## Importante: sem serviço em segundo plano, o app só recebe dados e alerta enquanto está aberto.

const PLUGIN := "SunTimeUsb"
const PERMISSAO := "android.permission.POST_NOTIFICATIONS"

var _plugin: Object = null


func _ready() -> void:
	if Engine.has_singleton(PLUGIN):
		_plugin = Engine.get_singleton(PLUGIN)


func disponivel() -> bool:
	return _plugin != null and _plugin.has_method("notificar")


## Pede POST_NOTIFICATIONS (Android 13+). Nas outras plataformas não faz nada.
func pedir_permissao() -> void:
	if OS.get_name() != "Android":
		return
	if _plugin and _plugin.has_method("pedir_permissao_notificacoes"):
		_plugin.pedir_permissao_notificacoes()
	else:
		OS.request_permission(PERMISSAO)


## Envia uma notificação do sistema. Retorna false se não houver implementação.
func enviar(titulo: String, corpo: String) -> bool:
	if not disponivel():
		return false
	return bool(_plugin.notificar(titulo, corpo))
