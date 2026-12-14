extends SceneTree
## 0.1.9: opções gráficas individuais por cima do preset.

const G = preload("res://scripts/graphics_overrides_019.gd")
var checks := 0
var failures := 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL: ", message)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var path := "user://graphics_019_test.cfg"
	if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	G.path_override = path
	# "auto" reproduz exatamente o comportamento anterior de cada preset.
	for level in 4:
		var r := G.resolve(level)
		check(bool(r.shadows) == (level >= 2), "sombras auto nível %d" % level)
		check(bool(r.effects) == (level >= 2), "efeitos auto nível %d" % level)
		check(is_equal_approx(float(r.scale), 0.8 if level == 0 else 1.0), "resolução auto nível %d (Mínimo a 80%%)" % level)
		check(is_equal_approx(float(r.water_quality), 1.0), "água auto nível %d" % level)
	check(is_equal_approx(float(G.resolve(0, {"resolution": "100"}).scale), 1.0), "100% força o tamanho cheio no Mínimo")
	check(int(G.resolve(0).msaa) == Viewport.MSAA_DISABLED and int(G.resolve(2).msaa) == Viewport.MSAA_2X and int(G.resolve(3).msaa) == Viewport.MSAA_4X, "AA auto")
	check(G.set_value("shadows", "off") == OK and G.set_value("resolution", "75") == OK and G.set_value("antialias", "4x") == OK, "salva escolhas")
	check(G.set_value("effects", "on") == OK and G.set_value("water", "full") == OK, "salva efeitos/água")
	check(G.set_value("shadows", "talvez") != OK and G.set_value("hack", "on") != OK, "valores inválidos recusados")
	var custom := G.resolve(3)
	check(not bool(custom.shadows) and is_equal_approx(float(custom.scale), 0.75), "Ultra sem sombras a 75%")
	check(int(G.resolve(0).msaa) == Viewport.MSAA_4X and bool(G.resolve(0).effects), "Mínimo com AA 4x e efeitos forçados")
	check(is_equal_approx(float(G.resolve(1).water_quality), 2.0), "água completa")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("[graphics_019]\nshadows=\"x\"\nresolution=7\n")
	file.close()
	check(G.load_all().shadows == "auto" and G.load_all().resolution == "auto", "arquivo inválido volta para auto")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("graphics_overrides_019: %d/%d" % [checks - failures, checks])
	quit(1 if failures > 0 else 0)
