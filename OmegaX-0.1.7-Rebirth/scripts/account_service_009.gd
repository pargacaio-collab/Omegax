class_name OmegaAccountService
extends Node
## Adaptador opcional para um serviço HTTPS real. Nenhuma autenticação é simulada.
## Tokens existem apenas em memória; segredos OAuth pertencem ao servidor.

signal capabilities_changed(capabilities: Dictionary)
signal request_completed(action: String, response: Dictionary)
signal request_failed(action: String, message: String)
signal google_authorization_required(details: Dictionary)
signal signed_in(profile: Dictionary)
signal signed_out

const CONFIG_PATH := "user://omega_x_accounts.cfg"
const PROJECT_CONFIG_PATH := "res://network/account_service.cfg"
var base_url := ""
var google_client_id := ""
var allow_local_http := false
var _capabilities: Dictionary = {}
var _capabilities_verified := false
var _http: HTTPRequest
var _action := ""
var _access_token := ""
var _session_id := ""
var _poll_interval := 3.0
var _poll_clock := 0.0
var _expires_at := 0
var _authorization_url := ""
var _pending_progress := false
var _sync_clock := 0.0


func _ready() -> void:
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) != OK:
		config.load(PROJECT_CONFIG_PATH)
	base_url = str(config.get_value("accounts", "base_url", "")).strip_edges().trim_suffix("/")
	google_client_id = str(config.get_value("accounts", "google_client_id", "")).strip_edges()
	allow_local_http = bool(config.get_value("accounts", "allow_local_http", false))
	_http = HTTPRequest.new()
	_http.timeout = 15
	_http.body_size_limit = 1048576
	_http.request_completed.connect(_on_response)
	add_child(_http)
	set_process(false)


func is_configured() -> bool:
	if base_url.contains("@") or base_url.contains("?") or base_url.contains("#"):
		return false
	if base_url.begins_with("https://") and base_url.length() > 8:
		return true
	if allow_local_http:
		return base_url.begins_with("http://127.0.0.1:") or base_url.begins_with("http://localhost:")
	return false


func get_capabilities() -> Dictionary:
	return _capabilities.duplicate(true) if _capabilities_verified else {}


func supports(capability: String) -> bool:
	return _capabilities_verified and bool(_capabilities.get(capability, false))


func can_google_sign_in() -> bool:
	return is_configured() and not google_client_id.is_empty() and supports("google_browser")


func is_signed_in() -> bool:
	return not _access_token.is_empty()


func probe() -> Error:
	_capabilities_verified = false
	_capabilities.clear()
	return _request("capabilities", "/v1/capabilities", HTTPClient.METHOD_GET)


func begin_google_sign_in() -> Error:
	if not can_google_sign_in():
		request_failed.emit("google_start", "O serviço ainda não confirmou suporte ao login Google.")
		return ERR_UNAVAILABLE
	return _request("google_start", "/v1/auth/google/start", HTTPClient.METHOD_POST,
			{"client_id": google_client_id, "platform": OS.get_name()})


func open_authorization_page() -> Error:
	if _authorization_url.is_empty() or _session_id.is_empty():
		return ERR_UNCONFIGURED
	return OS.shell_open(_authorization_url)


func fetch_profile() -> Error:
	return _authorized_request("profile", "/v1/profile", HTTPClient.METHOD_GET)


func save_progress(progress: Dictionary) -> Error:
	return _authorized_request("progress", "/v1/profile/progress", HTTPClient.METHOD_POST, {"progress": progress})


func reserve_nick(nick: String) -> Error:
	if not supports("nickname_reservation"):
		return ERR_UNAVAILABLE
	return _authorized_request("reserve_nick", "/v1/profile/nickname", HTTPClient.METHOD_POST, {"nick": nick.strip_edges().left(20)})


func fetch_friends() -> Error:
	if not supports("friends"):
		return ERR_UNAVAILABLE
	return _authorized_request("friends", "/v1/friends", HTTPClient.METHOD_GET)


func add_friend(profile_id: String) -> Error:
	if not supports("friends"):
		return ERR_UNAVAILABLE
	return _authorized_request("add_friend", "/v1/friends", HTTPClient.METHOD_POST, {"profile_id": profile_id.left(80)})


func cancel_authorization() -> void:
	_session_id = ""
	_authorization_url = ""
	_poll_clock = 0
	if _action.begins_with("google_") and _http != null:
		_http.cancel_request()
		_action = ""
	_update_processing()


func logout() -> void:
	cancel_authorization()
	_access_token = ""
	_pending_progress = false
	_update_processing()
	signed_out.emit()


func notify_profile_changed() -> void:
	if is_signed_in() and supports("profile"):
		_pending_progress = true
		_sync_clock = 0
	_update_processing()


