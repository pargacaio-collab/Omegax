@tool
extends EditorScript
## Instala o plugin USB serial (Build 2) no template Gradle.
## Como usar no editor Godot (celular ou PC):
##   1. Projeto > Instalar Modelo de Compilação Android (cria res://android/build).
##   2. Abra este arquivo no editor de scripts e use Arquivo > Executar (Ctrl+Shift+X).
## Pode rodar mais de uma vez: não duplica nada.

const Instalador := preload("res://tools/instalador_plugin_usb.gd")


func _run() -> void:
	var r: Dictionary = Instalador.aplicar()
	for m in r["mensagens"]:
		if r["ok"]:
			print("[Sun Time] ", m)
		else:
			push_warning("[Sun Time] " + m)
	if not r["ok"]:
		printerr("[Sun Time] Plugin USB NÃO aplicado. Siga a Build 1 (sem Gradle) ou instale o template.")
		return
	print("[Sun Time] Verificação:")
	for linha in Instalador.verificar():
		print("[Sun Time]   ", linha)
	print("[Sun Time] Se tudo estiver OK: ligue \"Use Gradle Build\", exporte de novo e reinstale o APK.")
