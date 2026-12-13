extends Control
## Shared eight-slot selector; favorites use the existing saved profile wheel.
signal selected(id: String)
signal closed
const Profile = preload("res://scripts/profile_009.gd")
const Catalog = preload("res://scripts/cosmetic_catalog.gd")
var _cards: Array[Button] = []
var _labels: Array[Label] = []
var _icons: Array[TextureRect] = []
var _ids: Array = []
var _editing := false
var _heading: Label
var _edit: Button
var _stop: Button
var _close: Button

func _init() -> void:
	custom_minimum_size = Vector2(320, 360)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_heading = Label.new()
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_heading.add_theme_font_size_override("font_size", 16)
	_heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_heading)
	for index in 8:
		var button := Button.new()
		button.pressed.connect(_pick.bind(index))
		for state in ["normal", "hover", "pressed", "focus"]:
			var style := StyleBoxFlat.new()
			style.bg_color = Color(.10,.055,.19,.97) if state == "normal" else Color(.30,.13,.48)
			style.border_color = Color(.58,.37,.85,.8)
			style.set_border_width_all(1)
			style.set_corner_radius_all(9)
			button.add_theme_stylebox_override(state, style)
		add_child(button)
		_cards.append(button)
		var icon := TextureRect.new()
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(icon)
		_icons.append(icon)
		var caption := Label.new()
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.add_theme_font_size_override("font_size", 10)
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(caption)
		_labels.append(caption)
	_stop = Button.new()
	_stop.text = "PARAR"
	_stop.pressed.connect(func(): selected.emit(""))
	add_child(_stop)
	_edit = Button.new()
	_edit.text = "FAVORITOS"
	_edit.pressed.connect(func(): _editing = not _editing; refresh())
	add_child(_edit)
	_close = Button.new()
	_close.text = "FECHAR"
	_close.pressed.connect(func(): closed.emit())
	add_child(_close)
	resized.connect(_layout)
	refresh()

func refresh() -> void:
	_ids = Profile.get_emote_wheel()
	_heading.text = "TOQUE PARA PRIORIZAR" if _editing else "EMOTES FAVORITOS"
	_edit.text = "CONCLUIR" if _editing else "FAVORITOS"
	for index in 8:
		_cards[index].disabled = index >= _ids.size()
		var id := str(_ids[index]) if index < _ids.size() else ""
		_labels[index].text = str(Catalog.get_emote(id).get("name", "Vazio")).left(19) if not id.is_empty() else "Vazio"
		# Nome completo como dica: identifica o cartão (PC/acessibilidade/testes).
		_cards[index].tooltip_text = str(Catalog.get_emote(id).get("name", "")) if not id.is_empty() else ""
		var path := "res://art/ui/wardrobe/emote_" + id + ".png"
		_icons[index].texture = load(path) if not id.is_empty() and ResourceLoader.exists(path) else null
	_layout()

func _pick(index: int) -> void:
	if index >= _ids.size(): return
	var id := str(_ids[index])
	if _editing:
		_ids.remove_at(index)
		_ids.push_front(id)
		Profile.set_emote_wheel(_ids)
		refresh()
	else: selected.emit(id)

func get_controls() -> Array[Control]:
	var result: Array[Control] = []
	for card in _cards: result.append(card)
	result.append_array([_stop, _edit, _close])
	return result

func _layout() -> void:
	if _cards.is_empty() or size.x < 100 or size.y < 100: return
	var extent := size
	var center := Vector2(extent.x * .5, (extent.y - 44) * .5)
	var radius := minf(extent.x * .34, (extent.y - 72) * .36)
	var card_size := Vector2(minf(100,extent.x*.24),minf(80,extent.y*.18))
	_heading.position = Vector2(0, 0)
	_heading.size = Vector2(extent.x, 24)
	for index in 8:
		var angle := -PI*.5 + TAU*float(index)/8.0
		_cards[index].position = center + Vector2(cos(angle),sin(angle))*radius - card_size*.5
		_cards[index].size = card_size
		_icons[index].position = Vector2(5,3)
		_icons[index].size = Vector2(card_size.x-10,card_size.y-24)
		_labels[index].position = Vector2(0,card_size.y-22)
		_labels[index].size = Vector2(card_size.x,20)
	_stop.position = center - Vector2(38,20)
	_stop.size = Vector2(76,40)
	_edit.position = Vector2(10,extent.y-38)
	_edit.size = Vector2(extent.x*.5-15,34)
	_close.position = Vector2(extent.x*.5+5,extent.y-38)
	_close.size = Vector2(extent.x*.5-15,34)
	queue_redraw()

func _draw() -> void:
	var center := Vector2(size.x*.5,(size.y-44)*.5)
	var radius := minf(size.x*.34,(size.y-72)*.36)
	draw_arc(center,radius,0,TAU,80,Color(.60,.34,.90,.38),2,true)