func _authorized_request(action: String, path: String, method: int, body: Dictionary = {}) -> Error:
	if not is_signed_in():
		request_failed.emit(action, "Entre na sua conta antes de acessar o serviço.")
		return ERR_UNAUTHORIZED
	return _request(action, path, method, body, true)


func _request(action: String, path: String, method: int, body: Dictionary = {}, authenticated := false) -> Error:
	if not is_configured() or _http == null:
		request_failed.emit(action, "Serviço de contas não configurado. Seu perfil local continua disponível.")
		return ERR_UNCONFIGURED
	if not _action.is_empty():
		return ERR_BUSY
	var headers := PackedStringArray(["Accept: application/json", "Content-Type: application/json"])
	if authenticated:
		headers.append("Authorization: Bearer " + _access_token)
	_action = action
	var result := _http.request(base_url + path, headers, method,
			JSON.stringify(body) if method != HTTPClient.METHOD_GET else "")
	if result != OK:
		_action = ""
		request_failed.emit(action, "Não foi possível iniciar a conexão (%d)." % result)
	return result


func _update_processing() -> void:
	set_process((not _session_id.is_empty()) or (_pending_progress and is_signed_in()))


func _on_response(result: int, status: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	_handle_response(result, status, headers, body)
	_update_processing()


func _handle_response(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var action := _action
	_action = ""
	if result != HTTPRequest.RESULT_SUCCESS:
		request_failed.emit(action, "Conexão indisponível. Tente novamente mais tarde.")
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not parsed is Dictionary:
		request_failed.emit(action, "O serviço enviou uma resposta inválida.")
		return
	var response: Dictionary = parsed
	if status < 200 or status >= 300:
		if status == 401:
			_access_token = ""
		var message := str(response.get("message", response.get("error", "Falha no serviço (%d)." % status)))
		request_failed.emit(action, message.left(200))
		return
	if action == "capabilities":
		if int(response.get("api_version", 0)) != 1 or not response.get("capabilities", null) is Dictionary:
			request_failed.emit(action, "A versão deste serviço de contas não é compatível.")
			return
		_capabilities = response.capabilities.duplicate(true)
		_capabilities_verified = true
		capabilities_changed.emit(get_capabilities())
	elif action == "google_start":
		var url := str(response.get("authorization_url", ""))
		var session := str(response.get("session_id", ""))
		if not url.begins_with("https://") or url.contains("@") or session.is_empty() or session.length() > 512:
			request_failed.emit(action, "O serviço enviou uma autorização inválida.")
			return
		_session_id = session
		_authorization_url = url
		_poll_interval = clampf(float(response.get("poll_interval", 3)), 2, 15)
		_expires_at = Time.get_ticks_msec() + clampi(int(response.get("expires_in", 180)), 30, 600) * 1000
		_poll_clock = 0
		google_authorization_required.emit({"authorization_url": url,
			"expires_in": int(response.get("expires_in", 180)), "user_code": str(response.get("user_code", ""))})
	elif action == "google_poll":
		var state := str(response.get("status", ""))
		if state == "complete":
			var token := str(response.get("access_token", ""))
			var profile: Variant = response.get("profile", null)
			if token.is_empty() or token.length() > 8192 or not profile is Dictionary \
					or str(profile.get("profile_id", "")).is_empty() or str(profile.get("nick", "")).is_empty():
				request_failed.emit(action, "O serviço não confirmou um perfil válido.")
				return
			_access_token = token
			_session_id = ""
			_authorization_url = ""
			signed_in.emit(profile.duplicate(true))
		elif state not in ["pending", "authorization_pending"]:
			cancel_authorization()
			request_failed.emit(action, "A autorização foi recusada ou expirou.")
	request_completed.emit(action, response)


func _process(delta: float) -> void:
	if _pending_progress and is_signed_in():
		_sync_clock += delta
		if _sync_clock >= 4.0 and _action.is_empty():
			var profile_script: Script = load("res://scripts/profile_009.gd")
			var profile: Dictionary = profile_script.data()
			var progress := {}
			for key in ["xp", "skin", "wrap", "melee", "emote", "glider_color"]:
				progress[key] = profile[key]
			if save_progress(progress) == OK:
				_pending_progress = false
	if _session_id.is_empty():
		_update_processing()
		return
	if Time.get_ticks_msec() >= _expires_at:
		cancel_authorization()
		request_failed.emit("google_poll", "A autorização expirou. Inicie o login novamente.")
		return
	_poll_clock += delta
	if _poll_clock >= _poll_interval and _action.is_empty():
		_poll_clock = 0
		_request("google_poll", "/v1/auth/google/poll", HTTPClient.METHOD_POST, {"session_id": _session_id})


func _exit_tree() -> void:
	_access_token = ""
	_session_id = ""
	if _http != null:
		_http.cancel_request()
