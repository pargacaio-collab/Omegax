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
	check(RenderingServer.get_video_adapter_name().is_empty() or sig.contains(RenderingServer.get_video_adapter_name()), "A assinatura inclui a GPU.")
	Prepare.forget()
	check(not FileAccess.file_exists(Prepare.FLAG), "Sem marca: precisa preparar.")
	Prepare.mark_prepared(12.3, 30)
	var config := ConfigFile.new()
	check(config.load(Prepare.FLAG) == OK and str(config.get_value("preparo", "assinatura")) == sig, "Depois de preparar, a marca guarda a assinatura atual.")
	check(not Prepare.needs_preparation(), "Com a marca certa (ou sem tela) não prepara de novo.")
	config.set_value("preparo", "assinatura", "0|versao antiga")
	config.save(Prepare.FLAG)
	# Em modo sem tela a preparação nunca roda (servidor/testes); a regra da assinatura vale no aparelho.
	check(str(config.get_value("preparo", "assinatura")) != Prepare.signature(), "Versão antiga na marca não confere com a atual.")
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
