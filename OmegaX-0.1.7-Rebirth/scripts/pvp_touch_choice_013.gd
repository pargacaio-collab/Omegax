class_name PvpTouchChoice013
extends HBoxContainer
## Seleção embutida no mesmo Canvas: nenhum PopupMenu captura o toque da sala.
signal item_selected(index: int)
var selected := 0
var item_count: int:
	get: return _labels.size()
var disabled := false:
	set(value):
		disabled = value
		_refresh()
var fit_to_longest_item := false
var _labels: Array[String] = []
var _ids: Array[int] = []
var _previous: Button
var _next: Button
var _value: Button

func _init() -> void:
	add_theme_constant_override("separation",4)
	_previous = _button("−")
	_value = _button("")
	_next = _button("+")
	_previous.custom_minimum_size.x = 40
	_next.custom_minimum_size.x = 40
	_value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_value.clip_text = true
	_value.add_theme_font_size_override("font_size",12)
	_previous.pressed.connect(func(): _step(-1))
	_next.pressed.connect(func(): _step(1))
	_value.pressed.connect(func(): _step(1))

func _button(caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 44
	button.add_theme_font_size_override("font_size",18)
	button.focus_mode = Control.FOCUS_ALL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(.10,.055,.20)
	style.border_color = Color(.40,.24,.60)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	button.add_theme_stylebox_override("normal",style)
	var active := style.duplicate() as StyleBoxFlat
	active.bg_color = Color(.26,.13,.40)
	button.add_theme_stylebox_override("pressed",active)
	button.add_theme_stylebox_override("hover",active)
	add_child(button)
	return button

func add_item(caption: String, id: int = -1) -> void:
	_labels.append(caption)
	_ids.append(_ids.size() if id < 0 else id)
	_refresh()

func get_item_id(index: int) -> int:
	return _ids[index] if index >= 0 and index < _ids.size() else -1

func get_selected_id() -> int:
	return get_item_id(selected)

func get_item_count() -> int:
	return _labels.size()

func select(index: int) -> void:
	selected = clampi(index,0,maxi(0,_labels.size()-1))
	_refresh()

func _step(direction: int) -> void:
	if disabled or _labels.is_empty(): return
	var next := clampi(selected+direction,0,_labels.size()-1)
	if next == selected: return
	select(next)
	item_selected.emit(selected)

func _refresh() -> void:
	if _value == null: return
	_value.text = _labels[selected] if not _labels.is_empty() else ""
	_value.tooltip_text = _value.text
	_previous.disabled = disabled or selected <= 0
	_next.disabled = disabled or selected >= _labels.size()-1
	_value.disabled = disabled or _labels.size() < 2

func get_controls() -> Array[Control]:
	return [_previous,_value,_next]
