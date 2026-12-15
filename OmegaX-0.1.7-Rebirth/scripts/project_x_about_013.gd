class_name ProjectXAbout013
extends VBoxContainer
## A identidade da equipe fica acessível nas configurações, sem texto de autor no jogo.
const Settings = preload("res://scripts/user_settings.gd")
const CREATOR := "Caio André Piedade Parga"

func _ready() -> void:
	name = "ProjectXAbout013"
	add_theme_constant_override("separation",10)
	var logo := TextureRect.new()
	logo.name = "ProjectXLogo"
	logo.texture = preload("res://art/references/project_x.jpg")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(0,clampf(get_viewport_rect().size.y*.18,60,125))
	add_child(logo)
	_label("Project X",24)
	_label(Settings.tr_text("Criador do jogo","Game creator"),13)
	_label(CREATOR,18)
	_label("© 2026 Project X",12)

func _label(caption: String, font_size: int) -> void:
	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size",font_size)
	add_child(label)
