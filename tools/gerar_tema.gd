extends SceneTree
## Gera res://tema/tema.tres (tema escuro do Sun Time).
## Uso: godot --headless -s res://tools/gerar_tema.gd

const FUNDO := Color("#0D0D0D")
const PAINEL := Color("#1B100A")
const PAINEL_2 := Color("#2A190E")
const LARANJA := Color("#FF7A00")
const LARANJA_ESCURO := Color("#C25A00")
const CREME := Color("#FFE8CC")
const CREME_SUAVE := Color("#CDB59A")


func caixa(cor: Color, raio: int = 28, borda: Color = Color.TRANSPARENT, largura_borda: int = 0, margem: int = 24) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = cor
	s.set_corner_radius_all(raio)
	s.border_color = borda
	s.set_border_width_all(largura_borda)
	s.content_margin_left = margem
	s.content_margin_right = margem
	s.content_margin_top = margem * 0.6
	s.content_margin_bottom = margem * 0.6
	s.anti_aliasing = true
	return s


func _init() -> void:
	var t := Theme.new()
	var regular: FontFile = load("res://fontes/Nunito-Regular.ttf")
	var negrito: FontFile = load("res://fontes/Nunito-ExtraBold.ttf")
	t.default_font = regular
	t.default_font_size = 40

	# Label
	t.set_color("font_color", "Label", CREME)
	t.set_font_size("font_size", "Label", 40)

	# Variações de Label
	for v in ["Titulo", "TituloGrande", "Subtitulo", "Pequeno", "Destaque"]:
		t.set_type_variation(v, "Label")
	t.set_font("font", "TituloGrande", negrito)
	t.set_font_size("font_size", "TituloGrande", 64)
	t.set_color("font_color", "TituloGrande", LARANJA)
	t.set_font("font", "Titulo", negrito)
	t.set_font_size("font_size", "Titulo", 48)
	t.set_color("font_color", "Titulo", CREME)
	t.set_font("font", "Subtitulo", negrito)
	t.set_font_size("font_size", "Subtitulo", 40)
	t.set_color("font_color", "Subtitulo", LARANJA)
	t.set_font_size("font_size", "Pequeno", 32)
	t.set_color("font_color", "Pequeno", CREME_SUAVE)
	t.set_font("font", "Destaque", negrito)
	t.set_font_size("font_size", "Destaque", 96)
	t.set_color("font_color", "Destaque", CREME)

	# RichTextLabel
	t.set_color("default_color", "RichTextLabel", CREME)
	t.set_font_size("normal_font_size", "RichTextLabel", 38)
	t.set_font_size("bold_font_size", "RichTextLabel", 38)
	t.set_font("bold_font", "RichTextLabel", negrito)

	# Panel / PanelContainer
	t.set_stylebox("panel", "Panel", caixa(FUNDO, 0))
	t.set_stylebox("panel", "PanelContainer", caixa(PAINEL, 36, Color("#3A2414"), 2, 32))
	t.set_type_variation("Card", "PanelContainer")
	t.set_stylebox("panel", "Card", caixa(PAINEL, 36, Color("#3A2414"), 2, 32))
	t.set_type_variation("Fundo", "PanelContainer")
	t.set_stylebox("panel", "Fundo", caixa(FUNDO, 0, Color.TRANSPARENT, 0, 0))
	t.set_type_variation("BarraInferior", "PanelContainer")
	var barra := caixa(PAINEL, 0, Color("#3A2414"), 0, 8)
	barra.border_width_top = 3
	barra.border_color = Color("#3A2414")
	t.set_stylebox("panel", "BarraInferior", barra)

	# Button
	t.set_font("font", "Button", negrito)
	t.set_font_size("font_size", "Button", 40)
	t.set_color("font_color", "Button", Color("#1A0D00"))
	t.set_color("font_hover_color", "Button", Color("#1A0D00"))
	t.set_color("font_pressed_color", "Button", Color("#1A0D00"))
	t.set_color("font_focus_color", "Button", Color("#1A0D00"))
	t.set_color("font_disabled_color", "Button", Color("#6B5A48"))
	t.set_stylebox("normal", "Button", caixa(LARANJA, 28, Color.TRANSPARENT, 0, 32))
	t.set_stylebox("hover", "Button", caixa(LARANJA.lightened(0.1), 28, Color.TRANSPARENT, 0, 32))
	t.set_stylebox("pressed", "Button", caixa(LARANJA_ESCURO, 28, Color.TRANSPARENT, 0, 32))
	t.set_stylebox("disabled", "Button", caixa(PAINEL_2, 28, Color.TRANSPARENT, 0, 32))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())

	# Botão secundário (contorno)
	t.set_type_variation("BotaoSecundario", "Button")
	for est in ["normal", "hover", "pressed"]:
		var c := PAINEL_2 if est != "pressed" else Color("#3A2414")
		t.set_stylebox(est, "BotaoSecundario", caixa(c, 28, LARANJA, 3, 28))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(k, "BotaoSecundario", CREME)

	# Chip (sugestões da Sunny)
	t.set_type_variation("Chip", "Button")
	t.set_font_size("font_size", "Chip", 32)
	for est in ["normal", "hover", "pressed"]:
		var c := Color("#2A190E") if est != "pressed" else Color("#4A2A10")
		t.set_stylebox(est, "Chip", caixa(c, 40, LARANJA, 2, 26))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(k, "Chip", CREME)

	# Aba da barra inferior
	t.set_type_variation("BotaoAba", "Button")
	t.set_font_size("font_size", "BotaoAba", 28)
	var aba := StyleBoxEmpty.new()
	aba.content_margin_top = 10
	aba.content_margin_bottom = 10
	for est in ["normal", "hover", "pressed", "hover_pressed"]:
		t.set_stylebox(est, "BotaoAba", aba)
	t.set_color("font_color", "BotaoAba", CREME_SUAVE)
	t.set_color("font_hover_color", "BotaoAba", CREME)
	t.set_color("font_pressed_color", "BotaoAba", LARANJA)
	t.set_color("font_hover_pressed_color", "BotaoAba", LARANJA)
	t.set_color("font_focus_color", "BotaoAba", CREME_SUAVE)
	t.set_color("icon_normal_color", "BotaoAba", CREME_SUAVE)
	t.set_color("icon_pressed_color", "BotaoAba", LARANJA)
	t.set_color("icon_hover_pressed_color", "BotaoAba", LARANJA)

	# OptionButton / PopupMenu
	t.set_stylebox("normal", "OptionButton", caixa(PAINEL_2, 24, LARANJA, 2, 28))
	t.set_stylebox("hover", "OptionButton", caixa(PAINEL_2, 24, LARANJA, 2, 28))
	t.set_stylebox("pressed", "OptionButton", caixa(PAINEL_2, 24, LARANJA, 2, 28))
	t.set_stylebox("focus", "OptionButton", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(k, "OptionButton", CREME)
	t.set_stylebox("panel", "PopupMenu", caixa(PAINEL_2, 24, LARANJA, 2, 20))
	t.set_font_size("font_size", "PopupMenu", 40)
	t.set_color("font_color", "PopupMenu", CREME)
	t.set_color("font_hover_color", "PopupMenu", LARANJA)
	t.set_stylebox("hover", "PopupMenu", caixa(Color("#3A2414"), 16, Color.TRANSPARENT, 0, 12))
	t.set_constant("v_separation", "PopupMenu", 24)

	# LineEdit / SpinBox
	t.set_stylebox("normal", "LineEdit", caixa(PAINEL_2, 40, Color("#5A3A1A"), 2, 30))
	t.set_stylebox("focus", "LineEdit", caixa(PAINEL_2, 40, LARANJA, 3, 30))
	t.set_color("font_color", "LineEdit", CREME)
	t.set_color("font_placeholder_color", "LineEdit", CREME_SUAVE.darkened(0.3))
	t.set_color("caret_color", "LineEdit", LARANJA)
	t.set_font_size("font_size", "LineEdit", 40)

	# Slider
	var trilho := caixa(Color("#3A2414"), 12, Color.TRANSPARENT, 0, 0)
	trilho.content_margin_top = 10
	trilho.content_margin_bottom = 10
	t.set_stylebox("slider", "HSlider", trilho)
	var area := caixa(LARANJA, 12, Color.TRANSPARENT, 0, 0)
	area.content_margin_top = 10
	area.content_margin_bottom = 10
	t.set_stylebox("grabber_area", "HSlider", area)
	t.set_stylebox("grabber_area_highlight", "HSlider", area)
	var g := Image.create(56, 56, false, Image.FORMAT_RGBA8)
	g.fill(Color(0, 0, 0, 0))
	for y in 56:
		for x in 56:
			var d := Vector2(x - 27.5, y - 27.5).length()
			if d <= 26.0:
				g.set_pixel(x, y, CREME if d < 22 else LARANJA)
	var tex := ImageTexture.create_from_image(g)
	t.set_icon("grabber", "HSlider", tex)
	t.set_icon("grabber_highlight", "HSlider", tex)

	# ScrollContainer: barras discretas
	var sb := caixa(Color(1, 1, 1, 0.0), 8, Color.TRANSPARENT, 0, 0)
	t.set_stylebox("scroll", "VScrollBar", sb)
	t.set_stylebox("grabber", "VScrollBar", caixa(Color(1, 0.48, 0, 0.35), 8, Color.TRANSPARENT, 0, 4))
	t.set_stylebox("grabber_highlight", "VScrollBar", caixa(Color(1, 0.48, 0, 0.6), 8, Color.TRANSPARENT, 0, 4))
	t.set_stylebox("grabber_pressed", "VScrollBar", caixa(Color(1, 0.48, 0, 0.8), 8, Color.TRANSPARENT, 0, 4))

	# CheckButton / CheckBox
	t.set_color("font_color", "CheckBox", CREME)

	# Separadores
	t.set_constant("separation", "VBoxContainer", 24)
	t.set_constant("separation", "HBoxContainer", 20)
	var linha := StyleBoxLine.new()
	linha.color = Color("#3A2414")
	linha.thickness = 2
	t.set_stylebox("separator", "HSeparator", linha)

	# Diálogos
	t.set_stylebox("panel", "AcceptDialog", caixa(PAINEL, 28, LARANJA, 2, 30))

	var err := ResourceSaver.save(t, "res://tema/tema.tres")
	print("tema salvo: ", err == OK)
	quit()
