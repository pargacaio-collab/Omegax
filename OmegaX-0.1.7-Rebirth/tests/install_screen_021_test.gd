extends SceneTree
## 0.2.1: tela própria de instalação de conteúdo (X ao fundo, barra com porcentagem exata)
## e som mudo durante a instalação inteira.
const Install = preload("res://scripts/install_screen_021.gd")
const Prepare = preload("res://scripts/game_prepare_020.gd")
var checks := 0
var failures := 0
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1; push_error(label)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	root.size = Vector2i(1280, 720)
	var screen = Install.new()
	root.add_child(screen)
	await process_frame
	check(screen.name == "InstallScreen021", "A tela tem nome próprio (não é a de carregamento das partidas)")
	check(screen.find_child("InstallTitle", true, false).text in ["INSTALANDO CONTEÚDO", "INSTALLING CONTENT"], "Título de instalação de conteúdo")
	check(screen.find_child("LoadingTip", true, false) == null, "Sem a dica das telas de partida")
	# Fases viram uma barra só e nunca voltam.
	screen.set_phase("load", 0.5)
	for i in 120: await process_frame
	check(absf(screen.get_progress() - 0.175) < 0.002, "Metade do carregamento = 17,5%% da barra (%.3f)" % screen.get_progress())
	check(screen.get_percent() == 17, "A porcentagem mostrada é a da barra (%d)" % screen.get_percent())
	check(screen.find_child("InstallPercent", true, false).text == "17%", "Texto da porcentagem igual à barra")
	screen.set_phase("world", 1.0)
	screen.set_phase("load", 0.1)
	for i in 120: await process_frame
	check(absf(screen.get_progress() - 0.55) < 0.002, "Fim da preparação do mundo = 55%% e a barra não volta (%.3f)" % screen.get_progress())
	var last := screen.get_progress()
	var monotonic := true
	for step in 11:
		screen.set_phase("sweep", float(step) / 10.0)
		for i in 6: await process_frame
		monotonic = monotonic and screen.get_progress() >= last - 0.00001
		last = screen.get_progress()
	check(monotonic, "A barra só sobe durante o passeio pelo mapa")
	screen.complete()
	check(screen.get_percent() == 100 and screen.find_child("InstallPercent", true, false).text == "100%", "Fim mostra 100%")
	# Som: mudo do início ao fim, e volta como estava.
	var master := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(master, false)
	set_meta("omega_prepare_was_muted", false)
	AudioServer.set_bus_mute(master, true)
	Prepare.restore_audio(self)
	check(not AudioServer.is_bus_mute(master) and not has_meta("omega_prepare_was_muted"), "Depois da instalação o som volta")
	Prepare.restore_audio(self)
	check(not AudioServer.is_bus_mute(master), "Restaurar de novo não muda nada")
	check(FileAccess.get_file_as_string("res://scripts/game_prepare_020.gd").contains("AudioServer.set_bus_mute(master, true)"), "A instalação começa com o som mudo")
	check(FileAccess.get_file_as_string("res://scripts/scene_loader.gd").contains("_build_install_screen"), "O carregador usa a tela própria na instalação")
	screen.queue_free()
	await process_frame
	print("Tela de instalação 0.2.1: ", checks - failures, "/", checks)
	quit(1 if failures else 0)
