extends Control

const Settings = preload("res://scripts/user_settings.gd")
const Loader = preload("res://scripts/scene_loader.gd")
const Prepare = preload("res://scripts/game_prepare_020.gd")


func _ready() -> void:
	Settings.apply_display()
	get_tree().quit_on_go_back = false
	get_tree().auto_accept_quit = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(black)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.modulate.a = 0
	column.add_theme_constant_override("separation", 16)
	center.add_child(column)
	var logo := TextureRect.new()
	logo.texture = load("res://art/references/project_x.jpg")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(580, 350)
	column.add_child(logo)
	var copyright := Label.new()
	copyright.text = "© 2026 Project X. Todos os direitos reservados."
	copyright.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	copyright.add_theme_font_size_override("font_size", 13)
	copyright.modulate.a = 0.5
	column.add_child(copyright)
	var tween := create_tween()
	tween.tween_property(column, "modulate:a", 1.0, 0.7)
	tween.tween_interval(1.25)
	tween.tween_property(column, "modulate:a", 0.0, 0.6)
	tween.tween_interval(0.15)
	tween.tween_callback(func():
		# 0.2.0: na primeira vez (ou depois de atualizar) prepara tudo antes do lobby.
		if Prepare.needs_preparation():
			Prepare.start(get_tree())
		else:
			Loader.go(get_tree(), "res://scenes/launcher.tscn", "Carregando lobby…"))
