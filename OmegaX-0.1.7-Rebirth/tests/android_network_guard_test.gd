extends SceneTree
const Guard = preload("res://network/android_network_guard.gd")
const Rules = preload("res://addons/omega_android_export/export_rules.gd")
var checks := 0
var failures := 0


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	check(Guard.evaluate({"android": false}).ok, "Desktop não recebe bloqueio fictício de permissão Android.")
	var missing := {"android": true, "internet": 0, "target_sdk": 36, "device_sdk": 36}
	var result: Dictionary = Guard.evaluate(missing)
	check(not result.ok and not result.pending and result.message.contains("INTERNET"), "APK sem INTERNET recebe causa específica antes de criar socket.")
	check(result.message.contains("Reexporte"), "Permissão normal ausente exige novo APK, não um pedido runtime inútil.")
	check(Guard.evaluate({"android": true, "internet": 1, "target_sdk": 36, "device_sdk": 37, "local_network": 0}).ok,
			"Target36 usa INTERNET mesmo em Android17; não solicitar permissão nova sem necessidade.")
	result = Guard.evaluate({"android": true, "internet": 1, "target_sdk": 37, "device_sdk": 37, "local_network": 0})
	check(not result.ok and result.pending and result.message.contains("rede local"), "Target37 com LAN negada produz diagnóstico específico.")
	check(Guard.evaluate({"android": true, "internet": 1, "target_sdk": 37, "device_sdk": 37, "local_network": 1}).ok,
			"Autorização LAN concedida não impede conexão.")
	check(Guard.evaluate({"android": true, "internet": -1, "bridge": false}).ok,
			"Godot antigo sem ponte não é interpretado como INTERNET ausente.")
	check(Rules.overrides_for_os("Linux").is_empty(), "Política só afeta presets Android.")
	var overrides: Dictionary = Rules.overrides_for_os("Android")
	for key in ["internet", "access_network_state", "access_wifi_state", "change_wifi_multicast_state"]:
		check(overrides.get("permissions/" + key) == true, "Preset Android novo recebe " + key)
	check(not overrides.has("gradle_build/target_sdk"), "Android padrão mantém o SDK alvo do template, sem exigir Gradle.")
	check(not overrides.has("gradle_build/use_gradle_build"), "O complemento preserva a escolha de exportar sem Gradle.")
	check(not overrides.has("permissions/custom_permissions"), "A política não apaga permissões personalizadas de outros recursos.")
	check(Rules.overrides_for_os("Windows").is_empty(), "Exportação desktop mantém opções originais.")
	var manifest: String = Rules.manifest_for_os("Android")
	check(manifest.contains("android.permission.INTERNET") and manifest.contains("CHANGE_WIFI_MULTICAST_STATE"),
			"Fluxo Gradle também recebe permissões pelo hook de manifesto.")
	var virtual_exists := false
	for method in ClassDB.class_get_method_list("EditorExportPlugin"):
		if method.name == "_get_export_options_overrides":
			virtual_exists = true
	check(virtual_exists, "O editor usado na validação possui o hook nativo real de override.")
	Guard.release_discovery_lock()
	print("APK/rede e política de exportação: ", checks - failures, "/", checks, " verificações aprovadas (sem sockets).")
	quit(1 if failures > 0 else 0)
