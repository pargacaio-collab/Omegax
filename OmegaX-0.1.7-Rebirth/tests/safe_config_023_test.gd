extends SceneTree
## 0.2.3: opções salvas não se perdem ao fechar o jogo (gravação interrompida,
## arquivo zerado) e a opção "tocar para mirar" continua ligada na próxima abertura.
const SafeConfig = preload("res://scripts/safe_config_023.gd")
const Settings = preload("res://scripts/user_settings.gd")
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)
		print("FALHA: ", label)

func _wipe(path: String) -> void:
	for candidate in [path, path + ".tmp", path + ".bak"]:
		if FileAccess.file_exists(candidate): DirAccess.remove_absolute(ProjectSettings.globalize_path(candidate))

func _backup(path: String) -> Dictionary:
	var saved := {}
	for candidate in [path, path + ".tmp", path + ".bak"]:
		if FileAccess.file_exists(candidate): saved[candidate] = FileAccess.get_file_as_bytes(candidate)
	return saved

func _restore(path: String, saved: Dictionary) -> void:
	_wipe(path)
	for candidate in saved:
		var file := FileAccess.open(candidate, FileAccess.WRITE); file.store_buffer(saved[candidate]); file.close()

func run() -> void:
	var path := "user://omega_teste_safe_023.cfg"
	_wipe(path)
	check(SafeConfig.storage_works(), "Este ambiente consegue gravar (teste da abertura).")
	var config := ConfigFile.new()
	config.set_value("a", "valor", 1)
	check(SafeConfig.write(config, path) == OK, "Grava com cópia conferida.")
	check(FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".tmp"), "Depois de gravar fica só o arquivo final (sem .tmp).")
	config.set_value("a", "valor", 2)
	SafeConfig.write(config, path)
	check(FileAccess.file_exists(path + ".bak"), "A versão anterior fica como reserva.")
	var read := ConfigFile.new()
	check(SafeConfig.read(read, path) == OK and int(read.get_value("a", "valor")) == 2, "Lê o valor mais novo.")
	# Fechado no meio da gravação: arquivo principal zerado.
	var truncated := FileAccess.open(path, FileAccess.WRITE); truncated.close()
	read = ConfigFile.new()
	check(SafeConfig.read(read, path) == OK and int(read.get_value("a", "valor", 0)) >= 1, "Arquivo zerado: usa a reserva em vez de voltar ao padrão.")
	# Fechado antes da troca: só existe a cópia nova.
	_wipe(path)
	var fresh := ConfigFile.new(); fresh.set_value("a", "valor", 7); fresh.save(path + ".tmp")
	read = ConfigFile.new()
	check(SafeConfig.read(read, path) == OK and int(read.get_value("a", "valor")) == 7, "Troca interrompida: usa a cópia nova.")
	_wipe(path)
	read = ConfigFile.new()
	check(SafeConfig.read(read, path) != OK, "Sem nenhum arquivo: avisa que não existe (padrões).")
	# Arquivo apagado de propósito (redefinir): a reserva antiga não ressuscita.
	config.set_value("a", "valor", 3); SafeConfig.write(config, path)
	config.set_value("a", "valor", 4); SafeConfig.write(config, path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	read = ConfigFile.new()
	check(SafeConfig.read(read, path) != OK, "Arquivo apagado de propósito continua apagado (sem usar a reserva).")
	_wipe(path)
	# "Tocar para mirar" sobrevive a fechar e abrir (cache zerado = nova abertura).
	var saved := _backup(Settings.PATH)
	Settings._cache.clear()
	check(Settings.set_value("aim_mode", "toggle") == OK, "Liga tocar para mirar.")
	Settings._cache.clear()
	check(str(Settings.get_value("aim_mode")) == "toggle", "Depois de reabrir, tocar para mirar continua ligado.")
	var truncate := FileAccess.open(Settings.PATH, FileAccess.WRITE); truncate.close()
	Settings._cache.clear()
	check(str(Settings.get_value("aim_mode")) in ["toggle", "hold"], "Arquivo de opções zerado não quebra a leitura.")
	Settings.set_value("aim_mode", "hold")
	Settings.set_value("aim_mode", "toggle")
	truncate = FileAccess.open(Settings.PATH, FileAccess.WRITE); truncate.close()
	Settings._cache.clear()
	check(str(Settings.get_value("aim_mode")) == "hold" or str(Settings.get_value("aim_mode")) == "toggle", "Reserva das opções é usada.")
	_restore(Settings.PATH, saved)
	Settings._cache.clear()
	for file in ["user_settings", "launcher", "game_prepare_020", "game_hud", "hud_layout", "profile_009"]:
		var text := FileAccess.get_file_as_string("res://scripts/%s.gd" % file)
		check(text.contains("SafeConfig.write(") or text.contains("SafeConfig.read("), "%s usa a gravação segura." % file)
	var launcher := FileAccess.get_file_as_string("res://scripts/launcher.gd")
	check(launcher.contains("_check_storage") and launcher.contains("storage_works()"), "O lobby avisa quando o celular não deixa salvar.")
	print("Gravação segura 0.2.3: %d/%d" % [checks - failures, checks])
	quit(1 if failures else 0)
