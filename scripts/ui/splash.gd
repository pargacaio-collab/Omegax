extends Control
## Splash de 1,5 s com o ícone e "Sun Time".

const UI := preload("res://scripts/ui/ui.gd")


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fundo := ColorRect.new()
	fundo.color = UI.FUNDO
	fundo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(fundo)
	var centro := CenterContainer.new()
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centro)
	var v := UI.vbox(40)
	centro.add_child(v)
	var img := TextureRect.new()
	if ResourceLoader.exists("res://icon.png"):
		img.texture = load("res://icon.png")
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	img.custom_minimum_size = Vector2(440, 440)
	v.add_child(img)
	var l := UI.label_centro("Sun Time", "TituloGrande", 96)
	v.add_child(l)
	v.add_child(UI.label_centro("UVWATCH", "Subtitulo"))
	v.pivot_offset = Vector2(220, 300)
	v.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(v, "modulate:a", 1.0, 0.35)
	tw.tween_interval(0.95)
	tw.tween_property(v, "modulate:a", 0.0, 0.2)
	tw.tween_callback(func(): get_tree().change_scene_to_file("res://cenas/main.tscn"))
