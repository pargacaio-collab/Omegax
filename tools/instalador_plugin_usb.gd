extends RefCounted
## Lógica do tools/aplicar_plugin_usb.gd (separada para poder ser testada).
## Idempotente: rodar duas vezes não duplica nada.

const ORIGEM := "res://android_extras/usb_serial/src/com/suntime/usb/SunTimeUsbPlugin.java"
const MARCA := "SunTime-USB"
const DEPENDENCIA := "implementation 'com.github.mik3y:usb-serial-for-android:3.8.1'"
const REPO := "maven { url 'https://jitpack.io' }"
const REPO_KTS := "maven { url = uri(\"https://jitpack.io\") }"
const META := "<meta-data android:name=\"org.godotengine.plugin.v2.SunTimeUsb\" android:value=\"com.suntime.usb.SunTimeUsbPlugin\" />"
const FEATURE := "<uses-feature android:name=\"android.hardware.usb.host\" android:required=\"false\" />"


## Aplica o plugin no template Gradle em `raiz` (ex.: res://android/build).
## Retorna {"ok": bool, "mensagens": Array[String]}.
static func aplicar(raiz: String = "res://android/build", origem: String = ORIGEM) -> Dictionary:
	var msgs: Array[String] = []
	var gradle := raiz.path_join("build.gradle")
	var gradle_kts := raiz.path_join("build.gradle.kts")
	var manifesto := raiz.path_join("src/main/AndroidManifest.xml")
	if not FileAccess.file_exists(manifesto):
		manifesto = raiz.path_join("AndroidManifest.xml")
	var usa_kts := not FileAccess.file_exists(gradle) and FileAccess.file_exists(gradle_kts)
	if usa_kts:
		gradle = gradle_kts
	if not DirAccess.dir_exists_absolute(raiz) or not FileAccess.file_exists(gradle) or not FileAccess.file_exists(manifesto):
		msgs.append("O template Gradle NÃO está instalado. No editor: Projeto > Instalar Modelo de Compilação Android. Depois rode este script de novo.")
		return {"ok": false, "mensagens": msgs}

	# 1) Copia o código do plugin
	var destino_dir := raiz.path_join("src/main/java/com/suntime/usb")
	DirAccess.make_dir_recursive_absolute(destino_dir)
	var codigo := FileAccess.get_file_as_string(origem)
	if codigo.is_empty():
		msgs.append("Não encontrei o código do plugin em " + origem)
		return {"ok": false, "mensagens": msgs}
	var f := FileAccess.open(destino_dir.path_join("SunTimeUsbPlugin.java"), FileAccess.WRITE)
	f.store_string(codigo)
	f.close()
	msgs.append("Plugin copiado para " + destino_dir)

	# 2) Gradle: repositório JitPack e dependência
	var texto := FileAccess.get_file_as_string(gradle)
	var novo := _gradle(texto, usa_kts)
	if novo != texto:
		_salvar(gradle, novo)
		msgs.append("build.gradle atualizado (JitPack + usb-serial-for-android)")
	else:
		msgs.append("build.gradle já estava atualizado")
	# settings.gradle só se ele centralizar os repositórios de dependências
	for nome in ["settings.gradle", "settings.gradle.kts"]:
		var s_caminho := raiz.path_join(nome)
		if FileAccess.file_exists(s_caminho):
			var s := FileAccess.get_file_as_string(s_caminho)
			if not "dependencyResolutionManagement" in s:
				continue
			var s_novo := _repositorios(s, nome.ends_with(".kts"))
			if s_novo != s:
				_salvar(s_caminho, s_novo)
				msgs.append(nome + " atualizado (JitPack)")

	# 3) AndroidManifest
	var m := FileAccess.get_file_as_string(manifesto)
	var m_novo := _manifesto(m)
	if m_novo != m:
		_salvar(manifesto, m_novo)
		msgs.append("AndroidManifest.xml atualizado (plugin v2 + usb.host)")
	else:
		msgs.append("AndroidManifest.xml já estava atualizado")
	msgs.append("Pronto. Agora ligue \"Use Gradle Build\" no preset Android e exporte.")
	return {"ok": true, "mensagens": msgs}


static func _gradle(texto: String, kts: bool) -> String:
	texto = _repositorios(texto, kts)
	if not "usb-serial-for-android" in texto:
		var dep := DEPENDENCIA if not kts else "implementation(\"com.github.mik3y:usb-serial-for-android:3.8.1\")"
		# Último bloco "dependencies {" no nível do topo (o do app, não o do buildscript)
		var linhas := texto.split("\n")
		var alvo := -1
		for i in linhas.size():
			if linhas[i].begins_with("dependencies {") or linhas[i].begins_with("dependencies{"):
				alvo = i
		if alvo >= 0:
			linhas.insert(alvo + 1, "    " + dep + " // " + MARCA)
			texto = "\n".join(linhas)
		else:
			texto += "\n\ndependencies {\n    " + dep + " // " + MARCA + "\n}\n"
	return texto


## Adiciona o JitPack em todos os blocos "repositories {" que tenham mavenCentral().
static func _repositorios(texto: String, kts: bool) -> String:
	if "jitpack.io" in texto:
		return texto
	var repo := REPO_KTS if kts else REPO
	var linhas := texto.split("\n")
	var saida: PackedStringArray = []
	var mudou := false
	for linha in linhas:
		saida.append(linha)
		var l := linha.strip_edges()
		if l.begins_with("mavenCentral()"):
			var recuo := linha.substr(0, linha.length() - linha.strip_edges(true, false).length())
			saida.append(recuo + repo + " // " + MARCA)
			mudou = true
	return "\n".join(saida) if mudou else texto


static func _manifesto(m: String) -> String:
	if not "android.hardware.usb.host" in m:
		var pos := m.find("<application")
		if pos >= 0:
			m = m.insert(pos, FEATURE + "\n\n    ")
	if not "org.godotengine.plugin.v2.SunTimeUsb" in m:
		var fim := m.rfind("</application>")
		if fim >= 0:
			m = m.insert(fim, "    " + META + "\n    ")
	return m


static func _salvar(caminho: String, texto: String) -> void:
	var f := FileAccess.open(caminho, FileAccess.WRITE)
	f.store_string(texto)
	f.close()


## Confere se o plugin está aplicado no template. Retorna linhas "OK ..." / "FALTA ...".
static func verificar(raiz: String = "res://android/build") -> Array[String]:
	var r: Array[String] = []
	var java := raiz.path_join("src/main/java/com/suntime/usb/SunTimeUsbPlugin.java")
	r.append(("OK " if FileAccess.file_exists(java) else "FALTA ") + "código do plugin em " + java)
	var gradle := raiz.path_join("build.gradle")
	var g := FileAccess.get_file_as_string(gradle) if FileAccess.file_exists(gradle) else ""
	r.append(("OK " if "usb-serial-for-android" in g else "FALTA ") + "dependência usb-serial-for-android no build.gradle")
	r.append(("OK " if "jitpack.io" in g else "FALTA ") + "repositório JitPack no build.gradle")
	var manifesto := raiz.path_join("src/main/AndroidManifest.xml")
	var m := FileAccess.get_file_as_string(manifesto) if FileAccess.file_exists(manifesto) else ""
	r.append(("OK " if "org.godotengine.plugin.v2.SunTimeUsb" in m else "FALTA ") + "registro do plugin no AndroidManifest")
	return r
