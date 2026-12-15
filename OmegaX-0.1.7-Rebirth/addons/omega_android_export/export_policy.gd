@tool
extends EditorExportPlugin
## Godot4.4+ aplica os overrides também a presets criados depois de importar o projeto.
## Godot4.2 mantém os presets fornecidos e a injeção de manifesto no fluxo Gradle.

const Rules = preload("res://addons/omega_android_export/export_rules.gd")

# Files injected by _export_begin must not be exported a second time by
# the normal resource scan or by a preset include_filter. APK signing
# rejects duplicate ZIP entry names.
var _injected_paths: Dictionary = {}


func _get_name() -> String:
	return "00OmegaXAndroidNetworkExport"


func _supports_platform(platform: EditorExportPlatform) -> bool:
	return platform != null and platform.get_os_name() == "Android"


func _get_export_options_overrides(platform: EditorExportPlatform) -> Dictionary:
	if not _supports_platform(platform):
		return {}
	# Não depende de o usuário ter escolhido os presets Omega nem marcado INTERNET.
	# Preserva SDKs, Gradle e templates escolhidos no preset. No Android padrão,
	# o SDK alvo vem do template; forçá-lo aqui impede exportar sem Gradle.
	return Rules.overrides_for_os(platform.get_os_name())


func _get_android_manifest_element_contents(platform: EditorExportPlatform, _debug: bool) -> String:
	if not _supports_platform(platform):
		return ""
	return Rules.manifest_for_os(platform.get_os_name())


func _export_begin(features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
	_injected_paths.clear()
	if not features.has("Android") and not features.has("android"):
		return
	# Preserve the original network config and credits, plus the new 0.1.5 data.
	for data_path: String in ["res://network/service.cfg", "res://audio/CREDITS.txt",
			"res://audio/LICENSES.txt", "res://art/navigation_015.json",
			"res://art/loot_ground_bounds_015.json"]:
		if FileAccess.file_exists(data_path):
			add_file(data_path, FileAccess.get_file_as_bytes(data_path), false)
			_injected_paths[data_path] = true
		else:
			push_warning("Omega X: missing export data: " + data_path)


func _export_end() -> void:
	_injected_paths.clear()

func _export_file(path: String, _type: String, _features: PackedStringArray) -> void:
	if _injected_paths.has(path):
		skip()
		return
	if path in Rules.SOURCE_ONLY_ASSETS:
		skip()
		return
	# Um preset genérico também deve manter testes, ferramentas e foto original
	# apenas no ZIP de fontes, como já fazem os presets Omega X.
	for prefix in ["res://addons/omega_android_export/", "res://tests/", "res://docs/",
			"res://tools/", "res://android_launcher/", "res://server_backend/", "res://server/", "res://icone_original/"]:
		if path.begins_with(prefix):
			skip()
			return
