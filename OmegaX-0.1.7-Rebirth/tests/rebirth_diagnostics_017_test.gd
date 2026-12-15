extends SceneTree
## Rebirth 0.1.7: a central de diagnóstico captura erros reais e exporta relatório.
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
	check(diagnostics != null, "autoload Diagnostics registrado")
	check(not diagnostics.is_enabled(), "interface desligada por padrão")
	push_error("erro de teste do diagnóstico")
	diagnostics.event("evento de teste")
	await process_frame
	await process_frame
	var path: String = diagnostics.export_report("teste")
	check(not path.is_empty() and FileAccess.file_exists(path), "relatório salvo em user://relatorios")
	var report: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(report is Dictionary, "relatório é JSON válido")
	if report is Dictionary:
		check(str(report.erros).contains("erro de teste do diagnóstico"), "erro capturado pelo Logger")
		check(str(report.eventos).contains("evento de teste"), "eventos anteriores registrados")
		check(report.has("aparelho") and report.has("versao") and report.has("cena"), "metadados técnicos presentes")
		check(not str(report).to_lower().contains("token"), "sem tokens no relatório")
	DirAccess.remove_absolute(path)
	print("Rebirth diagnóstico 0.1.7: %d/%d verificações aprovadas." % [checks - failures, checks])
	quit(1 if failures else 0)
