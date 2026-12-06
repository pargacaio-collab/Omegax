extends SceneTree
## Ferramenta de desenvolvimento: abre o app e salva PNGs de cada tela.
## Uso (PC com tela ou xvfb): godot -s res://tools/capturar_telas.gd -- <pasta_saida>

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var pasta := args[0] if args.size() > 0 else "user://capturas"
	DirAccess.make_dir_recursive_absolute(pasta)
	root.size = Vector2i(540, 960)
	change_scene_to_file("res://cenas/main.tscn")
	for i in 60:
		await process_frame
	var main = current_scene
	var extras: Array = args.slice(1)
	for i in 5:
		main.mostrar(i)
		for k in 40:
			await process_frame
		root.get_texture().get_image().save_png(pasta.path_join("tela_%d.png" % i))
		if i == 0:
			var sc: ScrollContainer = main._telas[0].get_child(1)
			sc.scroll_vertical = 1400
			for k in 10:
				await process_frame
			root.get_texture().get_image().save_png(pasta.path_join("tela_0b.png"))
			sc.scroll_vertical = 0
	if "config" in extras:
		main.mostrar(0)
		main._config.abrir()
		for k in 30:
			await process_frame
		root.get_texture().get_image().save_png(pasta.path_join("config.png"))
		main._config.fechar()
	if "chat" in extras:
		main.mostrar(3)
		var tela = main._telas[3]
		tela._enviar_texto("oq é uvwatch?")
		for k in 150:
			await process_frame
		root.get_texture().get_image().save_png(pasta.path_join("chat.png"))
		tela._enviar_texto("qual a capital da frança")
		for k in 150:
			await process_frame
		root.get_texture().get_image().save_png(pasta.path_join("chat2.png"))
	if "alerta" in extras:
		main.mostrar(0)
		root.get_node("Alertas").testar()
		for k in 40:
			await process_frame
		root.get_texture().get_image().save_png(pasta.path_join("alerta.png"))
	quit()
