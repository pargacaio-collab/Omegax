extends SceneTree
## Usado só no GitHub Actions (Build 2): aplica o plugin USB no template Gradle
## já instalado em res://android/build e falha se algo ficar faltando.

const Instalador := preload("res://tools/instalador_plugin_usb.gd")


func _initialize() -> void:
	var r: Dictionary = Instalador.aplicar()
	for m in r["mensagens"]:
		print("[Sun Time] ", m)
	var falta: bool = not r["ok"]
	for linha in Instalador.verificar():
		print("[Sun Time]   ", linha)
		if String(linha).begins_with("FALTA"):
			falta = true
	quit(1 if falta else 0)
