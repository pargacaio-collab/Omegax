extends RefCounted
## 0.2.3: gravação à prova de interrupção para as configurações do jogador.
##
## ConfigFile.save() apaga o arquivo e escreve de novo. Se o Android fecha o jogo
## (deslizar para fechar, falta de memória, bateria) bem nesse instante, o arquivo
## fica vazio e, na próxima abertura, todas as opções voltam ao padrão e a
## instalação de conteúdo é pedida de novo. Aqui a cópia nova é escrita ao lado
## (".tmp"), conferida e só então troca de lugar com a antiga. Na leitura, se o
## principal estiver vazio/estragado, a cópia ".tmp" ou a ".bak" é usada.

const TMP := ".tmp"
const BAK := ".bak"

## Último erro de gravação (para o aviso do lobby). OK quando tudo foi salvo.
static var last_error: Error = OK
static var last_failed_path := ""


static func write(config: ConfigFile, path: String) -> Error:
	var error := _save(config, path)
	last_error = error
	last_failed_path = path if error != OK else ""
	if error != OK:
		push_warning("Omega X: não foi possível salvar %s (%s)." % [path, error_string(error)])
	return error


static func _save(config: ConfigFile, path: String) -> Error:
	var temporary := path + TMP
	var error := config.save(temporary)
	if error != OK:
		return error
	# Confere a cópia nova antes de trocar (memória cheia pode gravar pela metade).
	var check := ConfigFile.new()
	if check.load(temporary) != OK:
		return ERR_FILE_CORRUPT
	var directory := DirAccess.open(path.get_base_dir())
	if directory == null:
		return ERR_CANT_OPEN
	var file := path.get_file()
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(path + BAK): directory.remove(file + BAK)
		directory.rename(file, file + BAK)
	error = directory.rename(file + TMP, file)
	if error != OK:
		# Sem a troca, devolve a cópia anterior para não ficar sem arquivo.
		if FileAccess.file_exists(path + BAK) and not FileAccess.file_exists(path):
			directory.rename(file + BAK, file)
		return error
	return OK


## Carrega o arquivo; se o principal não abrir, tenta a cópia nova e depois a anterior.
static func read(config: ConfigFile, path: String) -> Error:
	var error := config.load(path)
	# Um arquivo zerado por uma gravação interrompida "abre", mas vem sem nada.
	if error == OK and not config.get_sections().is_empty():
		return OK
	# A troca interrompida deixa a cópia nova (".tmp"); a reserva (".bak") só vale
	# quando o arquivo principal existe mas veio vazio/estragado. Arquivo apagado de
	# propósito (redefinir) continua apagado.
	var candidates: Array = [path + TMP]
	if FileAccess.file_exists(path): candidates.append(path + BAK)
	for candidate in candidates:
		if FileAccess.file_exists(candidate):
			var backup := ConfigFile.new()
			if backup.load(candidate) == OK:
				config.clear()
				for section in backup.get_sections():
					for key in backup.get_section_keys(section):
						config.set_value(section, key, backup.get_value(section, key))
				return OK
	return error


## Teste da abertura: o aparelho deixa o jogo guardar arquivos?
static func storage_works() -> bool:
	var probe := ConfigFile.new()
	probe.set_value("teste", "momento", Time.get_unix_time_from_system())
	var path := "user://omega_teste_gravacao.cfg"
	if probe.save(path) != OK: return false
	var back := ConfigFile.new()
	var ok := back.load(path) == OK and back.has_section_key("teste", "momento")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return ok
