extends SceneTree
## Rebirth 0.1.7: o hub fica leve desligado e liga em tempo real pelas configurações.
const Settings = preload("res://scripts/user_settings.gd")
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FALHA: " + label)
func run() -> void:
	var diagnostics: Node = root.get_node_or_null("Diagnostics")
	var previous: Variant = Settings.get_value("diagnostics_overlay", false)
	Settings.set_value("diagnostics_overlay", false)
	await create_timer(0.7).timeout
	check(not diagnostics.is_enabled(), "desligado")
	check(not diagnostics.is_processing(), "sem amostragem por quadro quando desligado")
	check(diagnostics.get_node_or_null("DiagnosticsPanel") == null, "painel não é criado enquanto desligado")
	Settings.set_value("diagnostics_overlay", true)
	await create_timer(0.7).timeout
	check(diagnostics.is_enabled(), "liga ao mudar a configuração")
	check(diagnostics.is_processing(), "amostragem ativa quando ligado")
	var panel: Control = diagnostics.get_node_or_null("DiagnosticsPanel")
	check(panel != null and panel.visible, "painel visível quando ligado")
	Settings.set_value("diagnostics_overlay", false)
	await create_timer(0.7).timeout
	check(panel != null and not panel.visible and not diagnostics.is_processing(), "desliga de novo")
	Settings.set_value("diagnostics_overlay", previous)
	print("Rebirth diagnóstico liga/desliga 0.1.7: %d/%d verificações aprovadas." % [checks - failures, checks])
	quit(1 if failures else 0)
