extends SceneTree
## Testa o instalador do plugin USB em uma cópia do template Gradle.
## godot --headless -s res://tests/test_instalador_usb.gd -- <pasta_com_template>

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var I = load("res://tools/instalador_plugin_usb.gd")
	var falhas := 0
	# Sem template: deve avisar
	var r0: Dictionary = I.aplicar("user://nao_existe")
	if r0["ok"]:
		falhas += 1
		printerr("FALHOU: deveria avisar que o template não existe")
	if args.size() > 0:
		var raiz: String = args[0]
		var r1: Dictionary = I.aplicar(raiz)
		var g1 := FileAccess.get_file_as_string(raiz.path_join("build.gradle"))
		var m1 := FileAccess.get_file_as_string(raiz.path_join("src/main/AndroidManifest.xml"))
		var r2: Dictionary = I.aplicar(raiz)
		var g2 := FileAccess.get_file_as_string(raiz.path_join("build.gradle"))
		var m2 := FileAccess.get_file_as_string(raiz.path_join("src/main/AndroidManifest.xml"))
		print("\n".join(r1["mensagens"]))
		if not r1["ok"] or not r2["ok"]: falhas += 1; printerr("FALHOU: aplicar")
		if g1 != g2 or m1 != m2: falhas += 1; printerr("FALHOU: não é idempotente")
		if g1.count("jitpack.io") != 1 or g1.count("usb-serial-for-android") != 1: falhas += 1; printerr("FALHOU: gradle")
		if m1.count("plugin.v2.SunTimeUsb") != 1 or m1.count("usb.host") != 1: falhas += 1; printerr("FALHOU: manifesto")
		if not FileAccess.file_exists(raiz.path_join("src/main/java/com/suntime/usb/SunTimeUsbPlugin.java")): falhas += 1; printerr("FALHOU: cópia")
		for linha in I.verificar(raiz):
			if not linha.begins_with("OK"): falhas += 1; printerr("FALHOU verificar: ", linha)
	print("test_instalador_usb: ", "ok" if falhas == 0 else "%d falhas" % falhas)
	quit(1 if falhas else 0)
