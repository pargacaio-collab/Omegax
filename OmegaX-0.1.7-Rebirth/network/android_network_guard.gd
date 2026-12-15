class_name AndroidNetworkGuard
extends RefCounted
## AndroidRuntime/JavaClassWrapper são opcionais (Godot4.4+). Godot4.2 continua carregando.
## Não usa OS.get_granted_permissions para concluir se INTERNET existe no manifesto.

const INTERNET := "android.permission.INTERNET"
const LOCAL_NETWORK := "android.permission.ACCESS_LOCAL_NETWORK"
const WIFI_MULTICAST := "android.permission.CHANGE_WIFI_MULTICAST_STATE"
const RECOMMENDED_TARGET := 36
static var _multicast_lock: Object
static var _requested_local := false


static func _runtime() -> Object:
	return Engine.get_singleton("AndroidRuntime") if Engine.has_singleton("AndroidRuntime") else null


static func _java() -> Object:
	return Engine.get_singleton("JavaClassWrapper") if Engine.has_singleton("JavaClassWrapper") else null


static func _context() -> Object:
	var runtime := _runtime()
	return runtime.call("getApplicationContext") if runtime != null and runtime.has_method("getApplicationContext") else null


static func _clear_java_exception() -> bool:
	var java := _java()
	return java != null and java.has_method("get_exception") and java.call("get_exception") != null


static func snapshot() -> Dictionary:
	var report := {"android": OS.has_feature("android"), "editor": OS.has_feature("editor"),
			"debug": OS.is_debug_build(), "os_version": OS.get_version(), "model": OS.get_model_name(),
			"godot": Engine.get_version_info().get("string", ""), "device_sdk": -1, "target_sdk": -1,
			"internet": -1, "local_network": -1, "wifi_multicast": -1, "bridge": false}
	if not report.android:
		return report
	var context := _context()
	var java := _java()
	if context == null or java == null:
		return report
	report.bridge = true
	var version: Object = java.call("wrap", "android.os.Build$VERSION")
	if version != null and not _clear_java_exception():
		report.device_sdk = int(version.get("SDK_INT"))
	var info: Object = context.call("getApplicationInfo")
	if info != null and not _clear_java_exception():
		report.target_sdk = int(info.get("targetSdkVersion"))
	for entry in [["internet", INTERNET], ["wifi_multicast", WIFI_MULTICAST]]:
		var result: Variant = context.call("checkSelfPermission", entry[1])
		if not _clear_java_exception():
			report[entry[0]] = 1 if int(result) == 0 else 0
	if int(report.device_sdk) >= 37 and int(report.target_sdk) >= 37:
		var result: Variant = context.call("checkSelfPermission", LOCAL_NETWORK)
		if not _clear_java_exception():
			report.local_network = 1 if int(result) == 0 else 0
	else:
		# Documentação Android: target<=36 usa INTERNET; não solicitar a permissão nova.
		report.local_network = report.internet
	return report


static func evaluate(report: Dictionary) -> Dictionary:
	if not bool(report.get("android", false)):
		return {"ok": true, "pending": false, "message": ""}
	if int(report.get("internet", -1)) == 0:
		return {"ok": false, "pending": false,
				"message": "Este APK não tem a permissão INTERNET. Reexporte com um preset Omega X e reinstale o APK; ativar Wi-Fi não corrige o manifesto."}
	if int(report.get("device_sdk", -1)) >= 37 and int(report.get("target_sdk", -1)) >= 37 \
			and int(report.get("local_network", -1)) == 0:
		return {"ok": false, "pending": true,
				"message": "O Android bloqueou o acesso à rede local deste APK. Permita Rede local/Dispositivos próximos nas configurações do app e tente novamente. Os presets desta revisão usam target SDK36."}
	return {"ok": true, "pending": false, "message": ""}


static func prepare_local_network() -> Dictionary:
	var result := evaluate(snapshot())
	if bool(result.pending) and not _requested_local:
		_requested_local = true
		OS.request_permission(LOCAL_NETWORK)
	return result


static func acquire_discovery_lock() -> void:
	if not OS.has_feature("android") or _multicast_lock != null:
		return
	var report := snapshot()
	if int(report.wifi_multicast) != 1:
		return
	var context := _context()
	if context == null:
		return
	var wifi: Object = context.call("getSystemService", "wifi")
	if wifi == null or _clear_java_exception():
		return
	var lock: Object = wifi.call("createMulticastLock", "OmegaX-LAN")
	if lock == null or _clear_java_exception():
		return
	lock.call("setReferenceCounted", false)
	lock.call("acquire")
	if not _clear_java_exception():
		_multicast_lock = lock


static func release_discovery_lock() -> void:
	if _multicast_lock != null:
		_multicast_lock.call("release")
		_clear_java_exception()
		_multicast_lock = null


static func diagnostic_report(last_error: int = OK) -> String:
	var report := snapshot()
	var internet := "permitida" if int(report.internet) == 1 else ("AUSENTE" if int(report.internet) == 0 else "não verificada")
	var access := evaluate(report)
	return "Godot %s · %s\nAndroid SDK%s / target%s · INTERNET %s\n%s\nÚltimo erro de rede: %s (%d)" % [
			str(report.godot), "editor" if bool(report.editor) else "aplicativo exportado",
			str(report.device_sdk), str(report.target_sdk), internet,
			str(access.message) if not bool(access.ok) else ("Permissões de rede verificadas; a conexão ainda depende da rede." if int(report.internet) == 1 else "Permissões Android não puderam ser verificadas nesta execução."),
			error_string(last_error), last_error]


static func socket_failure(operation: String, error: int) -> String:
	var result := evaluate(snapshot())
	if not bool(result.ok):
		return str(result.message)
	return "%s: %s (%d). No APK, confira o diagnóstico de rede e use o preset de exportação desta versão." % [operation, error_string(error), error]
