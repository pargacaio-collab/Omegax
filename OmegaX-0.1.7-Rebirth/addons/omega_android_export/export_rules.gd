@tool
extends RefCounted
## Dados da política separados do objeto EditorExportPlugin para teste sem editor.
const NETWORK_PERMISSIONS := [
	"android.permission.INTERNET", "android.permission.ACCESS_NETWORK_STATE",
	"android.permission.ACCESS_WIFI_STATE", "android.permission.CHANGE_WIFI_MULTICAST_STATE"
]
## Keep editable design references and superseded sounds in source, not in APKs.
## These paths have no runtime reference; weapon/category sounds use their banks.
const SOURCE_ONLY_ASSETS := [
	"res://audio/shot.wav", "res://audio/empty.wav", "res://audio/reload.wav",
	"res://audio/world_012/rock_step.wav", "res://audio/world_012/glider_deploy.wav",
	"res://art/menu_background.gdshader", "res://art/loot_metal_011.gdshader",
	"res://art/references/tuneco.jpg", "res://art/references/mr_shadow.jpg",
	"res://art/references/martin.jpg", "res://art/references/omega_x_009.jpg",
	"res://art/fonts/DejaVuSansCondensed-BoldOblique.ttf"
]


static func overrides_for_os(platform_os: String) -> Dictionary:
	if platform_os != "Android":
		return {}
	return {"launcher_icons/main_192x192": "res://art/icon.png", "permissions/internet": true, "permissions/access_network_state": true,
			"permissions/access_wifi_state": true, "permissions/change_wifi_multicast_state": true}


static func manifest_for_os(platform_os: String) -> String:
	if platform_os != "Android":
		return ""
	var text := ""
	for permission in NETWORK_PERMISSIONS:
		text += "<uses-permission android:name=\"%s\" />\n" % permission
	return text
