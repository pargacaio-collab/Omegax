@tool
extends EditorPlugin

const ExportPolicy = preload("res://addons/omega_android_export/export_policy.gd")
var _export_policy: EditorExportPlugin


func _enter_tree() -> void:
	_export_policy = ExportPolicy.new()
	add_export_plugin(_export_policy)


func _exit_tree() -> void:
	if _export_policy != null:
		remove_export_plugin(_export_policy)
		_export_policy = null
