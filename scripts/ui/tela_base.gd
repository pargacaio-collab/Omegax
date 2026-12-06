extends VBoxContainer
## Base das telas com título fixo e conteúdo rolável.

const UI := preload("res://scripts/ui/ui.gd")

var conteudo: VBoxContainer


func montar_base(titulo: String, icone: String) -> void:
	add_theme_constant_override("separation", 0)
	var barra := PanelContainer.new()
	barra.add_theme_stylebox_override("panel", UI.caixa(UI.PAINEL, 0, Color.TRANSPARENT, 0, 24))
	add_child(barra)
	var h := UI.hbox(20)
	barra.add_child(h)
	h.add_child(UI.icone(icone, 72))
	var l := UI.label(titulo, "TituloGrande")
	l.custom_minimum_size.y = 96
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	conteudo = UI.vbox(32)
	conteudo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var m := UI.margem(32, conteudo)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(m)
