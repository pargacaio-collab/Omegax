extends SceneTree
## 0.2.0: preparação geral da primeira abertura (shaders e mapa guardados).
const Prepare = preload("res://scripts/game_prepare_020.gd")
const Layout = preload("res://scripts/world_layout.gd")
const Cosmetics = preload("res://scripts/cosmetic_catalog.gd")
var checks := 0
var failures := 0
func _initialize() -> void: call_deferred("run")
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	var sig := Prepare.signature()
	check(sig.contains(str(ProjectSettings.get_setting("application/config/version"))), "A assinatura muda a cada versão (prepara de novo após atualizar).")
	check(sig.contains(str(Prepare.saved_graphics().quality)), "A assinatura inclui o perfil gráfico salvo.")
	check(not sig.contains(RenderingServer.get_video_adapter_name()) or RenderingServer.get_video_adapter_name().is_empty(), "0.2.3: o nome da GPU não entra mais (o driver às vezes muda o texto e a instalação voltava).")
	Prepare.forget()
	check(not FileAccess.file_exists(Prepare.FLAG), "Sem marca: precisa preparar.")
	var quality := str(Prepare.saved_graphics().quality)
	check(not Prepare.is_prepared(quality), "Sem marca: o perfil atual não está instalado.")
	Prepare.mark_prepared(12.3, 30)
	var config := ConfigFile.new()
	check(config.load(Prepare.FLAG) == OK and str(config.get_value("preparo", "assinatura")) == sig, "Depois de preparar, a marca guarda a assinatura atual.")
	check(Prepare.is_prepared(quality), "Depois de preparar, o perfil atual fica instalado.")
	check(not Prepare.needs_preparation(), "Com a marca certa (ou sem tela) não prepara de novo.")
	# 0.2.3: trocar de perfil e voltar não reinstala o que já foi instalado.
	var graphics_path := "user://graphics.cfg"
	var had_graphics := FileAccess.file_exists(graphics_path)
	var graphics_backup := FileAccess.get_file_as_string(graphics_path) if had_graphics else ""
	var other := "economy" if quality != "economy" else "high"
	check(not Prepare.is_prepared(other), "Outro perfil ainda não instalado.")
	var graphics := ConfigFile.new(); graphics.load(graphics_path)
	graphics.set_value("graphics", "quality", other); graphics.save(graphics_path)
	Prepare.mark_prepared(10.0, 30)
	check(Prepare.is_prepared(other) and Prepare.is_prepared(quality), "Os dois perfis instalados ficam guardados juntos.")
	graphics.set_value("graphics", "quality", quality); graphics.save(graphics_path)
	check(Prepare.is_prepared(str(Prepare.saved_graphics().quality)), "Voltar ao perfil anterior não pede a instalação de novo.")
	if had_graphics:
		var restore := FileAccess.open(graphics_path, FileAccess.WRITE); restore.store_string(graphics_backup); restore.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(graphics_path))
	# Marca da 0.2.2 (com a GPU no fim): vale se versão e perfil batem, qualquer GPU.
	var legacy := ConfigFile.new()
	legacy.set_value("preparo", "assinatura", "1|%s|%s|Mali-G57 MC2|ARM" % [Prepare._version(), quality])
	legacy.save(Prepare.FLAG)
	check(Prepare.is_prepared(quality), "Marca antiga da mesma versão continua valendo, com qualquer nome de GPU.")
	legacy.set_value("preparo", "assinatura", "1|ALPHA 0.0.1|%s|x|y" % quality)
	legacy.save(Prepare.FLAG)
	check(not Prepare.is_prepared(quality), "Versão antiga na marca: prepara de novo depois de atualizar.")
	var newer := ConfigFile.new()
	newer.set_value("preparo", "formato", Prepare.FORMAT)
	newer.set_value("preparo", "versao", "ALPHA 0.0.1")
	newer.set_value("preparo", "perfis", [quality])
	newer.save(Prepare.FLAG)
	check(not Prepare.is_prepared(quality), "Marca nova de outra versão também pede a instalação.")
	Prepare.forget()
	var terrain := CartoonTerrain.new(); root.add_child(terrain)
	var stops: Array = Prepare._stops(terrain)
	var aerial := stops.filter(func(stop): return bool(stop.aerial)).size()
	check(aerial >= 3, "O passeio inclui a vista do céu (avião e queda).")
	check(stops.size() - aerial >= Layout.POI_SITES.size() + Layout.SITES.size(), "O passeio passa por todos os locais e casas no chão (%d paradas)." % stops.size())
	var all_finite := true
	for stop in stops:
		if not (stop.from as Vector3).is_finite() or (stop.from as Vector3).distance_to(stop.to) < 1.0: all_finite = false
	check(all_finite, "Todas as paradas têm câmera válida.")
	var holder := Node3D.new(); root.add_child(holder)
	var showcase: Node3D = Prepare._showcase(holder)
	var skins := showcase.get_children().filter(func(n): return n is SkinAvatar).size()
	var zombies := showcase.get_children().filter(func(n): return n is ZombieAvatar)
	check(skins == Cosmetics.SKINS.size() * 2, "Todas as roupas (modelo completo e leve) entram na preparação (%d)." % skins)
	check(zombies.size() == 2 and zombies.any(func(z): return z.corrupted), "Zumbi comum e corrompido entram na preparação.")
	var boot := FileAccess.get_file_as_string("res://scripts/boot_009.gd")
	check(boot.contains("Prepare.needs_preparation()") and boot.contains("Prepare.start("), "A abertura chama a preparação antes do lobby.")
	var overlay := FileAccess.get_file_as_string("res://scripts/loading_overlay_010.gd")
	check(overlay.contains("Prepare.sweep(") and overlay.contains("launcher.tscn"), "Depois do passeio o jogo volta ao lobby.")
	check(bool(ProjectSettings.get_setting("rendering/shader_compiler/shader_cache/enabled", true)), "O cache de shaders em disco está ligado.")
	holder.queue_free(); terrain.queue_free()
	await process_frame
	print("Preparação 0.2.0: %d/%d" % [checks - failures, checks])
	quit(1 if failures else 0)
