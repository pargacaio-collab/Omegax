class_name OnlineDialog016
extends Control
## Canvas-only modal: uses the launcher's existing touch dispatch and viewport.
var body: VBoxContainer
var _heading: Label
var _panel: PanelContainer
var title := "":
	set(value):
		title = value
		if is_instance_valid(_heading): _heading.text = value
var min_size := Vector2i(580, 360)

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 80
	var veil := ColorRect.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(.015, .005, .04, .76)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(veil)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(.055, .025, .12, .99)
	style.border_color = Color(.58, .33, .85)
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	for side in ["left", "right", "top", "bottom"]: style.set("content_margin_" + side, 18)
	_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_panel.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	_heading = Label.new()
	_heading.add_theme_font_size_override("font_size", 16)
	_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_heading)
	var close := Button.new()
	close.text = "VOLTAR"
	close.custom_minimum_size = Vector2(100, 44)
	close.pressed.connect(hide)
	header.add_child(close)
	body = VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(body)
	hide()

func popup_centered(dimensions := Vector2i.ZERO) -> void:
	var wanted := Vector2(dimensions if dimensions != Vector2i.ZERO else min_size)
	var available := get_viewport_rect().size - Vector2(80, 150)
	_panel.custom_minimum_size = wanted.min(available)
	show()

func get_controls() -> Array[Control]:
	var result: Array[Control] = []
	for node in find_children("*", "Control", true, false):
		if node is BaseButton or node is LineEdit or node is HSlider: result.append(node)
	return result
