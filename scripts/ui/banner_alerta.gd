extends Control
## Banner/popup do alerta em primeiro plano, na cor do nível. Toque para fechar.

const UI := preload("res://scripts/ui/ui.gd")
const DURACAO := 7.0

var _painel: PanelContainer
var _estilo: StyleBoxFlat
var _titulo: Label
var _corpo: Label
var _icone: Control
var _tween: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := UI.margem(28)
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(m)
	_painel = PanelContainer.new()
	_estilo = UI.caixa(Color("#F77F00"), 36, Color.WHITE, 4, 32)
	_estilo.shadow_color = Color(0, 0, 0, 0.5)
	_estilo.shadow_size = 24
	_painel.add_theme_stylebox_override("panel", _estilo)
	_painel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var topo := VBoxContainer.new()
	topo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(topo)
	topo.add_child(_painel)
	var h := UI.hbox(24)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_painel.add_child(h)
	_icone = UI.icone("radiacao", 130, Color("#1B100A"))
	_icone.cor_fundo = Color.WHITE
	h.add_child(_icone)
	var v := UI.vbox(6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	_titulo = UI.label("Alerta de Radiação", "Titulo")
	_titulo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_titulo)
	_corpo = UI.label("", "", 36)
	_corpo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_corpo)
	_painel.gui_input.connect(func(e):
		if (e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed):
			esconder())
	_painel.visible = false


func mostrar(_indice: float, n: int, titulo: String, corpo: String) -> void:
	var cor := UvLevels.cor_por_idx(n)
	var txt := UvLevels.cor_texto_sobre(n)
	_estilo.bg_color = cor
	_titulo.text = titulo
	_corpo.text = corpo
	_titulo.add_theme_color_override("font_color", txt)
	_corpo.add_theme_color_override("font_color", txt)
	_painel.visible = true
	_painel.modulate.a = 0.0
	_painel.position.y = -60.0
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = create_tween().set_parallel()
	_tween.tween_property(_painel, "modulate:a", 1.0, 0.25)
	_tween.tween_property(_painel, "position:y", 0.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.chain().tween_interval(DURACAO)
	_tween.chain().tween_callback(esconder)


func esconder() -> void:
	if not _painel.visible:
		return
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_painel, "modulate:a", 0.0, 0.2)
	_tween.tween_callback(func(): _painel.visible = false)
